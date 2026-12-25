//
//  MedicationEditorView.swift
//  MedicAppRemind
//
//  F6.S3 — WCAG 2.2 AA-audited medication editor. Layout follows Screen 03 of
//  docs/design-mockups. Accessibility guarantees:
//  • Every field carries a visible label and an explicit .accessibilityLabel.
//  • Validation errors surface as visible Text AND move VoiceOver focus to the
//    first invalid field via @AccessibilityFocusState.
//  • Numeric fields use .keyboardType(.decimalPad) and .submitLabel.
//

import SwiftUI
import OSLog

struct MedicationEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.medicationStore) private var store
    @Environment(\.calendarSync) private var calendarSync

    // MARK: - Form state

    @State private var name: String
    @State private var doseLabel: String
    @State private var pillsPerDoseText: String
    @State private var currentStockText: String
    @State private var times: [DateComponents]
    @State private var notificationsEnabled = true
    @State private var showingTimePicker = false
    @State private var showingScanner = false
    @State private var showingDescribe = false
    @State private var pickerTime: Date

    // Describe-sourced fields (F10.S3): the drafted form has no visible control
    // (decision 7 — editor default unless drafted), and the notes only carry the
    // dictated text when the parse failed. Both apply on save, never before.
    @State private var draftedForm: MedicationForm?
    @State private var draftedNotes: String?
    @Environment(\.draftParser) private var draftParser

    // Pauta (AX-04): editing mode + the values each mode needs.
    @State private var kind: ScheduleKind
    @State private var selectedWeekdays: Set<Weekday>
    @State private var intervalHours: Int
    @State private var startTime: Date

    // Scan-sourced fields (FX.S5): only shown/editable once a scan has set a national
    // code — manual entry never surfaces these.
    @State private var expiryDate: Date?
    @State private var nationalCode: String?
    /// The serial of the box that prefilled this editor, recorded on save so rescanning
    /// that same box later doesn't add its stock again (F11.S10, bug 2).
    @State private var scannedSerial: String?
    @State private var scanNotice: ScanNotice?

    // MARK: - Validation + save

    @State private var validationErrors: Set<ValidationError> = []
    @State private var isSaving = false
    /// Why the calendar couldn't follow a save that did go through (F11.S10, D4).
    @State private var calendarFailureReason: String?

    // MARK: - Accessibility focus

    @AccessibilityFocusState private var focusedField: EditorField?
    /// Keyboard focus for the numeric fields, so the toolbar "Listo" button can dismiss the
    /// decimal pad (which has no return key) — F11.S4.
    @FocusState private var keyboardFocus: EditorField?

    private static let logger = Logger(subsystem: "dev.gliadev.MedicAppRemind", category: "Editor")

    // MARK: - Source data

    private let existingMedication: Medication?
    private let existingSchedule: DoseSchedule?
    private var isNew: Bool { existingMedication == nil }

    // MARK: - Init

    init(medication: Medication? = nil, schedule: DoseSchedule? = nil) {
        existingMedication = medication
        existingSchedule = schedule

        _name = State(initialValue: medication?.name ?? "")
        _doseLabel = State(initialValue: medication?.doseLabel ?? "")
        _pillsPerDoseText = State(initialValue: medication.map {
            $0.pillsPerDose.formatted(.number.precision(.fractionLength(0...2)))
        } ?? "1")
        _currentStockText = State(initialValue: medication.map {
            $0.currentStock.formatted(.number.precision(.fractionLength(0...2)))
        } ?? "0")
        _times = State(initialValue: schedule?.times ?? [])
        _expiryDate = State(initialValue: medication?.expiryDate)
        _nationalCode = State(initialValue: medication?.nationalCode)
        _pickerTime = State(initialValue: {
            Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now) ?? .now
        }())

        let frequency = schedule?.frequency
        _kind = State(initialValue: frequency.map(ScheduleKind.init) ?? .daily)
        _selectedWeekdays = State(initialValue: frequency?.selectedWeekdays ?? [])
        _intervalHours = State(initialValue: frequency?.intervalHours ?? DoseFrequency.defaultIntervalHours)
        _startTime = State(initialValue: {
            let fallback = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now) ?? .now
            return schedule?.startDate ?? fallback
        }())
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                nameAndDoseSection()
                quantitySection()
                expirySection()
                scheduleSection()
                notificationsSection()
            }
            // Short: "Nuevo medicamento" was truncated on iPhone between Cancelar and Guardar.
            .navigationTitle(isNew ? "Nuevo" : "Editar")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { keyboardFocus = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Guardar") { Task { await save() } }
                        .bold()
                        .disabled(isSaving)
                        .accessibilityHint("Guarda los datos de este medicamento")
                }
            }
            .sheet(isPresented: $showingTimePicker) {
                timePickerSheet()
            }
            .sheet(isPresented: $showingScanner) {
                MedicationScannerScreen(onResult: applyScan)
            }
            .sheet(isPresented: $showingDescribe) {
                DescribeMedicationSheet(onResult: applyDescription)
            }
            .alert(
                Text(scanNotice?.title ?? ""),
                isPresented: Binding(get: { scanNotice != nil }, set: { if !$0 { scanNotice = nil } }),
                presenting: scanNotice
            ) { notice in
                Button("Aceptar") {
                    if notice.closesEditor { dismiss() }
                }
            } message: { notice in
                Text(notice.message)
            }
            .alert(
                "Calendario sin actualizar",
                isPresented: Binding(get: { calendarFailureReason != nil }, set: { if !$0 { calendarFailureReason = nil } }),
                presenting: calendarFailureReason
            ) { _ in
                Button("Aceptar") { dismiss() }
            } message: { reason in
                Text("Se ha guardado, pero el calendario no se ha podido actualizar. \(reason)")
            }
        }
        // On iPad the default form sheet cut the schedule off; on iPhone this changes nothing.
        .presentationSizing(.page)
    }

    /// Applies the confirmation sheet's outcome (FX.S5). `.prefill` only fills the open
    /// editor's fields — nothing is written until the user taps "Guardar" — leaving
    /// anything the scan didn't carry untouched so nothing already typed is lost.
    /// The other outcomes mean the box matched an already-saved medication: after
    /// adding its stock (or finding the box already counted) this editor closes rather
    /// than risk a duplicate record for the same product; if the stock couldn't be
    /// added it stays open so the user can scan again (F11.S10, D2).
    private func applyScan(_ outcome: ScanOutcome) {
        switch outcome {
        case .prefill(let name, let dosis, let expiryDate, let units, let nationalCode, let serial):
            if !name.isEmpty { self.name = name }
            if let dosis, !dosis.isEmpty { self.doseLabel = dosis }
            if let expiryDate { self.expiryDate = expiryDate }
            if let units { self.currentStockText = Double(units).formatted(.number.precision(.fractionLength(0...2))) }
            self.nationalCode = nationalCode
            // The serial belongs to the box scanned last, even when it has none.
            self.scannedSerial = serial
        case .stockAdded(let medicationName, let units):
            let message = if let units {
                String(localized: "Se han sumado \(units) unidades al stock de \(medicationName).")
            } else {
                String(localized: "Se ha sumado esta caja al stock de \(medicationName).")
            }
            scanNotice = ScanNotice(title: String(localized: "Stock actualizado"), message: message, closesEditor: outcome.closesEditor)
        case .boxAlreadyCounted(let medicationName):
            scanNotice = ScanNotice(
                title: String(localized: "Stock sin cambios"),
                message: String(localized: "Esta caja ya estaba sumada al stock de \(medicationName)."),
                closesEditor: outcome.closesEditor
            )
        case .stockNotAdded:
            scanNotice = ScanNotice(
                title: String(localized: "No se ha sumado el stock"),
                message: String(localized: "No se ha podido guardar la caja. Vuelve a escanearla."),
                closesEditor: outcome.closesEditor
            )
        }
    }

    /// Applies the describe sheet's outcome (F10.S3). `.prefill` only fills the
    /// fields the draft carried — anything already typed and every editor default
    /// stays put, and nothing is written until "Guardar". `.failed` preserves the
    /// person's text into the notes applied on save, so nothing dictated is lost.
    private func applyDescription(_ result: DescribeFlowResult) {
        switch result {
        case .prefill(let prefill):
            if let value = prefill.name { name = value }
            if let value = prefill.doseLabel { doseLabel = value }
            if let value = prefill.pillsPerDose {
                pillsPerDoseText = value.formatted(.number.precision(.fractionLength(0...2)))
            }
            if let value = prefill.currentStock {
                currentStockText = value.formatted(.number.precision(.fractionLength(0...2)))
            }
            if let value = prefill.form { draftedForm = value }
            if let schedule = prefill.schedule {
                kind = ScheduleKind(schedule.frequency)
                selectedWeekdays = schedule.frequency.selectedWeekdays
                if let hours = schedule.frequency.intervalHours { intervalHours = hours }
                if case .everyNHours = schedule.frequency {
                    // The drafted anchor ("primera toma") drives the interval rhythm.
                    if let anchor = schedule.times.first {
                        startTime = Calendar.current.date(
                            bySettingHour: anchor.hour ?? 8,
                            minute: anchor.minute ?? 0,
                            second: 0,
                            of: .now
                        ) ?? startTime
                    }
                } else {
                    times = schedule.times
                }
            }
            AccessibilityNotification.Announcement(
                String(localized: "Campos rellenados a partir de tu descripción. Revísalos antes de guardar.")
            ).post()
            focusedField = .name
        case .failed(let notesText):
            let trimmed = notesText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { draftedNotes = trimmed }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private func nameAndDoseSection() -> some View {
        Section("Nombre y dosis") {
            Button("Escanear caja", systemImage: "camera.viewfinder") {
                showingScanner = true
            }
            .accessibilityHint("Usa la cámara para rellenar el nombre y la dosis desde la caja")

            // Hidden — never disabled — without Apple Intelligence (F10 decision 3).
            if showsDescribeEntry(draftParser) {
                Button("Describir", systemImage: "wand.and.stars") {
                    showingDescribe = true
                }
                .accessibilityHint("Escribe o dicta el medicamento y la pauta para rellenar los campos")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Nombre del medicamento")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Nombre", text: $name)
                    .submitLabel(.next)
                    .accessibilityLabel("Nombre del medicamento")
                    .accessibilityFocused($focusedField, equals: .name)
                if validationErrors.contains(.emptyName) {
                    validationText(for: .emptyName)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Dosis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Ej. 850 mg", text: $doseLabel)
                    .submitLabel(.done)
                    .accessibilityLabel("Etiqueta de dosis")
                    .accessibilityHint("Descripción de la dosis, por ejemplo 850 mg o 20 mcg")
            }
        }
    }

    @ViewBuilder
    private func quantitySection() -> some View {
        Section("Cantidad por toma") {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Pastillas por toma") {
                    TextField("1", text: $pillsPerDoseText)
                        .keyboardType(.decimalPad)
                        .focused($keyboardFocus, equals: .pillsPerDose)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 60)
                        .accessibilityLabel("Pastillas por toma")
                        .accessibilityFocused($focusedField, equals: .pillsPerDose)
                }
                if validationErrors.contains(.nonPositivePillsPerDose) {
                    validationText(for: .nonPositivePillsPerDose)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Stock actual") {
                    TextField("0", text: $currentStockText)
                        .keyboardType(.decimalPad)
                        .focused($keyboardFocus, equals: .stock)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 60)
                        .accessibilityLabel("Stock actual en pastillas")
                        .accessibilityHint("Número de pastillas que tienes en casa ahora mismo")
                        .accessibilityFocused($focusedField, equals: .stock)
                }
                if validationErrors.contains(.negativeStock) {
                    validationText(for: .negativeStock)
                }
            }
        }
    }

    /// Only shown once a scan has attached a national code (FX.S5) — manual entry
    /// never surfaces expiry, so the form stays uncluttered for that path.
    @ViewBuilder
    private func expirySection() -> some View {
        if nationalCode != nil {
            Section("Caducidad") {
                Toggle("Registrar fecha de caducidad", isOn: hasExpiryDateBinding)
                    .accessibilityHint("Activa para indicar cuándo caduca este medicamento")
                if expiryDate != nil {
                    DatePicker("Caduca el", selection: expiryDateBinding, displayedComponents: .date)
                        .accessibilityLabel("Fecha de caducidad")
                }
            }
        }
    }

    private var hasExpiryDateBinding: Binding<Bool> {
        Binding(
            get: { expiryDate != nil },
            set: { expiryDate = $0 ? (expiryDate ?? .now) : nil }
        )
    }

    private var expiryDateBinding: Binding<Date> {
        Binding(get: { expiryDate ?? .now }, set: { expiryDate = $0 })
    }

    @ViewBuilder
    private func scheduleSection() -> some View {
        Section("Horario de tomas") {
            Picker("Tipo de pauta", selection: $kind) {
                Text("Cada día").tag(ScheduleKind.daily)
                Text("Días concretos").tag(ScheduleKind.weekdays)
                Text("Cada X horas").tag(ScheduleKind.everyNHours)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Tipo de pauta")

            if validationErrors.contains(.emptySchedule) {
                validationText(for: .emptySchedule)
                    .accessibilityFocused($focusedField, equals: .schedule)
            } else if validationErrors.contains(.unsupportedInterval) {
                validationText(for: .unsupportedInterval)
                    .accessibilityFocused($focusedField, equals: .schedule)
            }

            switch kind {
            case .daily:
                timesEditor()
            case .weekdays:
                weekdaySelector()
                timesEditor()
            case .everyNHours:
                intervalEditor()
            }
        }
    }

    @ViewBuilder
    private func timesEditor() -> some View {
        ForEach(times.indices, id: \.self) { i in
            timeRow(at: i)
        }

        Button("Añadir hora", systemImage: "plus.circle") {
            showingTimePicker = true
        }
        .accessibilityHint("Añade una hora de toma a la pauta")
    }

    @ViewBuilder
    private func weekdaySelector() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Días de la semana")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(Self.orderedWeekdays, id: \.self) { day in
                    weekdayChip(day)
                }
            }
        }
    }

    @ViewBuilder
    private func weekdayChip(_ day: Weekday) -> some View {
        let isOn = selectedWeekdays.contains(day)
        Button {
            if isOn { selectedWeekdays.remove(day) } else { selectedWeekdays.insert(day) }
        } label: {
            Text(Self.veryShortSymbol(for: day))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary))
                }
                .overlay(alignment: .topTrailing) {
                    if isOn {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.white)
                            .padding(2)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.fullSymbol(for: day))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint("Toca para activar o desactivar este día")
    }

    @ViewBuilder
    private func intervalEditor() -> some View {
        Picker("Cada cuántas horas", selection: $intervalHours) {
            ForEach(DoseFrequency.intervalPresets, id: \.self) { hours in
                Text("Cada \(hours) horas").tag(hours)
            }
        }

        DatePicker("Primera toma", selection: $startTime, displayedComponents: .hourAndMinute)
            .accessibilityLabel("Hora de la primera toma")

        if let preview = intervalFireTimesText {
            LabeledContent("Avisos") { Text(preview) }
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func timeRow(at index: Int) -> some View {
        let comps = times[index]
        let label = formattedTime(hour: comps.hour ?? 0, minute: comps.minute ?? 0)
        HStack {
            Text(label)
                .font(.body.monospacedDigit())
            Spacer()
            Button("Quitar", systemImage: "xmark.circle.fill") {
                times.remove(at: index)
            }
            .foregroundStyle(.secondary)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .accessibilityLabel("Quitar hora \(label)")
        }
    }

    @ViewBuilder
    private func notificationsSection() -> some View {
        Section {
            Toggle(isOn: $notificationsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recordatorios")
                    Text("Avisar a la hora de cada toma")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("Recordatorios activos")
            .accessibilityHint("Activa o desactiva las notificaciones de este medicamento")
        }
    }

    // MARK: - Time picker sheet

    @ViewBuilder
    private func timePickerSheet() -> some View {
        NavigationStack {
            DatePicker(
                "Hora de toma",
                selection: $pickerTime,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .accessibilityLabel("Selecciona la hora de la toma")
            .padding()
            .navigationTitle("Añadir hora")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancelar") { showingTimePicker = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Añadir") {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: pickerTime)
                        if !times.contains(comps) { times.append(comps) }
                        showingTimePicker = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Validation text helper

    @ViewBuilder
    private func validationText(for error: ValidationError) -> some View {
        Text(error.errorDescription ?? "")
            .font(.caption)
            .foregroundStyle(.red)
            .accessibilityLabel("Error: \(error.errorDescription ?? "")")
    }

    // MARK: - Helpers

    private func formattedTime(hour: Int, minute: Int) -> String {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let date = Calendar.current.date(from: comps) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Weekdays in the user's locale order (honours `Calendar.firstWeekday`).
    private static let orderedWeekdays: [Weekday] = {
        let first = Calendar.current.firstWeekday
        return (0..<7).compactMap { offset in
            Weekday(rawValue: (first - 1 + offset) % 7 + 1)
        }
    }()

    private static func veryShortSymbol(for day: Weekday) -> String {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        let index = day.rawValue - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    private static func fullSymbol(for day: Weekday) -> String {
        let symbols = Calendar.current.weekdaySymbols
        let index = day.rawValue - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    /// Preview of the fire times for the current interval pauta (e.g. "8:00 · 16:00 · 0:00"),
    /// reusing the Domain's trigger expansion so the editor never re-derives the rhythm.
    private var intervalFireTimesText: String? {
        let schedule = DoseSchedule(
            times: [],
            frequency: .everyNHours(intervalHours),
            startDate: startTime,
            endDate: nil
        )
        let labels = schedule.doseTriggerComponents().map {
            formattedTime(hour: $0.hour ?? 0, minute: $0.minute ?? 0)
        }
        return labels.isEmpty ? nil : labels.joined(separator: " · ")
    }

    /// The schedule start date. For `.everyNHours` the time of day comes from the
    /// "primera toma" picker (it anchors the interval rhythm); otherwise the existing
    /// start date is kept, or now for a new medication.
    private func resolvedStartDate() -> Date {
        let base = existingSchedule?.startDate ?? .now
        guard kind == .everyNHours else { return base }
        let calendar = Calendar.current
        var merged = calendar.dateComponents([.year, .month, .day], from: base)
        let time = calendar.dateComponents([.hour, .minute], from: startTime)
        merged.hour = time.hour
        merged.minute = time.minute
        return calendar.date(from: merged) ?? base
    }

    // MARK: - Save

    private func save() async {
        guard let store else { return }

        let pillsPerDose = Double(pillsPerDoseText.replacing(",", with: ".")) ?? 0
        let currentStock = Double(currentStockText.replacing(",", with: ".")) ?? 0

        let medication = Medication(
            id: existingMedication?.id ?? UUID(),
            name: name,
            notes: draftedNotes ?? existingMedication?.notes ?? "",
            form: draftedForm ?? existingMedication?.form ?? .pill,
            doseLabel: doseLabel,
            pillsPerDose: pillsPerDose,
            currentStock: currentStock,
            lowStockThresholdDays: existingMedication?.lowStockThresholdDays ?? 7,
            createdAt: existingMedication?.createdAt ?? .now,
            updatedAt: .now,
            expiryDate: expiryDate,
            nationalCode: nationalCode
        )

        let frequency = DoseFrequency(
            kind: kind,
            weekdays: selectedWeekdays,
            intervalHours: intervalHours
        )
        let schedule = DoseSchedule(
            times: times,
            frequency: frequency,
            startDate: resolvedStartDate(),
            endDate: existingSchedule?.endDate
        )

        // The rules live in Domain; the editor only shows every failure at once.
        let errors = medication.validationErrors.union(schedule.validationErrors)
        guard errors.isEmpty else {
            validationErrors = errors
            focusedField = EditorField.firstInvalidField(for: errors)
            return
        }

        isSaving = true
        defer { isSaving = false }
        do {
            try await store.upsert(medication, schedule: schedule, recordingScannedSerial: scannedSerial)
            // Schedule/stock may have changed → reprogram reminders through the shared,
            // serialized service (F11.S5). It reads the plans itself and touches nothing
            // if that read fails.
            await NotificationService.shared.refreshAllReminders()
            // A mirrored medication's events are rebuilt with the new schedule, name and
            // dose (F11.S10, bug 4); one that isn't mirrored is a no-op that writes
            // nothing. If the calendar can't follow, the save still stands, but the user
            // is told: a calendar with old times is a clinical risk (D4).
            if let reason = await syncCalendar(medicationID: medication.id) {
                calendarFailureReason = reason
                return
            }
            dismiss()
        } catch {
            // Store-level error; validation path is covered above.
        }
    }

    /// Rebuilds the medication's calendar events after a save. Returns why it failed,
    /// or `nil` when it worked, wasn't needed or no calendar service is wired.
    private func syncCalendar(medicationID: UUID) async -> String? {
        guard let calendarSync else { return nil }
        do {
            try await calendarSync.apply(.scheduleChanged, to: medicationID)
            return nil
        } catch {
            Self.logger.error("Calendar update after save failed: \(error.localizedDescription, privacy: .public)")
            return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

// MARK: - Scan notice

/// What the editor tells the user after the scanner wrote to an existing medication,
/// and whether accepting it closes the editor (F11.S10, D2).
private struct ScanNotice {
    var title: String
    var message: String
    var closesEditor: Bool
}

// MARK: - Preview

#Preview("Nuevo") {
    MedicationEditorView()
}

#Preview("Editar") {
    let med = Medication(
        id: UUID(),
        name: "Metformina",
        notes: "",
        form: .pill,
        doseLabel: "850 mg",
        pillsPerDose: 1,
        currentStock: 8,
        lowStockThresholdDays: 7,
        createdAt: .now,
        updatedAt: .now
    )
    let schedule = DoseSchedule(
        times: [DateComponents(hour: 8), DateComponents(hour: 21)],
        frequency: .daily,
        startDate: .now,
        endDate: nil
    )
    MedicationEditorView(medication: med, schedule: schedule)
}
