import Foundation

/// One device signed in to the user's iCloud account that has Pinfocus with Sync on (#104). Each device
/// writes its own record; the Mac lists them in Settings › Sync.
public struct SyncDevice: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case mac
        case iPhone
        case iPad

        public var displayName: String {
            switch self {
            case .mac: "Mac"
            case .iPhone: "iPhone"
            case .iPad: "iPad"
            }
        }

        /// SF Symbol for the device list.
        public var symbolName: String {
            switch self {
            case .mac: "laptopcomputer"
            case .iPhone: "iphone"
            case .iPad: "ipad"
            }
        }
    }

    /// Stable per install; generated once and kept in the app's defaults.
    public var id: String
    /// What the user calls it ("Suraj's MacBook Pro").
    public var name: String
    public var kind: Kind
    /// The hardware ("MacBookPro18,3", "iPhone16,1"), for the subtitle.
    public var model: String
    public var lastSeen: Date
    public var appVersion: String

    public init(id: String, name: String, kind: Kind, model: String, lastSeen: Date, appVersion: String) {
        self.id = id
        self.name = name
        self.kind = kind
        self.model = model
        self.lastSeen = lastSeen
        self.appVersion = appVersion
    }

    /// A device not heard from in this long is shown as stale and may be removed.
    public static let staleAfter: TimeInterval = 30 * 24 * 60 * 60

    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(lastSeen) > Self.staleAfter
    }
}
