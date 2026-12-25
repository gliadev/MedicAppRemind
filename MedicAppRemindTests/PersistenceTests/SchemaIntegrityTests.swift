//
//  SchemaIntegrityTests.swift
//  MedicAppRemindTests
//
//  F2.S1 — The CloudKit-safe schema persists, maps back to domain, and
//  cascades deletes. In-memory store only; no CloudKit, no disk.
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

@MainActor
@Suite("Schema integrity")
struct SchemaIntegrityTests {

    @Test("A persisted medication graph reads back equal to its domain values")
    func graphRoundTripsToDomain() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext

        let medication = makeMedication(notes: "Con las comidas", currentStock: 42)
        let schedule = makeSchedule(.everyNHours(8))
        let log = makeIntakeLog(takenAt: domainFixtureDate, status: .taken, pillsTaken: 1)

        _ = try insertSampleGraph(into: context, medication: medication, schedule: schedule, log: log)

        let fetched = try #require(try context.fetch(FetchDescriptor<MedicationModel>()).first)
        #expect(fetched.toDomain() == medication)

        let fetchedSchedule = try #require(fetched.schedules?.first)
        #expect(try fetchedSchedule.toDomain() == schedule)

        let fetchedLog = try #require(fetched.intakeLogs?.first)
        #expect(try fetchedLog.toDomain() == log)
    }

    @Test("Deleting a medication cascades to its schedules and intake logs")
    func deleteCascadesToChildren() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext

        let medicationModel = try insertSampleGraph(
            into: context,
            medication: makeMedication(),
            schedule: makeSchedule(),
            log: makeIntakeLog()
        )

        context.delete(medicationModel)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<MedicationModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<DoseScheduleModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<IntakeLogModel>()) == 0)
    }

    /// F11.S9 — Writing keeps the format other devices (older app versions, via CloudKit)
    /// still read.
    @Test(
        "Writing a frequency produces its fixed stored payload",
        arguments: storedFrequencyFormats
    )
    func frequencyIsStoredInItsFixedFormat(_ testCase: (frequency: DoseFrequency, json: String)) throws {
        let scheduleModel = DoseScheduleModel()
        try scheduleModel.apply(makeSchedule(testCase.frequency, times: []))

        let frequencyData = try #require(scheduleModel.frequencyData)
        #expect(String(decoding: frequencyData, as: UTF8.self) == testCase.json)
    }

    /// F11.S9 — Records already on disk and in CloudKit hold these exact payloads. If a
    /// payload stopped decoding, `fetchPlans`/Hoy would skip the schedule without a word.
    @Test(
        "A stored frequency payload decodes to its frequency",
        arguments: storedFrequencyFormats
    )
    func storedFrequencyPayloadDecodes(_ testCase: (frequency: DoseFrequency, json: String)) throws {
        let scheduleModel = DoseScheduleModel()
        scheduleModel.frequencyData = Data(testCase.json.utf8)
        scheduleModel.timesData = Data("[]".utf8)

        #expect(try scheduleModel.toDomain().frequency == testCase.frequency)
    }
}

/// The stored JSON of each `DoseFrequency` shape (compiler-synthesized `Codable`,
/// SE-0295: unlabeled associated values are keyed `_0`; weekdays are `Calendar`
/// numbers, Monday = 2). Shared by the write and the read test so both pin one format.
private let storedFrequencyFormats: [(frequency: DoseFrequency, json: String)] = [
    (.daily, #"{"daily":{}}"#),
    (.weekdays([.monday, .wednesday, .friday]), #"{"weekdays":{"_0":[2,4,6]}}"#),
    (.everyNHours(8), #"{"everyNHours":{"_0":8}}"#),
]
