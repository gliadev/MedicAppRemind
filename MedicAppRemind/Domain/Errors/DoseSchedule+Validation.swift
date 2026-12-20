//
//  DoseSchedule+Validation.swift
//  MedicAppRemind
//
//  F1.S3 — Validates that a schedule actually fires.
//  F11.S9 — Same shape as `Medication.validationErrors`, so the editor merges both.
//

import Foundation

extension DoseSchedule {
    /// Every rule the schedule breaks; empty when it can be saved.
    ///
    /// A schedule with no times, no active weekdays, or a non-positive interval has a
    /// `dosesPerDay` of `0` and would never remind the patient — that is invalid.
    var validationErrors: Set<ValidationError> {
        dosesPerDay > 0 ? [] : [.emptySchedule]
    }
}
