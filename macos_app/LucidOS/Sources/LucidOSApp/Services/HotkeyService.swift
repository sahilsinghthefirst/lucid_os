// Hotkey placeholder: opens command mode from anywhere.
//
// V1 target binding: Option+Space → OPEN_COMMAND (mirrors the backend's
// normalized input events; Esc → CANCEL is handled in the SwiftUI layer).
//
// This sprint ships a local-monitor placeholder only. A truly global hotkey
// (working while other apps are focused) needs either a Carbon
// RegisterEventHotKey wrapper or an NSEvent global monitor, and global
// monitors require Input Monitoring/Accessibility permission — deferred to
// the permissions pass (docs/MACOS_OVERLAY_PLAN.md).
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit

@MainActor
final class HotkeyService {
    private let state: OverlayState
    private var localMonitor: Any?

    init(state: OverlayState) {
        self.state = state
    }

    func start() {
        // Local monitor: works while the overlay itself is key. Global
        // hotkey is a TODO (see header).
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            guard let self else { return event }
            if event.modifierFlags.contains(.option),
               event.keyCode == 49 {  // 49 = Space
                self.state.openCommandMode()
                return nil  // consume
            }
            if event.keyCode == 53 {  // 53 = Esc
                self.state.dismissToPassive()
                return nil
            }
            return event
        }
    }

    func stop() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }
}
