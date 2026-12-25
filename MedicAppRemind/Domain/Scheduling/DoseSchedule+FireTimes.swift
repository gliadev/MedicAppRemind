//
//  DoseSchedule+FireTimes.swift
//  MedicAppRemind
//
//  F6.S1 — Determines whether a schedule fires on a specific calendar date
//  and, if so, the concrete fire times for that day. Feeds TodayView's
//  dose-slot computation. Pure Foundation; no SwiftUI or SwiftData.
//
//  F11.S5 (risk 3, D2) — Moved from Features/Today to Domain: it is now the single rule
//  for which doses exist, shared by Hoy, the planner's dated reminders and Siri. A dose
//  before the treatment's start instant does not exist; the end day counts whole.
//

import Foundation

extension DoseSchedule {
    /// Whether this schedule is active on `date`.
    ///
    /// A schedule is active when:
    /// - `date` is on or after `startDate` (calendar-day granularity).
    /// - `date` is on or before `endDate` when one is set.
    /// - For `.weekdays` schedules: the calendar weekday of `date` is listed.
    func isActive(on date: Date, calendar: Calendar = .current) -> Bool {
        let targetDay = calendar.startOfDay(for: date)
        guard targetDay >= calendar.startOfDay(for: startDate) else { return false }
        if let endDate {
            guard targetDay <= calendar.startOfDay(for: endDate) else { return false }
        }
        if case .weekdays(let days) = frequency {
            let weekday = calendar.component(.weekday, from: date)
            return days.contains { $0.rawValue == weekday }
        }
        return true
    }

    /// The `Date` instances at which this schedule fires on `date`.
    ///
    /// Delegates to `doseTriggerComponents` for the hour/minute pattern, then
    /// stamps those times onto the calendar date given with `Calendar.doseInstant`,
    /// the formula the notification response and Siri share (F11.S5). `isActive`
    /// handles the weekday filter so callers get a clean list of concrete instants
    /// without any weekday component in the returned dates.
    ///
    /// On the start day, doses before `startDate` itself are left out (F11.S5): a
    /// medication added at 15:00 has no 08:00 dose that morning. For an interval pauta
    /// `startDate` is its first dose, so that dose is kept.
    ///
    /// Returns an empty array when the schedule is inactive on `date`.
    func fireTimes(on date: Date, calendar: Calendar = .current) -> [Date] {
        guard isActive(on: date, calendar: calendar) else { return [] }
        // A weekly pauta's triggers are one per (day × time), tagged with their weekday;
        // only that day's count (F11.S10: before, every listed day's landed on it).
        let weekday = calendar.component(.weekday, from: date)
        return doseTriggerComponents(calendar: calendar)
            .filter { $0.weekday == nil || $0.weekday == weekday }
            .compactMap { calendar.doseInstant(on: date, at: $0) }
            .filter { $0 >= startDate }
    }
}
