import Foundation
import Testing
@testable import Pinfocus

@MainActor
struct SoftwareUpdatesTests {
    @Test func appStoreBuildOpensTheUpdatesPageAndHasNoToggle() {
        var opened: [URL] = []
        let updates = SoftwareUpdates.appStore { opened.append($0) }
        #expect(updates.channel == .appStore)
        #expect(updates.checksAutomatically == false)
        #expect(updates.lastChecked == nil)

        updates.check()
        #expect(opened == [SoftwareUpdates.appStoreUpdatesPage])
        #expect(SoftwareUpdates.appStoreUpdatesPage.scheme == "macappstore")
    }

    @Test func directBuildChecksAndReadsTheLastCheckBack() {
        var checks = 0
        var recorded: Date?
        let updates = SoftwareUpdates(
            channel: .direct,
            checksAutomatically: true,
            lastChecked: { recorded },
            check: { checks += 1; recorded = Date(timeIntervalSince1970: 1_000) }
        )
        #expect(updates.lastChecked == nil)

        updates.check()
        #expect(checks == 1)
        #expect(updates.lastChecked == Date(timeIntervalSince1970: 1_000))

        recorded = Date(timeIntervalSince1970: 2_000)
        updates.refresh()
        #expect(updates.lastChecked == Date(timeIntervalSince1970: 2_000))
    }

    @Test func automaticCheckToggleReachesTheUpdaterOnceOnChange() {
        var automatic: [Bool] = []
        let updates = SoftwareUpdates(
            channel: .direct,
            checksAutomatically: true,
            setAutomaticChecks: { automatic.append($0) },
            check: {}
        )
        #expect(automatic.isEmpty, "The initial value is Sparkle's own; nothing is written back")

        updates.checksAutomatically = false
        updates.checksAutomatically = false
        updates.checksAutomatically = true
        #expect(automatic == [false, true])
    }
}
