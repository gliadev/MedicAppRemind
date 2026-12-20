//
//  NotificationScheduling.swift
//  MedicAppRemind
//
//  F11.S5 (risk 2) — The seam between `NotificationService` and the notification center.
//  The service hands over plain `Sendable` values; only the system adapter touches
//  `UNUserNotificationCenter` and its non-`Sendable` request types. Tests use a fake, so
//  the refresh's fail-safe rules are checked without the real center.
//

import Foundation
import UserNotifications

/// A local notification ready to be scheduled, in value form.
struct PendingNotification: Equatable, Sendable {
    /// When the notification fires.
    enum Trigger: Equatable, Sendable {
        /// Matches calendar components: a time of day (repeating dose reminders) or a
        /// full day and time (one-shot alerts).
        case calendar(DateComponents, repeats: Bool)
        /// Once, this many seconds from now (a snooze).
        case after(TimeInterval)
    }

    var identifier: String
    var kind: PlannedReminder.Kind
    /// Supplies the payload's medication id. Its name never reaches the content.
    var medication: Medication
    /// Which dose a dose reminder is for, carried in its payload.
    var occurrence: DoseOccurrenceReference?
    var trigger: Trigger
}

/// What `NotificationService` needs from a notification center.
protocol NotificationScheduling: Sendable {
    /// The identifiers of every request still waiting to fire.
    func pendingIdentifiers() async -> [String]
    /// Schedules the notification, replacing any pending one with the same identifier.
    func add(_ notification: PendingNotification) async throws
    /// Cancels the pending requests with these identifiers.
    func removePending(withIdentifiers identifiers: [String]) async
}

/// The real center. Resolves `UNUserNotificationCenter.current()` per call rather than
/// storing it, since it isn't `Sendable`.
struct SystemNotificationCenter: NotificationScheduling {
    func pendingIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    func add(_ notification: PendingNotification) async throws {
        let content = NotificationService.notificationContent(
            for: notification.kind,
            medication: notification.medication,
            occurrence: notification.occurrence
        )
        let trigger: UNNotificationTrigger = switch notification.trigger {
        case .calendar(let components, let repeats):
            UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        case .after(let seconds):
            UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        }
        let request = UNNotificationRequest(identifier: notification.identifier, content: content, trigger: trigger)
        try await UNUserNotificationCenter.current().add(request)
    }

    func removePending(withIdentifiers identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}
