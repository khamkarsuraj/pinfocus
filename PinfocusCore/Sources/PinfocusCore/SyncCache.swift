import Foundation

/// What `SyncEngine` keeps on the device between launches: its own identity, the device list and the last
/// snapshot, so Settings › Sync and the phone's screen are filled before iCloud answers (#105).
@MainActor
public protocol SyncCache: AnyObject {
    /// Generated once and kept for the life of the install.
    var deviceID: String { get }
    var devices: [SyncDevice] { get set }
    var snapshot: TimerSnapshot? { get set }
}

/// `UserDefaults`-backed cache, the one the apps use.
@MainActor
public final class UserDefaultsSyncCache: SyncCache {
    public enum Keys {
        public static let deviceID = "sync.deviceID"
        public static let devices = "sync.devices"
        public static let snapshot = "sync.snapshot"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var deviceID: String {
        if let id = defaults.string(forKey: Keys.deviceID), !id.isEmpty {
            return id
        }
        let id = UUID().uuidString
        defaults.set(id, forKey: Keys.deviceID)
        return id
    }

    public var devices: [SyncDevice] {
        get { decode([SyncDevice].self, Keys.devices) ?? [] }
        set { encode(newValue, Keys.devices) }
    }

    public var snapshot: TimerSnapshot? {
        get { decode(TimerSnapshot.self, Keys.snapshot) }
        set {
            if let newValue {
                encode(newValue, Keys.snapshot)
            } else {
                defaults.removeObject(forKey: Keys.snapshot)
            }
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func encode<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}

/// In-memory cache for tests.
@MainActor
public final class MemorySyncCache: SyncCache {
    public let deviceID: String
    public var devices: [SyncDevice] = []
    public var snapshot: TimerSnapshot?

    public init(deviceID: String = UUID().uuidString) {
        self.deviceID = deviceID
    }
}
