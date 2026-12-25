//
//  SingleDiscountScenarioTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 1) — One dose, logged from every path the app has (Hoy, the
//  notification on time or late, its snooze, Siri), in both orders, is one log and
//  one decrement. Each path computes its instant exactly as production does: Hoy from
//  `fireTimes`, the notification from its payload and delivery date, Siri with
//  `logNearestDose`. Madrid time; 9 June 2026, the dose is at 08:00 CEST (06:00Z).
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

@Suite("SingleDiscountScenario")
struct SingleDiscountScenarioTests {

    private let dose: Date
    private let calendar: Calendar
    private let schedule: DoseSchedule

    init() throws {
        dose = try isoDate("2026-06-09T06:00:00Z")
        calendar = try madridCalendar()
        schedule = makeSchedule(.daily, times: [DateComponents(hour: 8)], startDate: try isoDate("2026-06-01T06:00:00Z"))
    }

    /// The instant Hoy shows for the day's only dose.
    private func hoyInstant() throws -> Date {
        try #require(schedule.fireTimes(on: dose, calendar: calendar).first)
    }

    /// The instant the notification response resolves, delivered at `delivered`.
    private func notificationInstant(deliveredAt delivered: Date) -> Date {
        DosePayload(medicationID: medicationFixtureID, occurrence: .timeOfDay(hour: 8, minute: 0))
            .scheduledOccurrence(deliveredAt: delivered, calendar: calendar)
    }

    /// The instant "Tomada" on the snooze of that notification resolves.
    private func snoozeInstant(postponedAt delivered: Date) -> Date {
        let original = notificationInstant(deliveredAt: delivered)
        return DosePayload(medicationID: medicationFixtureID, occurrence: .instant(original))
            .scheduledOccurrence(deliveredAt: delivered.addingTimeInterval(600), calendar: calendar)
    }

    @MainActor
    @Test("Hoy first, then the late notification, its snooze and Siri: one decrement")
    func hoyThenEveryOtherPath() async throws {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.upsert(makeMedication(pillsPerDose: 1, currentStock: 10), schedule: schedule)
        let lateDelivery = try isoDate("2026-06-09T06:07:12Z").addingTimeInterval(0.4)

        let fromHoy = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: try hoyInstant(), takenAt: dose, using: store)
        let fromNotification = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: notificationInstant(deliveredAt: lateDelivery), takenAt: lateDelivery, using: store)
        let fromSnooze = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: snoozeInstant(postponedAt: lateDelivery), takenAt: lateDelivery, using: store)
        let fromSiri = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T06:20:00Z"), calendar: calendar)

        #expect(fromHoy == true)
        #expect(fromNotification == false)
        #expect(fromSnooze == false)
        #expect(fromSiri.outcome == .alreadyRecorded(scheduledAt: dose))
        #expect(try await store.medication(id: medicationFixtureID)?.currentStock == 9)
        #expect(try controller.mainContext.fetch(FetchDescriptor<IntakeLogModel>()).count == 1)
    }

    @MainActor
    @Test("Siri first, then the notification, its snooze and Hoy: one decrement")
    func siriThenEveryOtherPath() async throws {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.upsert(makeMedication(pillsPerDose: 1, currentStock: 10), schedule: schedule)
        let onTime = dose.addingTimeInterval(0.3)

        let fromSiri = try await logNearestDose(medicationID: medicationFixtureID, using: store, at: try isoDate("2026-06-09T05:40:00Z"), calendar: calendar)
        let fromNotification = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: notificationInstant(deliveredAt: onTime), takenAt: onTime, using: store)
        let fromSnooze = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: snoozeInstant(postponedAt: onTime), takenAt: onTime, using: store)
        let fromHoy = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: try hoyInstant(), takenAt: onTime, using: store)

        #expect(fromSiri.outcome == .recorded(scheduledAt: dose))
        #expect(fromNotification == false)
        #expect(fromSnooze == false)
        #expect(fromHoy == false)
        #expect(try await store.medication(id: medicationFixtureID)?.currentStock == 9)
        #expect(try controller.mainContext.fetch(FetchDescriptor<IntakeLogModel>()).count == 1)
    }

    @MainActor
    @Test("A dose taken from a late notification shows as taken in Hoy")
    func lateNotificationMarksHoysSlot() async throws {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        try await store.upsert(makeMedication(pillsPerDose: 1, currentStock: 10), schedule: schedule)
        let lateDelivery = try isoDate("2026-06-09T08:30:00Z") // 10:30 CEST

        _ = try await logScheduledDose(medicationID: medicationFixtureID, scheduledAt: notificationInstant(deliveredAt: lateDelivery), takenAt: lateDelivery, using: store)

        // Hoy's own slot code, over the main context its @Query reads.
        let medications = try controller.mainContext.fetch(FetchDescriptor<MedicationModel>())
        let logs = try controller.mainContext.fetch(FetchDescriptor<IntakeLogModel>())
        let slots = DoseSlot.slots(from: medications, logs: logs, on: dose, calendar: calendar)
        let slot = try #require(slots.first)
        #expect(slots.count == 1)
        #expect(slot.scheduledAt == dose)
        #expect(slot.isTaken == true)
    }
}
