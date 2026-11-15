import AppKit
import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

/// Where the pointer is and which screens exist, as the controller sees them.
@MainActor
private final class FakePointer {
    var location = CGPoint(x: 500, y: 500)
    var screens = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
}

/// One-minute phases, a manual clock and a controller listening to the engine.
@MainActor
private final class Harness {
    let clock = ManualClock()
    let ticks = ManualTickSource()
    let pointer = FakePointer()
    let settings: SettingsStore
    let engine: TimerEngine
    let controller: PointerCountdownController

    init(_ configure: (SettingsStore) -> Void = { _ in }) {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = SettingsStore(userDefaults: defaults)
        settings.focusMinutes = 1
        settings.shortBreakMinutes = 1
        settings.longBreakMinutes = 1
        configure(settings)
        engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        controller = PointerCountdownController(
            engine: engine,
            settings: settings,
            pointerLocation: { [pointer] in pointer.location },
            screenFrames: { [pointer] in pointer.screens }
        )
        controller.start()
    }

    /// Advances one second and ticks; returns what the bubble says afterwards.
    @discardableResult
    func second() -> String? {
        clock.advance(by: 1)
        ticks.tick()
        return controller.countdown?.text
    }

    /// Ticks once a second until the running phase ends, recording what the bubble says after each tick.
    func runPhase() -> [String?] {
        let phase = engine.phase
        var said: [String?] = []
        while engine.phase == phase, engine.state == .running, said.count < 3600 {
            said.append(second())
        }
        return said
    }

    /// Ticks until the bubble is up with `seconds` left.
    func runUntil(secondsLeft seconds: Int) {
        clock.advance(by: engine.remaining() - TimeInterval(seconds) - 1)
        second()
    }
}

@MainActor
struct PointerCountdownTests {

    // MARK: - Wording

    @Test func countsTheLastFiveWholeSecondsAsThePinShowsThem() {
        #expect(PointerCountdown(remaining: 5, upcoming: .shortBreak)?.text == "Break in 5")
        #expect(PointerCountdown(remaining: 4.2, upcoming: .shortBreak)?.seconds == 5)
        #expect(PointerCountdown(remaining: 0.4, upcoming: .shortBreak)?.seconds == 1)
        #expect(PointerCountdown(remaining: 5.01, upcoming: .shortBreak) == nil)
        #expect(PointerCountdown(remaining: 0, upcoming: .shortBreak) == nil)
        #expect(PointerCountdown(remaining: 25 * 60, upcoming: .shortBreak) == nil)
    }

    @Test func tenSecondsCountsFromTen() {
        #expect(PointerCountdown(remaining: 10, upcoming: .shortBreak, length: .ten)?.text == "Break in 10")
        #expect(PointerCountdown(remaining: 9.5, upcoming: .focus, length: .ten)?.text == "Break ends in 10")
        #expect(PointerCountdown(remaining: 10.01, upcoming: .shortBreak, length: .ten) == nil)
        #expect(PointerCountdown(remaining: 7, upcoming: .shortBreak, length: .five) == nil)
        #expect(PointerCountdown(remaining: 10, upcoming: .shortBreak, length: .ten)?.fraction == 1)
        #expect(PointerCountdown(remaining: 1, upcoming: .shortBreak, length: .ten)?.fraction == 0.1)
    }

    @Test func wordingDependsOnWhatComesNext() {
        #expect(PointerCountdown(remaining: 3, upcoming: .shortBreak)?.text == "Break in 3")
        #expect(PointerCountdown(remaining: 3, upcoming: .longBreak)?.text == "Long break in 3")
        #expect(PointerCountdown(remaining: 3, upcoming: .focus)?.text == "Break ends in 3")
        #expect(PointerCountdown(remaining: 3, upcoming: .shortBreak)?.spoken == "Break in 3 seconds")
        #expect(PointerCountdown(remaining: 1, upcoming: .focus)?.spoken == "Break ends in 1 second")
        #expect(PointerCountdown(remaining: 5, upcoming: .focus)?.fraction == 1)
        #expect(PointerCountdown(remaining: 1, upcoming: .focus)?.fraction == 0.2)
    }

    // MARK: - Placement

    private let size = CGSize(width: 120, height: 30)
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func sitsBelowRightOfTheArrow() {
        let origin = PointerCountdownPlacement.origin(pointer: CGPoint(x: 100, y: 500), size: size, screen: screen)
        #expect(origin == CGPoint(x: 116, y: 462))
    }

    @Test func flipsLeftAtTheRightEdgeAndUpAtTheBottom() {
        let right = PointerCountdownPlacement.origin(pointer: CGPoint(x: 1400, y: 500), size: size, screen: screen)
        #expect(right == CGPoint(x: 1272, y: 462))
        let bottom = PointerCountdownPlacement.origin(pointer: CGPoint(x: 100, y: 20), size: size, screen: screen)
        #expect(bottom == CGPoint(x: 116, y: 28))
        let corner = PointerCountdownPlacement.origin(pointer: CGPoint(x: 1435, y: 10), size: size, screen: screen)
        #expect(corner == CGPoint(x: 1307, y: 18))
    }

    @Test func staysOnTheScreenAndSitsBesideThePointerWhenThereIsNone() {
        let outside = PointerCountdownPlacement.origin(pointer: CGPoint(x: -50, y: 500), size: size, screen: screen)
        #expect(outside == CGPoint(x: 0, y: 462))
        let noScreen = PointerCountdownPlacement.origin(pointer: CGPoint(x: 100, y: 500), size: size, screen: nil)
        #expect(noScreen == CGPoint(x: 116, y: 462))
    }

    @Test func findsThePointersScreenEdgesIncluded() {
        let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let left = CGRect(x: -1920, y: -180, width: 1920, height: 1080)
        let frames = [main, left]
        #expect(PointerCountdownPlacement.screen(containing: CGPoint(x: -100, y: 0), in: frames) == left)
        #expect(PointerCountdownPlacement.screen(containing: CGPoint(x: 1440, y: 900), in: frames) == main)
        #expect(PointerCountdownPlacement.screen(containing: CGPoint(x: 2000, y: 500), in: frames) == main)
        #expect(PointerCountdownPlacement.screen(containing: .zero, in: []) == nil)
    }

    // MARK: - Following the timer

    @Test func focusCountsDownFiveToOneThenGoesAway() {
        let harness = Harness()
        harness.engine.start()
        let said = harness.runPhase()
        #expect(said.count == 60)
        #expect(Array(said.suffix(6)) == ["Break in 5", "Break in 4", "Break in 3", "Break in 2", "Break in 1", nil])
        #expect(said.dropLast(6).allSatisfy { $0 == nil })
        #expect(!harness.controller.isFollowingPointer)
    }

    @Test func theSetsLastFocusSaysLongBreak() {
        let harness = Harness { $0.roundsPerSet = 1 }
        harness.engine.start()
        let said = harness.runPhase().compactMap { $0 }
        #expect(said.first == "Long break in 5")
        #expect(harness.engine.phase == .longBreak)
    }

    @Test func aBreakCountsDownToItsEnd() {
        let harness = Harness()
        harness.engine.skip() // idle, in the short break
        harness.engine.start()
        let said = harness.runPhase().compactMap { $0 }
        #expect(said == ["Break ends in 5", "Break ends in 4", "Break ends in 3", "Break ends in 2", "Break ends in 1"])
    }

    @Test func showsWhileRunningAndFollowsThePointer() throws {
        let harness = Harness()
        harness.engine.start()
        harness.runUntil(secondsLeft: 3)
        #expect(harness.controller.countdown?.text == "Break in 3")
        #expect(harness.controller.isFollowingPointer)
        let panel = try #require(harness.controller.panel)
        #expect(panel.isVisible)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.canBecomeKey)
        #expect(panel.frame.height == PointerCountdownView.height)
        #expect(panel.frame.width > 100)
        // Beside the pointer at (500, 500) on the one screen.
        #expect(panel.frame.minX == 516)
        #expect(panel.frame.maxY == 492)

        // The pointer moves to the bottom-right corner of a second screen: the bubble follows and flips.
        harness.pointer.screens.append(CGRect(x: 1440, y: 0, width: 1920, height: 1080))
        harness.pointer.location = CGPoint(x: 3350, y: 20)
        harness.controller.followPointer()
        #expect(panel.frame.maxX == 3342)
        #expect(panel.frame.minY == 28)
    }

    @Test func pauseHidesItAndResumeBringsItBackOnTheNextTick() {
        let harness = Harness()
        harness.engine.start()
        harness.runUntil(secondsLeft: 4)
        #expect(harness.controller.countdown?.seconds == 4)
        harness.engine.pause()
        #expect(harness.controller.countdown == nil)
        #expect(!harness.controller.isFollowingPointer)
        harness.clock.advance(by: 30)
        harness.engine.resume()
        #expect(harness.second() == "Break in 3")
    }

    @Test func skipAndResetHideIt() {
        let harness = Harness()
        harness.engine.start()
        harness.runUntil(secondsLeft: 2)
        harness.engine.skip() // still running, now in the break
        #expect(harness.controller.countdown == nil)
        harness.runUntil(secondsLeft: 5)
        #expect(harness.controller.countdown?.text == "Break ends in 5")
        harness.engine.reset()
        #expect(harness.controller.countdown == nil)
    }

    @Test func autoStartHidesItAsTheNextPhaseBegins() {
        let harness = Harness { $0.autoStartNextPhase = true }
        harness.engine.start()
        let focus = harness.runPhase()
        #expect(focus.last == .some(nil))
        #expect(harness.engine.state == .running)
        #expect(harness.engine.phase == .shortBreak)
        #expect(harness.runPhase().compactMap { $0 }.first == "Break ends in 5")
    }

    @Test func theSettingTurnsItOff() {
        let harness = Harness { $0.pointerCountdownEnabled = false }
        harness.engine.start()
        #expect(harness.runPhase().allSatisfy { $0 == nil })
        #expect(harness.controller.panel == nil)

        // Turned on mid-countdown it shows from the next tick; turned off it goes at once.
        harness.engine.start() // the break
        harness.runUntil(secondsLeft: 4)
        #expect(harness.controller.countdown == nil)
        harness.settings.pointerCountdownEnabled = true
        #expect(harness.second() == "Break ends in 3")
        harness.settings.pointerCountdownEnabled = false
        #expect(harness.controller.countdown == nil)
        #expect(!harness.controller.isFollowingPointer)
    }

    @Test func theSettingCanCountFromTen() {
        let harness = Harness { $0.pointerCountdownSeconds = .ten }
        harness.engine.start()
        let said = harness.runPhase()
        #expect(said.compactMap { $0 } == (1...10).reversed().map { "Break in \($0)" })
        #expect(Array(said.suffix(11)).first == "Break in 10")

        // Shortened to five while it shows eight: it goes, and the next phase counts from five.
        harness.engine.start()
        harness.runUntil(secondsLeft: 8)
        #expect(harness.controller.countdown?.text == "Break ends in 8")
        harness.settings.pointerCountdownSeconds = .five
        #expect(harness.second() == nil)
        #expect(harness.runPhase().compactMap { $0 }.first == "Break ends in 5")
    }

    @Test func stopUnsubscribes() {
        let harness = Harness()
        harness.controller.stop()
        harness.engine.start()
        #expect(harness.runPhase().allSatisfy { $0 == nil })
    }

    @Test func thePanelLeavesTheScreenOnceFadedOut() async throws {
        let harness = Harness()
        harness.engine.start()
        harness.runUntil(secondsLeft: 1)
        let panel = try #require(harness.controller.panel)
        #expect(panel.isVisible)
        harness.second() // the phase ends
        try await Task.sleep(for: .seconds(PointerCountdownController.fadeDuration + 0.5))
        #expect(!panel.isVisible)
    }
}
