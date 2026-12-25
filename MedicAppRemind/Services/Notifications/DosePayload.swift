//
//  DosePayload.swift
//  MedicAppRemind
//
//  F3.S3 — The single source of truth for the `userInfo` a dose notification
//  carries. NotificationService writes it when scheduling; the delegate reads it
//  back to deep-link or act. Keeping the key and its parsing in one type means
//  producer and consumer can never drift.
//
//  F11.S5 — It also says which dose the notification is for, so "Tomada" lands on the
//  same occurrence Hoy shows even when the notification arrives late or was postponed.
//

import Foundation

/// Which dose a notification is for, beyond its medication.
enum DoseOccurrenceReference: Equatable, Sendable {
    /// A repeating reminder: the dose's time of day. The day comes from the delivery.
    case timeOfDay(hour: Int, minute: Int)
    /// A one-shot reminder, such as a snooze: the exact instant of the original dose.
    case instant(Date)
}

/// The data a dose notification carries in `userInfo`: the medication it is for and,
/// since F11.S5, the dose.
///
/// `init?(userInfo:)` returns `nil` for a missing or malformed medication id rather than
/// trapping, so a stray notification degrades to "ignore" instead of crashing. A missing
/// or malformed dose reference only leaves `occurrence` empty: notifications scheduled by
/// an older version carry none.
struct DosePayload: Equatable, Sendable {
    /// The `userInfo` key under which the medication id is stored.
    static let medicationIDKey = "medicationID"
    /// The key of a repeating reminder's time of day, stored as `"hour:minute"`.
    static let doseTimeKey = "doseTime"
    /// The key of a one-shot reminder's dose instant, stored as seconds since the
    /// reference date: a decimal `Double` string, which round-trips exactly.
    static let scheduledAtKey = "scheduledAt"

    /// How far a notification may arrive *before* its dose's computed instant and still
    /// belong to that day. iOS never delivers early, but on a spring-forward day Hoy moves
    /// a dose inside the gap an hour later (02:30 → 03:30) while the trigger may fire at
    /// 03:00. One hour covers that gap and nothing else.
    static let earlyDeliveryTolerance: TimeInterval = 3600

    var medicationID: UUID
    var occurrence: DoseOccurrenceReference?

    init(medicationID: UUID, occurrence: DoseOccurrenceReference? = nil) {
        self.medicationID = medicationID
        self.occurrence = occurrence
    }

    /// Parses the payload from a delivered notification's `userInfo`, or `nil`
    /// when the medication id is absent or not a valid UUID string.
    init?(userInfo: [AnyHashable: Any]) {
        guard let raw = userInfo[Self.medicationIDKey] as? String,
              let id = UUID(uuidString: raw) else {
            return nil
        }
        medicationID = id
        occurrence = Self.occurrence(from: userInfo)
    }

    /// The `userInfo` dictionary to attach to a notification's content.
    var userInfo: [String: String] {
        var info = [Self.medicationIDKey: medicationID.uuidString]
        switch occurrence {
        case .timeOfDay(let hour, let minute):
            info[Self.doseTimeKey] = "\(hour):\(minute)"
        case .instant(let date):
            info[Self.scheduledAtKey] = String(date.timeIntervalSinceReferenceDate)
        case nil:
            break
        }
        return info
    }

    /// The scheduled instant of the dose this notification is for — the instant Hoy
    /// computes for it, so both map to the same `doseOccurrenceID`.
    ///
    /// - `.instant`: that instant, as carried (a snooze keeps its original dose).
    /// - `.timeOfDay`: the latest instant of that time at or before the delivery, on the
    ///   delivery's day or the one before (a 23:30 dose delivered after midnight), with
    ///   `earlyDeliveryTolerance` of slack. A late delivery resolves to the same dose.
    /// - none (scheduled by an older version): the delivery minute, which matches the
    ///   dose's instant when it arrived on time.
    func scheduledOccurrence(deliveredAt delivered: Date, calendar: Calendar) -> Date {
        switch occurrence {
        case .instant(let date):
            return date
        case .timeOfDay(let hour, let minute):
            let time = DateComponents(hour: hour, minute: minute)
            if let sameDay = calendar.doseInstant(on: delivered, at: time),
               sameDay <= delivered.addingTimeInterval(Self.earlyDeliveryTolerance) {
                return sameDay
            }
            if let dayBefore = calendar.date(byAdding: .day, value: -1, to: delivered),
               let previous = calendar.doseInstant(on: dayBefore, at: time) {
                return previous
            }
            return Self.deliveryMinute(delivered, calendar: calendar)
        case nil:
            return Self.deliveryMinute(delivered, calendar: calendar)
        }
    }

    /// The start of the delivery's minute.
    private static func deliveryMinute(_ delivered: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .minute, for: delivered)?.start ?? delivered
    }

    /// The dose reference stored in `userInfo`, or `nil` when absent or malformed. An
    /// exact instant wins over a time of day if both were somehow present.
    private static func occurrence(from userInfo: [AnyHashable: Any]) -> DoseOccurrenceReference? {
        if let raw = userInfo[scheduledAtKey] as? String,
           let seconds = Double(raw), seconds.isFinite {
            return .instant(Date(timeIntervalSinceReferenceDate: seconds))
        }
        guard let raw = userInfo[doseTimeKey] as? String else { return nil }
        let parts = raw.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]), (0...23).contains(hour),
              let minute = Int(parts[1]), (0...59).contains(minute) else {
            return nil
        }
        return .timeOfDay(hour: hour, minute: minute)
    }
}
