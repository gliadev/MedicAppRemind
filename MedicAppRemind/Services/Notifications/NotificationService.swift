//
//  NotificationService.swift
//  MedicAppRemind
//
//  F3.S1 — Local dose reminders (the "effect"). The planning is pure and tested
//  (see DoseSchedule+DoseTriggers); this layer turns those components into repeating
//  UNCalendarNotificationTriggers.
//
//  F11.S5 (risk 2) — One shared service, and a fail-safe refresh: it reads the plans
//  itself and touches nothing when that read fails; it never clears everything, so a
//  pending snooze survives; a request iOS rejects is logged and keeps its previous
//  version; and refreshes run one after the other. The center sits behind
//  `NotificationScheduling`, so tests use a fake.
//

import Foundation
import OSLog
import UserNotifications

/// Schedules and cancels local notifications for medication doses.
///
/// An `actor` so reminder bookkeeping is serialized off the main thread; UI presentation
/// (F3.S3 delegate) is the only part that needs the main actor. The app uses `shared`,
/// so the launch, the editor, the notification and Siri all refresh through one queue.
actor NotificationService {
    /// Reads every medication with its schedules: the refresh's input.
    typealias PlanSource = @Sendable () async throws -> [MedicationPlan]

    private static let logger = Logger(subsystem: "dev.gliadev.MedicAppRemind", category: "Reminders")

    private let center: any NotificationScheduling
    private let planSource: PlanSource
    /// The last refresh started; the next one waits for it.
    private var latestRefresh: Task<Void, Never>?

    init(center: any NotificationScheduling = SystemNotificationCenter(), planSource: @escaping PlanSource) {
        self.center = center
        self.planSource = planSource
    }

    /// Requests permission for alerts, sound and badge. Returns `false` if denied or on
    /// error, so callers can degrade gracefully rather than assume reminders will fire.
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return granted ?? false
    }

    /// Recomputes and reprograms every medication's reminders — dose, low-stock and
    /// expiry — honoring the 64 pending limit. The single scheduling entry point: called
    /// on app launch and after each write that moves a date (intake, edit, scan).
    ///
    /// Fail-safe (F11.S5):
    /// - It reads the plans itself; if that read fails, no reminder is touched.
    /// - Only requests the new plan no longer contains are removed, and a pending snooze
    ///   of an existing medication is kept (it takes one slot of the budget).
    /// - A request iOS rejects is logged and keeps its previous version; the rest are
    ///   still scheduled.
    /// - Refreshes are serialized: one that starts while another runs waits for it. The
    ///   actor alone doesn't guarantee that, since each `await` lets another call in.
    ///
    /// - Parameter referenceDate: "now"; injectable for tests.
    func refreshAllReminders(from referenceDate: Date = .now, calendar: Calendar = .current) async {
        let previous = latestRefresh
        let refresh = Task {
            await previous?.value
            await performRefresh(from: referenceDate, calendar: calendar)
        }
        latestRefresh = refresh
        await refresh.value
    }

    /// One refresh, run only after the previous one has finished.
    private func performRefresh(from referenceDate: Date, calendar: Calendar) async {
        let plans: [MedicationPlan]
        do {
            plans = try await planSource()
        } catch {
            Self.logger.error("Reminder refresh skipped, the plans could not be read: \(String(describing: error), privacy: .public)")
            return
        }
        let medicationsByID = Dictionary(plans.map { ($0.medication.id, $0.medication) }) { first, _ in first }
        let snoozeIdentifiers = Set(plans.map(\.medication.snoozeIdentifier))

        let pending = await center.pendingIdentifiers()
        let keptSnoozes = pending.filter { snoozeIdentifiers.contains($0) }
        let reminders = plannedReminders(
            for: plans,
            from: referenceDate,
            calendar: calendar,
            limit: max(0, PlannedReminder.maxPending - keptSnoozes.count)
        )
        let kept = Set(reminders.map(\.identifier)).union(keptSnoozes)
        let obsolete = pending.filter { !kept.contains($0) }
        if !obsolete.isEmpty {
            await center.removePending(withIdentifiers: obsolete)
        }

        for reminder in reminders {
            guard let medication = medicationsByID[reminder.medicationID] else { continue }
            let notification = PendingNotification(
                identifier: reminder.identifier,
                kind: reminder.kind,
                medication: medication,
                occurrence: reminder.occurrence,
                trigger: .calendar(reminder.component, repeats: reminder.repeats)
            )
            do {
                try await center.add(notification)
            } catch {
                Self.logger.error("Reminder \(reminder.identifier, privacy: .public) could not be scheduled: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Registers the actionable dose category, so dose reminders show the
    /// "Tomada"/"Posponer" buttons. Call once at launch, before the first reminder
    /// is scheduled.
    func registerDoseCategory() {
        UNUserNotificationCenter.current().setNotificationCategories([.makeDose()])
    }

    /// Schedules a one-shot reminder `DoseAction.snoozeInterval` from now for the
    /// "Posponer" action. Replaces any pending snooze for the same medication so
    /// repeated postponing never stacks.
    ///
    /// - Parameter occurrence: the scheduled instant of the postponed dose. The snooze
    ///   carries it, so "Tomada" on the snooze logs that dose and not a new one (F11.S5).
    func scheduleSnooze(for medication: Medication, occurrence: Date) async {
        await center.removePending(withIdentifiers: [medication.snoozeIdentifier])
        let notification = PendingNotification(
            identifier: medication.snoozeIdentifier,
            kind: .dose,
            medication: medication,
            occurrence: .instant(occurrence),
            trigger: .after(Double(DoseAction.snoozeInterval.components.seconds))
        )
        do {
            try await center.add(notification)
        } catch {
            Self.logger.error("Snooze \(notification.identifier, privacy: .public) could not be scheduled: \(String(describing: error), privacy: .public)")
        }
    }

    /// The localized content of a reminder: title, body, sound, the `medicationID` in
    /// `userInfo` for the F3.S3 deep-link, and the actionable category on dose reminders.
    /// A dose reminder's `occurrence` also goes into `userInfo` (F11.S5), so the response
    /// identifies the dose and not just the medication.
    ///
    /// Title and body are intentionally generic — medication names and doses are clinical
    /// data and must not appear on the lock screen. The deep-link in `userInfo` routes the
    /// user to the full detail once the device is unlocked.
    ///
    /// `static nonisolated` and pure, so tests assert the real content (and the privacy
    /// guarantee) without the actor or `UNUserNotificationCenter`. `locale` pins the
    /// language in tests; production follows the user's locale.
    static nonisolated func notificationContent(
        for kind: PlannedReminder.Kind,
        medication: Medication,
        occurrence: DoseOccurrenceReference? = nil,
        locale: Locale = .current
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        switch kind {
        case .dose:
            content.title = localized("Hora de tu medicación", locale: locale)
            content.body = localized("Tienes una toma pendiente.", locale: locale)
            content.categoryIdentifier = UNNotificationCategory.doseIdentifier
        case .lowStock:
            content.title = localized("Stock bajo", locale: locale)
            content.body = localized("Recarga tu medicación pronto.", locale: locale)
        case .expiry:
            content.title = localized("Medicación por caducar", locale: locale)
            content.body = localized("Revisa la caducidad de tu medicación.", locale: locale)
        }
        content.sound = .default
        content.userInfo = DosePayload(medicationID: medication.id, occurrence: occurrence).userInfo
        return content
    }

    /// Looks a catalog string up in `locale`, the same way the other pure text helpers do.
    private static nonisolated func localized(_ resource: LocalizedStringResource, locale: Locale) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

/// Why the shared refresh couldn't read the plans.
enum ReminderRefreshError: Error {
    /// The app's store couldn't be opened.
    case storeUnavailable
}

extension NotificationService {
    /// The app's single reminder service, shared by the launch, the editor, the
    /// notification response and the App Intents, so their refreshes queue up instead
    /// of overlapping. Each refresh reads through a fresh store actor (a fresh context),
    /// so it sees exactly what has been saved, whichever actor saved it.
    static let shared = NotificationService(planSource: {
        guard let container = PersistenceController.shared?.container else {
            throw ReminderRefreshError.storeUnavailable
        }
        return try await MedicationStoreActor(modelContainer: container).fetchPlans()
    })
}
