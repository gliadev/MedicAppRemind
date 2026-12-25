//
//  MedicationFormTests.swift
//  MedicAppRemindTests
//
//  F11.S9 — `MedicationForm` is persisted as its `rawValue` (`MedicationModel.formRaw`)
//  and synced through CloudKit, so the raw strings are a stored format: renaming one
//  would turn existing records into `.other`. Replaces the old MedicationTests, which
//  covered the removed `Codable` conformance and the compiler-synthesized `Equatable`.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("MedicationForm")
struct MedicationFormTests {

    @Test(
        "Each form keeps its stored raw value",
        arguments: [
            (form: MedicationForm.pill, raw: "pill"),
            (form: .capsule, raw: "capsule"),
            (form: .tablet, raw: "tablet"),
            (form: .liquid, raw: "liquid"),
            (form: .injection, raw: "injection"),
            (form: .other, raw: "other"),
        ]
    )
    func rawValueIsStable(_ testCase: (form: MedicationForm, raw: String)) {
        #expect(testCase.form.rawValue == testCase.raw)
        #expect(MedicationForm(rawValue: testCase.raw) == testCase.form)
    }

    @Test("No form was added without pinning its raw value here")
    func everyFormIsPinned() {
        #expect(MedicationForm.allCases.count == 6)
    }
}
