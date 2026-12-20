//
//  NearestDoseTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (D1) — Siri and the Detail assign "a dose" to today's scheduled dose nearest to
//  now. Instants are hand-computed in Europe/Madrid (CEST = UTC+2 in June); 9 June 2026
//  is a Tuesday.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("NearestDose")
struct NearestDoseTests {

    /// Daily at 08:00 and 20:00, started on 1 June.
    private func twiceDaily() throws -> DoseSchedule {
        makeSchedule(.daily, times: [DateComponents(hour: 8), DateComponents(hour: 20)], startDate: try isoDate("2026-06-01T06:00:00Z"))
    }

    @Test("Before the midpoint the earlier dose is nearest")
    func earlierDoseBeforeMidpoint() throws {
        let calendar = try madridCalendar()
        let schedules = [try twiceDaily()]
        let now = try isoDate("2026-06-09T11:00:00Z") // 13:00
        let expected = try isoDate("2026-06-09T06:00:00Z") // 08:00
        #expect(schedules.nearestDoseInstant(to: now, calendar: calendar) == expected)
    }

    @Test("After the midpoint the later dose is nearest")
    func laterDoseAfterMidpoint() throws {
        let calendar = try madridCalendar()
        let schedules = [try twiceDaily()]
        let now = try isoDate("2026-06-09T13:00:00Z") // 15:00
        let expected = try isoDate("2026-06-09T18:00:00Z") // 20:00
        #expect(schedules.nearestDoseInstant(to: now, calendar: calendar) == expected)
    }

    @Test("Exactly between two doses the earlier one wins")
    func tieGoesToTheEarlierDose() throws {
        let calendar = try madridCalendar()
        let schedules = [try twiceDaily()]
        let now = try isoDate("2026-06-09T12:00:00Z") // 14:00, 6 h from each dose
        let expected = try isoDate("2026-06-09T06:00:00Z") // 08:00
        #expect(schedules.nearestDoseInstant(to: now, calendar: calendar) == expected)
    }

    @Test("Doses from every schedule compete")
    func considersEverySchedule() throws {
        let calendar = try madridCalendar()
        let tuesdayNoon = makeSchedule(.weekdays([.tuesday]), times: [DateComponents(hour: 12)], startDate: try isoDate("2026-06-01T06:00:00Z"))
        let schedules = [try twiceDaily(), tuesdayNoon]
        let now = try isoDate("2026-06-09T09:00:00Z") // 11:00: 1 h before 12:00, 3 h after 08:00
        let expected = try isoDate("2026-06-09T10:00:00Z") // 12:00
        #expect(schedules.nearestDoseInstant(to: now, calendar: calendar) == expected)
    }

    @Test("A day without doses has no nearest dose")
    func noDoseTodayIsNil() throws {
        let calendar = try madridCalendar()
        let mondays = makeSchedule(.weekdays([.monday]), times: [DateComponents(hour: 8)], startDate: try isoDate("2026-06-01T06:00:00Z"))
        let tuesdayMorning = try isoDate("2026-06-09T06:00:00Z")
        #expect([mondays].nearestDoseInstant(to: tuesdayMorning, calendar: calendar) == nil)
    }
}
