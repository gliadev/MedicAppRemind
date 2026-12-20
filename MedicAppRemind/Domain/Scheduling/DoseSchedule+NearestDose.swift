//
//  DoseSchedule+NearestDose.swift
//  MedicAppRemind
//
//  F11.S5 (decision D1) — Siri and the Detail log "a dose" without naming which one.
//  They assign it to today's scheduled dose nearest to the current time, with the same
//  instant Hoy shows, so a dose logged by voice and the same dose logged from Hoy or the
//  notification are one occurrence and are discounted once.
//

import Foundation

extension Collection where Element == DoseSchedule {
    /// Today's scheduled dose nearest to `instant`, across every schedule, or `nil` when
    /// none of them fires on `instant`'s day.
    ///
    /// "Today" is `instant`'s calendar day, and a dose counts only where `fireTimes(on:)`
    /// lists it, so start/end dates and weekdays apply exactly as in Hoy. When two doses
    /// are equally near, the earlier wins: a dose already due is the likelier one taken.
    func nearestDoseInstant(to instant: Date, calendar: Calendar = .current) -> Date? {
        flatMap { $0.fireTimes(on: instant, calendar: calendar) }
            .min { lhs, rhs in
                let lhsDistance = abs(lhs.timeIntervalSince(instant))
                let rhsDistance = abs(rhs.timeIntervalSince(instant))
                return lhsDistance == rhsDistance ? lhs < rhs : lhsDistance < rhsDistance
            }
    }
}
