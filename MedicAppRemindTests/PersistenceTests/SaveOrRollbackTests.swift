//
//  SaveOrRollbackTests.swift
//  MedicAppRemindTests
//
//  F11.S5 (backlog, rollback) — A write that fails halfway must leave nothing pending in
//  the actor's context; otherwise the next, unrelated save would persist it. A failed
//  `save()` does not discard pending changes; `ModelContext.rollback()` does. Checked
//  from a second context (the main one), which only sees what was really saved.
//

import Testing
import Foundation
import SwiftData
@testable import MedicAppRemind

/// The failure the test hook throws halfway through a write.
private enum ForcedFailure: Error, Equatable {
    case midWrite
}

private extension MedicationStoreActor {
    /// Test hook: inserts the medication inside `saveOrRollback`, then fails before the
    /// save, as `upsert(_:schedule:)` would if encoding its schedule threw.
    func insertThenFail(_ medication: Medication) throws {
        try saveOrRollback {
            let model = MedicationModel()
            model.apply(medication)
            modelContext.insert(model)
            throw ForcedFailure.midWrite
        }
    }
}

@Suite("SaveOrRollback")
struct SaveOrRollbackTests {

    @MainActor
    @Test("A write that fails halfway leaves nothing for the next save to persist")
    func failedWriteIsRolledBack() async throws {
        let controller = try PersistenceController(inMemory: true)
        let store = MedicationStoreActor(modelContainer: controller.container)
        let halfWritten = makeMedication(id: try #require(UUID(uuidString: "0BADF00D-0000-0000-0000-0000000000F1")), name: "A medias")
        let unrelated = makeMedication(id: try #require(UUID(uuidString: "0BADF00D-0000-0000-0000-0000000000F2")), name: "Otro")

        await #expect(throws: ForcedFailure.midWrite) {
            try await store.insertThenFail(halfWritten)
        }
        // The next, unrelated write saves the actor's context again.
        try await store.seed(unrelated)

        let names = try controller.mainContext.fetch(FetchDescriptor<MedicationModel>()).map(\.name)
        #expect(names == ["Otro"])
    }
}
