#if DIRECT_DISTRIBUTION
import Sparkle

/// Software updates for the direct-download build, through Sparkle. Compiled only when
/// `DIRECT_DISTRIBUTION` is set (the `PinfocusDirect` project); the App Store build has no update code,
/// no Sparkle and no network entitlement, because the App Store delivers its updates.
///
/// The schedule lives in `Direct/Info.plist`: automatic checks are on from the first launch and run once
/// a day, including shortly after launch when the last check is more than a day old. Sparkle shows its
/// own window when there is an update, where it can be installed, postponed or skipped.
@MainActor
final class UpdateController {
    private let controller = SPUStandardUpdaterController(
        startingUpdater: false,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    /// Starts the daily schedule. Called once, after the chip and pins are up.
    func start() {
        controller.startUpdater()
    }

    /// "Check for Updates…" in the chip's menu: checks now and always reports the result.
    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
#endif
