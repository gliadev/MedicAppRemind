//
//  DoseSchedule+Validation.swift
//  MedicAppRemind
//
//  F1.S3 — Validates that a schedule actually fires.
//  F11.S9 — Same shape as `Medication.validationErrors`, so the editor merges both.
//  F11.S5 (D3) — Only intervals that divide 24 are valid.
//

import Foundation

extension DoseSchedule {
    /// Every rule the schedule breaks; empty when it can be saved.
    ///
    /// - A schedule with no times, no active weekdays, or a non-positive interval has a
    ///   `dosesPerDay` of `0` and would never remind the patient — that is invalid.
    /// - An every-N-hours interval must divide 24 (D3, F11.S5), so the doses are evenly
    ///   spaced and repeat at the same times every day; the editor offers 4/6/8/12 h.
    var validationErrors: Set<ValidationError> {
        guard dosesPerDay > 0 else { return [.emptySchedule] }
        if case .everyNHours(let hours) = frequency, 24 % hours != 0 {
            return [.unsupportedInterval]
        }
        return []
    }
}
