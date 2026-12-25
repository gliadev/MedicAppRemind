//
//  AppLockMonitorTests.swift
//  MedicAppRemindTests
//
//  Security finding #5 — verifies AppLockMonitor's state machine against fake
//  biometric services. Keychain / Secure Enclave calls are excluded (device-only);
//  these tests cover the lock/unlock logic and the enable/disable transitions.
//  F11.S9: each test gets its own `UserDefaults` suite (never `.standard`), and the
//  Keychain fake keeps the sentinel as state, so tests assert what the monitor left
//  behind — in memory, in the persisted flag and in the "Keychain" — not which calls
//  it made.
//

import Testing
import Foundation
@testable import MedicAppRemind

// MARK: - Fakes

/// Keychain stand-in that records whether the sentinel is present, the state the
/// real service keeps in the Keychain. `authenticates` decides the Face ID outcome.
actor SentinelKeychainFake: BiometricLockServicing {
    private(set) var hasSentinel = false
    private let authenticates: Bool

    init(authenticates: Bool = true) {
        self.authenticates = authenticates
    }

    var isBiometricsAvailable: Bool { true }

    func storeSentinel() async throws {
        hasSentinel = true
    }

    func authenticate() async throws {
        guard authenticates else { throw BiometricLockError.authenticationFailed }
    }

    func removeSentinel() async {
        hasSentinel = false
    }
}

/// Biometrics unavailable — `enable()` must throw.
struct UnavailableLockService: BiometricLockServicing {
    var isBiometricsAvailable: Bool { false }
    func storeSentinel() async throws { throw BiometricLockError.biometricsUnavailable }
    func authenticate() async throws { throw BiometricLockError.authenticationFailed }
    func removeSentinel() async {}
}

// MARK: - Tests

@Suite("AppLockMonitor")
@MainActor
struct AppLockMonitorTests {

    /// A fresh, empty defaults suite for one test. The caller removes it with
    /// `removePersistentDomain(forName:)` in a `defer`.
    private func isolatedDefaults() throws -> (defaults: UserDefaults, suite: String) {
        let suite = "AppLockMonitorTests-\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test("lock() has no effect when feature is disabled")
    func lockWhenDisabled() throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AppLockMonitor(service: SentinelKeychainFake(), defaults: defaults)

        monitor.lock()

        #expect(monitor.isLocked == false)
    }

    @Test("enable() stores the sentinel, and the enabled flag survives a relaunch")
    func enablePersists() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let keychain = SentinelKeychainFake()
        let monitor = AppLockMonitor(service: keychain, defaults: defaults)

        try await monitor.enable()

        #expect(monitor.isEnabled == true)
        #expect(await keychain.hasSentinel == true)
        #expect(AppLockMonitor(service: keychain, defaults: defaults).isEnabled == true)
    }

    @Test("lock() locks the app when feature is enabled")
    func lockWhenEnabled() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AppLockMonitor(service: SentinelKeychainFake(), defaults: defaults)
        try await monitor.enable()

        monitor.lock()

        #expect(monitor.isLocked == true)
    }

    @Test("unlock() clears isLocked after successful authentication")
    func unlockSucceeds() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AppLockMonitor(service: SentinelKeychainFake(), defaults: defaults)
        try await monitor.enable()
        monitor.lock()

        await monitor.unlock()

        #expect(monitor.isLocked == false)
    }

    @Test("unlock() keeps isLocked when authentication fails")
    func unlockFails() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AppLockMonitor(service: SentinelKeychainFake(authenticates: false), defaults: defaults)
        try await monitor.enable()
        monitor.lock()

        await monitor.unlock()

        #expect(monitor.isLocked == true)
    }

    @Test("enable() throws and stays disabled when biometrics are unavailable, also after a relaunch")
    func enableThrowsWhenUnavailable() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AppLockMonitor(service: UnavailableLockService(), defaults: defaults)

        await #expect(throws: BiometricLockError.biometricsUnavailable) {
            try await monitor.enable()
        }

        #expect(monitor.isEnabled == false)
        #expect(AppLockMonitor(service: UnavailableLockService(), defaults: defaults).isEnabled == false)
    }

    @Test("disable() unlocks, removes the sentinel and stays disabled after a relaunch")
    func disableUnlocks() async throws {
        let (defaults, suite) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let keychain = SentinelKeychainFake()
        let monitor = AppLockMonitor(service: keychain, defaults: defaults)
        try await monitor.enable()
        monitor.lock()

        await monitor.disable()

        #expect(monitor.isEnabled == false)
        #expect(monitor.isLocked == false)
        #expect(await keychain.hasSentinel == false)
        #expect(AppLockMonitor(service: keychain, defaults: defaults).isEnabled == false)
    }
}
