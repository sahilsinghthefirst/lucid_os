// Command hotkey: opens command mode. Option+Space, Esc to dismiss.
//
// Two layers:
//   1. A true GLOBAL hotkey (Carbon RegisterEventHotKey) so Option+Space
//      works while Chrome/VS Code/Terminal/etc. are focused.
//   2. A LOCAL NSEvent monitor for Esc (dismiss) and as an Option+Space
//      fallback while the overlay itself is key — useful if global
//      registration fails or conflicts.
//
// The reported HotkeyStatus lands on OverlayState for the dashboard.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit

@MainActor
final class HotkeyService {
    private let state: OverlayState
    private let onActivateCommand: () -> Void
    private var localMonitor: Any?
    private let globalHotkey = GlobalHotkey()

    init(state: OverlayState, onActivateCommand: @escaping () -> Void) {
        self.state = state
        self.onActivateCommand = onActivateCommand
    }

    func start() {
        // 1) Global Option+Space.
        let registered = globalHotkey.register { [weak self] in
            self?.onActivateCommand()
        }

        // 2) Local monitor: Esc always dismisses; Option+Space also works
        // while the overlay is key (and is the fallback if global failed).
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {  // Esc
                self.state.dismissToPassive()
                return nil
            }
            if event.modifierFlags.contains(.option), event.keyCode == 49 {
                self.onActivateCommand()
                return nil
            }
            return event
        }

        state.hotkeyStatus = registered ? .registered : .localOnlyFallback
    }

    func stop() {
        globalHotkey.unregister()
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }
}
