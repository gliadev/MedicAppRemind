//
//  DoseSlotStatusTests.swift
//  MedicAppRemindTests
//
//  F11.S7 — What a dose row on Today shows: pending, overdue (60 min after the
//  scheduled time) or taken, computed from the slot and an injected `now`, never the
//  wall clock. Instants are hand-computed in Europe/Madrid: CET = UTC+1 in December
//  and on 29 March 2026 until 02:00, when clocks jump to 03:00 CEST = UTC+2.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("DoseSlot status")
struct DoseSlotStatusTests {

    private func slot(at iso: String, taken: Bool = false) throws -> DoseSlot {
        DoseSlot(
            id: medicationFixtureID,
            medicationID: medicationFixtureID,
            medicationName: "Metformina",
            doseLabel: "850 mg",
            pillsPerDose: 1,
            scheduledAt: try isoDate(iso),
            period: .morning,
            isTaken: taken
        )
    }

    // MARK: - Threshold

    @Test(
        "A dose of 08:00 not taken turns overdue at 09:00, not a second earlier",
        arguments: [
            (now: "2026-12-20T06:30:00Z", expected: DoseSlot.Status.pending), // 07:30, before the dose
            (now: "2026-12-20T07:00:00Z", expected: .pending),                 // 08:00, on time
            (now: "2026-12-20T07:59:59Z", expected: .pending),                 // 08:59:59, just before
            (now: "2026-12-20T08:00:00Z", expected: .overdue),                 // 09:00, threshold included
            (now: "2026-12-20T08:01:00Z", expected: .overdue),                 // 09:01, just after
            (now: "2026-12-20T22:34:00Z", expected: .overdue),                 // 23:34, the backlog case
        ]
    )
    func thresholdIsSixtyMinutes(_ testCase: (now: String, expected: DoseSlot.Status)) throws {
        let dose = try slot(at: "2026-12-20T07:00:00Z") // 08:00
        #expect(dose.status(at: try isoDate(testCase.now)) == testCase.expected)
    }

    @Test(
        "A taken dose stays taken however late or early it was logged",
        arguments: [
            "2026-12-20T06:30:00Z", // 07:30, before the scheduled time
            "2026-12-20T22:34:00Z", // 23:34, hours past the threshold
        ]
    )
    func takenWinsOverTheClock(_ now: String) throws {
        let dose = try slot(at: "2026-12-20T07:00:00Z", taken: true) // 08:00
        #expect(dose.status(at: try isoDate(now)) == .taken)
    }

    // MARK: - Elapsed time, not the wall clock

    @Test(
        "A dose of 23:30 turns overdue at 00:30 of the next day",
        arguments: [
            (now: "2026-12-20T23:29:59Z", expected: DoseSlot.Status.pending), // 00:29:59 on the 21st
            (now: "2026-12-20T23:30:00Z", expected: .overdue),                 // 00:30 on the 21st
        ]
    )
    func thresholdCrossesMidnight(_ testCase: (now: String, expected: DoseSlot.Status)) throws {
        let dose = try slot(at: "2026-12-20T22:30:00Z") // 23:30 on the 20th
        #expect(dose.status(at: try isoDate(testCase.now)) == testCase.expected)
    }

    @Test(
        "On the spring-forward night the threshold counts real minutes",
        arguments: [
            // 03:29 CEST is only 59 real minutes after 01:30 CET (the wall clock says 1 h 59).
            (now: "2026-03-29T01:29:00Z", expected: DoseSlot.Status.pending),
            (now: "2026-03-29T01:30:00Z", expected: .overdue), // 03:30 CEST, 60 real minutes
        ]
    )
    func thresholdUsesElapsedTimeAcrossDST(_ testCase: (now: String, expected: DoseSlot.Status)) throws {
        let dose = try slot(at: "2026-03-29T00:30:00Z") // 01:30 CET
        #expect(dose.status(at: try isoDate(testCase.now)) == testCase.expected)
    }

    // MARK: - VoiceOver

    @Test(
        "VoiceOver reads name, dose, state and the scheduled time",
        arguments: [
            (status: DoseSlot.Status.overdue, expected: "Metformina, 850 mg, Atrasada, prevista a las 8:00"),
            (status: .pending, expected: "Metformina, 850 mg, Pendiente, prevista a las 8:00"),
            (status: .taken, expected: "Metformina, 850 mg, Tomada, prevista a las 8:00"),
        ]
    )
    func voiceOverLabelPerStatus(_ testCase: (status: DoseSlot.Status, expected: String)) throws {
        let dose = try slot(at: "2026-12-20T07:00:00Z") // 08:00
        let label = dose.voiceOverLabel(
            for: testCase.status,
            locale: Locale(identifier: "es"),
            calendar: try madridCalendar()
        )
        #expect(label == testCase.expected)
    }

    @Test(
        "The article agrees with the hour: «a la» only for one o'clock",
        arguments: [
            (dose: "2026-12-20T00:30:00Z", expected: "Metformina, 850 mg, Atrasada, prevista a la 1:30"),   // 01:30
            (dose: "2026-12-20T12:00:00Z", expected: "Metformina, 850 mg, Atrasada, prevista a las 13:00"), // 13:00
        ]
    )
    func voiceOverArticleAgreesWithHour(_ testCase: (dose: String, expected: String)) throws {
        let dose = try slot(at: testCase.dose)
        let label = dose.voiceOverLabel(
            for: .overdue,
            locale: Locale(identifier: "es"),
            calendar: try madridCalendar()
        )
        #expect(label == testCase.expected)
    }
}
