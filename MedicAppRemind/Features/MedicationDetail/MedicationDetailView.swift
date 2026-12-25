//
//  MedicationDetailView.swift
//  MedicAppRemind
//
//  F6.S2 — Real medication detail screen. Replaces the F3.S3/F4.S2 placeholder.
//  Layout follows Screen 02 of docs/design-mockups. WCAG 2.2 AA audited:
//  • Button "Registrar toma" carries text + systemImage label.
//  • accessibilityHint on the primary action.
//  • VoiceOver announcement via AccessibilityNotification.Announcement after recording.
//  • accessibilityAction(named:) on header for rotor (Editar — wired in F6.S3).
//  • safeAreaInset background adapts automatically to accessibilityReduceTransparency.
//  • AnyLayout adapts header to stacked layout at AX5 Dynamic Type sizes.
//

import SwiftUI
import SwiftData

struct MedicationDetailView: View {
    @Query private var medications: [MedicationModel]

    @Environment(\.medicationStore) private var store
    @Environment(\.calendarSync) private var calendarSync
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize 
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRecording = false
    @State private var errorMessage: String?
    /// Why the last "Registrar toma" wrote nothing (D1): that dose was already logged,
    /// or there is none today. `nil` after a dose is recorded.
    @State private var doseStatusMessage: String?
    @State private var showingEditor = false
    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    /// Set when the medication was deleted but its calendar events could not be removed;
    /// the alert says so, and closing it leaves the (now gone) detail.
    @State private var showingCalendarNotCleaned = false

    let medicationID: UUID

    init(medicationID: UUID) {
        self.medicationID = medicationID
        _medications = Query(filter: #Predicate { $0.id == medicationID })
    }

    var body: some View {
        Group {
            if let model = medications.first {
                detailContent(for: model)
            } else {
                ContentUnavailableView(
                    "Medicamento no encontrado",
                    systemImage: "pills",
                    description: Text("Puede que se haya eliminado.")
                )
            }
        }
        .alert(
            "Error",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("Medicamento eliminado", isPresented: $showingCalendarNotCleaned) {
            Button("OK") { dismiss() }
        } message: {
            Text("No se han podido quitar sus eventos del calendario. Puedes borrarlos desde la app Calendario.")
        }
    }

    // MARK: - Detail layout

    @ViewBuilder
    private func detailContent(for model: MedicationModel) -> some View {
        let medication = model.toDomain()
        let schedules = (model.schedules ?? []).compactMap { try? $0.toDomain() }
        let stockStatus = medication.stockStatus(for: schedules)
        let recentLogs: [IntakeLog] = (model.intakeLogs ?? [])
            .sorted { $0.scheduledAt > $1.scheduledAt }
            .prefix(10)
            .compactMap { try? $0.toDomain() }

        List {
            headerSection(medication: medication)

            Section {
                MedicationStatCards(
                    medication: medication,
                    schedules: schedules,
                    stockStatus: stockStatus
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            // At accessibility sizes the button is too tall to float over the content,
            // so it becomes a row right after the stock cards.
            if dynamicTypeSize.isAccessibilitySize {
                Section {
                    registerDoseControls(for: medication)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }

            ForEach(schedules.indices, id: \.self) { i in
                let schedule = schedules[i]
                let times = schedule.displayDoseTimes()
                if !times.isEmpty {
                    Section {
                        ForEach(times.indices, id: \.self) { j in
                            MedicationScheduleRow(
                                time: times[j],
                                pillsPerDose: medication.pillsPerDose
                            )
                        }
                    } header: {
                        scheduleSectionHeader(for: schedule.frequency)
                    }
                }
            }

            if !recentLogs.isEmpty {
                Section("Historial de tomas") {
                    ForEach(recentLogs) { log in
                        IntakeLogRow(log: log)
                    }
                }
            }

            MedicationCalendarSection(medication: model)

            deleteSection(for: medication)
        }
        .listStyle(.insetGrouped)
        .navigationTitle(medication.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Editar") { showingEditor = true }
            }
        }
        .sheet(isPresented: $showingEditor) {
            MedicationEditorView(medication: medication, schedule: schedules.first)
        }
        // safeAreaBar (not safeAreaInset): besides making room, it extends the scroll edge
        // effect, so content passing under the floating button blurs instead of mixing with it.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                registerDoseControls(for: medication)
            }
        }
    }

    // MARK: - Delete

    /// Last section of the list, away from "Registrar toma" so it is never tapped by
    /// mistake; the confirmation names the medication. The mockup has no delete action.
    private func deleteSection(for medication: Medication) -> some View {
        Section {
            Button(role: .destructive) {
                showingDeleteConfirmation = true
            } label: {
                // The destructive role reddens the title only; in a list the icon keeps the
                // accent (`.tint` does not reach it), so the icon gets its own colour.
                Label {
                    Text("Eliminar medicamento")
                } icon: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                }
            }
            .disabled(isDeleting || store == nil)
            .accessibilityHint("Pide confirmación antes de eliminar \(medication.name)")
            // On the button, not the list: on iPad the dialog is a popover anchored to
            // the view that owns it.
            .confirmationDialog(
                "¿Eliminar \(medication.name)?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Eliminar medicamento", role: .destructive) {
                    Task { await delete(medication) }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borrarán también su pauta y su historial de tomas, y dejarán de sonar sus avisos. No se puede deshacer.")
            }
        }
    }

    /// Deletes the medication, its calendar events and its reminders, then leaves the
    /// detail. A calendar failure doesn't block the deletion; it is reported first.
    private func delete(_ medication: Medication) async {
        guard let store else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            let outcome = try await deleteMedication(
                id: medication.id,
                using: store,
                removingCalendarEvents: {
                    guard let calendarSync else { return }
                    try await calendarSync.apply(.disable, to: medication.id)
                }
            )
            await NotificationService.shared.refreshAllReminders()
            AccessibilityNotification.Announcement(
                String(localized: "\(medication.name) eliminado.")
            ).post()
            switch outcome {
            case .deleted: dismiss()
            case .deletedCalendarNotCleaned: showingCalendarNotCleaned = true
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: - Schedule section header

    /// Section title that mirrors the pauta kind: daily, the selected weekdays, or the
    /// dosing interval. Weekly pautas name their days here so the rows can list each time
    /// of day just once.
    private func scheduleSectionHeader(for frequency: DoseFrequency) -> Text {
        switch frequency {
        case .daily:
            return Text("Pauta diaria", comment: "Detail schedule section title — every day")
        case .weekdays(let days):
            let names = Self.weekdayNames(for: days)
            return Text(
                "Días: \(names)",
                comment: "Detail schedule section title — weekly. Placeholder is a list of weekday names"
            )
        case .everyNHours(let hours):
            return Text(
                "Cada \(hours) horas",
                comment: "Detail schedule section title — every N hours"
            )
        }
    }

    /// Selected weekdays as a short, comma-separated list in the user's locale order
    /// (honours `Calendar.firstWeekday`), reusing the system's localized day names.
    private static func weekdayNames(for days: [Weekday]) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols
        let first = Calendar.current.firstWeekday
        let selected = Set(days)
        let ordered = (0..<7).compactMap { offset in
            Weekday(rawValue: (first - 1 + offset) % 7 + 1)
        }
        let names = ordered
            .filter { selected.contains($0) }
            .compactMap { day -> String? in
                let index = day.rawValue - 1
                return symbols.indices.contains(index) ? symbols[index] : nil
            }
        return names.formatted(.list(type: .and))
    }

    // MARK: - Header section

    @ViewBuilder
    private func headerSection(medication: Medication) -> some View {
        Section {
            let layout: AnyLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 14))

            layout {
                MedicationFormIcon(form: medication.form)
                VStack(alignment: .leading, spacing: 3) {
                    Text(medication.name)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                    if !medication.doseLabel.isEmpty {
                        Text(medication.doseLabel)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(named: "Editar") { showingEditor = true }
        }
    }

    // MARK: - Primary action button

    /// The button plus the note explaining why a tap wrote nothing. Shown as a floating
    /// bar at regular sizes and as a list row at accessibility sizes.
    @ViewBuilder
    private func registerDoseControls(for medication: Medication) -> some View {
        VStack(spacing: 0) {
            if let doseStatusMessage {
                Text(doseStatusMessage)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
                    .padding(.horizontal)
                    .padding(.top, 8)
            }
            Button("Registrar toma", systemImage: "checkmark.circle") {
                Task { await recordDose(for: medication) }
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .padding()
            .disabled(isRecording || store == nil)
            .accessibilityHint("Resta una pastilla del stock y registra la toma")
        }
    }

    // MARK: - Dose recording

    /// Logs today's dose nearest to now (D1), the same dose Hoy shows, so it is never
    /// discounted twice. When nothing is written, a note above the button and a
    /// VoiceOver announcement say why.
    private func recordDose(for medication: Medication) async {
        guard let store else { return }
        isRecording = true
        defer { isRecording = false }
        do {
            let logged = try await logNearestDose(medicationID: medication.id, using: store, at: .now)
            let announcement: String
            switch logged.outcome {
            case .recorded:
                doseStatusMessage = nil
                announcement = medication.doseRegisteredAnnouncement(remainingAfter: logged.remainingPills)
                // Stock moved, so the low-stock alert is reprogrammed.
                await NotificationService.shared.refreshAllReminders()
            case .alreadyRecorded(let scheduledAt):
                let time = scheduledAt.formatted(date: .omitted, time: .shortened)
                announcement = String(localized: "La toma de \(time) ya estaba registrada.")
                doseStatusMessage = announcement
            case .noDoseToday:
                announcement = String(localized: "Hoy no hay tomas previstas.")
                doseStatusMessage = announcement
            }
            AccessibilityNotification.Announcement(announcement).post()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

// MARK: - Preview

#Preview {
    let controller = try? PersistenceController(inMemory: true)
    if let controller {
        let medicationID: UUID = {
            let context = ModelContext(controller.container)
            let med = MedicationModel()
            med.id = UUID(uuidString: "DEADBEEF-0000-0000-0000-000000000001") ?? UUID()
            med.name = "Metformina"
            med.doseLabel = "850 mg"
            med.formRaw = MedicationForm.pill.rawValue
            med.currentStock = 8
            med.lowStockThresholdDays = 7
            context.insert(med)
            let schedule = DoseScheduleModel()
            schedule.timesData = try? JSONEncoder().encode([DateComponents(hour: 8), DateComponents(hour: 21)])
            schedule.frequencyData = try? JSONEncoder().encode(DoseFrequency.daily)
            schedule.startDate = .now
            schedule.medication = med
            context.insert(schedule)
            try? context.save()
            return med.id
        }()

        NavigationStack {
            MedicationDetailView(medicationID: medicationID)
        }
        .modelContainer(controller.container)
        .environment(\.calendarSync, nil)
    }
}
