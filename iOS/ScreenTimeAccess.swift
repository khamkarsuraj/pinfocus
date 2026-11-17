import Combine
import FamilyControls
import Foundation
import os

/// Screen Time access for this device's own user (#117): the shield cannot be applied without it. Asked for
/// once with the system dialog; "denied" can only be undone in Settings › Screen Time.
@MainActor
final class ScreenTimeAccess: ObservableObject {
    @Published private(set) var status: AuthorizationStatus
    private var cancellable: AnyCancellable?
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "ScreenTime")

    init() {
        status = AuthorizationCenter.shared.authorizationStatus
        cancellable = AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in self?.status = status }
    }

    var isApproved: Bool { status == .approved }
    var isDenied: Bool { status == .denied }

    /// The system dialog, once. The simulator and "Designed for iPad" on a Mac refuse; the screen says so.
    func requestIfNeeded() {
        guard status == .notDetermined else { return }
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            } catch {
                logger.error("Screen Time access: \(error, privacy: .public)")
            }
            status = AuthorizationCenter.shared.authorizationStatus
        }
    }
}
