//
//  DraftParserErrorTests.swift
//  MedicAppRemindTests
//
//  F10.S2 — The single public parser error reads as a sentence, never as its case
//  name. (F11.S9: the fake moved to ServicesTestSupport; its own tests only
//  exercised the double and were removed.)
//

import Testing
import Foundation
@testable import MedicAppRemind

@Suite("DraftParserError")
struct DraftParserErrorTests {

    @Test("The parser error localizes its description (never a bare case name)")
    func errorHasLocalizedDescription() throws {
        let description = try #require(DraftParserError.couldNotParse.errorDescription)
        #expect(description.isEmpty == false)
        #expect(description.contains("couldNotParse") == false)
    }
}
