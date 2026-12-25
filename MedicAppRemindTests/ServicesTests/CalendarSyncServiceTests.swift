//
//  CalendarSyncServiceTests.swift
//  MedicAppRemindTests
//
//  F11.S10 (bug 4) — The editor now emits `.scheduleChanged` on every save. For a
//  medication that isn't mirrored to the calendar that must be a true no-op: no
//  EventKit call and no write to the store (which would also push a needless CloudKit
//  change). In-memory store; the plan is empty, so EventKit is never reached.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("CalendarSyncService")
struct CalendarSyncServiceTests {

    @Test("A schedule change on a medication that isn't mirrored writes nothing")
    func scheduleChangeOnUnmirroredMedicationWritesNothing() async throws {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.seed(makeMedication(updatedAt: domainFixtureDate))
        let service = CalendarSyncService(calendarService: CalendarService(), store: store)

        let mirrored = try await service.apply(.scheduleChanged, to: medicationFixtureID)

        #expect(mirrored == [])
        let medication = try #require(try await store.medication(id: medicationFixtureID))
        #expect(medication.updatedAt == domainFixtureDate)
    }
}
