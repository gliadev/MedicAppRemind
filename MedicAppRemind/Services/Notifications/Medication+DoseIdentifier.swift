//
//  Medication+DoseIdentifier.swift
//  MedicAppRemind
//
//  F3.S1 — Deterministic notification identifiers for a medication's dose reminders.
//  Determinism lets re-scheduling replace requests instead of duplicating them; a
//  prefix per kind keeps dose, low-stock, expiry and snooze requests in separate
//  namespaces. (F11.S9: per-medication cancellation by prefix was removed —
//  `refreshAllReminders` clears and rebuilds every request.)
//

import Foundation

extension Medication {
    /// The identifier prefix shared by every dose reminder of the medication with this id.
    static func doseIdentifierPrefix(for id: UUID) -> String {
        "dose-\(id.uuidString)-"
    }

    /// The identifier prefix shared by all of this medication's dose reminders.
    var doseIdentifierPrefix: String {
        Self.doseIdentifierPrefix(for: id)
    }

    /// A stable identifier for the reminder at the given trigger component.
    ///
    /// Built from the prefix plus the component's hour/minute/weekday, so two distinct
    /// trigger components of the same medication never collide and re-scheduling the same
    /// component reuses the same request.
    func doseIdentifier(for component: DateComponents) -> String {
        "\(doseIdentifierPrefix)\(component.hour ?? 0)-\(component.minute ?? 0)-\(component.weekday ?? 0)"
    }

    /// A stable identifier for a dated, one-shot dose reminder (F11.S5, D2): the prefix
    /// plus the instant's whole seconds since the reference date, unique per dose.
    func doseIdentifier(at instant: Date) -> String {
        "\(doseIdentifierPrefix)at-\(Int(instant.timeIntervalSinceReferenceDate))"
    }

    /// The identifier of the medication's single low-stock alert.
    ///
    /// One per medication (not per dose), so refreshing replaces it instead of stacking
    /// duplicates. A distinct namespace from the dose prefix keeps the two from colliding.
    static func lowStockIdentifier(for id: UUID) -> String {
        "lowstock-\(id.uuidString)"
    }

    /// The identifier of this medication's low-stock alert.
    var lowStockIdentifier: String {
        Self.lowStockIdentifier(for: id)
    }

    /// The identifier prefix shared by this medication's expiry alerts, in its own
    /// namespace so it never collides with dose or low-stock reminders.
    static func expiryIdentifierPrefix(for id: UUID) -> String {
        "expiry-\(id.uuidString)-"
    }

    /// The identifier prefix shared by this medication's expiry alerts.
    var expiryIdentifierPrefix: String {
        Self.expiryIdentifierPrefix(for: id)
    }

    /// The stable identifier for one of this medication's expiry alerts, distinct per
    /// `kind` so the heads-up and on-expiry alerts never collide and re-scheduling reuses
    /// the same request.
    func expiryIdentifier(for kind: ExpiryAlertKind) -> String {
        "\(expiryIdentifierPrefix)\(kind.rawValue)"
    }

    /// The identifier of this medication's pending "snooze" reminder.
    ///
    /// One per medication, in its own namespace, so postponing again replaces the
    /// previous snooze instead of stacking duplicates and never collides with a
    /// dose or low-stock reminder.
    var snoozeIdentifier: String {
        "snooze-\(id.uuidString)"
    }
}
