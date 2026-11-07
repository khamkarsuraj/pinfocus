import Foundation

/// The sounds shipped in the app bundle: the three phase-end sounds (FR-22, each under 3 s) and the
/// 70 ms tick for the last 10 seconds (#43). Files are `Resources/Sounds/<fileName>.m4a`; origin and
/// licence in `Resources/Sounds/LICENSES.md`; the generator is `Tools/generate_sounds.py`.
enum BundledSound: String, CaseIterable, Sendable {
    case bell
    case chime
    case singingBowl
    case tick

    /// The sounds a user can pick for a phase end; the tick is not one of them.
    static let phaseEndSounds: [BundledSound] = [.bell, .chime, .singingBowl]

    var fileName: String {
        switch self {
        case .bell: "bell"
        case .chime: "chime"
        case .singingBowl: "singing-bowl"
        case .tick: "tick"
        }
    }

    var displayName: String {
        switch self {
        case .bell: "Bell"
        case .chime: "Chime"
        case .singingBowl: "Singing bowl"
        case .tick: "Tick"
        }
    }

    /// The file in the app bundle, or nil when the bundle is missing it (a build problem, not a runtime one).
    var url: URL? {
        Self.bundle.url(forResource: fileName, withExtension: "m4a")
    }

    /// The app bundle, also when the caller is the test bundle loaded into the app.
    static let bundle = Bundle(for: BundleToken.self)
}

private final class BundleToken {}

extension SoundChoice {
    /// The bundled file behind the choice, or nil for `.none`.
    var bundledSound: BundledSound? {
        switch self {
        case .bell: .bell
        case .chime: .chime
        case .singingBowl: .singingBowl
        case .none: nil
        }
    }

    var displayName: String {
        bundledSound?.displayName ?? "None"
    }
}
