//
//  FakeNotificationCenter.swift
//  MedicAppRemindTests
//
//  F11.S5 (risk 2) — Test double for the notification center behind `NotificationService`.
//  It keeps the pending requests the way iOS does (adding an identifier again replaces
//  it), can reject chosen identifiers, and records what the service asked for, in order,
//  so a test can tell two refreshes that ran one after the other from two that
//  interleaved. An actor, because the service calls it concurrently.
//

import Foundation
@testable import MedicAppRemind

enum FakeNotificationCenterError: Error, Equatable {
    case rejected
}

actor FakeNotificationCenter: NotificationScheduling {
    private(set) var pending: [String: PendingNotification]
    /// What the service asked for, in order: `"remove"` once per removal call, and
    /// `"add <identifier>"` per request the center accepted.
    private(set) var events: [String] = []
    private let rejected: Set<String>
    private let yieldsOnAdd: Bool

    /// - Parameters:
    ///   - pending: the requests already scheduled before the test.
    ///   - rejected: identifiers whose `add` throws, as a failing iOS call would.
    ///   - yieldsOnAdd: suspends inside each `add`, giving a second refresh the chance to
    ///     interleave if nothing serializes them.
    init(pending: [PendingNotification] = [], rejected: Set<String> = [], yieldsOnAdd: Bool = false) {
        self.pending = Dictionary(pending.map { ($0.identifier, $0) }) { first, _ in first }
        self.rejected = rejected
        self.yieldsOnAdd = yieldsOnAdd
    }

    func pendingIdentifiers() async -> [String] {
        pending.keys.sorted()
    }

    func add(_ notification: PendingNotification) async throws {
        if yieldsOnAdd { await Task.yield() }
        guard !rejected.contains(notification.identifier) else {
            throw FakeNotificationCenterError.rejected
        }
        pending[notification.identifier] = notification
        events.append("add \(notification.identifier)")
    }

    func removePending(withIdentifiers identifiers: [String]) async {
        for identifier in identifiers { pending[identifier] = nil }
        events.append("remove")
    }
}
