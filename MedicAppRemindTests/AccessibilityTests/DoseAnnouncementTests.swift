//
//  DoseAnnouncementTests.swift
//  MedicAppRemindTests
//
//  F6.S2 — `Medication.doseRegisteredAnnouncement(remainingAfter:)`, the VoiceOver
//  announcement after a dose is recorded. F11.S9: every case compares the whole
//  sentence with the locale pinned to Spanish, so a missing floor, clamp or plural
//  can no longer hide behind a `contains`.
//

import Foundation
import Testing
@testable import MedicAppRemind

@Suite("Medication.doseRegisteredAnnouncement")
struct DoseAnnouncementTests {

    @Test(
        "The announcement reads the remaining whole pills",
        arguments: [
            (remaining: 12.0, expected: "Toma registrada, quedan 12 pastillas"),
            // F11.S6 — exactly one pill agrees in number.
            (remaining: 1, expected: "Toma registrada, queda 1 pastilla"),
            (remaining: 1.9, expected: "Toma registrada, queda 1 pastilla"),
            (remaining: 0, expected: "Toma registrada, quedan 0 pastillas"),
            // Fractional stock is floored: 4.9 pills are 4 whole doses' worth, never 5.
            (remaining: 4.9, expected: "Toma registrada, quedan 4 pastillas"),
            // Stock is never negative: a negative value is clamped to zero.
            (remaining: -3, expected: "Toma registrada, quedan 0 pastillas"),
        ]
    )
    func announcementText(_ testCase: (remaining: Double, expected: String)) {
        let text = makeMedication().doseRegisteredAnnouncement(
            remainingAfter: testCase.remaining,
            locale: Locale(identifier: "es")
        )
        #expect(text == testCase.expected)
    }
}
