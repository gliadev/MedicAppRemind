//
//  NotificationPrivacyTests.swift
//  MedicAppRemindTests
//
//  Security finding #2 — the lock screen never shows PHI. F11.S9: the tests now
//  exercise the real content builder (`notificationContent(for:medication:locale:)`)
//  with a medication that has a name and a dose, instead of a body function that
//  never received the medication.
//

import Testing
import Foundation
import UserNotifications
@testable import MedicAppRemind

@Suite("NotificationPrivacy")
struct NotificationPrivacyTests {

    private let medication = makeMedication(name: "Atorvastatina", doseLabel: "20 mg")

    @Test(
        "Title and body never contain the medication name or dose",
        arguments: [PlannedReminder.Kind.dose, .lowStock, .expiry],
        ["es", "en"]
    )
    func contentCarriesNoPHI(kind: PlannedReminder.Kind, localeID: String) {
        let content = NotificationService.notificationContent(
            for: kind,
            medication: medication,
            locale: Locale(identifier: localeID)
        )
        for text in [content.title, content.body] {
            #expect(text.isEmpty == false)
            #expect(text.localizedStandardContains("Atorvastatina") == false)
            #expect(text.localizedStandardContains("20 mg") == false)
        }
    }

    @Test(
        "Each kind has its exact Spanish title, body and category",
        arguments: [
            (kind: PlannedReminder.Kind.dose, title: "Hora de tu medicación",
             body: "Tienes una toma pendiente.", category: "DOSE_REMINDER"),
            (kind: .lowStock, title: "Stock bajo",
             body: "Recarga tu medicación pronto.", category: ""),
            (kind: .expiry, title: "Medicación por caducar",
             body: "Revisa la caducidad de tu medicación.", category: ""),
        ]
    )
    func exactSpanishContent(
        _ testCase: (kind: PlannedReminder.Kind, title: String, body: String, category: String)
    ) {
        let content = NotificationService.notificationContent(
            for: testCase.kind,
            medication: medication,
            locale: Locale(identifier: "es")
        )
        #expect(content.title == testCase.title)
        #expect(content.body == testCase.body)
        #expect(content.categoryIdentifier == testCase.category)
    }

    @Test("Every kind carries the medication id for the deep-link", arguments: [PlannedReminder.Kind.dose, .lowStock, .expiry])
    func userInfoCarriesMedicationID(kind: PlannedReminder.Kind) throws {
        let content = NotificationService.notificationContent(for: kind, medication: medication)
        let payload = try #require(DosePayload(userInfo: content.userInfo))
        #expect(payload.medicationID == medicationFixtureID)
    }
}
