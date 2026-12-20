//
//  TodayDoseRow.swift
//  MedicAppRemind
//
//  F6.S1 — One dose row in TodayView. Tapping marks the dose as taken
//  (idempotent via occurrence ID). State is communicated by icon + text +
//  colour, never colour alone (WCAG 1.4.1). The whole row is a single Button
//  so VoiceOver reads it as one action with a combined label.
//  F11.S7 — The row shows pending / overdue / taken (`DoseSlot.status(at:)`) for the
//  `now` TodayView's timeline hands down. An overdue dose can still be logged.
//

import SwiftUI

struct TodayDoseRow: View {
    let slot: DoseSlot
    /// The instant the row is drawn for, from TodayView's timeline.
    let now: Date
    let onToggle: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let status = slot.status(at: now)
        Button(action: onToggle) {
            if dynamicTypeSize.isAccessibilitySize {
                // AX layout: stack icon + status on top, name + dose below
                VStack(alignment: .leading) {
                    HStack(spacing: 10) {
                        circleIcon(for: status)
                        statusBadge(for: status)
                        Spacer()
                    }
                    Text(slot.medicationName)
                        .font(.headline)
                    Text(slot.doseLabel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                // Standard layout: icon | name/dose | status badge
                HStack(spacing: 14) {
                    circleIcon(for: status)
                    VStack(alignment: .leading) {
                        Text(slot.medicationName)
                            .font(.headline)
                        Text(slot.doseLabel)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    statusBadge(for: status)
                }
                .padding(.vertical, 4)
            }
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        // Single combined label for VoiceOver: name + dose + status + scheduled time
        .accessibilityLabel(slot.voiceOverLabel(for: status))
        .accessibilityHint(
            status == .taken
                ? String(localized: "Toma ya registrada")
                : String(localized: "Pulsa para registrar la toma")
        )
        .accessibilityAddTraits(status == .taken ? .isSelected : [])
    }

    // MARK: - Sub-views

    /// Circle indicator — decorative, covered by the button's accessibilityLabel.
    /// It stays an empty circle while the dose can still be logged, overdue or not.
    private func circleIcon(for status: DoseSlot.Status) -> some View {
        Image(systemName: status == .taken ? "checkmark.circle.fill" : "circle")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(status == .taken ? Color("stockOk") : Color.secondary)
            .imageScale(.large)
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }

    /// Status badge: icon + text, never colour alone (WCAG 1.4.1).
    /// Hidden from VoiceOver; the button label already conveys the state.
    private func statusBadge(for status: DoseSlot.Status) -> some View {
        HStack(spacing: 4) {
            if let symbol = status.badgeSymbol {
                Image(systemName: symbol)
                    .imageScale(.small)
            }
            Text(status.title)
                .font(.subheadline)
                .bold(status != .pending)
        }
        .foregroundStyle(status.badgeTint)
        .accessibilityHidden(true)
    }
}

private extension DoseSlot.Status {
    /// Pending keeps the mockup's text-only badge; overdue and taken add an icon.
    var badgeSymbol: String? {
        switch self {
        case .pending: nil
        case .overdue: "clock.badge.exclamationmark"
        case .taken: "checkmark"
        }
    }

    /// Stock tokens, all AA on the row background in light and dark (AX-01).
    var badgeTint: Color {
        switch self {
        case .pending: Color("stockLow")
        case .overdue: Color("stockCritical")
        case .taken: Color("stockOk")
        }
    }
}

#Preview {
    // Drawn at 10:00: one dose of each state.
    let cal = Calendar.current
    let now = cal.date(bySettingHour: 10, minute: 0, second: 0, of: .now) ?? .now
    let early = cal.date(bySettingHour: 8, minute: 0, second: 0, of: now) ?? now
    let late = cal.date(bySettingHour: 9, minute: 30, second: 0, of: now) ?? now
    List {
        TodayDoseRow(
            slot: DoseSlot(
                id: UUID(), medicationID: UUID(),
                medicationName: "Atorvastatina", doseLabel: "20 mg",
                pillsPerDose: 1, scheduledAt: early, period: .morning, isTaken: false
            ),
            now: now,
            onToggle: {}
        )
        TodayDoseRow(
            slot: DoseSlot(
                id: UUID(), medicationID: UUID(),
                medicationName: "Omeprazol", doseLabel: "20 mg",
                pillsPerDose: 1, scheduledAt: late, period: .morning, isTaken: false
            ),
            now: now,
            onToggle: {}
        )
        TodayDoseRow(
            slot: DoseSlot(
                id: UUID(), medicationID: UUID(),
                medicationName: "Metformina", doseLabel: "500 mg",
                pillsPerDose: 2, scheduledAt: early, period: .morning, isTaken: true
            ),
            now: now,
            onToggle: {}
        )
    }
}
