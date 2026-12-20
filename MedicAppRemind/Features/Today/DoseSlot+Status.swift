//
//  DoseSlot+Status.swift
//  MedicAppRemind
//
//  F11.S7 — What a Today row shows for its dose: pending, overdue or taken. Derived
//  from the slot (scheduled instant + log) and an injected `now`, never stored, so it
//  needs no schema change; TodayView refreshes it with a TimelineView.
//

import Foundation

extension DoseSlot {
    /// The state a dose row shows. Computed, never persisted: an explicit "omitted"
    /// state would need a new kind of log and is out of F11's scope.
    enum Status: Equatable {
        /// Not taken, and less than `overdueAfter` past its scheduled time (or still ahead).
        case pending
        /// Not taken `overdueAfter` or more after its scheduled time. It can still be logged.
        case overdue
        /// Logged as taken, whenever that happened.
        case taken
    }

    /// How long after its scheduled time an untaken dose turns overdue.
    static let overdueAfter: Duration = .seconds(60 * 60)

    /// The dose's state at `now`. It measures the real time elapsed since the scheduled
    /// instant, so it holds across midnight and on daylight-saving nights.
    func status(at now: Date) -> Status {
        guard !isTaken else { return .taken }
        let elapsed = Duration.seconds(now.timeIntervalSince(scheduledAt))
        return elapsed >= Self.overdueAfter ? .overdue : .pending
    }

    /// The row's VoiceOver label: "Metformina, 850 mg, Atrasada, prevista a las 8:00".
    func voiceOverLabel(
        for status: Status,
        locale: Locale = .current,
        calendar: Calendar = .current
    ) -> String {
        let time = scheduledAt.formatted(
            Date.FormatStyle(
                date: .omitted,
                time: .shortened,
                locale: locale,
                calendar: calendar,
                timeZone: calendar.timeZone
            )
        )
        var statusText = status.title
        statusText.locale = locale
        var scheduledText: LocalizedStringResource = readsAsOneOClock(locale: locale, calendar: calendar)
            ? "prevista a la \(time)"
            : "prevista a las \(time)"
        scheduledText.locale = locale
        return [medicationName, doseLabel, String(localized: statusText), String(localized: scheduledText)]
            .joined(separator: ", ")
    }

    /// Whether the scheduled time reads as one o'clock in `locale` ("1:30", or "1:30 p. m."
    /// with a 12-hour clock): Spanish then takes the singular article, "a la 1:30".
    private func readsAsOneOClock(locale: Locale, calendar: Calendar) -> Bool {
        let hour = scheduledAt.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .hour(.defaultDigits(amPM: .omitted))
        )
        return Int(hour) == 1
    }
}

extension DoseSlot.Status {
    /// The state's name: the row's badge shows it and VoiceOver reads it.
    var title: LocalizedStringResource {
        switch self {
        case .pending: "Pendiente"
        case .overdue: "Atrasada"
        case .taken: "Tomada"
        }
    }
}
