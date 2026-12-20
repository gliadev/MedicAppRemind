//
//  ScanDebouncer.swift
//  MedicAppRemind
//
//  FX.S3 — The metadata output repeats the same code many times per second while
//  it stays in frame. This collapses that stream so a single box routes exactly
//  once. Pure value type; the bridge holds one and mutates it on its serial queue.
//
//  F11.S10 (bug 1) — A code routes again once it has been out of frame for
//  `quietPeriod`. Before, only a different code re-armed it, so after cancelling the
//  sheet the same box was ignored. Keying by "time since last seen" instead of a
//  plain reset means a box still in front of the camera never reopens the sheet in a
//  loop: the user moves it away and back. Each code keeps its own timestamp, so the
//  DataMatrix and EAN-13 printed on one box don't re-arm each other.
//

struct ScanDebouncer {
    /// How long a code must stay out of frame before it routes again.
    static let quietPeriod: Duration = .seconds(1)

    /// When each code was last seen. Only codes seen within `quietPeriod` are kept.
    private var lastSeen: [String: ContinuousClock.Instant] = [:]

    /// `true` when `value` hasn't been seen for at least `quietPeriod` before `now`
    /// (or ever); `false` while it keeps appearing. Every sighting restarts its quiet
    /// period.
    mutating func shouldHandle(_ value: String, at now: ContinuousClock.Instant) -> Bool {
        let isFresh = lastSeen[value].map { now - $0 >= Self.quietPeriod } ?? true
        lastSeen = lastSeen.filter { now - $0.value < Self.quietPeriod }
        lastSeen[value] = now
        return isFresh
    }
}
