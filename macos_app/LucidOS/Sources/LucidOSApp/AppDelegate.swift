// App delegate: owns the overlay window controller and app-level lifecycle.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayController: OverlayWindowController?
    private var hotkeyService: HotkeyService?

    // Single shared state object for the whole overlay UI. The mock backend
    // is the only data source in this sprint (docs/MACOS_OVERLAY_PLAN.md).
    private let state = OverlayState()
    private let backend: BackendClient = MockBackendClient()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Accessory: no Dock icon, no menu bar takeover — the overlay
        // floats over whatever the user is doing.
        NSApp.setActivationPolicy(.accessory)

        let controller = OverlayWindowController(state: state, backend: backend)
        controller.show()
        overlayController = controller

        let hotkeys = HotkeyService(state: state)
        hotkeys.start()
        hotkeyService = hotkeys

        Task { await state.refreshStatus(from: backend) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyService?.stop()
    }
}
