//
//  ScanConfirmationTests.swift
//  MedicAppRemindTests
//
//  FX.S5 — The confirmation sheet's presentation model is a pure function of the
//  CIMA suggestion, the parsed box and the store's dedup preview. Every test fixes
//  those three inputs and asserts a hand-computed model — no actor, no UI.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("ScanConfirmation")
struct ScanConfirmationTests {

    private let existingID = UUID(uuidString: "0BADF00D-0000-0000-0000-000000000009") ?? UUID()

    /// A single-active-ingredient medicine: CIMA gives one dose, which can be prefilled.
    private func paracetamolSuggestion() -> MedicationLookupSuggestion {
        MedicationLookupSuggestion(cimaMedicamento: CIMAMedicamento(
            nregistro: "70310",
            nombre: "PARACETAMOL CINFA 1 g",
            dosis: "1000 mg",
            labtitular: nil,
            receta: nil,
            principiosActivos: [.init(nombre: "PARACETAMOL", cantidad: "1000", unidad: "mg")]
        ))
    }

    /// A two-active-ingredient medicine: CIMA gives no single dose, so the user types it.
    /// (F11.S9: was `suggestion(dosis: nil)`, which kept the paracetamol name.)
    private func amoxicilinaClavulanicoSuggestion() -> MedicationLookupSuggestion {
        MedicationLookupSuggestion(cimaMedicamento: CIMAMedicamento(
            nregistro: "62645",
            nombre: "AMOXICILINA/ACIDO CLAVULANICO CINFA 875 mg/125 mg",
            dosis: nil,
            labtitular: nil,
            receta: nil,
            principiosActivos: [
                .init(nombre: "AMOXICILINA", cantidad: "875", unidad: "mg"),
                .init(nombre: "CLAVULANICO", cantidad: "125", unidad: "mg"),
            ]
        ))
    }

    @Test("An unknown national code carries create through, with the scanned fields")
    func createCarriesFieldsThrough() throws {
        let expiry = Date(timeIntervalSinceReferenceDate: 0)
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: 20, expiry: expiry)
        let preview = ScanMergePreview(decision: .create(units: 20), medicationID: nil, medicationName: nil)

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.nombre == "PARACETAMOL CINFA 1 g")
        #expect(model.dosis == "1000 mg")
        #expect(model.expiryDate == expiry)
        #expect(model.units == 20)
        #expect(model.nationalCode == "662025")
        #expect(model.serial == "SN-1")
        #expect(model.action == .create)
        #expect(model.doseNeedsUserInput == false)
    }

    @Test("A known national code with a new serial offers to add stock, naming the medication")
    func addStockNamesTheExistingMedication() throws {
        let box = ScannedBox(nationalCode: "662025", serial: "SN-2", units: 20, expiry: nil)
        let preview = ScanMergePreview(decision: .addStock(units: 20), medicationID: existingID, medicationName: "Paracetamol")

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.action == .addStock(medicationID: existingID, medicationName: "Paracetamol"))
    }

    @Test("An already-recorded serial offers nothing but the duplicate notice")
    func duplicateNamesTheExistingMedication() throws {
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: 20, expiry: nil)
        let preview = ScanMergePreview(decision: .duplicateBox, medicationID: existingID, medicationName: "Paracetamol")

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.action == .duplicateBox(medicationName: "Paracetamol"))
    }

    @Test("Multiple active ingredients flag the dose field as needing user input, never a guess")
    func multiPAFlagsDoseNeedsUserInput() throws {
        let box = ScannedBox(nationalCode: "694759", serial: "SN-1", units: 20, expiry: nil)
        let preview = ScanMergePreview(decision: .create(units: 20), medicationID: nil, medicationName: nil)

        let model = scanConfirmation(suggestion: amoxicilinaClavulanicoSuggestion(), box: box, preview: preview)

        #expect(model.dosis == nil)
        #expect(model.doseNeedsUserInput == true)
    }

    @Test("A missing units count carries through as nil — the user types the stock")
    func missingUnitsCarriesThroughAsNil() throws {
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: nil, expiry: nil)
        let preview = ScanMergePreview(decision: .create(units: nil), medicationID: nil, medicationName: nil)

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.units == nil)
    }

    // MARK: - Unverifiable store (F11.S10, bug 3)

    @Test("An addStock preview missing the medication identity offers nothing, never create")
    func addStockMissingIdentityCannotBeVerified() throws {
        // The actor always names the match it found, but if it ever didn't, offering
        // create would save a second medication with this national code.
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: 20, expiry: nil)
        let preview = ScanMergePreview(decision: .addStock(units: 20), medicationID: nil, medicationName: nil)

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.action == .cannotVerify)
    }

    @Test("A store that can't be read offers nothing, never create")
    func unreadableStoreCannotBeVerified() throws {
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: 20, expiry: nil)

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: nil)

        #expect(model.action == .cannotVerify)
        // The scanned data are still shown.
        #expect(model.nombre == "PARACETAMOL CINFA 1 g")
        #expect(model.units == 20)
    }

    // MARK: - Prefill (F11.S10, bug 2)

    @Test("Using a new box's data hands its serial to the editor")
    func prefillCarriesTheSerial() throws {
        let expiry = Date(timeIntervalSinceReferenceDate: 0)
        let box = ScannedBox(nationalCode: "662025", serial: "SN-1", units: 20, expiry: expiry)
        let preview = ScanMergePreview(decision: .create(units: 20), medicationID: nil, medicationName: nil)

        let model = scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)

        #expect(model.prefillOutcome == .prefill(
            name: "PARACETAMOL CINFA 1 g",
            dosis: "1000 mg",
            expiryDate: expiry,
            units: 20,
            nationalCode: "662025",
            serial: "SN-1"
        ))
    }

    // MARK: - scanOutcome: what "Sumar stock" announces (F11.S10, bug 2)

    private struct StoreWriteFailure: Error {}

    /// The sheet offered to add a new box (SN-2) to the saved "Paracetamol".
    private func addStockModel() -> ScanConfirmationModel {
        let box = ScannedBox(nationalCode: "662025", serial: "SN-2", units: 20, expiry: nil)
        let preview = ScanMergePreview(decision: .addStock(units: 20), medicationID: existingID, medicationName: "Paracetamol")
        return scanConfirmation(suggestion: paracetamolSuggestion(), box: box, preview: preview)
    }

    @Test("Stock that was really added is announced with the box's units")
    func addedStockIsAnnounced() {
        let outcome = scanOutcome(model: addStockModel(), mergeResult: .success(.addStock(units: 20)))
        #expect(outcome == .stockAdded(medicationName: "Paracetamol", units: 20))
    }

    @Test("A box counted meanwhile (a second tap, another device) says nothing was added")
    func boxCountedMeanwhileIsNotAnnouncedAsAdded() {
        let outcome = scanOutcome(model: addStockModel(), mergeResult: .success(.duplicateBox))
        #expect(outcome == .boxAlreadyCounted(medicationName: "Paracetamol"))
    }

    @Test("A medication gone since the preview turns the box into a new one, serial included")
    func vanishedMedicationPrefillsTheEditor() {
        let outcome = scanOutcome(model: addStockModel(), mergeResult: .success(.create(units: 20)))
        #expect(outcome == .prefill(
            name: "PARACETAMOL CINFA 1 g",
            dosis: "1000 mg",
            expiryDate: nil,
            units: 20,
            nationalCode: "662025",
            serial: "SN-2"
        ))
    }

    @Test("A failed write is never announced as added stock")
    func failedWriteIsNotAnnouncedAsAdded() {
        let outcome = scanOutcome(model: addStockModel(), mergeResult: .failure(StoreWriteFailure()))
        #expect(outcome == .stockNotAdded)
    }

    @Test(
        "Only a failed write keeps the editor open, so the user can scan again",
        arguments: zip(
            [
                ScanOutcome.stockAdded(medicationName: "Paracetamol", units: 20),
                .boxAlreadyCounted(medicationName: "Paracetamol"),
                .stockNotAdded,
                .prefill(name: "Paracetamol", dosis: nil, expiryDate: nil, units: nil, nationalCode: "662025", serial: nil),
            ],
            [true, true, false, false]
        )
    )
    func onlyAFailedWriteKeepsTheEditorOpen(outcome: ScanOutcome, closesEditor: Bool) {
        #expect(outcome.closesEditor == closesEditor)
    }
}
