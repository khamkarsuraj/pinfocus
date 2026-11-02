import Foundation

/// Namespace for the first-launch flow (FR-26 to FR-29). Implemented in M5.
///
/// Step 5 ("Place your first pin") reflects the all-displays default decided in #14: a pin appears
/// on every connected display, the user drags the one in front of them where they want it, and the
/// copy reads "Your timer is pinned on every display. Drag it anywhere. Prefer one screen? Turn off
/// All displays in the menu bar." The menu bar chip is highlighted at the same time.
enum Onboarding {}
