import Foundation

/// A 1 Hz heartbeat that tells `TimerEngine` to check whether the current phase has ended.
/// The engine never counts ticks; it only compares `clock.now()` with `endDate` on each tick,
/// so a missed or late tick (sleep, heavy load) costs nothing in accuracy.
@MainActor
protocol TickSource: AnyObject {
    func start(_ handler: @escaping @MainActor () -> Void)
    func stop()
}

/// `DispatchSourceTimer`-backed tick source firing once per second on the main queue.
/// Leeway is generous: display updates only need to land within the second.
@MainActor
final class DispatchTickSource: TickSource {
    private var timer: DispatchSourceTimer?

    func start(_ handler: @escaping @MainActor () -> Void) {
        stop()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        timer.setEventHandler {
            MainActor.assumeIsolated { handler() }
        }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }
}

/// Tick source driven by hand. Used by tests.
@MainActor
final class ManualTickSource: TickSource {
    private(set) var handler: (@MainActor () -> Void)?
    private(set) var isRunning = false

    func start(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        isRunning = true
    }

    func stop() {
        isRunning = false
        handler = nil
    }

    func tick() {
        handler?()
    }
}
