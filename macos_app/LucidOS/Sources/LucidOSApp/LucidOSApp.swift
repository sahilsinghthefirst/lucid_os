// LucidOS overlay app entry point.
//
// The overlay is an ordinary macOS window layered over the desktop — on an
// XREAL One-series display it simply renders on the same 32:9 virtual
// monitor. It is NOT a native XREAL app (docs/V1_SCOPE.md).
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION — cannot compile or run in Linux CI.

import SwiftUI

@main
struct LucidOSApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The overlay itself is an NSPanel owned by OverlayWindowController
        // (created in AppDelegate), not a SwiftUI WindowGroup: WindowGroup
        // windows cannot easily opt out of activation, the Dock, and Cmd-Tab
        // the way the overlay must. Settings is the only SwiftUI scene.
        Settings {
            SettingsPlaceholderView()
        }
    }
}

/// Placeholder settings pane; real settings UI is a later sprint.
struct SettingsPlaceholderView: View {
    var body: some View {
        Text("LucidOS settings — coming in a later sprint")
            .padding(24)
            .frame(width: 360)
    }
}
