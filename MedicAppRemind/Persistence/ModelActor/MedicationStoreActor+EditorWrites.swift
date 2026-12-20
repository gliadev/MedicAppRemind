//
//  MedicationStoreActor+EditorWrites.swift
//  MedicAppRemind
//
//  F6.S3 — Upserts a medication together with its primary schedule in a single
//  save. Used by MedicationEditorView when the user taps "Guardar".
//

import Foundation
import SwiftData

extension MedicationStoreActor {
    /// Upserts a medication and replaces (or creates) its primary schedule atomically.
    ///
    /// Idempotent by medication `id`. A second call with the same id updates the
    /// existing record; it never creates a duplicate. Extra schedules beyond the
    /// first are left untouched so that `addDoseTime` (F5.S2) data is not lost.
    ///
    /// All or nothing (F11.S5): if encoding the schedule or the save fails, nothing of
    /// the medication stays pending for a later save (`saveOrRollback`).
    ///
    /// `serial` is the box that prefilled the editor (F11.S10, bug 2): recorded in the
    /// same write, so rescanning that box later is a duplicate, not more stock. Serials
    /// already recorded are kept.
    func upsert(_ medication: Medication, schedule: DoseSchedule, recordingScannedSerial serial: String? = nil) throws {
        // Capture only the id: a predicate's captured values must be Codable.
        let id = medication.id
        var medDescriptor = FetchDescriptor<MedicationModel>(
            predicate: #Predicate { $0.id == id }
        )
        medDescriptor.fetchLimit = 1
        let existingMedication = try modelContext.fetch(medDescriptor).first
        try saveOrRollback {
            let medModel: MedicationModel
            if let existingMedication {
                medModel = existingMedication
            } else {
                medModel = MedicationModel()
                modelContext.insert(medModel)
            }
            medModel.apply(medication)
            if let serial { medModel.appendScannedSerial(serial) }

            let scheduleModel: DoseScheduleModel
            if let existing = medModel.schedules?.first {
                scheduleModel = existing
            } else {
                scheduleModel = DoseScheduleModel()
                scheduleModel.medication = medModel
                modelContext.insert(scheduleModel)
            }
            try scheduleModel.apply(schedule)
        }
    }
}
