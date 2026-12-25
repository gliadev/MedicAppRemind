//
//  DoseOccurrenceResolutionTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 1) — A dose notification names its dose (a time of day, or the exact
//  instant of a snooze), and the response resolves it to the instant Hoy computes. The
//  stored `userInfo` format is fixed with literals, and the instants are hand-computed
//  in Europe/Madrid (CEST = UTC+2, CET = UTC+1). The daylight-saving instants were
//  checked against Foundation with a code snippet on 2026-12-20.
//

import Testing
import Foundation
import UserNotifications
@testable import MedicAppRemind

@Suite("DoseOccurrenceResolution")
struct DoseOccurrenceResolutionTests {

    private let medID = UUID(uuidString: "0BADF00D-0000-0000-0000-0000000000AB") ?? UUID()

    // MARK: - userInfo format (a stored format: pending notifications outlive an update)

    @Test("A repeating reminder stores its time of day as hour:minute")
    func timeOfDayIsStoredAsHourColonMinute() {
        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 8, minute: 5))
        #expect(payload.userInfo == [
            DosePayload.medicationIDKey: medID.uuidString,
            DosePayload.doseTimeKey: "8:5"
        ])
        #expect(DosePayload(userInfo: payload.userInfo) == payload)
    }

    @Test("A snooze stores its dose instant as seconds since the reference date")
    func instantIsStoredAsReferenceSeconds() throws {
        // 2026-06-09T06:00:00Z is 802 677 600 s after 2001-01-01T00:00:00Z.
        let dose = try isoDate("2026-06-09T06:00:00Z")
        let payload = DosePayload(medicationID: medID, occurrence: .instant(dose))
        #expect(payload.userInfo == [
            DosePayload.medicationIDKey: medID.uuidString,
            DosePayload.scheduledAtKey: "802677600.0"
        ])
        #expect(DosePayload(userInfo: payload.userInfo) == payload)
    }

    @Test("A malformed dose reference keeps the medication but no occurrence", arguments: [
        [DosePayload.doseTimeKey: "25:00"],
        [DosePayload.doseTimeKey: "8"],
        [DosePayload.doseTimeKey: "8:60"],
        [DosePayload.scheduledAtKey: "mañana"]
    ])
    func malformedReferenceIsDropped(extra: [String: String]) {
        let userInfo = extra.merging([DosePayload.medicationIDKey: medID.uuidString]) { first, _ in first }
        #expect(DosePayload(userInfo: userInfo) == DosePayload(medicationID: medID, occurrence: nil))
    }

    @Test("A planned dose reminder carries its time of day into the notification")
    func plannedDoseReminderCarriesItsTimeOfDay() throws {
        let calendar = try madridCalendar()
        let med = makeMedication(id: medID)
        let schedule = makeSchedule(.daily, times: [DateComponents(hour: 8, minute: 30)], startDate: try isoDate("2026-06-01T06:00:00Z"))
        // The plan also yields a low-stock alert (30 pills); only the dose reminder matters here.
        let reminders = plannedReminders(for: [makePlan(med, [schedule])], from: try isoDate("2026-06-09T05:00:00Z"), calendar: calendar)
            .filter { $0.kind == .dose }
        let reminder = try #require(reminders.first)
        #expect(reminders.count == 1)
        #expect(reminder.occurrence == .timeOfDay(hour: 8, minute: 30))

        let content = NotificationService.notificationContent(for: reminder.kind, medication: med, occurrence: reminder.occurrence)
        #expect(content.userInfo as? [String: String] == [
            DosePayload.medicationIDKey: medID.uuidString,
            DosePayload.doseTimeKey: "8:30"
        ])
    }

    // MARK: - Resolving the dose's instant

    @Test("An on-time delivery a fraction of a second late resolves to the exact dose instant")
    func onTimeDeliveryResolvesToTheDose() throws {
        let calendar = try madridCalendar()
        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 8, minute: 0))
        let delivered = try isoDate("2026-06-09T06:00:00Z").addingTimeInterval(0.4)
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == (try isoDate("2026-06-09T06:00:00Z")))
    }

    @Test("A delivery three hours late still resolves to the same dose")
    func lateDeliveryResolvesToTheSameDose() throws {
        let calendar = try madridCalendar()
        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 8, minute: 0))
        let delivered = try isoDate("2026-06-09T09:07:12Z") // 11:07 CEST
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == (try isoDate("2026-06-09T06:00:00Z")))
    }

    @Test("A 23:30 dose delivered after midnight belongs to the day before")
    func afterMidnightDeliveryBelongsToThePreviousDay() throws {
        let calendar = try madridCalendar()
        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 23, minute: 30))
        let delivered = try isoDate("2026-06-09T22:10:00Z") // 00:10 CEST on 10 June
        // 23:30 CEST on 9 June.
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == (try isoDate("2026-06-09T21:30:00Z")))
    }

    @Test("A snooze resolves to the original dose, whenever it is delivered")
    func snoozeResolvesToTheOriginalDose() throws {
        let calendar = try madridCalendar()
        let dose = try isoDate("2026-06-09T06:00:00Z")
        let payload = DosePayload(medicationID: medID, occurrence: .instant(dose))
        #expect(payload.scheduledOccurrence(deliveredAt: try isoDate("2026-06-09T06:10:00Z"), calendar: calendar) == dose)
    }

    @Test("A notification from an older version resolves to its delivery minute")
    func legacyNotificationResolvesToTheDeliveryMinute() throws {
        let calendar = try madridCalendar()
        let payload = DosePayload(medicationID: medID)
        let delivered = try isoDate("2026-06-09T06:00:00Z").addingTimeInterval(0.4)
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == (try isoDate("2026-06-09T06:00:00Z")))
    }

    // MARK: - Daylight-saving changes: the notification and Hoy agree

    @Test("Spring forward: a 02:30 dose is 03:30 in Hoy, and a 03:00 delivery resolves to it")
    func springForwardMatchesHoy() throws {
        let calendar = try madridCalendar()
        // 29 March 2026: 02:00 CET jumps to 03:00 CEST, so 02:30 does not exist.
        let schedule = makeSchedule(.daily, times: [DateComponents(hour: 2, minute: 30)], startDate: try isoDate("2026-03-01T00:00:00Z"))
        let day = try isoDate("2026-03-29T10:00:00Z")
        let hoy = try #require(schedule.fireTimes(on: day, calendar: calendar).first)
        #expect(hoy == (try isoDate("2026-03-29T01:30:00Z"))) // 03:30 CEST

        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 2, minute: 30))
        let delivered = try isoDate("2026-03-29T01:00:00Z") // 03:00 CEST
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == hoy)
    }

    @Test("Fall back: a 02:30 dose delivered at the second 02:30 resolves to the first, as in Hoy")
    func fallBackMatchesHoy() throws {
        let calendar = try madridCalendar()
        // 25 October 2026: 03:00 CEST goes back to 02:00 CET, so 02:30 happens twice.
        let schedule = makeSchedule(.daily, times: [DateComponents(hour: 2, minute: 30)], startDate: try isoDate("2026-10-01T00:00:00Z"))
        let day = try isoDate("2026-10-25T10:00:00Z")
        let hoy = try #require(schedule.fireTimes(on: day, calendar: calendar).first)
        #expect(hoy == (try isoDate("2026-10-25T00:30:00Z"))) // the first 02:30, CEST

        let payload = DosePayload(medicationID: medID, occurrence: .timeOfDay(hour: 2, minute: 30))
        let delivered = try isoDate("2026-10-25T01:30:00Z") // the second 02:30, CET
        #expect(payload.scheduledOccurrence(deliveredAt: delivered, calendar: calendar) == hoy)
    }
}
