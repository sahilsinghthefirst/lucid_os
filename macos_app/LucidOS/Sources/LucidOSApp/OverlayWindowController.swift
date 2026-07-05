// Owns the overlay panel and hosts the SwiftUI overlay root inside it.
//
// Placement strategy (docs/MACOS_OVERLAY_PLAN.md): the overlay tracks the
// screen the user designates as the workspace display (the XREAL glasses
// when connected, otherwise the main display) and sizes itself to that
// screen's full frame; the SwiftUI layer positions its own content so the
// visible chrome stays small and out of the work area.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import SwiftUI

@MainActor
final class OverlayWindowController {
    private let panel: OverlayPanel
    private let state: OverlayState

    init(state: OverlayState, backend: BackendClient) {
        self.state = state

        let screenFrame = Self.workspaceScreen()?.frame ?? .zero
        panel = OverlayPanel(contentRect: screenFrame)

        let root = RootOverlayView()
            .environmentObject(state)
            .environment(\.backendClient, backend)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: screenFrame.size)
        panel.contentView = hosting

        // Follow display changes (glasses plugged in/out, ultrawide mode
        // toggled on the glasses changes the resolution).
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Delivered on the main queue (queue: .main above), so it is safe
            // to assume main-actor isolation for the @MainActor reposition call.
            MainActor.assumeIsolated { self?.repositionToWorkspaceScreen() }
        }
    }

    func show() {
        repositionToWorkspaceScreen()
        panel.orderFrontRegardless()
    }

    /// Bring the overlay into command mode and focus its prompt box. The
    /// panel is non-activating, so making it key lets the prompt receive
    /// keystrokes WITHOUT activating LucidOS as the frontmost app — when the
    /// user dismisses (Esc), keyboard focus returns to their previous app.
    func activateForCommand() {
        state.openCommandMode()
        panel.makeKeyAndOrderFront(nil)
    }

    func repositionToWorkspaceScreen() {
        guard let screen = Self.workspaceScreen() else { return }
        panel.setFrame(screen.frame, display: true)
        state.currentDisplayDescription = Self.describe(screen: screen)
    }

    /// The screen the overlay should live on.
    ///
    /// V1 heuristic: prefer the widest attached screen (a 32:9 XREAL
    /// ultrawide mode is wider than any laptop panel); fall back to main.
    /// TODO(mac stage): make this a user setting and detect the XREAL
    /// display by name/vendor where macOS exposes it.
    static func workspaceScreen() -> NSScreen? {
        NSScreen.screens.max(by: { $0.frame.width < $1.frame.width })
            ?? NSScreen.main
    }

    static func describe(screen: NSScreen) -> String {
        let size = screen.frame.size
        return "\(screen.localizedName) \(Int(size.width))x\(Int(size.height))"
    }
}

// Dependency-injection key so views can reach the backend client without
// singletons; swapped for a real HTTP client in a later sprint.
private struct BackendClientKey: EnvironmentKey {
    static let defaultValue: BackendClient = MockBackendClient()
}

extension EnvironmentValues {
    var backendClient: BackendClient {
        get { self[BackendClientKey.self] }
        set { self[BackendClientKey.self] = newValue }
    }
}
