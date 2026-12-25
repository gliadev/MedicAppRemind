//
//  DoseTimeText.swift
//  MedicAppRemind
//
//  Localized texts for dose times and the day's progress. The time follows the
//  locale's clock, so a 12-hour one keeps its AM/PM marker.
//

import Foundation

/// Time of a dose, e.g. "14:00" (es_ES) or "2:00 PM" (en_US).
func doseTimeText(_ date: Date, locale: Locale = .current, calendar: Calendar = .current) -> String {
    date.formatted(
        Date.FormatStyle(
            date: .omitted,
            time: .shortened,
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone
        )
    )
}

/// Date of an intake log relative to `now`: "Hoy · 14:00", "Ayer · 14:00" or the date and time.
func intakeDateText(
    _ date: Date,
    now: Date = .now,
    locale: Locale = .current,
    calendar: Calendar = .current
) -> String {
    let time = doseTimeText(date, locale: locale, calendar: calendar)
    var resource: LocalizedStringResource
    if calendar.isDate(date, inSameDayAs: now) {
        resource = "Hoy · \(time)"
    } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
              calendar.isDate(date, inSameDayAs: yesterday) {
        resource = "Ayer · \(time)"
    } else {
        let day = date.formatted(
            Date.FormatStyle(
                date: .abbreviated,
                time: .omitted,
                locale: locale,
                calendar: calendar,
                timeZone: calendar.timeZone
            )
        )
        return "\(day) · \(time)"
    }
    resource.locale = locale
    return String(localized: resource)
}

/// What is left to take today.
func remainingDosesText(_ remaining: Int, locale: Locale = .current) -> String {
    var resource: LocalizedStringResource = switch remaining {
    case 0: "¡Todo tomado por hoy!"
    case 1: "Queda 1 toma pendiente"
    default: "Quedan \(remaining) tomas pendientes"
    }
    resource.locale = locale
    return String(localized: resource)
}
