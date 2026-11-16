import Foundation
import Testing

/// The two builds differ in exactly one capability: the direct-download build may make outbound network
/// requests (Sparkle's update check); the App Store build may not, which the privacy policy relies on. Both
/// carry the iCloud container and silent push for Sync (#110); CloudKit's networking is the system's, not
/// the app's, so the App Store build still needs no network entitlement.
struct DistributionEntitlementsTests {
    private static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func entitlements(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repository.appendingPathComponent(path))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any])
    }

    private static let syncKeys = [
        "com.apple.developer.icloud-container-identifiers",
        "com.apple.developer.icloud-services",
        "com.apple.developer.aps-environment",
    ]

    @Test func appStoreBuildHasTheSandboxAndSyncAndNothingElse() throws {
        let appStore = try entitlements("Pinfocus/Pinfocus.entitlements")
        #expect(Set(appStore.keys) == Set(["com.apple.security.app-sandbox"] + Self.syncKeys))
        #expect(appStore["com.apple.security.app-sandbox"] as? Bool == true)
    }

    @Test(arguments: ["Pinfocus/Pinfocus.entitlements", "Direct/PinfocusDirect.entitlements"])
    func bothBuildsUseTheSameICloudContainerWithSilentPush(path: String) throws {
        let plist = try entitlements(path)
        #expect(plist["com.apple.developer.icloud-container-identifiers"] as? [String] == ["iCloud.app.pinfocus"])
        #expect(plist["com.apple.developer.icloud-services"] as? [String] == ["CloudKit"])
        #expect(plist["com.apple.developer.aps-environment"] as? String == "production")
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
