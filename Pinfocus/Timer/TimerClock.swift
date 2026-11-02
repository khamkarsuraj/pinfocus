import Foundation

/// Source of "now" for `TimerEngine`. Injected so tests can simulate sleep/wake and clock jumps.
/// (Named `TimerClock` to avoid shadowing Swift's `Clock` protocol.)
protocol TimerClock: Sendable {
    func now() -> Date
}

/// The real wall clock.
struct SystemClock: TimerClock {
    func now() -> Date { Date() }
}

/// A clock that only moves when told to. Used by tests.
final class ManualClock: TimerClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        current = start
    }

    func now() -> Date {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    /// Moves the clock forward (or backward, with a negative interval).
    func advance(by interval: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        current = current.addingTimeInterval(interval)
    }

    func set(_ date: Date) {
        lock.lock(); defer { lock.unlock() }
        current = date
    }
}
