//
//  ReminderRefreshTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 2) — The reminder refresh is fail-safe: a failed read touches nothing, a
//  pending snooze survives, a request iOS rejects keeps its previous version while the
//  rest are scheduled, and two overlapping refreshes never interleave. Runs against
//  `FakeNotificationCenter`; identifiers are literals. Madrid time, 9 June 2026 at 07:00.
//

import Testing
import Foundation
@testable import MedicAppRemind

/// The failure a plan source throws when the store can't be read.
private enum PlanReadError: Error {
    case storeUnavailable
}

@Suite("ReminderRefresh")
struct ReminderRefreshTests {

    private let calendar: Calendar
    private let now: Date
    /// One medication, daily at 08:00 and 20:00: two dose reminders plus a low-stock
    /// alert (30 pills at 2 a day crosses the 7-day threshold on 17 June).
    private let plan: MedicationPlan
    private let a = medicationFixtureID.uuidString

    init() throws {
        calendar = try madridCalendar()
        now = try isoDate("2026-06-09T05:00:00Z") // 07:00 CEST
        let schedule = makeSchedule(
            .daily,
            times: [DateComponents(hour: 8), DateComponents(hour: 20)],
            startDate: try isoDate("2026-06-01T06:00:00Z")
        )
        plan = makePlan(makeMedication(), [schedule])
    }

    /// A request scheduled by an earlier refresh or an older version: no dose reference.
    private func previous(_ identifier: String, hour: Int = 9) -> PendingNotification {
        PendingNotification(
            identifier: identifier,
            kind: .dose,
            medication: makeMedication(),
            occurrence: nil,
            trigger: .calendar(DateComponents(hour: hour, minute: 0), repeats: true)
        )
    }

    @Test("When the plans can't be read, no reminder is touched")
    func readFailureLeavesRemindersUntouched() async throws {
        let center = FakeNotificationCenter(pending: [previous("dose-\(a)-9-0-0"), previous("snooze-\(a)")])
        let service = NotificationService(center: center, planSource: { throw PlanReadError.storeUnavailable })

        await service.refreshAllReminders(from: now, calendar: calendar)

        #expect(await center.pendingIdentifiers() == ["dose-\(a)-9-0-0", "snooze-\(a)"])
        #expect(await center.events.isEmpty)
    }

    @Test("A refresh replaces stale reminders, keeps the pending snooze and drops a deleted medication's")
    func refreshReplacesStaleRemindersAndKeepsTheSnooze() async throws {
        let deleted = "0BADF00D-0000-0000-0000-0000000000B2"
        let center = FakeNotificationCenter(pending: [
            previous("dose-\(a)-9-0-0"),
            previous("snooze-\(a)"),
            previous("snooze-\(deleted)")
        ])
        let plan = plan
        let service = NotificationService(center: center, planSource: { [plan] })

        await service.refreshAllReminders(from: now, calendar: calendar)

        #expect(await center.pendingIdentifiers() == [
            "dose-\(a)-20-0-0",
            "dose-\(a)-8-0-0",
            "lowstock-\(a)",
            "snooze-\(a)"
        ])
    }

    @Test("A reminder iOS rejects keeps its previous version, and the rest are still scheduled")
    func rejectedReminderKeepsItsPreviousVersion() async throws {
        let older = previous("dose-\(a)-8-0-0", hour: 8)
        let center = FakeNotificationCenter(pending: [older], rejected: ["dose-\(a)-8-0-0"])
        let plan = plan
        let service = NotificationService(center: center, planSource: { [plan] })

        await service.refreshAllReminders(from: now, calendar: calendar)

        #expect(await center.pendingIdentifiers() == ["dose-\(a)-20-0-0", "dose-\(a)-8-0-0", "lowstock-\(a)"])
        #expect(await center.pending["dose-\(a)-8-0-0"] == older)
    }

    @Test("Two overlapping refreshes run one after the other, never interleaved")
    func overlappingRefreshesRunOneAfterTheOther() async throws {
        let center = FakeNotificationCenter(yieldsOnAdd: true)
        let plan = plan
        let service = NotificationService(center: center, planSource: { [plan] })

        async let first: Void = service.refreshAllReminders(from: now, calendar: calendar)
        async let second: Void = service.refreshAllReminders(from: now, calendar: calendar)
        _ = await (first, second)

        // Nearest first: 08:00 and 20:00 today, then the low-stock alert on 17 June.
        let oneRefresh = ["add dose-\(a)-8-0-0", "add dose-\(a)-20-0-0", "add lowstock-\(a)"]
        #expect(await center.events == oneRefresh + oneRefresh)
    }

    @Test("A pending snooze takes its slot out of the 64-request budget")
    func pendingSnoozeLowersTheCap() async throws {
        // 72 doses a day, every 20 minutes: more candidates than iOS keeps.
        let times = (0..<72).map { DateComponents(hour: $0 / 3, minute: ($0 % 3) * 20) }
        let crowded = makePlan(makeMedication(), [makeSchedule(.daily, times: times, startDate: try isoDate("2026-06-01T06:00:00Z"))])
        let center = FakeNotificationCenter(pending: [previous("snooze-\(a)")])
        let service = NotificationService(center: center, planSource: { [crowded] })

        await service.refreshAllReminders(from: now, calendar: calendar)

        let pending = await center.pendingIdentifiers()
        #expect(pending.count == 64)
        #expect(pending.contains("snooze-\(a)"))
    }

    @Test("Posponer schedules a 10-minute snooze that carries the postponed dose")
    func snoozeCarriesThePostponedDose() async throws {
        let center = FakeNotificationCenter()
        let service = NotificationService(center: center, planSource: { [] })
        let medication = makeMedication()
        let dose = try isoDate("2026-06-09T06:00:00Z")

        await service.scheduleSnooze(for: medication, occurrence: dose)

        #expect(await center.pending["snooze-\(a)"] == PendingNotification(
            identifier: "snooze-\(a)",
            kind: .dose,
            medication: medication,
            occurrence: .instant(dose),
            trigger: .after(600)
        ))
    }
}
