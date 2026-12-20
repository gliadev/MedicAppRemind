//
//  Calendar+DoseInstant.swift
//  MedicAppRemind
//
//  F11.S5 — The single formula that turns "a day + a time of day" into the instant of a
//  dose. Hoy, the notification response and Siri all go through it, so the same dose
//  always lands on the same instant and therefore on the same `doseOccurrenceID`: that
//  shared identity is what stops a dose from being discounted twice.
//

import Foundation

extension Calendar {
    /// The instant of a dose at `time` (its hour and minute) on `day`'s calendar day.
    ///
    /// A missing hour or minute counts as `0`, matching the trigger components the
    /// planner emits. On a spring-forward day a time inside the gap moves forward with
    /// it (in Europe/Madrid, 29 March 2026 at 02:30 becomes 03:30).
    func doseInstant(on day: Date, at time: DateComponents) -> Date? {
        var components = dateComponents([.year, .month, .day], from: day)
        components.hour = time.hour ?? 0
        components.minute = time.minute ?? 0
        return date(from: components)
    }
}
