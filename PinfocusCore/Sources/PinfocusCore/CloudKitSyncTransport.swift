import CloudKit
import Foundation
import os
#if os(macOS)
import Security
#endif

/// The user's private iCloud database as the shared store (#103). One custom zone holds a `Device` record
/// per device and a single `Timer` record; a database subscription delivers a silent push on every change,
/// and reads go through zone change fetching with a server change token, so no field needs an index.
public final class CloudKitSyncTransport: SyncTransport, @unchecked Sendable {
    public static let containerIdentifier = "iCloud.app.pinfocus"
    public static let zoneName = "PinfocusSync"
    public static let subscriptionID = "pinfocus-private-changes"
    static let deviceRecordType = "Device"
    static let timerRecordType = "Timer"
    static let timerRecordName = "timer"

    enum Keys {
        static let changeToken = "sync.cloudKit.changeToken"
        static let prepared = "sync.cloudKit.prepared"
    }

    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "app.pinfocus", category: "CloudKit")

    public init(containerIdentifier: String = CloudKitSyncTransport.containerIdentifier, defaults: UserDefaults = .standard) {
        container = CKContainer(identifier: containerIdentifier)
        database = container.privateCloudDatabase
        zoneID = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
        self.defaults = defaults
    }

    /// True when the running app was signed with the iCloud entitlement. Without it CloudKit refuses every
    /// call, so the apps fall back to `UnavailableSyncTransport` and say so.
    public static var isEntitled: Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil) != nil
        #else
        return true
        #endif
    }

    // MARK: - SyncTransport

    public func accountStatus() async throws -> SyncAccountStatus {
        switch try await container.accountStatus() {
        case .available: .available
        case .noAccount: .noAccount
        case .restricted: .restricted
        case .temporarilyUnavailable: .temporarilyUnavailable
        case .couldNotDetermine: .couldNotDetermine
        @unknown default: .couldNotDetermine
        }
    }

    public func prepare() async throws {
        guard !defaults.bool(forKey: Keys.prepared) else { return }
        let zones = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
        for (_, result) in zones.saveResults {
            _ = try result.get()
        }
        let subscription = CKDatabaseSubscription(subscriptionID: Self.subscriptionID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        let subscriptions = try await database.modifySubscriptions(saving: [subscription], deleting: [])
        for (_, result) in subscriptions.saveResults {
            _ = try result.get()
        }
        defaults.set(true, forKey: Keys.prepared)
    }

    public func save(device: SyncDevice) async throws {
        let record = CKRecord(recordType: Self.deviceRecordType, recordID: recordID(device.id))
        record["name"] = device.name
        record["kind"] = device.kind.rawValue
        record["model"] = device.model
        record["lastSeen"] = device.lastSeen
        record["appVersion"] = device.appVersion
        try await modify(saving: [record], deleting: [])
    }

    public func delete(deviceID: String) async throws {
        try await modify(saving: [], deleting: [recordID(deviceID)])
    }

    public func save(snapshot: TimerSnapshot) async throws {
        let record = CKRecord(recordType: Self.timerRecordType, recordID: recordID(Self.timerRecordName))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let payload = String(bytes: try encoder.encode(snapshot), encoding: .utf8) else {
            throw CKError(.invalidArguments)
        }
        record["payload"] = payload
        record["updatedAt"] = snapshot.updatedAt
        record["controllerID"] = snapshot.controllerID
        try await modify(saving: [record], deleting: [])
    }

    public func deleteSnapshot() async throws {
        try await modify(saving: [], deleting: [recordID(Self.timerRecordName)])
    }

    public func fetchChanges() async throws -> SyncChanges {
        do {
            return try await fetchZoneChanges(since: storedToken())
        } catch let error as CKError where error.code == .changeTokenExpired {
            store(token: nil)
            return try await fetchZoneChanges(since: nil)
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            // The zone is gone (iCloud data deleted from Settings): make it again and start over.
            defaults.set(false, forKey: Keys.prepared)
            store(token: nil)
            try await prepare()
            return try await fetchZoneChanges(since: nil)
        }
    }

    // MARK: - Records

    private func recordID(_ name: String) -> CKRecord.ID {
        CKRecord.ID(recordName: name, zoneID: zoneID)
    }

    /// Last writer wins: `.allKeys` overwrites whatever is there, which is the rule for the timer and
    /// harmless for a device's own record. Deleting what is already gone is not an error.
    private func modify(saving: [CKRecord], deleting: [CKRecord.ID]) async throws {
        let results = try await database.modifyRecords(saving: saving, deleting: deleting, savePolicy: .allKeys, atomically: true)
        for (_, result) in results.saveResults {
            _ = try result.get()
        }
        for (_, result) in results.deleteResults {
            if case .failure(let error) = result, (error as? CKError)?.code != .unknownItem {
                throw error
            }
        }
    }

    static func device(from record: CKRecord) -> SyncDevice? {
        guard record.recordType == deviceRecordType else { return nil }
        return SyncDevice(
            id: record.recordID.recordName,
            name: record["name"] as? String ?? "",
            kind: SyncDevice.Kind(rawValue: record["kind"] as? String ?? "") ?? .mac,
            model: record["model"] as? String ?? "",
            lastSeen: record["lastSeen"] as? Date ?? .distantPast,
            appVersion: record["appVersion"] as? String ?? ""
        )
    }

    static func snapshot(from record: CKRecord) -> TimerSnapshot? {
        guard record.recordType == timerRecordType, let payload = record["payload"] as? String else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(TimerSnapshot.self, from: Data(payload.utf8))
    }

    // MARK: - Zone changes

    private func fetchZoneChanges(since token: CKServerChangeToken?) async throws -> SyncChanges {
        let collected = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ZoneChanges, Error>) in
            let configuration = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
            configuration.previousServerChangeToken = token
            let operation = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: configuration]
            )
            operation.qualityOfService = .userInitiated
            let changes = ZoneChanges()
            operation.recordWasChangedBlock = { _, result in
                if case .success(let record) = result {
                    changes.changed(record)
                }
            }
            operation.recordWithIDWasDeletedBlock = { id, type in
                changes.deleted(id, type: type)
            }
            operation.recordZoneChangeTokensUpdatedBlock = { _, token, _ in
                changes.token = token
            }
            operation.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let fetched): changes.token = fetched.serverChangeToken
                case .failure(let error): changes.zoneError = error
                }
            }
            operation.fetchRecordZoneChangesResultBlock = { result in
                switch result {
                case .success:
                    if let error = changes.zoneError {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: changes)
                    }
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(operation)
        }
        store(token: collected.token)
        return collected.changes
    }

    private func storedToken() -> CKServerChangeToken? {
        guard let data = defaults.data(forKey: Keys.changeToken) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
    }

    private func store(token: CKServerChangeToken?) {
        guard let token, let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else {
            defaults.removeObject(forKey: Keys.changeToken)
            return
        }
        defaults.set(data, forKey: Keys.changeToken)
    }

    /// Gathers one operation's callbacks. They arrive one at a time on the operation's queue; the lock
    /// makes that a guarantee rather than an observation.
    private final class ZoneChanges: @unchecked Sendable {
        private let lock = NSLock()
        private var devices: [SyncDevice] = []
        private var deletedDeviceIDs: [String] = []
        private var snapshot: SyncChanges.SnapshotChange = .unchanged
        private var storedToken: CKServerChangeToken?
        private var storedError: Error?

        var token: CKServerChangeToken? {
            get { lock.withLock { storedToken } }
            set { lock.withLock { storedToken = newValue } }
        }

        var zoneError: Error? {
            get { lock.withLock { storedError } }
            set { lock.withLock { storedError = newValue } }
        }

        func changed(_ record: CKRecord) {
            lock.withLock {
                if let device = CloudKitSyncTransport.device(from: record) {
                    devices.append(device)
                } else if let timer = CloudKitSyncTransport.snapshot(from: record) {
                    snapshot = .updated(timer)
                }
            }
        }

        func deleted(_ id: CKRecord.ID, type: String) {
            lock.withLock {
                if type == CloudKitSyncTransport.timerRecordType || id.recordName == CloudKitSyncTransport.timerRecordName {
                    snapshot = .deleted
                } else {
                    deletedDeviceIDs.append(id.recordName)
                }
            }
        }

        var changes: SyncChanges {
            lock.withLock { SyncChanges(devices: devices, deletedDeviceIDs: deletedDeviceIDs, snapshot: snapshot) }
        }
    }
}
