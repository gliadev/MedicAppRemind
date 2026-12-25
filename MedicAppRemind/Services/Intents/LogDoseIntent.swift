//
//  LogDoseIntent.swift
//  MedicAppRemind
//
//  F5.S2 — "Registrar toma" for Siri and Shortcuts. A thin facade: it resolves the
//  shared store and delegates the clinical work to `logNearestDose`, then formats the
//  spoken confirmation. The write lands in the shared container, so the app's
//  `@Query` reflects it immediately.
//
//  F11.S5 — Siri logs today's dose nearest to now (D1) and says which one. When that
//  dose is already logged, or there is none today, it writes nothing and says so.
//

import AppIntents
import Foundation

struct LogDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar toma"
    static let description = IntentDescription("Registra una toma y descuenta una pastilla del stock.")
    // Writing clinical state (dose log + stock decrement) requires an unlocked device.
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(title: "Medicamento")
    var medication: MedicationEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar toma de \(\.$medication)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let store = MedicationStoreActor.shared else {
            throw IntentError.medicationNotFound
        }
        let logged = try await logNearestDose(medicationID: medication.id, using: store, at: .now)
        let name = logged.medicationName
        let dialog: IntentDialog
        switch logged.outcome {
        case .recorded(let scheduledAt):
            // Stock moved, so the low-stock alert is reprogrammed.
            await NotificationService.shared.refreshAllReminders()
            let time = scheduledAt.formatted(date: .omitted, time: .shortened)
            let pills = pillCountText(logged.remainingPills)
            dialog = "Registrada la toma de \(name) de \(time). Te quedan \(pills)."
        case .alreadyRecorded(let scheduledAt):
            let time = scheduledAt.formatted(date: .omitted, time: .shortened)
            dialog = "La toma de \(name) de \(time) ya estaba registrada. No he descontado nada."
        case .noDoseToday:
            dialog = "Hoy no tienes tomas previstas de \(name). No he registrado nada."
        }
        return .result(dialog: dialog)
    }
}
