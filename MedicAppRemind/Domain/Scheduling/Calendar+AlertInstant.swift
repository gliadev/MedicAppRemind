//
//  Calendar+AlertInstant.swift
//  MedicAppRemind
//
//  F11.S5 (bug 6, decided by Adolfo on 2026-12-20) — Low-stock and expiry alerts fire at
//  a fixed morning hour, never on an instant already gone. An alert "for today" scheduled
//  after that hour would match a past minute and never fire, so it moves to the next
//  morning. One hour a day, not two: the low-stock threshold leaves a week of margin, and
//  fewer alerts keep the patient from tuning all notifications out.
//

import Foundation

extension Calendar {
    /// The first `hour`:00 on or after `day`'s calendar day that is still ahead of `now`.
    ///
    /// A `day` already in the past counts as today. When today's `hour`:00 is not ahead
    /// of `now` (it has passed, or this is that very minute), the alert is tomorrow's.
    func alertInstant(onDayOf day: Date, atHour hour: Int, after now: Date) -> Date? {
        let firstDay = Swift.max(startOfDay(for: day), startOfDay(for: now))
        guard let sameDay = date(bySettingHour: hour, minute: 0, second: 0, of: firstDay) else {
            return nil
        }
        if sameDay > now { return sameDay }
        guard let nextDay = date(byAdding: .day, value: 1, to: firstDay) else { return nil }
        return date(bySettingHour: hour, minute: 0, second: 0, of: nextDay)
    }
}
