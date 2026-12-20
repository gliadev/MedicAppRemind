//
//  RecurrenceMappingTests.swift
//  MedicAppRemindTests
//
//  F4.S1 — The pure decision behind calendar integration. The mapping from a dose
//  frequency to a recurrence, and from a schedule to its event seeds, is tested here;
//  the EventKit effect (EKEventStore) is never touched. Every test fixes an input and
//  asserts a hand-computed output.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("RecurrenceMapping")
struct RecurrenceMappingTests {

    // MARK: - DoseFrequency → DoseRecurrence

    @Test("Daily maps to a daily recurrence, interval 1, no weekdays")
    func dailyMapsToDaily() {
        #expect(DoseFrequency.daily.recurrence == DoseRecurrence(cadence: .daily, interval: 1, weekdays: []))
    }

    @Test("Every-N-hours maps to a daily recurrence — the multiplicity comes from the event seeds")
    func everyNHoursMapsToDaily() {
        #expect(DoseFrequency.everyNHours(8).recurrence == DoseRecurrence(cadence: .daily, interval: 1, weekdays: []))
    }

    @Test("Weekdays maps to a weekly recurrence carrying exactly those days")
    func weekdaysMapsToWeekly() {
        let recurrence = DoseFrequency.weekdays([.monday, .friday]).recurrence
        #expect(recurrence == DoseRecurrence(cadence: .weekly, interval: 1, weekdays: [.monday, .friday]))
    }

    @Test("A frequency that never recurs maps to nil")
    func nonRecurringMapsToNil() {
        #expect(DoseFrequency.weekdays([]).recurrence == nil)
        #expect(DoseFrequency.everyNHours(0).recurrence == nil)
        #expect(DoseFrequency.everyNHours(-3).recurrence == nil)
    }

    // MARK: - DoseSchedule → calendar series (F11.S10)
    //
    // Fixtures in UTC: 2026-12-21 is a Monday, 22 a Tuesday, 25 a Friday and 28 the next
    // Monday. Each series starts at the nearest dose Hoy would list, and stops at the end
    // of the window (90 days) or on the pauta's last day, whichever comes first.

    @Test("A daily schedule starts one series per time of day, nearest first")
    func dailyStartsOneSeriesPerTime() throws {
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 9), DateComponents(hour: 21, minute: 30)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == CalendarSeriesPlan(
            firstOccurrences: [try isoDate("2026-12-22T21:30:00Z"), try isoDate("2026-12-23T09:00:00Z")],
            until: try isoDate("2027-03-22T10:00:00Z")
        ))
    }

    @Test("Every 8 h from an 08:00 start gives three daily series")
    func everyEightHoursStartsThreeSeries() throws {
        let schedule = makeSchedule(.everyNHours(8), startDate: try isoDate("2026-06-09T08:00:00Z"))
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [
            try isoDate("2026-12-22T16:00:00Z"),
            try isoDate("2026-12-23T00:00:00Z"),
            try isoDate("2026-12-23T08:00:00Z"),
        ])
    }

    @Test("Monday and Friday, seen on a Tuesday: the series starts this Friday (bug 5)")
    func weeklyStartsOnThisWeeksNextDay() throws {
        let schedule = makeSchedule(
            .weekdays([.monday, .friday]),
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [try isoDate("2026-12-25T09:00:00Z")])
    }

    @Test("Two days at two times give one series per time of day, not one per day and time")
    func weeklyGivesOneSeriesPerTimeOfDay() throws {
        // The weekdays live in each series' rule: a series per (day × time) would show
        // every dose twice in the calendar.
        let schedule = makeSchedule(
            .weekdays([.monday, .friday]),
            times: [DateComponents(hour: 9), DateComponents(hour: 21)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [try isoDate("2026-12-25T09:00:00Z"), try isoDate("2026-12-25T21:00:00Z")])
    }

    @Test("Sunday and Wednesday, seen on a Monday: Wednesday comes first, not Sunday (bug 5)")
    func weeklyIgnoresTheWeekdayNumbering() throws {
        // Sunday is weekday 1, the lowest, which the old rule always anchored to.
        let schedule = makeSchedule(
            .weekdays([.sunday, .wednesday]),
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-21T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [try isoDate("2026-12-23T09:00:00Z")])
    }

    @Test("A listed day whose time hasn't passed yet starts the series today")
    func weeklyStartsTodayWhenTheTimeIsAhead() throws {
        let schedule = makeSchedule(
            .weekdays([.monday, .friday]),
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-21T08:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [try isoDate("2026-12-21T09:00:00Z")])
    }

    @Test("On the last listed day of the week, once its time has passed, the series starts next week")
    func weeklyWrapsToNextWeek() throws {
        let schedule = makeSchedule(
            .weekdays([.monday, .friday]),
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-25T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan?.firstOccurrences == [try isoDate("2026-12-28T09:00:00Z")])
    }

    @Test("A pauta that starts later starts its series on its first day, and the window counts from there")
    func futureStartCountsFromTheStart() throws {
        let schedule = makeSchedule(.daily, times: [DateComponents(hour: 9)], startDate: try isoDate("2027-01-04T00:00:00Z"))
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == CalendarSeriesPlan(
            firstOccurrences: [try isoDate("2027-01-04T09:00:00Z")],
            until: try isoDate("2027-04-04T00:00:00Z")
        ))
    }

    @Test("A pauta with an end date stops on the last second of its last day, before the window ends (X2)")
    func endDateCapsTheSeries() throws {
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z"),
            endDate: try isoDate("2026-12-31T15:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == CalendarSeriesPlan(
            firstOccurrences: [try isoDate("2026-12-23T09:00:00Z")],
            until: try isoDate("2026-12-31T23:59:59Z")
        ))
    }

    @Test("A pauta that has already ended creates no events (X2)")
    func endedPautaCreatesNothing() throws {
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z"),
            endDate: try isoDate("2026-12-20T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == nil)
    }

    @Test("A pauta ending today, with today's dose already past, creates no events (X2)")
    func pautaEndingTodayWithNoDoseLeftCreatesNothing() throws {
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 9)],
            startDate: try isoDate("2026-12-01T00:00:00Z"),
            endDate: try isoDate("2026-12-22T00:00:00Z")
        )
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == nil)
    }

    @Test("A weekly schedule with no active days creates no events")
    func weeklyWithNoDaysCreatesNothing() throws {
        let schedule = makeSchedule(.weekdays([]), times: [DateComponents(hour: 9)])
        let plan = schedule.calendarSeriesPlan(
            after: try isoDate("2026-12-22T10:00:00Z"), windowDays: 90, calendar: try utcCalendar()
        )
        #expect(plan == nil)
    }
}
