//
//  LowStockAlertTests.swift
//  MedicAppRemindTests
//
//  F3.S2 — The low-stock alert date is pure dose math derived from `refillDate`
//  (the single clinical formula). Every test fixes an input and asserts a
//  hand-computed date with an injected UTC calendar.
//
//  F11.S5 (bug 6) — The alert fires at a fixed 09:00, on the crossing day or, when
//  that 09:00 has already passed, the next morning: never on a minute already gone.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("LowStockAlert")
struct LowStockAlertTests {

    /// A once-daily 09:00 schedule, so consumption is exactly one dose per day.
    private let dailySchedule = makeSchedule(.daily, times: [DateComponents(hour: 9)])

    @Test("Stock lasting 10 days with a 7-day threshold alerts at 09:00 on day 3")
    func alertsThreeDaysIn() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T15:00:00Z")
        // 10 pills, 1 per dose, once daily → 10 days of supply; crosses the 7-day
        // threshold 3 days from now (10 − 7): 12 June, at the fixed 09:00, not at 15:00.
        let med = makeMedication(currentStock: 10, lowStockThresholdDays: 7)
        let alert = try #require(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar))
        #expect(alert == (try isoDate("2026-06-12T09:00:00Z")))
    }

    @Test("Stock already below the threshold before 09:00 alerts this morning at 09:00")
    func alertsThisMorningWhenAlreadyLow() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T07:30:00Z")
        // 5 days of supply, threshold 7 → already below; 09:00 today is still ahead.
        let med = makeMedication(currentStock: 5, lowStockThresholdDays: 7)
        let alert = try #require(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar))
        #expect(alert == (try isoDate("2026-06-09T09:00:00Z")))
    }

    @Test("Stock already below the threshold after 09:00 alerts tomorrow at 09:00, never in the past")
    func alertsTomorrowWhenAlreadyLowAfterNine() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T15:00:00Z")
        // Bug 6: the alert used to land on the current minute, which never fires.
        let med = makeMedication(currentStock: 5, lowStockThresholdDays: 7)
        let alert = try #require(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar))
        #expect(alert == (try isoDate("2026-06-10T09:00:00Z")))
    }

    @Test("Supply exactly at the threshold alerts today at 09:00")
    func alertsTodayAtThreshold() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T07:30:00Z")
        // 7 days of supply, threshold 7 → crossing is today.
        let med = makeMedication(currentStock: 7, lowStockThresholdDays: 7)
        let alert = try #require(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar))
        #expect(alert == (try isoDate("2026-06-09T09:00:00Z")))
    }

    @Test("At 09:00 sharp the alert moves to tomorrow: that minute has already started")
    func atNineSharpAlertsTomorrow() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T09:00:00Z")
        let med = makeMedication(currentStock: 5, lowStockThresholdDays: 7)
        let alert = try #require(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar))
        #expect(alert == (try isoDate("2026-06-10T09:00:00Z")))
    }

    @Test("An undefined consumption rate yields no alert date")
    func noAlertWhenRateUndefined() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T09:00:00Z")
        // pillsPerDose 0 → remainingDays undefined → a never-consumed med can't run low.
        let med = makeMedication(pillsPerDose: 0, currentStock: 10)
        #expect(med.lowStockAlertDate(from: reference, for: dailySchedule, calendar: calendar) == nil)
    }
}
