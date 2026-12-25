//
//  Medication+LowStockAlert.swift
//  MedicAppRemind
//
//  F3.S2 — Pure low-stock alert date (the "decision"). Derived entirely from
//  `refillDate` so the clinical formula lives in one place; the NotificationService
//  turns this date into a one-shot trigger (the "effect"). No UserNotifications import.
//  F11.S5 — At a fixed 09:00 that is still ahead, never on a past minute (bug 6).
//

import Foundation

extension Medication {
    /// The hour of day low-stock alerts fire at, the same morning hour as expiry alerts.
    static let lowStockAlertHour = 9

    /// When to warn the patient to refill: `lowStockAlertHour` on the day this
    /// medication's remaining supply crosses the low-stock threshold.
    ///
    /// Built from `refillDate` (the single clinical formula): if stock lasts until the
    /// exhaustion day, the threshold is crossed `lowStockThresholdDays` days earlier.
    /// When that morning has already passed, or stock is already at or below the
    /// threshold, the alert moves to the next `lowStockAlertHour` still ahead of `date`
    /// (F11.S5, bug 6): an alert on a minute already gone never fires. Returns `nil` when
    /// the consumption rate is undefined — a never-consumed medication can't run low.
    ///
    /// - Parameter calendar: injectable for deterministic tests.
    func lowStockAlertDate(from date: Date, for schedule: DoseSchedule, calendar: Calendar = .current) -> Date? {
        guard let refill = refillDate(from: date, for: schedule, calendar: calendar),
              let crossing = calendar.date(byAdding: .day, value: -lowStockThresholdDays, to: refill) else {
            return nil
        }
        return calendar.alertInstant(onDayOf: crossing, atHour: Self.lowStockAlertHour, after: date)
    }
}
