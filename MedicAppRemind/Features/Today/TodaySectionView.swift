//
//  TodaySectionView.swift
//  MedicAppRemind
//
//  F6.S1 — One time-period section (Mañana / Mediodía / Noche) in TodayView.
//  The section title is marked `.isHeader` for VoiceOver rotor navigation.
//  F11.S7: passes `now` down so each row can show whether its dose is overdue.
//

import SwiftUI

struct TodaySectionView: View {
    let period: DayPeriod
    let slots: [DoseSlot]
    /// The instant the rows are drawn for, from TodayView's timeline.
    let now: Date
    let onToggle: (DoseSlot) -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 6) {
                Text(period.rawValue)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                if let firstTime = slots.first?.scheduledAt {
                    Text(firstTime, format: .dateTime.hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)

            VStack(spacing: 0) {
                ForEach(slots) { slot in
                    TodayDoseRow(slot: slot, now: now, onToggle: { onToggle(slot) })
                        .padding(.horizontal)
                    if slot.id != slots.last?.id {
                        Divider()
                            .padding(.leading, 74)
                    }
                }
            }
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .padding(.horizontal)
        }
    }
}

#Preview {
    // Drawn at 10:00: the 08:00 dose is taken, the 08:30 one overdue, the 09:30 one pending.
    let cal = Calendar.current
    let now = cal.date(bySettingHour: 10, minute: 0, second: 0, of: .now) ?? .now
    let slots = [
        DoseSlot(id: UUID(), medicationID: UUID(), medicationName: "Atorvastatina", doseLabel: "20 mg", pillsPerDose: 1, scheduledAt: cal.date(bySettingHour: 8, minute: 0, second: 0, of: now) ?? now, period: .morning, isTaken: true),
        DoseSlot(id: UUID(), medicationID: UUID(), medicationName: "Metformina", doseLabel: "500 mg", pillsPerDose: 2, scheduledAt: cal.date(bySettingHour: 8, minute: 30, second: 0, of: now) ?? now, period: .morning, isTaken: false),
        DoseSlot(id: UUID(), medicationID: UUID(), medicationName: "Omeprazol", doseLabel: "20 mg", pillsPerDose: 1, scheduledAt: cal.date(bySettingHour: 9, minute: 30, second: 0, of: now) ?? now, period: .morning, isTaken: false),
    ]
    ScrollView {
        TodaySectionView(period: .morning, slots: slots, now: now, onToggle: { _ in })
    }
}
