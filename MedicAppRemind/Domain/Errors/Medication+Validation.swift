//
//  Medication+Validation.swift
//  MedicAppRemind
//
//  F1.S3 — Validates a medication's fields before it can be saved.
//  F11.S9 — Returns every failure at once (the editor's single source of rules).
//

import Foundation

extension Medication {
    /// Every rule the medication's own fields break; empty when it can be saved.
    ///
    /// Checks name (at least one non-whitespace character), stock (non-negative) and pills
    /// per dose (strictly positive — also the divide-by-zero guard for `DoseMath`). All
    /// failures are returned together, so the editor can flag each invalid field and move
    /// focus to the first one. A `NaN` stock or pills-per-dose fails its rule: the checks
    /// accept only values known to be valid. Schedule validity is checked separately by
    /// `DoseSchedule.validationErrors`.
    var validationErrors: Set<ValidationError> {
        var errors: Set<ValidationError> = []
        if name.contains(where: { !$0.isWhitespace }) == false {
            errors.insert(.emptyName)
        }
        if (currentStock >= 0) == false {
            errors.insert(.negativeStock)
        }
        if (pillsPerDose > 0) == false {
            errors.insert(.nonPositivePillsPerDose)
        }
        return errors
    }
}
