//
//  AccessibilityDescriptionTests.swift
//  MedicAppRemindTests
//
//  F6.S1 — Smoke tests for `Medication.accessibilityDescription(for:)`.
//  Verifies that the VoiceOver phrase always includes name, dose label, and
//  remaining-days info for every stock level. Pure domain: no UI, no store.
//

import Foundation
import Testing
@testable import MedicAppRemind

@Suite("Medication.accessibilityDescription")
struct AccessibilityDescriptionTests {

    // Once-daily schedule at 09:00 — 1 dose/day
    private let daily = makeSchedule()

    // Pin Spanish so the localized phrase is deterministic regardless of the
    // test runner's language.
    private let spanish = Locale(identifier: "es")

    // F11.S9 — Each case compares the whole phrase: a `contains("30")` also passed
    // for 300, and a missing dose label went unnoticed.
    // F11.S6 — The phrase takes ALL the schedules (like the list badge) and agrees in
    // number: "queda 1 día" / "quedan N días".

    @Test("ok — name, dose, remaining days and 'stock correcto'")
    func okStock() {
        // 30 pills ÷ 1 pill/dose × 1 dose/day = 30 days
        let med = makeMedication(currentStock: 30, lowStockThresholdDays: 7)
        #expect(
            med.accessibilityDescription(for: [daily], locale: spanish)
                == "Ibuprofeno, 600 mg, quedan 30 días, stock correcto"
        )
    }

    @Test("low — name, dose, remaining days and 'stock bajo'")
    func lowStock() {
        // 5 pills ÷ 1 pill/dose × 1 dose/day = 5 days ≤ threshold 7 → low
        let med = makeMedication(currentStock: 5, lowStockThresholdDays: 7)
        #expect(
            med.accessibilityDescription(for: [daily], locale: spanish)
                == "Ibuprofeno, 600 mg, quedan 5 días, stock bajo"
        )
    }

    @Test("critical — name, dose and 'sin stock'")
    func criticalStock() {
        // 0 pills → remainingDays = 0, level = .critical
        let med = makeMedication(currentStock: 0, lowStockThresholdDays: 7)
        #expect(med.accessibilityDescription(for: [daily], locale: spanish) == "Ibuprofeno, 600 mg, sin stock")
    }

    @Test("unknown — an empty-times schedule reads 'sin pauta'")
    func unknownStock() {
        // No dose times → dosesPerDay = 0 → remainingDays = nil → .unknown
        let noTimes = makeSchedule(.daily, times: [])
        let med = makeMedication()
        #expect(med.accessibilityDescription(for: [noTimes], locale: spanish) == "Ibuprofeno, 600 mg, sin pauta")
    }

    @Test("one day left reads 'queda 1 día' in both stock levels")
    func singularDay() {
        // 1 pill ÷ 1 pill/dose × 1 dose/day = 1 day. Threshold 7 → low; threshold 0 → ok.
        let low = makeMedication(currentStock: 1, lowStockThresholdDays: 7)
        let ok = makeMedication(currentStock: 1, lowStockThresholdDays: 0)
        #expect(
            low.accessibilityDescription(for: [daily], locale: spanish)
                == "Ibuprofeno, 600 mg, queda 1 día, stock bajo"
        )
        #expect(
            ok.accessibilityDescription(for: [daily], locale: spanish)
                == "Ibuprofeno, 600 mg, queda 1 día, stock correcto"
        )
    }

    @Test("with several schedules the one that runs out first is read, like the badge")
    func soonestScheduleIsRead() {
        // 20 pills: once a day lasts 20 days (ok), three times a day 6.67 → 6 days (low).
        let med = makeMedication(currentStock: 20, lowStockThresholdDays: 7)
        let thrice = makeSchedule(.daily, times: [
            DateComponents(hour: 8), DateComponents(hour: 14), DateComponents(hour: 20),
        ])
        #expect(
            med.accessibilityDescription(for: [daily, thrice], locale: spanish)
                == "Ibuprofeno, 600 mg, quedan 6 días, stock bajo"
        )
    }

    @Test("no schedules at all reads 'sin pauta'")
    func noSchedules() {
        #expect(
            makeMedication().accessibilityDescription(for: [], locale: spanish)
                == "Ibuprofeno, 600 mg, sin pauta"
        )
    }
}
