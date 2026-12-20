//
//  DoseLogging.swift
//  MedicAppRemind
//
//  F5.S2 — Born as the testable core of `LogDoseIntent`, reusing the F3 `recordedDose`
//  reducer and the store's idempotent `recordIntake`.
//
//  F11.S5 — The one way to log a taken dose. Hoy and the notification name the dose
//  (`logScheduledDose`); Siri and the Detail don't, so they take today's dose nearest to
//  now (`logNearestDose`, decision D1). Every path derives the log id from the dose's
//  scheduled instant with `doseOccurrenceID`, so the same dose is one log and one
//  decrement, whichever path logs it first.
//

import Foundation

/// What logging "a dose" without naming it did (Siri, the Detail), ready for the
/// spoken or written confirmation.
struct LoggedDose: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        /// Today's dose nearest to now was logged, and stock decremented.
        case recorded(scheduledAt: Date)
        /// That dose was already logged: nothing was written.
        case alreadyRecorded(scheduledAt: Date)
        /// The medication has no dose scheduled today: nothing was written.
        case noDoseToday
    }

    var medicationName: String
    var outcome: Outcome
    /// The stock after the call: unchanged unless the dose was `.recorded`.
    var remainingPills: Double
}

/// Logs the dose scheduled at `scheduledAt` as taken and decrements stock, once.
///
/// - Parameters:
///   - scheduledAt: the dose's scheduled instant, as Hoy computes it. It seeds the
///     deterministic log id, so logging the same dose again writes nothing.
///   - takenAt: when the patient confirmed it.
/// - Returns: `true` when the dose was new and was written; `false` when it was already
///   logged, or the medication no longer exists.
func logScheduledDose(
    medicationID: UUID,
    scheduledAt: Date,
    takenAt: Date,
    using store: MedicationStoreActor
) async throws -> Bool {
    guard let medication = try await store.medication(id: medicationID) else { return false }
    let recorded = recordedDose(
        for: medication,
        scheduledAt: scheduledAt,
        takenAt: takenAt,
        logID: doseOccurrenceID(medicationID: medicationID, scheduledAt: scheduledAt)
    )
    return try await store.recordIntake(recorded.log, decrementingStockBy: recorded.stockDecrement)
}

/// Logs today's dose nearest to `instant` (decision D1) and reports what happened.
///
/// The dose is the one Hoy shows (`nearestDoseInstant`), so a dose logged here and the
/// same dose logged from Hoy or its notification are one occurrence. When it is already
/// logged, or nothing is scheduled today, nothing is written: the caller says so.
///
/// - Parameters:
///   - instant: "now"; both the reference for "nearest" and the log's `takenAt`.
///   - calendar: injectable for deterministic tests.
/// - Throws: `IntentError.medicationNotFound` when the medication doesn't exist.
func logNearestDose(
    medicationID: UUID,
    using store: MedicationStoreActor,
    at instant: Date,
    calendar: Calendar = .current
) async throws -> LoggedDose {
    guard let plan = try await store.plan(id: medicationID) else {
        throw IntentError.medicationNotFound
    }
    let medication = plan.medication
    guard let scheduledAt = plan.schedules.nearestDoseInstant(to: instant, calendar: calendar) else {
        return LoggedDose(medicationName: medication.name, outcome: .noDoseToday, remainingPills: medication.currentStock)
    }
    let didRecord = try await logScheduledDose(
        medicationID: medicationID,
        scheduledAt: scheduledAt,
        takenAt: instant,
        using: store
    )
    let remaining = try await store.medication(id: medicationID)?.currentStock ?? medication.currentStock
    return LoggedDose(
        medicationName: medication.name,
        outcome: didRecord ? .recorded(scheduledAt: scheduledAt) : .alreadyRecorded(scheduledAt: scheduledAt),
        remainingPills: remaining
    )
}
