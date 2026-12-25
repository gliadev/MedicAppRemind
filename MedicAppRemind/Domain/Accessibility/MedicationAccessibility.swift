//
//  MedicationAccessibility.swift
//  MedicAppRemind
//
//  F6.S1 — Pure VoiceOver description for a medication row. No SwiftUI;
//  fully testable as a domain function. Combines name, dose label, remaining
//  days, and stock level into a single coherent phrase.
//

import Foundation

extension Medication {
    /// A single, coherent VoiceOver phrase for a medication list row.
    ///
    /// Examples:
    /// - "Ibuprofeno, 600 mg, quedan 30 días, stock correcto"
    /// - "Metformina, 850 mg, quedan 4 días, stock bajo"
    /// - "Metformina, 850 mg, queda 1 día, stock bajo"
    /// - "Atorvastatina, 20 mg, sin stock"
    /// - "Vitamina C, 500 mg, sin pauta"
    ///
    /// Takes ALL the medication's schedules and delegates to `stockStatus(for:)`,
    /// so the phrase says exactly what the list badge shows (the schedule that
    /// runs out first) and the clinical thresholds stay a single source of truth.
    /// Number agreement ("queda 1 día" / "quedan N días") is a separate localized
    /// key per case, never an assembled fragment.
    ///
    /// Each branch is a full-sentence localized key (translators control the
    /// whole phrase, never assembled fragments). `locale` drives which
    /// localization is looked up via `LocalizedStringResource.locale`, so tests
    /// can pin a language; production omits it and follows the user's locale.
    func accessibilityDescription(
        for schedules: [DoseSchedule],
        locale: Locale = .current
    ) -> String {
        let stock = stockStatus(for: schedules)
        var resource: LocalizedStringResource
        switch stock.level {
        case .unknown:
            resource = "\(name), \(doseLabel), sin pauta"
        case .critical:
            resource = "\(name), \(doseLabel), sin stock"
        case .ok:
            let days = stock.remainingDays ?? 0
            resource = days == 1
                ? "\(name), \(doseLabel), queda 1 día, stock correcto"
                : "\(name), \(doseLabel), quedan \(days) días, stock correcto"
        case .low:
            let days = stock.remainingDays ?? 0
            resource = days == 1
                ? "\(name), \(doseLabel), queda 1 día, stock bajo"
                : "\(name), \(doseLabel), quedan \(days) días, stock bajo"
        }
        resource.locale = locale
        return String(localized: resource)
    }
}
