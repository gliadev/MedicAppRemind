//
//  DoseSchedule+CalendarEvents.swift
//  MedicAppRemind
//
//  F4.S1 — Pure decision: the recurring events CalendarService creates for a schedule.
//  Keeping this out of the effect means the per-frequency branching is unit-tested
//  rather than buried in the EventKit save loop.
//
//  F11.S10 — Each series now starts at the nearest dose Hoy would list for its time of
//  day, among every day of the pauta. Before, a weekly series was anchored to the day
//  with the lowest weekday number, so on a Tuesday a Monday-and-Friday pauta lost this
//  week's Friday (bug 5). And the series stops on the pauta's last day (X2, the same
//  rule as D2 in F11.S5): before, it ran the whole window even after the treatment.
//
//  EventKit follows RFC 5545, where the first occurrence must match the rule (it does:
//  it's one of the pauta's days) and the end date is inclusive. Ending on the last
//  second of the last day keeps that day's doses and none of the next.
//

import Foundation

/// The recurring calendar events for one schedule: one series per time of day, each
/// repeating by `DoseFrequency.recurrence`.
struct CalendarSeriesPlan: Equatable {
    /// The first occurrence of each series, nearest first.
    var firstOccurrences: [Date]
    /// When every series stops recurring: the end of the window, or the last second of
    /// the pauta's last day if that comes first.
    var until: Date
}

extension DoseSchedule {
    /// The series to create from `now` on, for a window of `windowDays` days counted
    /// from `now` (or from the start of a pauta that starts later).
    ///
    /// Returns `nil` when nothing is left to create: a frequency that never recurs, a
    /// pauta that has ended, or one whose last day has no dose left after `now`.
    ///
    /// - Parameter calendar: injectable for tests; the same calendar Hoy uses.
    func calendarSeriesPlan(after now: Date, windowDays: Int, calendar: Calendar = .current) -> CalendarSeriesPlan? {
        guard frequency.recurrence != nil else { return nil }
        let reference = max(now, startDate)
        guard var until = calendar.date(byAdding: .day, value: windowDays, to: reference) else { return nil }
        if let endDate {
            guard let dayAfterEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) else {
                return nil
            }
            until = min(until, dayAfterEnd.addingTimeInterval(-1))
        }

        let firstOccurrences = timesOfDay(calendar: calendar)
            .compactMap { firstOccurrence(of: $0, onOrAfter: reference, calendar: calendar) }
            .filter { $0 <= until }
            .sorted()
        guard !firstOccurrences.isEmpty else { return nil }
        return CalendarSeriesPlan(firstOccurrences: firstOccurrences, until: until)
    }

    /// One entry per distinct time of day. A weekly pauta's triggers come one per
    /// `(day × time)`; its weekdays live in the recurrence rule, so each time of day is
    /// a single series — two series for Monday and Friday at 09:00 would duplicate
    /// every event.
    private func timesOfDay(calendar: Calendar) -> [DateComponents] {
        var seen: Set<DateComponents> = []
        return doseTriggerComponents(calendar: calendar)
            .map { DateComponents(hour: $0.hour ?? 0, minute: $0.minute ?? 0) }
            .filter { seen.insert($0).inserted }
    }

    /// The first dose at `time` on or after `reference`, on a day the pauta is active.
    /// A week and a day cover every weekly pattern, including today's dose already past.
    private func firstOccurrence(of time: DateComponents, onOrAfter reference: Date, calendar: Calendar) -> Date? {
        let firstDay = calendar.startOfDay(for: reference)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay) else { return nil }
            guard isActive(on: day, calendar: calendar),
                  let instant = calendar.doseInstant(on: day, at: time),
                  instant >= reference else { continue }
            return instant
        }
        return nil
    }
}
