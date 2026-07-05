// Global command hotkey via Carbon RegisterEventHotKey.
//
// Why Carbon and not CGEventTap: RegisterEventHotKey is the lightweight,
// native way to get a system-wide hotkey WITHOUT Input Monitoring / an event
// tap (which would need Accessibility/Input-Monitoring permission and can see
// every keystroke). We only ask the OS to notify us for one specific combo —
// no keylogging surface. Justified in docs/MACOS_OVERLAY_PLAN.md; no new
// third-party dependency needed.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import Carbon.HIToolbox

@MainActor
final class GlobalHotkey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    // The Carbon event handler is a C function pointer that cannot capture
    // context, so the fire closure lives in a process-global. It is written
    // and read only on the main thread — Carbon delivers hot-key events on
    // the main run loop — so `assumeIsolated` below is sound.
    nonisolated(unsafe) private static var fireHandler: (() -> Void)?

    /// Register the global hotkey. Returns whether registration succeeded.
    /// Defaults to Option+Space.
    func register(
        keyCode: UInt32 = UInt32(kVK_Space),
        modifiers: UInt32 = UInt32(optionKey),
        onFire: @escaping () -> Void
    ) -> Bool {
        GlobalHotkey.fireHandler = onFire

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, _, _) -> OSStatus in
                // Delivered on the main thread by the Carbon dispatcher.
                MainActor.assumeIsolated { GlobalHotkey.fireHandler?() }
                return noErr
            },
            1, &eventSpec, nil, &handlerRef
        )
        guard installStatus == noErr else {
            GlobalHotkey.fireHandler = nil
            return false
        }

        let hotKeyID = EventHotKeyID(
            signature: OSType(0x4C43_4453),  // 'LCDS'
            id: 1
        )
        let registerStatus = RegisterEventHotKey(
            keyCode, modifiers, hotKeyID,
            GetApplicationEventTarget(), 0, &hotKeyRef
        )
        if registerStatus != noErr {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        GlobalHotkey.fireHandler = nil
    }
}
