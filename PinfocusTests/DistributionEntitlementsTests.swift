import Foundation
import Testing

/// The two builds differ in exactly one capability: the direct-download build may make outbound network
/// requests (Sparkle's update check); the App Store build may not, which the privacy policy relies on.
struct DistributionEntitlementsTests {
    private static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func entitlements(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repository.appendingPathComponent(path))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any])
    }

    @Test func appStoreBuildHasTheSandboxAndNothingElse() throws {
        let appStore = try entitlements("Pinfocus/Pinfocus.entitlements")
        #expect(Array(appStore.keys) == ["com.apple.security.app-sandbox"])
        #expect(appStore["com.apple.security.app-sandbox"] as? Bool == true)
    }

    @Test func directBuildIsSandboxedWithOutboundNetworkOnly() throws {
        let direct = try entitlements("Direct/PinfocusDirect.entitlements")
        #expect(direct["com.apple.security.app-sandbox"] as? Bool == true)
        #expect(direct["com.apple.security.network.client"] as? Bool == true)
        #expect(direct["com.apple.security.network.server"] == nil)
    }

    @Test func directBuildChecksForUpdatesDailyWithoutAsking() throws {
        let info = try entitlements("Direct/Info.plist")
        #expect(info["SUEnableAutomaticChecks"] as? Bool == true)
        #expect(info["SUScheduledCheckInterval"] as? Int == 86_400)
        #expect(info["SUEnableInstallerLauncherService"] as? Bool == true)
    }
}
