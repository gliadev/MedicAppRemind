//
//  DatedReminderTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 3, decision D2) — A schedule with an end date, or one that starts later,
//  gets one-shot reminders with a full date: the nearest instants Hoy will show, within
//  the 64 cap. An open schedule that has already started keeps its repeating reminders.
//  Madrid time, now = 9 June 2026 at 07:00 CEST. Identifiers carry the instant's seconds
//  since 2001-01-01 (9 June 06:00Z = 802 677 600 s).
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("DatedReminder")
struct DatedReminderTests {

    private let a = medicationFixtureID.uuidString
    private let twice = [DateComponents(hour: 8), DateComponents(hour: 20)]

    private func doseReminders(_ schedule: DoseSchedule, limit: Int = PlannedReminder.maxPending) throws -> [PlannedReminder] {
        plannedReminders(
            for: [makePlan(makeMedication(), [schedule])],
            from: try isoDate("2026-06-09T05:00:00Z"),
            calendar: try madridCalendar(),
            limit: limit
        ).filter { $0.kind == .dose }
    }

    @Test("A schedule that starts later is reminded from its start, with dated one-shot reminders")
    func futureStartGetsDatedReminders() throws {
        // Starts on 10 June at 19:00 CEST: the first dose is that evening at 20:00.
        let schedule = makeSchedule(.daily, times: twice, startDate: try isoDate("2026-06-10T17:00:00Z"))
        let reminders = try doseReminders(schedule, limit: 3)

        #expect(reminders.map(\.identifier) == [
            "dose-\(a)-at-802807200", // 10 June 20:00 CEST
            "dose-\(a)-at-802850400", // 11 June 08:00
            "dose-\(a)-at-802893600"  // 11 June 20:00
        ])
        let first = try #require(reminders.first)
        let firstDose = try isoDate("2026-06-10T18:00:00Z")
        #expect(first.repeats == false)
        #expect(first.component == DateComponents(year: 2026, month: 6, day: 10, hour: 20, minute: 0))
        #expect(first.occurrence == .instant(firstDose))
        // The same instant Hoy lists for that day.
        #expect(schedule.fireTimes(on: firstDose, calendar: try madridCalendar()) == [firstDose])
    }

    @Test("A schedule with an end date stops reminding after its last day")
    func endDateStopsTheReminders() throws {
        let schedule = makeSchedule(
            .daily,
            times: twice,
            startDate: try isoDate("2026-06-01T06:00:00Z"),
            endDate: try isoDate("2026-06-10T10:00:00Z") // last day: 10 June
        )
        let reminders = try doseReminders(schedule)

        #expect(reminders.map(\.identifier) == [
            "dose-\(a)-at-802677600", // 9 June 08:00 CEST
            "dose-\(a)-at-802720800", // 9 June 20:00
            "dose-\(a)-at-802764000", // 10 June 08:00
            "dose-\(a)-at-802807200"  // 10 June 20:00
        ])
        #expect(reminders.allSatisfy { $0.repeats == false })
    }

    @Test("An open schedule that has started keeps its repeating reminders")
    func openStartedScheduleRepeats() throws {
        let schedule = makeSchedule(.daily, times: twice, startDate: try isoDate("2026-06-01T06:00:00Z"))
        let reminders = try doseReminders(schedule)

        #expect(reminders.map(\.identifier) == ["dose-\(a)-8-0-0", "dose-\(a)-20-0-0"])
        #expect(reminders.allSatisfy { $0.repeats })
    }

    @Test("A schedule that has ended yields no reminder at all, not even low stock")
    func endedScheduleYieldsNothing() throws {
        let schedule = makeSchedule(
            .daily,
            times: twice,
            startDate: try isoDate("2026-05-01T06:00:00Z"),
            endDate: try isoDate("2026-06-05T10:00:00Z")
        )
        let reminders = plannedReminders(
            for: [makePlan(makeMedication(currentStock: 3), [schedule])],
            from: try isoDate("2026-06-09T05:00:00Z"),
            calendar: try madridCalendar()
        )
        #expect(reminders.isEmpty)
    }
}
