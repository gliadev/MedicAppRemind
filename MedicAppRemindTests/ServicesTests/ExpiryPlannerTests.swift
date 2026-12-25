//
//  ExpiryPlannerTests.swift
//  MedicAppRemindTests
//
//  FX.S4 — The expiry alert dates are pure calendar math (the "decision"): a heads-up
//  `expiryWarningLeadDays` before expiry and one on the expiry day, each clamped to today
//  when already in the past. Every test fixes an input and asserts hand-computed literal
//  instants (F11.S9: no longer derived from the production constants) with an injected
//  UTC calendar.
//
//  F11.S5 (bug 6) — When today's 09:00 has already passed, an alert "for today" moves to
//  tomorrow at 09:00 instead of a past instant that never fires.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("ExpiryPlanner")
struct ExpiryPlannerTests {

    @Test("A box expiring in the future warns 30 days before and again on the expiry day")
    func warnsThirtyDaysBeforeAndOnExpiry() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T08:00:00Z")
        let expiry = try isoDate("2026-08-31T00:00:00Z") // 83 days out, comfortably beyond 30
        let med = makeMedication(expiryDate: expiry)

        let alerts = med.expiryAlerts(from: reference, calendar: calendar)

        // 31 Aug − 30 days = 1 Aug; both alerts at 09:00.
        let expectedUpcoming = try isoDate("2026-08-01T09:00:00Z")
        let expectedOnExpiry = try isoDate("2026-08-31T09:00:00Z")
        #expect(alerts == [
            ExpiryAlert(kind: .upcoming, date: expectedUpcoming),
            ExpiryAlert(kind: .onExpiry, date: expectedOnExpiry)
        ])
    }

    @Test("A box already inside the 30-day window warns today and on the expiry day")
    func warnsTodayWhenInsideWindow() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T08:00:00Z")
        let expiry = try isoDate("2026-06-19T00:00:00Z") // 10 days out → the -30d warning is in the past
        let med = makeMedication(expiryDate: expiry)

        let alerts = med.expiryAlerts(from: reference, calendar: calendar)

        let expectedUpcoming = try isoDate("2026-06-09T09:00:00Z") // clamped to today
        let expectedOnExpiry = try isoDate("2026-06-19T09:00:00Z")
        #expect(alerts == [
            ExpiryAlert(kind: .upcoming, date: expectedUpcoming),
            ExpiryAlert(kind: .onExpiry, date: expectedOnExpiry)
        ])
    }

    @Test("An already-expired box collapses to a single alert today")
    func alreadyExpiredAlertsTodayOnce() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T08:00:00Z")
        let expiry = try isoDate("2026-05-01T00:00:00Z") // in the past
        let med = makeMedication(expiryDate: expiry)

        let alerts = med.expiryAlerts(from: reference, calendar: calendar)

        let expectedToday = try isoDate("2026-06-09T09:00:00Z")
        #expect(alerts == [ExpiryAlert(kind: .onExpiry, date: expectedToday)])
    }

    @Test("Inside the window after 09:00, the heads-up moves to tomorrow at 09:00")
    func insideWindowAfterNineWarnsTomorrow() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T10:00:00Z") // today's 09:00 has passed (bug 6)
        let expiry = try isoDate("2026-06-19T00:00:00Z")
        let med = makeMedication(expiryDate: expiry)

        let alerts = med.expiryAlerts(from: reference, calendar: calendar)

        let expectedUpcoming = try isoDate("2026-06-10T09:00:00Z")
        let expectedOnExpiry = try isoDate("2026-06-19T09:00:00Z")
        #expect(alerts == [
            ExpiryAlert(kind: .upcoming, date: expectedUpcoming),
            ExpiryAlert(kind: .onExpiry, date: expectedOnExpiry)
        ])
    }

    @Test("An already-expired box checked after 09:00 alerts once, tomorrow at 09:00")
    func alreadyExpiredAfterNineAlertsTomorrowOnce() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T10:00:00Z")
        let med = makeMedication(expiryDate: try isoDate("2026-05-01T00:00:00Z"))

        let alerts = med.expiryAlerts(from: reference, calendar: calendar)

        let expectedTomorrow = try isoDate("2026-06-10T09:00:00Z")
        #expect(alerts == [ExpiryAlert(kind: .onExpiry, date: expectedTomorrow)])
    }

    @Test("No stored expiry yields no alerts")
    func noExpiryNoAlerts() throws {
        let calendar = try utcCalendar()
        let reference = try isoDate("2026-06-09T08:00:00Z")
        let med = makeMedication(expiryDate: nil)
        #expect(med.expiryAlerts(from: reference, calendar: calendar).isEmpty)
    }
}
