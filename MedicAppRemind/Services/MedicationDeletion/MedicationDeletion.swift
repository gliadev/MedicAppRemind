//
//  MedicationDeletion.swift
//  MedicAppRemind
//
//  F11.S11 — The one way to delete a medication. The calendar mirror goes first, while the
//  store still knows the event identifiers; a calendar failure never blocks the deletion
//  (the patient must be able to delete), it is reported so the screen can say so.
//

import Foundation

/// What `deleteMedication` did.
enum MedicationDeletionOutcome: Equatable {
    /// The medication and everything it owned is gone, calendar events included.
    case deleted
    /// The medication is gone, but its calendar events could not be removed.
    case deletedCalendarNotCleaned
}

/// Deletes the medication (cascading to its schedules and logs) after removing its
/// calendar events.
///
/// The caller refreshes the reminders afterwards: the planner drops every pending
/// notification of a medication that no longer exists, snoozed ones included.
///
/// - Parameter removingCalendarEvents: removes the medication's calendar mirror. It runs
///   before the deletion, because it reads the stored event identifiers. If it throws,
///   the medication is deleted anyway.
func deleteMedication(
    id: UUID,
    using store: MedicationStoreActor,
    removingCalendarEvents: () async throws -> Void
) async throws -> MedicationDeletionOutcome {
    var calendarCleaned = true
    do {
        try await removingCalendarEvents()
    } catch {
        calendarCleaned = false
    }
    try await store.delete(id: id)
    return calendarCleaned ? .deleted : .deletedCalendarNotCleaned
}
