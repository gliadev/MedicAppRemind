//
//  DoseSchedule+DatedDoses.swift
//  MedicAppRemind
//
//  F11.S5 (risk 3, decision D2) — A repeating reminder knows a time of day, not a date
//  range: it would fire before a treatment starts and keep firing after it ends. So only
//  an open pauta that has already started repeats; one with an end date, or one that
//  starts later, gets dated one-shot reminders, taken from the same `fireTimes` Hoy lists.
//

import Foundation

extension DoseSchedule {
    /// How many days ahead dated doses are looked for: a year, enough for any limit the
    /// 64-request budget allows, even for a once-a-week pauta.
    static let datedDoseHorizonDays = 366

    /// Whether repeating reminders describe this pauta from `referenceDate` on: it has no
    /// end and has already started. Otherwise it needs dated reminders.
    func usesRepeatingReminders(at referenceDate: Date) -> Bool {
        endDate == nil && startDate <= referenceDate
    }

    /// Whether the pauta's last day is already behind `referenceDate`'s day: it has no
    /// doses left, so it neither reminds nor consumes stock.
    func hasEnded(at referenceDate: Date, calendar: Calendar = .current) -> Bool {
        guard let endDate else { return false }
        return calendar.startOfDay(for: referenceDate) > calendar.startOfDay(for: endDate)
    }

    /// The pauta's next `limit` doses after `referenceDate`, nearest first: exactly the
    /// instants Hoy will list on each day (`fireTimes`), from its start day to its end day.
    /// Empty for a pauta that never fires. Searches at most `datedDoseHorizonDays` days.
    func upcomingDoseInstants(after referenceDate: Date, limit: Int, calendar: Calendar = .current) -> [Date] {
        guard limit > 0, !doseTriggerComponents(calendar: calendar).isEmpty else { return [] }
        let lastDay = endDate.map { calendar.startOfDay(for: $0) }
        var day = Swift.max(calendar.startOfDay(for: referenceDate), calendar.startOfDay(for: startDate))
        var instants: [Date] = []
        for _ in 0..<Self.datedDoseHorizonDays {
            if let lastDay, day > lastDay { break }
            instants += fireTimes(on: day, calendar: calendar).filter { $0 > referenceDate }.sorted()
            if instants.count >= limit { break }
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = nextDay
        }
        return Array(instants.prefix(limit))
    }
}
