//
//  MedicationStoreActor.swift
//  MedicAppRemind
//
//  F2.S2 — All writes go through this actor, off the main thread. It never lets
//  a `ModelContext` or `@Model` cross its boundary: callers pass domain value
//  types and `UUID`s in, and receive domain value types out.
//
//  F11.S5 — Every write goes through `saveOrRollback`: all or nothing, so a failed
//  write never leaves changes pending for the next save.
//

import Foundation
import SwiftData

/// Serialized, off-main access to the persistence store. Identity is logical
/// (`Medication.id`), deduplicated here rather than with `@Attribute(.unique)`,
/// which CloudKit forbids.
@ModelActor
actor MedicationStoreActor {

    /// All medications, sorted by name, projected to domain values.
    func fetchAll() throws -> [Medication] {
        let descriptor = FetchDescriptor<MedicationModel>(sortBy: [SortDescriptor(\.name)])
        return try modelContext.fetch(descriptor).map { $0.toDomain() }
    }

    /// Deletes the medication with the given `id` (cascading to its schedules and
    /// logs). A missing id is a no-op. Wired to the UI in F11.S11.
    func delete(id: UUID) throws {
        guard let model = try existingMedication(id: id) else { return }
        try saveOrRollback {
            modelContext.delete(model)
        }
    }

    /// Records a confirmed dose: appends the log and subtracts stock in one save,
    /// idempotently. Returns `false` without writing when a log with the same `id`
    /// already exists, so re-handling the same notification (a double tap) never
    /// double-logs or double-decrements. Returns `true` when the intake was new.
    ///
    /// Throws `PersistenceError.orphanIntakeLog` when the medication is unknown.
    func recordIntake(_ log: IntakeLog, decrementingStockBy pills: Double) throws -> Bool {
        guard try existingIntakeLog(id: log.id) == nil else { return false }
        guard let medication = try existingMedication(id: log.medicationID) else {
            throw PersistenceError.orphanIntakeLog
        }
        try saveOrRollback {
            let model = IntakeLogModel()
            model.apply(log)
            model.medication = medication
            modelContext.insert(model)
            medication.currentStock = max(0, medication.currentStock - pills)
            medication.updatedAt = .now
        }
        return true
    }

    /// Every medication paired with its decoded schedules — the reminder planner's
    /// input. A schedule whose stored payload is corrupted is skipped rather than
    /// failing the whole refresh.
    func fetchPlans() throws -> [MedicationPlan] {
        let descriptor = FetchDescriptor<MedicationModel>(sortBy: [SortDescriptor(\.name)])
        return try modelContext.fetch(descriptor).map { model in
            let schedules = (model.schedules ?? []).compactMap { try? $0.toDomain() }
            return MedicationPlan(medication: model.toDomain(), schedules: schedules)
        }
    }

    /// The medication with this `id`, projected to its domain value, or `nil` if
    /// none exists.
    func medication(id: UUID) throws -> Medication? {
        try existingMedication(id: id)?.toDomain()
    }

    /// The medication with this `id` paired with its decoded schedules — the input
    /// CalendarSyncService needs to build calendar events. A schedule whose stored
    /// payload is corrupted is skipped. `nil` when the medication is unknown.
    func plan(id: UUID) throws -> MedicationPlan? {
        guard let model = try existingMedication(id: id) else { return nil }
        let schedules = (model.schedules ?? []).compactMap { try? $0.toDomain() }
        return MedicationPlan(medication: model.toDomain(), schedules: schedules)
    }

    /// The calendar `eventIdentifier`s currently mirrored for this medication (F4.S2),
    /// or `[]` when it isn't mirrored or the medication is unknown.
    func calendarEventIDs(medicationID: UUID) throws -> [String] {
        try existingMedication(id: medicationID)?.calendarEventIDs ?? []
    }

    /// Records the calendar `eventIdentifier`s now mirrored for this medication,
    /// replacing any previous set. An empty array clears the field. A missing id is a
    /// no-op.
    func setCalendarEventIDs(_ identifiers: [String], medicationID: UUID) throws {
        guard let model = try existingMedication(id: medicationID) else { return }
        try saveOrRollback {
            model.calendarEventIDs = identifiers
            model.updatedAt = .now
        }
    }

    /// Applies `changes` and saves them as one write: all or nothing.
    ///
    /// A `save()` that throws keeps the pending changes in the context, so the next,
    /// unrelated save would persist a half-applied write. On any failure, from `changes`
    /// or from the save, this rolls the context back (`ModelContext.rollback()` discards
    /// pending inserts and deletes and restores changed models) and rethrows (F11.S5).
    func saveOrRollback(_ changes: () throws -> Void) throws {
        do {
            try changes()
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    // MARK: - Helpers

    private func existingMedication(id: UUID) throws -> MedicationModel? {
        var descriptor = FetchDescriptor<MedicationModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func existingIntakeLog(id: UUID) throws -> IntakeLogModel? {
        var descriptor = FetchDescriptor<IntakeLogModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}
