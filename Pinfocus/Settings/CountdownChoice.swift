import Foundation

/// How many seconds before the end of a phase the tick plays and the pointer countdown shows (#75).
enum CountdownLength: Int, Codable, CaseIterable, Sendable {
    case five = 5
    case ten = 10

    var seconds: Int { rawValue }
}

/// The three-way Off | 5 sec | 10 sec control for the tick and for the pointer countdown in Settings › Sounds.
/// It reads and writes the two stored settings behind each (on/off and length), so turning one off keeps
/// the length for the next time it is on.
enum CountdownChoice: CaseIterable, Sendable {
    case off
    case five
    case ten

    init(enabled: Bool, length: CountdownLength) {
        guard enabled else {
            self = .off
            return
        }
        switch length {
        case .five: self = .five
        case .ten: self = .ten
        }
    }

    /// The length to switch on with; nil for off.
    var length: CountdownLength? {
        switch self {
        case .off: nil
        case .five: .five
        case .ten: .ten
        }
    }

    /// The segment's label: "Off", "5 sec", "10 sec".
    var shortName: String {
        length.map { "\($0.seconds) sec" } ?? "Off"
    }

    /// What VoiceOver says for the segment: "Off", "5 seconds", "10 seconds".
    var spokenName: String {
        length.map { "\($0.seconds) seconds" } ?? "Off"
    }
}

extension SettingsStore {
    /// Settings › Sounds' Off | 5 sec | 10 sec control for the tick.
    var tickChoice: CountdownChoice {
        get { CountdownChoice(enabled: tickEnabled, length: tickSeconds) }
        set {
            // The length first, so whatever follows the switch sees the new length when it turns on.
            if let length = newValue.length { tickSeconds = length }
            tickEnabled = newValue != .off
        }
    }

    /// Settings › Sounds' Off | 5 sec | 10 sec control for the pointer countdown.
    var pointerCountdownChoice: CountdownChoice {
        get { CountdownChoice(enabled: pointerCountdownEnabled, length: pointerCountdownSeconds) }
        set {
            if let length = newValue.length { pointerCountdownSeconds = length }
            pointerCountdownEnabled = newValue != .off
        }
    }
}
