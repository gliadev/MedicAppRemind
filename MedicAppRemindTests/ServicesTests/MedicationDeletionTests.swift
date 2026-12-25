//
//  MedicationDeletionTests.swift
//  MedicAppRemindTests
//
//  F11.S11 — Deleting a medication cleans the calendar first and never leaves the
//  patient stuck: a calendar failure still deletes, and says so. In-memory store only.
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

@Suite("Medication deletion")
struct MedicationDeletionTests {

    private struct CalendarFailure: Error {}

    private func makeSeededStore() async throws -> (controller: PersistenceController, store: MedicationStoreActor) {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.upsert(
            makeMedication(),
            schedule: makeSchedule(.daily, times: [DateComponents(hour: 8, minute: 0)])
        )
        return (controller, store)
    }

    @Test("Deleting removes the medication and reports a clean deletion")
    func deletesAndReportsClean() async throws {
        let (_, store) = try await makeSeededStore()

        let outcome = try await deleteMedication(
            id: medicationFixtureID,
            using: store,
            removingCalendarEvents: {}
        )

        #expect(outcome == .deleted)
        #expect(try await store.medication(id: medicationFixtureID) == nil)
    }

    @Test("The calendar events are removed while the medication still exists")
    func calendarCleanupRunsBeforeTheDeletion() async throws {
        let (_, store) = try await makeSeededStore()
        var existedDuringCleanup: Bool?

        _ = try await deleteMedication(
            id: medicationFixtureID,
            using: store,
            removingCalendarEvents: {
                existedDuringCleanup = try await store.medication(id: medicationFixtureID) != nil
            }
        )

        #expect(existedDuringCleanup == true)
        #expect(try await store.medication(id: medicationFixtureID) == nil)
    }

    @Test("A calendar failure still deletes the medication and says the calendar was not cleaned")
    func calendarFailureStillDeletes() async throws {
        let (_, store) = try await makeSeededStore()

        let outcome = try await deleteMedication(
            id: medicationFixtureID,
            using: store,
            removingCalendarEvents: { throw CalendarFailure() }
        )

        #expect(outcome == .deletedCalendarNotCleaned)
        #expect(try await store.medication(id: medicationFixtureID) == nil)
    }

    @Test("Deleting cascades to the schedules and the intake logs")
    func cascadesToChildren() async throws {
        let (controller, store) = try await makeSeededStore()
        let log = makeIntakeLog(takenAt: domainFixtureDate, status: .taken, pillsTaken: 1)
        try #require(try await store.recordIntake(log, decrementingStockBy: 1))

        _ = try await deleteMedication(id: medicationFixtureID, using: store, removingCalendarEvents: {})

        let context = ModelContext(controller.container)
        #expect(try context.fetchCount(FetchDescriptor<DoseScheduleModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<IntakeLogModel>()) == 0)
    }
}
