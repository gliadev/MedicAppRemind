//
//  MedicationStoreActorTests.swift
//  MedicAppRemindTests
//
//  F2.S2 — The store actor persists and reads back domain value types only.
//  F11.S9 — Rewritten against the methods production calls: the editor's
//  `upsert(_:schedule:)`, the planner's `fetchPlans()`, the calendar's `plan(id:)`
//  and `delete(id:)` (wired in F11.S11). In-memory store only.
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

@Suite("MedicationStoreActor")
struct MedicationStoreActorTests {

    /// Fresh in-memory store + actor for one test, with nothing leaking between tests.
    /// The controller is returned too, so a test can verify through a second context.
    private func makeStore() throws -> (controller: PersistenceController, store: MedicationStoreActor) {
        let controller = try PersistenceController(inMemory: true)
        return (controller, MedicationStoreActor(modelContainer: controller.container))
    }

    private let morningAndNight = makeSchedule(
        .daily,
        times: [DateComponents(hour: 8, minute: 0), DateComponents(hour: 21, minute: 0)]
    )

    // MARK: - upsert(_:schedule:) — the editor's "Guardar"

    @Test("Saving a new medication stores it together with its schedule")
    func upsertWithScheduleCreatesBoth() async throws {
        let (_, store) = try makeStore()
        let medication = makeMedication(currentStock: 20)

        try await store.upsert(medication, schedule: morningAndNight)

        let plan = try #require(try await store.plan(id: medicationFixtureID))
        #expect(plan.medication == medication)
        #expect(plan.schedules == [morningAndNight])
    }

    @Test("Saving the same id again updates in place and replaces the schedule, never duplicates")
    func upsertWithScheduleUpdatesInPlace() async throws {
        let (_, store) = try makeStore()
        let evening = makeSchedule(.daily, times: [DateComponents(hour: 21, minute: 0)])

        try await store.upsert(makeMedication(currentStock: 30), schedule: morningAndNight)
        try await store.upsert(makeMedication(currentStock: 12), schedule: evening)

        let plans = try await store.fetchPlans()
        #expect(plans.count == 1)
        #expect(plans.first?.medication.currentStock == 12)
        #expect(plans.first?.schedules == [evening])
    }

    @Test("Saving a medication that was seeded without a schedule attaches one")
    func upsertWithScheduleAttachesToScheduleless() async throws {
        let (_, store) = try makeStore()
        try await store.seed(makeMedication())

        try await store.upsert(makeMedication(), schedule: morningAndNight)

        let plan = try #require(try await store.plan(id: medicationFixtureID))
        #expect(plan.schedules == [morningAndNight])
    }

    @Test("Fifty concurrent saves of distinct ids end as fifty plans with one schedule each")
    func concurrentUpsertsProduceDistinctEntries() async throws {
        let (_, store) = try makeStore()
        let schedule = morningAndNight

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<50 {
                group.addTask {
                    try await store.upsert(makeMedication(id: UUID(), name: "Med \(index)"), schedule: schedule)
                }
            }
            try await group.waitForAll()
        }

        let plans = try await store.fetchPlans()
        #expect(plans.count == 50)
        #expect(plans.allSatisfy { $0.schedules == [schedule] })
    }

    // MARK: - fetchPlans() — the reminder planner's input

    @Test("Plans come sorted by name, and a medication without a schedule has none")
    func fetchPlansSortsByNameAndKeepsSchedulelessMedication() async throws {
        let (_, store) = try makeStore()
        try await store.seed(makeMedication(id: UUID(), name: "Zinc"))
        try await store.upsert(makeMedication(name: "Amoxicilina"), schedule: morningAndNight)

        let plans = try await store.fetchPlans()

        #expect(plans.map(\.medication.name) == ["Amoxicilina", "Zinc"])
        #expect(plans.map(\.schedules.count) == [1, 0])
    }

    @MainActor
    @Test("A schedule with a corrupted payload is skipped; its medication is still listed")
    func fetchPlansSkipsCorruptedSchedule() async throws {
        let (controller, store) = try makeStore()
        let medicationModel = MedicationModel()
        medicationModel.apply(makeMedication())
        controller.mainContext.insert(medicationModel)
        let scheduleModel = DoseScheduleModel()
        scheduleModel.frequencyData = Data("not json".utf8)
        scheduleModel.medication = medicationModel
        controller.mainContext.insert(scheduleModel)
        try controller.mainContext.save()

        let plans = try await store.fetchPlans()

        #expect(plans.map(\.medication.id) == [medicationFixtureID])
        #expect(plans.first?.schedules.isEmpty == true)
    }

    // MARK: - plan(id:) — the calendar sync's input

    @Test("An unknown id has no plan")
    func planForUnknownIDIsNil() async throws {
        let (_, store) = try makeStore()
        try await store.upsert(makeMedication(), schedule: morningAndNight)

        #expect(try await store.plan(id: UUID()) == nil)
    }

    // MARK: - delete(id:)

    @MainActor
    @Test("Deleting a medication removes it and cascades to its schedules and logs")
    func deleteCascadesToSchedulesAndLogs() async throws {
        let (controller, store) = try makeStore()
        try await store.upsert(makeMedication(), schedule: morningAndNight)
        let log = makeIntakeLog(takenAt: domainFixtureDate, status: .taken, pillsTaken: 1)
        try #require(try await store.recordIntake(log, decrementingStockBy: 1))

        try await store.delete(id: medicationFixtureID)

        let context = controller.mainContext
        #expect(try context.fetchCount(FetchDescriptor<MedicationModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<DoseScheduleModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<IntakeLogModel>()) == 0)
    }

    @Test("Deleting an unknown id changes nothing")
    func deleteUnknownIDIsNoOp() async throws {
        let (_, store) = try makeStore()
        try await store.upsert(makeMedication(), schedule: morningAndNight)

        try await store.delete(id: UUID())

        #expect(try await store.fetchAll().map(\.id) == [medicationFixtureID])
    }
}
