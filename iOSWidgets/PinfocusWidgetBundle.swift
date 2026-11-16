import SwiftUI
import WidgetKit

/// The extension that draws the Live Activity (#108). No home-screen widgets in v0.2.
@main
struct PinfocusWidgetBundle: WidgetBundle {
    var body: some Widget {
        PinfocusLiveActivity()
    }
}
