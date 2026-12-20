//
//  LogDoseIntentLogicTests.swift
//  MedicAppRemindTests
//
//  F5.S2 — The testable core of `LogDoseIntent`. The intent's `perform()` is a
//  thin wrapper over `logNearestDose`, which reuses the F3 `recordedDose` reducer and
//  the store's idempotent `recordIntake`. The last test is the dual-container guard:
//  a dose logged through the actor must be visible to the main context the UI's
//  `@Query` reads — one shared container, no stale read.
//
//  F11.S5 (D1) — Siri logs today's dose nearest to now, with the instant Hoy shows.
//  All instants are in Europe/Madrid (CEST, UTC+2, in June); 9 June 2026 is a Tuesday.
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

@Suite("LogDoseIntent logic")
struct LogDoseIntentLogicTests {

    /// Fresh in-memory store + actor for one test, with nothing leaking between tests.
    private func makeStore() throws -> MedicationStoreActor {
        let controller = try PersistenceController(inMemory: true)
        return MedicationStoreActor(modelContainer: controller.container)
    }

    /// Daily at 08:00 and 20:00 (Madrid), started on 1 June.
    private func twiceDaily() throws -> DoseSchedule {
        makeSchedule(
            .daily,
            times: [DateComponents(hour: 8), DateComponents(hour: 20)],
            startDate: try isoDate("2026-06-01T06:00:00Z")
        )
    }

    @MainActor
    @Test("Logging records today's nearest dose as taken and decrements stock by pillsPerDose")
    func logDoseRecordsAndDecrements() async throws {
        let calendar = try madridCalendar()
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.upsert(makeMedication(pillsPerDose: 2, currentStock: 10), schedule: try twiceDaily())

        // 07:50 CEST: the nearest dose is 08:00 CEST (06:00Z).
        let now = try isoDate("2026-06-09T05:50:00Z")
        let dose = try isoDate("2026-06-09T06:00:00Z")
        let logged = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: now, calendar: calendar)

        #expect(logged == LoggedDose(medicationName: "Ibuprofeno", outcome: .recorded(scheduledAt: dose), remainingPills: 8))
        // The decrement is persisted, not merely computed for the dialog.
        #expect(try await store.medication(id: medicationFixtureID)?.currentStock == 8)
        // And exactly one log: that dose, taken now, for the dose's pills, with Hoy's id.
        let logs = try controller.mainContext.fetch(FetchDescriptor<IntakeLogModel>())
        let log = try #require(logs.first).toDomain()
        #expect(logs.count == 1)
        #expect(log.id == doseOccurrenceID(medicationID: medicationFixtureID, scheduledAt: dose))
        #expect(log.medicationID == medicationFixtureID)
        #expect(log.status == .taken)
        #expect(log.pillsTaken == 2)
        #expect(log.scheduledAt == dose)
        #expect(log.takenAt == now)
    }

    @Test("Two requests for the same dose, minutes apart, decrement only once")
    func logDoseIsIdempotentByOccurrence() async throws {
        let calendar = try madridCalendar()
        let store = try makeStore()
        // Daily at 08:00 (Madrid) since 1 June: 9 June has a single dose, at 08:00.
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 8)],
            startDate: try isoDate("2026-06-01T06:00:00Z")
        )
        try await store.upsert(makeMedication(pillsPerDose: 1, currentStock: 10), schedule: schedule)

        // 08:05 and 08:20 CEST: both requests point at the same 08:00 dose.
        _ = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T06:05:00Z"), calendar: calendar)
        let second = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T06:20:00Z"), calendar: calendar)

        // One dose → one decrement: 10 − 1. The second request says it was already logged.
        let dose = try isoDate("2026-06-09T06:00:00Z")
        #expect(second == LoggedDose(medicationName: "Ibuprofeno", outcome: .alreadyRecorded(scheduledAt: dose), remainingPills: 9))
    }

    @Test("Past the midpoint between doses, the later dose is the one logged")
    func logDosePicksTheLaterDoseAfterMidpoint() async throws {
        let calendar = try madridCalendar()
        let store = try makeStore()
        try await store.upsert(makeMedication(currentStock: 10), schedule: try twiceDaily())

        // 15:00 CEST: 7 h after 08:00, 5 h before 20:00 (18:00Z).
        let logged = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T13:00:00Z"), calendar: calendar)

        #expect(logged.outcome == .recorded(scheduledAt: try isoDate("2026-06-09T18:00:00Z")))
    }

    @MainActor
    @Test("With no dose scheduled today nothing is written")
    func logDoseWithNoDoseTodayWritesNothing() async throws {
        let calendar = try madridCalendar()
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        // Mondays only; 9 June 2026 is a Tuesday.
        let mondays = makeSchedule(.weekdays([.monday]), times: [DateComponents(hour: 8)], startDate: try isoDate("2026-06-01T06:00:00Z"))
        try await store.upsert(makeMedication(currentStock: 10), schedule: mondays)

        let logged = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T06:00:00Z"), calendar: calendar)

        #expect(logged == LoggedDose(medicationName: "Ibuprofeno", outcome: .noDoseToday, remainingPills: 10))
        #expect(try controller.mainContext.fetch(FetchDescriptor<IntakeLogModel>()).isEmpty)
    }

    @Test("Logging an unknown medication throws")
    func logDoseUnknownThrows() async throws {
        let store = try makeStore()

        await #expect(throws: IntentError.medicationNotFound) {
            _ = try await logNearestDose(medicationID: UUID(), using: store, at: domainFixtureDate)
        }
    }

    /// The dual-container guard. The App Intents runtime writes through a
    /// `MedicationStoreActor` over the *shared* container; the UI reads the same
    /// container's `mainContext` via `@Query`. This proves the property that design
    /// relies on: a dose logged through the actor is visible to the main context of
    /// the same container, with no stale read. It does not prove which container the
    /// intent runtime uses — that wiring is fixed in production code, not here.
    @MainActor
    @Test("A dose logged through the actor is visible to the main context @Query reads")
    func loggedDoseReflectsInMainContext() async throws {
        let calendar = try madridCalendar()
        let controller = try PersistenceController(inMemory: true)
        let container = controller.container
        let store = MedicationStoreActor(modelContainer: container)
        try await store.upsert(makeMedication(pillsPerDose: 2, currentStock: 10), schedule: try twiceDaily())

        // Prime the main context the way a live @Query does.
        let primed = try #require(try container.mainContext.fetch(FetchDescriptor<MedicationModel>()).first)
        #expect(primed.currentStock == 10)

        _ = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T06:00:00Z"), calendar: calendar)

        // What @Query re-reads on change must reflect the decrement.
        let reread = try #require(try container.mainContext.fetch(FetchDescriptor<MedicationModel>()).first)
        #expect(reread.currentStock == 8)
    }
}
