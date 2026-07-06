// App delegate: owns the overlay window controller and app-level lifecycle.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayController: OverlayWindowController?
    private var hotkeyService: HotkeyService?

    // Single shared state object for the whole overlay UI. Backend comes
    // from settings: mock (default) or HTTP to the local Python server
    // (docs/LOCAL_BACKEND_IPC.md).
    private let state = OverlayState()
    private let backendMode = BackendMode.fromSettings()
    private lazy var backend: BackendClient = makeBackendClient(mode: backendMode)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Accessory: no Dock icon, no menu bar takeover — the overlay
        // floats over whatever the user is doing.
        NSApp.setActivationPolicy(.accessory)

        let controller = OverlayWindowController(state: state, backend: backend)
        controller.show()
        overlayController = controller

        // Global Option+Space brings the overlay into command mode from any
        // app and focuses the prompt without permanently stealing activation.
        let hotkeys = HotkeyService(state: state) { [weak controller] in
            controller?.activateForCommand()
        }
        hotkeys.start()
        hotkeyService = hotkeys

        // Desktop control: services wired here (Mac-only). The master switch
        // stays OFF until the user enables it in the dashboard; no
        // Accessibility prompt happens at launch (docs/SAFETY_MODEL.md).
        state.desktopController = WindowLayoutExecutor(
            permission: AccessibilityPermissionService(),
            discovery: WindowDiscoveryService()
        )
        state.refreshDesktopControlStatus()

        // Clipboard reader for notes capture (read-only; no Cmd+C simulation).
        state.clipboard = ClipboardService()

        state.backendLabel = backendMode.label
        Task {
            await state.refreshStatus(from: backend)
            await state.loadProfiles(from: backend)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyService?.stop()
    }
}
