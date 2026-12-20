//
//  DayPeriodTests.swift
//  MedicAppRemindTests
//
//  F11.S6 — The Today section titles are "Por la mañana / Por la tarde / Por la
//  noche" (the old "Mañana" read as "tomorrow"), and come from the catalog, not
//  from the enum's raw value. Locale pinned to Spanish and English.
//

import Foundation
import Testing
@testable import MedicAppRemind

@Suite("DayPeriod")
struct DayPeriodTests {

    @Test(
        "An hour falls in the period its section is named after",
        arguments: [
            (hour: 0, period: DayPeriod.morning), (hour: 11, period: .morning),
            (hour: 12, period: .afternoon), (hour: 16, period: .afternoon),
            (hour: 17, period: .evening), (hour: 23, period: .evening),
        ]
    )
    func periodForHour(_ testCase: (hour: Int, period: DayPeriod)) {
        #expect(DayPeriod.forHour(testCase.hour) == testCase.period)
    }

    @Test("Spanish titles are unambiguous")
    func spanishTitles() {
        let spanish = Locale(identifier: "es")
        #expect(DayPeriod.morning.title(locale: spanish) == "Por la mañana")
        #expect(DayPeriod.afternoon.title(locale: spanish) == "Por la tarde")
        #expect(DayPeriod.evening.title(locale: spanish) == "Por la noche")
    }

    @Test("English titles")
    func englishTitles() {
        let english = Locale(identifier: "en")
        #expect(DayPeriod.morning.title(locale: english) == "In the morning")
        #expect(DayPeriod.afternoon.title(locale: english) == "In the afternoon")
        #expect(DayPeriod.evening.title(locale: english) == "In the evening")
    }
}
