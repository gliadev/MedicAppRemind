//
//  DoseTimeTextTests.swift
//  MedicAppRemindTests
//
//  Times and day labels of doses and intake logs. A 12-hour locale must say AM or PM:
//  "02:00" for 14:00 reads as two in the morning.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("Dose time and progress texts")
struct DoseTimeTextTests {

    private func calendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Madrid"))
        return calendar
    }

    @Test(
        "A 12-hour locale tells morning from afternoon",
        arguments: [
            (iso: "2026-12-20T01:00:00Z", clock: "2:00", marker: "AM"),
            (iso: "2026-12-20T13:00:00Z", clock: "2:00", marker: "PM"),
        ]
    )
    func twelveHourLocaleKeepsMarker(_ testCase: (iso: String, clock: String, marker: String)) throws {
        let text = doseTimeText(try isoDate(testCase.iso), locale: Locale(identifier: "en_US"), calendar: try calendar())
        #expect(text.hasPrefix(testCase.clock))
        #expect(text.hasSuffix(testCase.marker))
    }

    @Test("A 24-hour locale shows 14:00")
    func twentyFourHourLocale() throws {
        let text = doseTimeText(try isoDate("2026-12-20T13:00:00Z"), locale: Locale(identifier: "es_ES"), calendar: try calendar())
        #expect(text == "14:00")
    }

    @Test(
        "Intake date names today and yesterday in the reader's language",
        arguments: [
            (iso: "2026-12-20T13:00:00Z", locale: "es_ES", day: "Hoy · "),
            (iso: "2026-12-20T13:00:00Z", locale: "en_US", day: "Today · "),
            (iso: "2026-12-19T13:00:00Z", locale: "es_ES", day: "Ayer · "),
            (iso: "2026-12-19T13:00:00Z", locale: "en_US", day: "Yesterday · "),
        ]
    )
    func intakeDateNamesDay(_ testCase: (iso: String, locale: String, day: String)) throws {
        let text = intakeDateText(
            try isoDate(testCase.iso),
            now: try isoDate("2026-12-20T18:00:00Z"),
            locale: Locale(identifier: testCase.locale),
            calendar: try calendar()
        )
        #expect(text.hasPrefix(testCase.day))
    }

    @Test(
        "Remaining doses are worded per count and language",
        arguments: [
            (remaining: 0, locale: "es_ES", expected: "¡Todo tomado por hoy!"),
            (remaining: 1, locale: "es_ES", expected: "Queda 1 toma pendiente"),
            (remaining: 2, locale: "es_ES", expected: "Quedan 2 tomas pendientes"),
            (remaining: 0, locale: "en_US", expected: "All taken for today!"),
            (remaining: 1, locale: "en_US", expected: "1 dose left"),
            (remaining: 2, locale: "en_US", expected: "2 doses left"),
        ]
    )
    func remainingDoses(_ testCase: (remaining: Int, locale: String, expected: String)) {
        let text = remainingDosesText(testCase.remaining, locale: Locale(identifier: testCase.locale))
        #expect(text == testCase.expected)
    }
}
