import Foundation
@testable import PinfocusCore

/// An in-memory store that records every call and can be told to fail.
final class FakeSyncTransport: SyncTransport, @unchecked Sendable {
    struct Failure: LocalizedError {
        let call: String
        var errorDescription: String? { "\(call) failed" }
    }

    private let lock = NSLock()
    private var storedStatus: SyncAccountStatus = .available
    private var storedDevices: [String: SyncDevice] = [:]
    private var storedSnapshot: TimerSnapshot?
    private var storedCalls: [String] = []
    private var storedPending: [SyncChanges] = []
    private var storedFailing: Set<String> = []
    private var storedPrepared = false

    var status: SyncAccountStatus {
        get { lock.withLock { storedStatus } }
        set { lock.withLock { storedStatus = newValue } }
    }

    /// Names of calls that throw: "prepare", "save(device)", "delete", "save(snapshot)", "deleteSnapshot", "fetchChanges".
    var failing: Set<String> {
        get { lock.withLock { storedFailing } }
        set { lock.withLock { storedFailing = newValue } }
    }

    var calls: [String] { lock.withLock { storedCalls } }
    var devices: [String: SyncDevice] { lock.withLock { storedDevices } }
    var snapshot: TimerSnapshot? { lock.withLock { storedSnapshot } }
    var prepared: Bool { lock.withLock { storedPrepared } }

    /// Puts a device in the store without recording a call.
    func seed(_ device: SyncDevice) {
        lock.withLock { storedDevices[device.id] = device }
    }

    /// What the next `fetchChanges()` returns, in order; empty means "no changes".
    func queueChanges(_ changes: SyncChanges) {
        lock.withLock { storedPending.append(changes) }
    }

    private func record(_ call: String) throws {
        try lock.withLock {
            storedCalls.append(call)
            if storedFailing.contains(call) { throw Failure(call: call) }
        }
    }

    func accountStatus() async throws -> SyncAccountStatus {
        try record("accountStatus")
        return status
    }

    func prepare() async throws {
        try record("prepare")
        lock.withLock { storedPrepared = true }
    }

    func save(device: SyncDevice) async throws {
        try record("save(device)")
        lock.withLock { storedDevices[device.id] = device }
    }

    func delete(deviceID: String) async throws {
        try record("delete")
        lock.withLock { _ = storedDevices.removeValue(forKey: deviceID) }
    }

    func save(snapshot: TimerSnapshot) async throws {
        try record("save(snapshot)")
        lock.withLock { storedSnapshot = snapshot }
    }

    func deleteSnapshot() async throws {
        try record("deleteSnapshot")
        lock.withLock { storedSnapshot = nil }
    }

    func fetchChanges() async throws -> SyncChanges {
        try record("fetchChanges")
        return lock.withLock { storedPending.isEmpty ? .none : storedPending.removeFirst() }
    }
}

extension SyncDevice {
    static func mac(_ id: String, name: String = "Mac", lastSeen: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> SyncDevice {
        SyncDevice(id: id, name: name, kind: .mac, model: "Mac15,6", lastSeen: lastSeen, appVersion: "0.2")
    }

    static func phone(_ id: String, name: String = "iPhone", lastSeen: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> SyncDevice {
        SyncDevice(id: id, name: name, kind: .iPhone, model: "iPhone16,1", lastSeen: lastSeen, appVersion: "0.2")
    }
}

extension TimerSnapshot {
    static func running(
        by controller: String,
        name: String = "Mac",
        at now: Date,
        duration: TimeInterval = 25 * 60,
        targets: Set<String> = [],
        reminder: ReminderFrequency = .once,
        phase: TimerPhase = .focus
    ) -> TimerSnapshot {
        TimerSnapshot(
            phase: phase,
            state: .running,
            round: 1,
            roundsPerSet: 4,
            phaseDuration: duration,
            endDate: now.addingTimeInterval(duration),
            pausedRemaining: nil,
            controllerID: controller,
            controllerName: name,
            updatedAt: now,
            targetDeviceIDs: targets,
            reminderFrequency: reminder
        )
    }
}
