// The always-on-top transparent overlay panel.
//
// NSPanel (not NSWindow) because panels can become key without activating
// the app, which keeps the user's real work app focused while they type
// into the prompt box.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION — window level/collection behavior
// must be confirmed against real macOS, and on the XREAL display in both
// extended-desktop and ultrawide modes.

import AppKit

final class OverlayPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            // .nonactivatingPanel: clicking the overlay must not steal
            // activation from the app the user is working in.
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        // Float above normal windows but below screen savers/system UI.
        level = .statusBar

        // Visible on every Space and in Mission Control-adjacent contexts;
        // full-screen behavior on the XREAL display needs hardware testing.
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
        ]

        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    // Allow the prompt box to receive keystrokes even though the panel is
    // non-activating.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
