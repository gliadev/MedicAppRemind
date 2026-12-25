//
//  ServicesTestSupport.swift
//  MedicAppRemindTests
//
//  F3 — Deterministic fixtures and helpers for the services test suite.
//  Dates are fixed; nothing here reads the wall clock.
//

import Foundation
import Testing
@testable import MedicAppRemind

/// Gregorian calendar pinned to UTC so date math is independent of the test
/// machine's time zone.
func utcCalendar() throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    return calendar
}

/// Gregorian calendar pinned to Europe/Madrid, the app's main market, for tests where
/// local wall-clock times matter: Hoy's dose instants, the notification's dose and the
/// daylight-saving changes (29 March and 25 October 2026).
func madridCalendar() throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Madrid"))
    return calendar
}

/// Parses an ISO-8601 instant for fixtures. Never the wall clock.
func isoDate(_ iso: String) throws -> Date {
    try Date(iso, strategy: .iso8601)
}

/// Test double for `MedicationDraftParsing` (F10): returns a fixed draft or throws the
/// single public parser error, as configured. Used by `DescribeFlowTests`; no test ever
/// invokes the real on-device model.
struct FakeDraftParser: MedicationDraftParsing {
    var isAvailable: Bool = true
    var result: MedicationDraft?

    func parseDraft(from text: String) async throws -> MedicationDraft {
        guard let result else { throw DraftParserError.couldNotParse }
        return result
    }
}

/// Pairs a medication with its schedules — the reminder planner's input unit.
func makePlan(_ medication: Medication, _ schedules: [DoseSchedule]) -> MedicationPlan {
    MedicationPlan(medication: medication, schedules: schedules)
}
