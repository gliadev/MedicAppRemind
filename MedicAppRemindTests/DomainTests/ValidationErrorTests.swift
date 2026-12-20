//
//  ValidationErrorTests.swift
//  MedicAppRemindTests
//
//  F1.S3 — Domain validation. F11.S9: the rules now return every failure at once
//  (`validationErrors`), which is what the editor shows, so each case asserts the
//  exact set — including several failures together.
//

import Testing
import Foundation
@testable import MedicAppRemind

/// One medication validation case: the fields under test and the exact failures.
private typealias MedicationCase = (name: String, stock: Double, pills: Double, expected: Set<ValidationError>)

@Suite("ValidationError")
struct ValidationErrorTests {

    // MARK: - Medication.validationErrors

    @Test(
        "A medication reports exactly the rules its fields break",
        arguments: [
            (name: "", stock: 30, pills: 1, expected: [.emptyName]),
            (name: "   ", stock: 30, pills: 1, expected: [.emptyName]),
            (name: "Ibuprofeno", stock: -1, pills: 1, expected: [.negativeStock]),
            (name: "Ibuprofeno", stock: .nan, pills: 1, expected: [.negativeStock]),
            (name: "Ibuprofeno", stock: 30, pills: 0, expected: [.nonPositivePillsPerDose]),
            (name: "Ibuprofeno", stock: 30, pills: -2, expected: [.nonPositivePillsPerDose]),
            (name: "Ibuprofeno", stock: 30, pills: .nan, expected: [.nonPositivePillsPerDose]),
            (name: " ", stock: -1, pills: 0, expected: [.emptyName, .negativeStock, .nonPositivePillsPerDose]),
        ] as [MedicationCase]
    )
    fileprivate func medicationBreaksExactRules(_ testCase: MedicationCase) {
        let medication = makeMedication(
            name: testCase.name,
            pillsPerDose: testCase.pills,
            currentStock: testCase.stock
        )
        #expect(medication.validationErrors == testCase.expected)
    }

    @Test("A valid medication, with zero stock as the boundary, reports nothing")
    func validMedicationReportsNothing() {
        #expect(makeMedication(pillsPerDose: 0.5, currentStock: 0).validationErrors.isEmpty)
    }

    // MARK: - DoseSchedule.validationErrors

    @Test("A schedule that never fires reports .emptySchedule")
    func emptyScheduleReportsEmpty() {
        #expect(makeSchedule(.daily, times: []).validationErrors == [.emptySchedule])
    }

    @Test("A zero-hour interval never fires and reports .emptySchedule")
    func zeroIntervalReportsEmpty() {
        #expect(makeSchedule(.everyNHours(0), times: []).validationErrors == [.emptySchedule])
    }

    @Test("A schedule with a dose time reports nothing")
    func nonEmptyScheduleReportsNothing() {
        #expect(makeSchedule(.daily, times: [DateComponents(hour: 9)]).validationErrors.isEmpty)
    }

    // MARK: - Localized descriptions

    @Test("Every error case has its own non-empty localized description")
    func everyCaseHasDistinctLocalizedDescription() throws {
        let cases: [ValidationError] = [.emptyName, .negativeStock, .nonPositivePillsPerDose, .emptySchedule]
        let descriptions = try cases.map { try #require($0.errorDescription) }
        #expect(descriptions.allSatisfy { $0.isEmpty == false })
        #expect(Set(descriptions).count == cases.count, "Two cases share a message")
    }
}
