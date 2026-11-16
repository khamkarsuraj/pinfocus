import Combine
import Foundation
import os

/// Drives Sync on one device (#104): registers the device in the shared store, publishes the timer when
/// this device controls it, pulls what the others wrote, and keeps a local cache so the UI has something to
/// show before the store answers.
///
/// Every store call goes through one serial queue, so a register never races a publish and a slow fetch
/// never reorders a write. Failures are logged and surfaced as `lastError`; nothing here can delay or block
/// the local timer, which never waits on this object.
@MainActor
public final class SyncEngine: ObservableObject {
    /// Every device known to the store, this one included, by name.
    @Published public private(set) var devices: [SyncDevice]
    /// The latest timer written by any controller, this device included.
    @Published public private(set) var snapshot: TimerSnapshot?
    /// Nil until `start()` has asked.
    @Published public private(set) var accountStatus: SyncAccountStatus?
    /// The last store failure, in the user's words; nil after the next success.
    @Published public private(set) var lastError: String?
    /// True between `start()` and `stop()`.
    @Published public private(set) var isActive = false

    public private(set) var thisDevice: SyncDevice
    /// How often the device's `lastSeen` is refreshed and the store re-read while active.
    public var heartbeatInterval: TimeInterval = 60 * 60
    /// Rapid timer changes (start, then skip) collapse into one write.
    public var publishDelay: TimeInterval = 0.3
    /// Re-reads the store this often while active, in case a silent push never arrives. Nil polls never.
    public var pollInterval: TimeInterval? {
        didSet { restartPolling() }
    }

    private let makeTransport: @Sendable () -> any SyncTransport
    private lazy var transport: any SyncTransport = makeTransport()
    private let cache: any SyncCache
    private let now: @MainActor () -> Date
    private var queue: Task<Void, Never>?
    private var publishTask: Task<Void, Never>?
    private var pendingSnapshot: TimerSnapshot?
    private var heartbeat: Task<Void, Never>?
    private var poller: Task<Void, Never>?
    private let logger = Logger(subsystem: "app.pinfocus", category: "Sync")

    /// `transport` is called once, on the first store call, so a build without iCloud never touches CloudKit
    /// until Sync is turned on. `device.id` should be `cache.deviceID`.
    public init(
        transport: @escaping @Sendable () -> any SyncTransport,
        cache: any SyncCache,
        device: SyncDevice,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        makeTransport = transport
        self.cache = cache
        self.now = now
        thisDevice = device
        devices = cache.devices
        snapshot = cache.snapshot
    }

    // MARK: - Reading

    public var otherDevices: [SyncDevice] {
        devices.filter { $0.id != thisDevice.id }
    }

    public func devices(of kind: SyncDevice.Kind) -> [SyncDevice] {
        otherDevices.filter { $0.kind == kind }
    }

    /// The snapshot another device controls and aimed at this one, if any.
    public var followedSnapshot: TimerSnapshot? {
        guard let snapshot, snapshot.controllerID != thisDevice.id, snapshot.targets(thisDevice.id) else { return nil }
        return snapshot
    }

    // MARK: - Lifecycle

    /// Checks the account, prepares the store, registers this device and pulls everything. Then refreshes
    /// every `heartbeatInterval` until `stop()`.
    public func start() {
        guard !isActive else { return }
        isActive = true
        enqueue("start") { [self] in
            let status = try await transport.accountStatus()
            accountStatus = status
            guard status == .available else { return }
            try await transport.prepare()
            try await register()
            try await pull()
        }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                let interval = self?.heartbeatInterval ?? 60 * 60
                try? await Task.sleep(for: .seconds(interval))
                guard let self, isActive, !Task.isCancelled else { return }
                enqueue("heartbeat") { [self] in
                    try await register()
                    try await pull()
                }
            }
        }
        restartPolling()
    }

    private func restartPolling() {
        poller?.cancel()
        poller = nil
        guard isActive, let interval = pollInterval else { return }
        poller = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard let self, isActive, !Task.isCancelled else { return }
                refresh()
            }
        }
    }

    /// Leaves the store: this device's record goes, and so does the timer if this device controls it, so
    /// followers and phones stop showing it. The cached device list stays for the next time Sync is on.
    public func stop() {
        guard isActive else { return }
        isActive = false
        heartbeat?.cancel()
        heartbeat = nil
        poller?.cancel()
        poller = nil
        publishTask?.cancel()
        publishTask = nil
        pendingSnapshot = nil
        if snapshot?.controllerID == thisDevice.id {
            snapshot = nil
            cache.snapshot = nil
            enqueue("stop: timer") { [self] in try await transport.deleteSnapshot() }
        }
        enqueue("stop: device") { [self] in try await transport.delete(deviceID: thisDevice.id) }
    }

    /// Re-reads the store: on a push, on wake, on coming to the foreground.
    public func refresh() {
        guard isActive else { return }
        enqueue("refresh") { [self] in try await pull() }
    }

    /// Writes `snapshot` after `publishDelay`, dropping any earlier one still waiting. Shown locally at once.
    public func publish(_ snapshot: TimerSnapshot) {
        guard isActive else { return }
        self.snapshot = snapshot
        cache.snapshot = snapshot
        pendingSnapshot = snapshot
        publishTask?.cancel()
        publishTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(publishDelay))
            guard !Task.isCancelled, let pending = pendingSnapshot else { return }
            pendingSnapshot = nil
            enqueue("publish") { [self] in try await transport.save(snapshot: pending) }
        }
    }

    /// Settings › Sync "Remove": forgets a device, in the store and in the list.
    public func remove(deviceID: String) {
        devices.removeAll { $0.id == deviceID }
        cache.devices = devices
        enqueue("remove") { [self] in try await transport.delete(deviceID: deviceID) }
    }

    /// Waits for every queued store call. For tests.
    public func flush() async {
        for _ in 0..<10 {
            let publish = publishTask
            let work = queue
            _ = await publish?.value
            _ = await work?.value
            if publish == publishTask, work == queue { return }
        }
    }

    // MARK: - Store calls

    private func register() async throws {
        thisDevice.lastSeen = now()
        try await transport.save(device: thisDevice)
        apply(SyncChanges(devices: [thisDevice]))
    }

    private func pull() async throws {
        apply(try await transport.fetchChanges())
    }

    private func apply(_ changes: SyncChanges) {
        var byID = devices.reduce(into: [String: SyncDevice]()) { $0[$1.id] = $1 }
        for device in changes.devices {
            byID[device.id] = device
        }
        for id in changes.deletedDeviceIDs {
            byID.removeValue(forKey: id)
        }
        devices = byID.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        cache.devices = devices

        switch changes.snapshot {
        case .unchanged:
            break
        case .updated(let remote):
            // A write of ours still on its way out is newer than anything the store has.
            if let current = snapshot, current.updatedAt > remote.updatedAt { break }
            snapshot = remote
            cache.snapshot = remote
        case .deleted:
            if pendingSnapshot == nil {
                snapshot = nil
                cache.snapshot = nil
            }
        }
    }

    /// Runs `work` after everything queued before it. A failure is recorded and does not stop later work.
    private func enqueue(_ name: String, _ work: @escaping @MainActor () async throws -> Void) {
        let previous = queue
        queue = Task { @MainActor [weak self] in
            _ = await previous?.value
            guard let self else { return }
            do {
                try await work()
                lastError = nil
            } catch {
                lastError = error.localizedDescription
                logger.error("\(name, privacy: .public) failed: \(error, privacy: .public)")
            }
        }
    }
}
