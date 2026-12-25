//
//  FireTimesTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 3) — The doses a schedule has on a given day: what Hoy lists, and since
//  D2 the same rule the planner follows. No dose before the treatment's start instant,
//  the end day shown whole, and wall-clock times kept across the daylight-saving
//  changes. Europe/Madrid; instants hand-computed (CEST = UTC+2, CET = UTC+1), the DST
//  ones checked against Foundation with a code snippet on 2026-12-20.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("FireTimes")
struct FireTimesTests {

    private let twice = [DateComponents(hour: 8), DateComponents(hour: 20)]

    @Test("On the start day, the doses before the start instant are not listed")
    func startDayHidesDosesBeforeTheStart() throws {
        let calendar = try madridCalendar()
        // Added on 9 June at 15:00 CEST: the 08:00 dose that morning was never due.
        let schedule = makeSchedule(.daily, times: twice, startDate: try isoDate("2026-06-09T13:00:00Z"))
        let expected = [try isoDate("2026-06-09T18:00:00Z")] // 20:00
        #expect(schedule.fireTimes(on: try isoDate("2026-06-09T13:00:00Z"), calendar: calendar) == expected)
    }

    @Test("The day after the start, every dose is listed")
    func dayAfterStartListsEveryDose() throws {
        let calendar = try madridCalendar()
        let schedule = makeSchedule(.daily, times: twice, startDate: try isoDate("2026-06-09T13:00:00Z"))
        let expected = [try isoDate("2026-06-10T06:00:00Z"), try isoDate("2026-06-10T18:00:00Z")]
        #expect(schedule.fireTimes(on: try isoDate("2026-06-10T10:00:00Z"), calendar: calendar) == expected)
    }

    @Test("An interval started at 08:00 lists 08:00 and 16:00 that day, not the 00:00 before it")
    func intervalStartDayBeginsAtTheAnchor() throws {
        let calendar = try madridCalendar()
        let schedule = makeSchedule(.everyNHours(8), startDate: try isoDate("2026-06-09T06:00:00Z")) // 08:00 CEST
        let expected = [try isoDate("2026-06-09T06:00:00Z"), try isoDate("2026-06-09T14:00:00Z")]
        #expect(schedule.fireTimes(on: try isoDate("2026-06-09T10:00:00Z"), calendar: calendar) == expected)
    }

    @Test("The end day is listed whole, and the day after has nothing")
    func endDayIsInclusive() throws {
        let calendar = try madridCalendar()
        let schedule = makeSchedule(
            .daily,
            times: twice,
            startDate: try isoDate("2026-06-01T06:00:00Z"),
            endDate: try isoDate("2026-06-12T10:00:00Z") // 12 June, 12:00 CEST
        )
        let lastDay = [try isoDate("2026-06-12T06:00:00Z"), try isoDate("2026-06-12T18:00:00Z")]
        #expect(schedule.fireTimes(on: try isoDate("2026-06-12T10:00:00Z"), calendar: calendar) == lastDay)
        #expect(schedule.fireTimes(on: try isoDate("2026-06-13T10:00:00Z"), calendar: calendar).isEmpty)
    }

    @Test("Spring forward: daily doses keep their wall-clock time, and every 8 h tiles the wall clock")
    func springForwardKeepsWallClockTimes() throws {
        let calendar = try madridCalendar()
        let day = try isoDate("2026-03-29T10:00:00Z") // 29 March 2026: 02:00 CET → 03:00 CEST
        let daily = makeSchedule(.daily, times: [DateComponents(hour: 8), DateComponents(hour: 22)], startDate: try isoDate("2026-03-01T00:00:00Z"))
        let dailyExpected = [try isoDate("2026-03-29T06:00:00Z"), try isoDate("2026-03-29T20:00:00Z")]
        #expect(daily.fireTimes(on: day, calendar: calendar) == dailyExpected)

        // Anchored at 00:00: 00:00 CET, then 08:00 and 16:00 CEST (only 7 real hours apart).
        let interval = makeSchedule(.everyNHours(8), startDate: try isoDate("2026-02-28T23:00:00Z"))
        let intervalExpected = [
            try isoDate("2026-03-28T23:00:00Z"),
            try isoDate("2026-03-29T06:00:00Z"),
            try isoDate("2026-03-29T14:00:00Z")
        ]
        #expect(interval.fireTimes(on: day, calendar: calendar) == intervalExpected)
    }

    @Test("Fall back: every 8 h from 00:00 is 00:00 CEST, then 08:00 and 16:00 CET")
    func fallBackKeepsWallClockTimes() throws {
        let calendar = try madridCalendar()
        let day = try isoDate("2026-10-25T10:00:00Z") // 25 October 2026: 03:00 CEST → 02:00 CET
        let interval = makeSchedule(.everyNHours(8), startDate: try isoDate("2026-09-30T22:00:00Z"))
        // 9 real hours between the first two doses.
        let expected = [
            try isoDate("2026-10-24T22:00:00Z"),
            try isoDate("2026-10-25T07:00:00Z"),
            try isoDate("2026-10-25T15:00:00Z")
        ]
        #expect(interval.fireTimes(on: day, calendar: calendar) == expected)
    }

    // MARK: - Weekly pautas (F11.S10)
    //
    // A weekly pauta's triggers come one per (day × time), each tagged with its weekday
    // for the repeating reminders. On a given day only that day's triggers count:
    // before, every listed day's triggers landed on it, so Monday, Wednesday and Friday
    // at 08:00 and 20:00 listed six doses on a Monday. December, CET = UTC+1.

    private func mondayWednesdayFriday() throws -> DoseSchedule {
        makeSchedule(.weekdays([.monday, .wednesday, .friday]), times: twice, startDate: try isoDate("2026-12-01T00:00:00Z"))
    }

    @Test("A weekly pauta lists each of the day's doses once")
    func weeklyListsEachDoseOnce() throws {
        let expected = [try isoDate("2026-12-21T07:00:00Z"), try isoDate("2026-12-21T19:00:00Z")] // Monday 08:00, 20:00
        #expect(try mondayWednesdayFriday().fireTimes(on: try isoDate("2026-12-21T12:00:00Z"), calendar: try madridCalendar()) == expected)
    }

    @Test("A weekly pauta lists nothing on a day it doesn't have")
    func weeklyListsNothingOnAnUnlistedDay() throws {
        #expect(try mondayWednesdayFriday().fireTimes(on: try isoDate("2026-12-22T12:00:00Z"), calendar: try madridCalendar()) == [])
    }

    @Test("A weekly pauta's upcoming doses don't repeat, so dated reminders don't waste the budget")
    func weeklyUpcomingDosesDontRepeat() throws {
        // From Monday 00:00 local: Monday's two doses, then Wednesday 08:00.
        let upcoming = try mondayWednesdayFriday().upcomingDoseInstants(
            after: try isoDate("2026-12-20T23:00:00Z"), limit: 3, calendar: try madridCalendar()
        )
        #expect(upcoming == [
            try isoDate("2026-12-21T07:00:00Z"),
            try isoDate("2026-12-21T19:00:00Z"),
            try isoDate("2026-12-23T07:00:00Z"),
        ])
    }
}
