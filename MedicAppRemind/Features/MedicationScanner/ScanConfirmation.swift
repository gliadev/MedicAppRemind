//
//  ScanConfirmation.swift
//  MedicAppRemind
//
//  FX.S5 — What the confirmation sheet shows and offers, decided purely from CIMA's
//  suggestion, the parsed box and the store's dedup preview (FX.S4's read-only
//  `previewScanMerge`). No actor calls, no writes — building this never mutates
//  anything, so the sheet can always show it before the user commits to an action.
//

import Foundation

/// The action "Usar datos" performs once the user confirms.
enum ScanConfirmationAction: Equatable, Sendable {
    /// No medication with this box's national code exists yet — prefills the open
    /// editor; nothing is written until the user taps "Guardar" there.
    case create
    /// This national code matches an existing medication and the box's serial is new —
    /// adds the box's units to its stock directly.
    case addStock(medicationID: UUID, medicationName: String)
    /// This exact box (same serial) was already scanned — nothing left to confirm.
    case duplicateBox(medicationName: String)
    /// The store couldn't say whether this medication is already saved (F11.S10, bug 3)
    /// — nothing is offered, so a failed check never creates a second record.
    case cannotVerify
}

/// The confirmation sheet's presentation model for one resolved box.
struct ScanConfirmationModel: Equatable, Sendable {
    var nombre: String
    var dosis: String?
    var expiryDate: Date?
    var units: Int?
    var nationalCode: String
    var serial: String?
    var photoURL: URL?
    var action: ScanConfirmationAction
    /// The dose field is empty because CIMA reported more than one active ingredient —
    /// shown blank and flagged in the sheet, never guessed.
    var doseNeedsUserInput: Bool
}

/// Builds the confirmation model for a resolved box. `preview` is `nil` when the
/// store couldn't be read. `preview.decision` and `preview.medicationID`/`medicationName`
/// always agree by construction (the actor names the match whenever it isn't
/// `.create`); if they ever don't, the `.addStock` branch offers nothing rather than
/// force-unwrapping.
///
/// F11.S10 (bug 3): neither case degrades to `.create` any more — not knowing whether
/// the medication is saved must never lead to saving it twice.
func scanConfirmation(
    suggestion: MedicationLookupSuggestion,
    box: ScannedBox,
    preview: ScanMergePreview?,
    photoURL: URL? = nil
) -> ScanConfirmationModel {
    let action: ScanConfirmationAction
    switch preview?.decision {
    case nil:
        action = .cannotVerify
    case .create:
        action = .create
    case .addStock:
        if let id = preview?.medicationID, let name = preview?.medicationName {
            action = .addStock(medicationID: id, medicationName: name)
        } else {
            action = .cannotVerify
        }
    case .duplicateBox:
        action = .duplicateBox(medicationName: preview?.medicationName ?? "")
    }
    return ScanConfirmationModel(
        nombre: suggestion.nombre,
        dosis: suggestion.dosis,
        expiryDate: box.expiry,
        units: box.units,
        nationalCode: box.nationalCode,
        serial: box.serial,
        photoURL: photoURL,
        action: action,
        doseNeedsUserInput: suggestion.dosis == nil
    )
}

/// What confirming a scan hands back to whoever presented the scanner (the medication
/// editor, FX.S5). Anything but `.prefill` reports a write the screen already tried on
/// confirm: the sheet only offers "Sumar stock", the screen performs the merge.
enum ScanOutcome: Equatable, Sendable {
    /// Fill the open editor; nothing is saved until its "Guardar". The serial travels
    /// with it so the save records it (F11.S10, bug 2).
    case prefill(name: String, dosis: String?, expiryDate: Date?, units: Int?, nationalCode: String, serial: String?)
    /// The box's units were added to an already-saved medication.
    case stockAdded(medicationName: String, units: Int?)
    /// The box was already counted by the time the write ran — nothing was added.
    case boxAlreadyCounted(medicationName: String)
    /// The write failed — nothing was added.
    case stockNotAdded
}

extension ScanConfirmationModel {
    /// The prefill this box hands to the editor, serial included.
    var prefillOutcome: ScanOutcome {
        .prefill(name: nombre, dosis: dosis, expiryDate: expiryDate, units: units, nationalCode: nationalCode, serial: serial)
    }
}

/// What "Sumar stock" announces, from the merge's real result rather than from what
/// the preview promised (F11.S10, bug 2). A medication gone since the preview leaves
/// no record to add to, so the box becomes a new one: prefilling is then safe.
func scanOutcome(model: ScanConfirmationModel, mergeResult: Result<ScanMergeDecision, any Error>) -> ScanOutcome {
    let medicationName = switch model.action {
    case .addStock(_, let name), .duplicateBox(let name): name
    case .create, .cannotVerify: model.nombre
    }
    switch mergeResult {
    case .success(.addStock(let units)):
        return .stockAdded(medicationName: medicationName, units: units)
    case .success(.duplicateBox):
        return .boxAlreadyCounted(medicationName: medicationName)
    case .success(.create):
        return model.prefillOutcome
    case .failure:
        return .stockNotAdded
    }
}

extension ScanOutcome {
    /// Whether accepting the editor's notice closes it (F11.S10, D2). After a write to
    /// another, saved medication the editor closes so it can't create a duplicate of
    /// it; after a failed write it stays open so the user can scan again.
    var closesEditor: Bool {
        switch self {
        case .stockAdded, .boxAlreadyCounted: true
        case .prefill, .stockNotAdded: false
        }
    }
}
