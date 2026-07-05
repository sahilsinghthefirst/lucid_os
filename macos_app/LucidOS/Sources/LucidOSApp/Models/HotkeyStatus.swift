// Status of the command hotkey (Option+Space), surfaced in the dashboard.

import Foundation

enum HotkeyStatus: String, Equatable {
    /// Global hotkey registered — works from any focused app.
    case registered
    /// Registration attempted but failed (e.g. another app owns the combo).
    case failed
    /// Global hotkey not available on this system/config.
    case unavailable
    /// Global registration failed; the local monitor still handles the
    /// shortcut while the overlay itself is focused.
    case localOnlyFallback

    var label: String {
        switch self {
        case .registered: return "Global (Option+Space)"
        case .failed: return "Failed"
        case .unavailable: return "Unavailable"
        case .localOnlyFallback: return "Local only (overlay focused)"
        }
    }

    var isGlobal: Bool { self == .registered }
}
