// Clipboard reading for notes capture.
//
// SAFETY (docs/NOTES_CAPTURE_V0.md): clipboard is the default, safest source.
// V0 does NOT simulate Cmd+C — it only reads the current clipboard text, and
// only when the user issues a notes command. No typing, no clicking, no
// clipboard mutation. Selected-text capture (simulated copy with
// save/restore) is deferred.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit

/// Seam so OverlayState/tests don't depend on NSPasteboard directly.
protocol ClipboardReading: Sendable {
    /// Current clipboard text, or nil if empty / not text.
    func readText() -> String?
    /// Frontmost app name (the note's source), if available.
    func frontmostAppName() -> String?
}

struct ClipboardService: ClipboardReading {
    func readText() -> String? {
        let text = NSPasteboard.general.string(forType: .string)
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }

    func frontmostAppName() -> String? {
        // The overlay is non-activating, so the user's app stays frontmost.
        NSWorkspace.shared.frontmostApplication?.localizedName
    }
}
