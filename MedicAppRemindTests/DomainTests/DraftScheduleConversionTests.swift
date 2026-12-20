//
//  DraftScheduleConversionTests.swift
//  MedicAppRemindTests
//
//  F10.S1 — The drafted schedule (flat, LLM-generable mirror) must convert to
//  the Domain's DoseFrequency/DateComponents deterministically. Invalid values
//  are dropped, never silently corrected; a schedule that could never fire
//  converts to nil so the editor asks for a pauta, exactly as it does today.
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("DraftSchedule → editor prefill conversion")
struct DraftScheduleConversionTests {

    // MARK: - Frequency mapping

    @Test("everyNHours(8) maps to DoseFrequency.everyNHours(8) with its anchor time")
    func everyEightHoursMapsAndAnchors() throws {
        let draft = DraftSchedule(timesOfDay: [DraftTime(hour: 8, minute: 0)], kind: .everyNHours(8))
        let prefill = try #require(draft.editorPrefill())
        #expect(prefill.frequency == .everyNHours(8))
        #expect(prefill.times == [DateComponents(hour: 8, minute: 0)])
    }

    @Test("Drafted weekdays map sorted and deduplicated")
    func weekdaysMapSortedAndDeduplicated() throws {
        let draft = DraftSchedule(
            timesOfDay: [DraftTime(hour: 9, minute: 15)],
            kind: .weekdays([.friday, .monday, .monday])
        )
        let prefill = try #require(draft.editorPrefill())
        #expect(prefill.frequency == .weekdays([.monday, .friday]))
        #expect(prefill.times == [DateComponents(hour: 9, minute: 15)])
    }

    @Test("timesOfDay map to exact hour/minute components, in order")
    func timesMapExactly() throws {
        let draft = DraftSchedule(
            timesOfDay: [DraftTime(hour: 8, minute: 0), DraftTime(hour: 16, minute: 30)],
            kind: .daily
        )
        let prefill = try #require(draft.editorPrefill())
        #expect(prefill.frequency == .daily)
        #expect(prefill.times == [DateComponents(hour: 8, minute: 0), DateComponents(hour: 16, minute: 30)])
    }

    // MARK: - Invalid values are dropped, never corrected

    @Test("An out-of-range time is dropped; the valid ones survive")
    func invalidTimeDropped() throws {
        let draft = DraftSchedule(
            timesOfDay: [
                DraftTime(hour: 25, minute: 0),
                DraftTime(hour: 9, minute: 15),
                DraftTime(hour: 9, minute: 75)
            ],
            kind: .daily
        )
        let prefill = try #require(draft.editorPrefill())
        #expect(prefill.times == [DateComponents(hour: 9, minute: 15)])
    }

    @Test("A daily schedule whose only time is invalid never fires → nil")
    func dailyWithOnlyInvalidTimeIsNil() {
        let draft = DraftSchedule(timesOfDay: [DraftTime(hour: 24, minute: 0)], kind: .daily)
        #expect(draft.editorPrefill() == nil)
    }

    @Test("Empty or absent timesOfDay with a per-day kind → nil")
    func emptyScheduleIsNil() {
        #expect(DraftSchedule(timesOfDay: nil, kind: .daily).editorPrefill() == nil)
        #expect(DraftSchedule(timesOfDay: [], kind: .daily).editorPrefill() == nil)
    }

    @Test("A weekday schedule without any weekday → nil")
    func emptyWeekdaysIsNil() {
        let draft = DraftSchedule(timesOfDay: [DraftTime(hour: 8, minute: 0)], kind: .weekdays([]))
        #expect(draft.editorPrefill() == nil)
    }

    /// F11.S5 (D3) — Only the intervals the editor offers are prefilled: one that doesn't
    /// divide 24 (5 h), or that the picker can't show (2, 3, 24 h), leaves the pauta empty
    /// for the patient to choose.
    @Test("An interval the editor doesn't offer leaves the pauta empty", arguments: [0, 2, 3, 5, 7, 24, 48])
    func intervalOutsideThePresetsIsNil(hours: Int) {
        #expect(DraftSchedule(timesOfDay: nil, kind: .everyNHours(hours)).editorPrefill() == nil)
    }

    @Test("Every interval the editor offers is prefilled as is", arguments: [4, 6, 8, 12])
    func presetIntervalIsPrefilled(hours: Int) throws {
        let prefill = try #require(DraftSchedule(timesOfDay: nil, kind: .everyNHours(hours)).editorPrefill())
        #expect(prefill.frequency == .everyNHours(hours))
    }

    @Test("An interval schedule needs no times; the editor keeps its default anchor")
    func intervalWithoutTimesIsValid() throws {
        let prefill = try #require(DraftSchedule(timesOfDay: nil, kind: .everyNHours(12)).editorPrefill())
        #expect(prefill.frequency == .everyNHours(12))
        #expect(prefill.times.isEmpty)
    }
}
