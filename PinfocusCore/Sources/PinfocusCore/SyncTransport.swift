import Foundation

/// Whether the user's iCloud account can be used, in the app's words.
public enum SyncAccountStatus: Equatable, Sendable {
    case available
    case noAccount
    case restricted
    case temporarilyUnavailable
    case couldNotDetermine

    /// Settings › Sync status row.
    public var displayName: String {
        switch self {
        case .available: "Signed in"
        case .noAccount: "Not signed in to iCloud"
        case .restricted: "iCloud is restricted on this device"
        case .temporarilyUnavailable: "iCloud is not available right now"
        case .couldNotDetermine: "Could not check iCloud"
        }
    }
}

/// What changed on the server since the last fetch.
public struct SyncChanges: Equatable, Sendable {
    public enum SnapshotChange: Equatable, Sendable {
        case unchanged
        case updated(TimerSnapshot)
        case deleted
    }

    public var devices: [SyncDevice]
    public var deletedDeviceIDs: [String]
    public var snapshot: SnapshotChange

    public init(devices: [SyncDevice] = [], deletedDeviceIDs: [String] = [], snapshot: SnapshotChange = .unchanged) {
        self.devices = devices
        self.deletedDeviceIDs = deletedDeviceIDs
        self.snapshot = snapshot
    }

    public static let none = SyncChanges()
}

/// The store the devices share. `CloudKitSyncTransport` is the real one (the user's private iCloud
/// database); tests use an in-memory fake. Every call may throw; `SyncEngine` logs and carries on.
public protocol SyncTransport: Sendable {
    func accountStatus() async throws -> SyncAccountStatus
    /// Creates whatever the store needs before the first write (the zone and the push subscription).
    func prepare() async throws
    func save(device: SyncDevice) async throws
    func delete(deviceID: String) async throws
    func save(snapshot: TimerSnapshot) async throws
    func deleteSnapshot() async throws
    /// Everything changed since the previous call; the first call returns everything.
    func fetchChanges() async throws -> SyncChanges
}

/// Stands in when the build has no iCloud entitlement: every call fails with one clear message.
public struct UnavailableSyncTransport: SyncTransport {
    public struct NotEntitled: LocalizedError {
        public var errorDescription: String? { "This copy of Pinfocus was built without iCloud, so Sync cannot run." }
    }

    public init() {}

    public func accountStatus() async throws -> SyncAccountStatus { throw NotEntitled() }
    public func prepare() async throws { throw NotEntitled() }
    public func save(device: SyncDevice) async throws { throw NotEntitled() }
    public func delete(deviceID: String) async throws { throw NotEntitled() }
    public func save(snapshot: TimerSnapshot) async throws { throw NotEntitled() }
    public func deleteSnapshot() async throws { throw NotEntitled() }
    public func fetchChanges() async throws -> SyncChanges { throw NotEntitled() }
}
