//
//  NotificationService.swift
//  MedicAppRemind
//
//  F3.S1 — Local dose reminders (the "effect"). The planning is pure and tested
//  (see DoseSchedule+DoseTriggers); this layer turns those components into repeating
//  UNCalendarNotificationTriggers. The notification center is resolved per call rather
//  than stored, since UNUserNotificationCenter is not Sendable.
//

import Foundation
import UserNotifications

/// Schedules and cancels local notifications for medication doses.
///
/// An `actor` so reminder bookkeeping is serialized off the main thread; UI presentation
/// (F3.S3 delegate) is the only part that needs the main actor.
actor NotificationService {

    /// Requests permission for alerts, sound and badge. Returns `false` if denied or on
    /// error, so callers can degrade gracefully rather than assume reminders will fire.
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return granted ?? false
    }

    /// Recomputes and reprograms every medication's reminders — dose, low-stock and
    /// expiry — honoring the 64 pending limit. The single scheduling entry point: called
    /// on app launch and after each write that moves a date (intake, edit, scan). Clears
    /// all pending requests first, so it is idempotent.
    ///
    /// - Parameter referenceDate: "now"; injectable for tests.
    func refreshAllReminders(
        for plans: [MedicationPlan],
        from referenceDate: Date = .now,
        calendar: Calendar = .current
    ) async {
        let reminders = plannedReminders(for: plans, from: referenceDate, calendar: calendar)
        let medicationsByID = Dictionary(plans.map { ($0.medication.id, $0.medication) }) { first, _ in first }
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for reminder in reminders {
            guard let medication = medicationsByID[reminder.medicationID] else { continue }
            let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.component, repeats: reminder.repeats)
            let request = UNNotificationRequest(
                identifier: reminder.identifier,
                content: Self.notificationContent(
                    for: reminder.kind,
                    medication: medication,
                    occurrence: reminder.occurrence
                ),
                trigger: trigger
            )
            try? await center.add(request)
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
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [medication.snoozeIdentifier])
        let seconds = Double(DoseAction.snoozeInterval.components.seconds)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let request = UNNotificationRequest(
            identifier: medication.snoozeIdentifier,
            content: Self.notificationContent(for: .dose, medication: medication, occurrence: .instant(occurrence)),
            trigger: trigger
        )
        try? await center.add(request)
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
