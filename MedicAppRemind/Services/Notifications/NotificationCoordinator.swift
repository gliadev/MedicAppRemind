//
//  NotificationCoordinator.swift
//  MedicAppRemind
//
//  F3.S3 — The effect side of notification responses: the delegate that turns a
//  user's interaction into persistence writes and navigation. It owns no clinical
//  logic — it parses the response, asks the pure `doseResponse`/`recordedDose`
//  reducers what to do, and dispatches that to the store actor, the notification
//  service, and the router.
//
//  F11.S5 — The dose comes from the payload (its time of day, or the original instant
//  of a snooze), not from the delivery date, so a late or postponed notification still
//  logs the dose Hoy shows.
//

import Foundation
import UserNotifications

/// Receives notification responses and foreground presentations, dispatching the
/// pure decision to the store, the notification service and the router.
///
/// `@MainActor` because it touches the router (UI state); data work hops to the
/// `MedicationStoreActor`. The delegate callbacks are `nonisolated` so they can
/// extract the `Sendable` essentials off the non-`Sendable` notification objects
/// before crossing onto the main actor.
@MainActor
final class NotificationCoordinator: NSObject {
    private let store: MedicationStoreActor
    private let notificationService: NotificationService
    private let router: AppRouter

    init(store: MedicationStoreActor, notificationService: NotificationService, router: AppRouter) {
        self.store = store
        self.notificationService = notificationService
        self.router = router
    }

    /// Dispatches a decided outcome. The dose is the occurrence the payload names,
    /// resolved against the delivery date, so "Tomada" stays idempotent across a double
    /// tap, a late delivery and a snooze, and matches the dose Hoy shows.
    private func handle(_ outcome: DoseResponse, payload: DosePayload?, deliveredAt: Date) async {
        let scheduledAt = payload?.scheduledOccurrence(deliveredAt: deliveredAt, calendar: .current) ?? deliveredAt
        switch outcome {
        case .recordTaken(let medicationID):
            await recordTaken(medicationID: medicationID, scheduledAt: scheduledAt)
        case .snooze(let medicationID):
            await snooze(medicationID: medicationID, scheduledAt: scheduledAt)
        case .openDetail(let medicationID):
            router.openMedication(medicationID)
        case .ignore:
            break
        }
    }

    /// Logs the taken dose and decrements stock through the actor, then reprograms
    /// reminders (stock moved, so the refill date moved). Idempotent: the actor
    /// no-ops a repeat of the same occurrence, and we only refresh when it wrote.
    private func recordTaken(medicationID: UUID, scheduledAt: Date) async {
        let didRecord = (try? await logScheduledDose(
            medicationID: medicationID,
            scheduledAt: scheduledAt,
            takenAt: .now,
            using: store
        )) ?? false
        guard didRecord else { return }
        let plans = (try? await store.fetchPlans()) ?? []
        await notificationService.refreshAllReminders(for: plans)
    }

    /// Reschedules the reminder a few minutes out for the "Posponer" action. The snooze
    /// carries the postponed dose's instant, so "Tomada" on it logs that same dose.
    private func snooze(medicationID: UUID, scheduledAt: Date) async {
        guard let medication = try? await store.medication(id: medicationID) else { return }
        await notificationService.scheduleSnooze(for: medication, occurrence: scheduledAt)
    }
}

extension NotificationCoordinator: UNUserNotificationCenterDelegate {
    /// Shows dose reminders while the app is in the foreground (banner + sound),
    /// so an open app never silently swallows a dose.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// Extracts the `Sendable` essentials from the response, then dispatches the
    /// decided outcome on the main actor.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let payload = DosePayload(userInfo: response.notification.request.content.userInfo)
        let outcome = doseResponse(actionIdentifier: response.actionIdentifier, medicationID: payload?.medicationID)
        let deliveredAt = response.notification.date
        await handle(outcome, payload: payload, deliveredAt: deliveredAt)
    }
}
