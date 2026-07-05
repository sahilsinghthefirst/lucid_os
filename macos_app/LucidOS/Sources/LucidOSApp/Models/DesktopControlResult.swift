// Result types for the macOS desktop-control (window layout) feature.
//
// Pure value types — no AppKit — so they are trivially testable and can be
// surfaced in the dashboard and last-result line.

import Foundation

/// Whether the app currently holds macOS Accessibility permission.
enum AccessibilityStatus: String, Equatable {
    case granted   // AXIsProcessTrusted() == true
    case missing   // enabled but not trusted → user must grant in System Settings
    case unknown   // not checked yet (desktop control never enabled)

    var label: String {
        switch self {
        case .granted: return "Granted"
        case .missing: return "Missing"
        case .unknown: return "Unknown"
        }
    }
}

/// Outcome of attempting to apply a layout to real windows.
enum DesktopControlResult: Equatable {
    /// Desktop control is off — backend/overlay state updated, no windows moved.
    case disabled
    /// Enabled but Accessibility permission is not granted.
    case permissionMissing
    /// Enabled + granted, but no eligible windows were found to move.
    case noWindows
    /// Applied: `moved` windows placed into `regions` target regions.
    /// `moved < regions` means partial success (fewer windows than regions).
    case applied(moved: Int, regions: Int)
    /// Something went wrong (e.g. no target display).
    case failed(String)

    var succeeded: Bool {
        switch self {
        case .applied(let moved, _): return moved > 0
        default: return false
        }
    }

    /// Human-readable line for the overlay / dashboard.
    var summary: String {
        switch self {
        case .disabled:
            return "layout state updated; desktop control off"
        case .permissionMissing:
            return "desktop control on, but Accessibility permission is "
                + "missing — grant it in System Settings ▸ Privacy & "
                + "Security ▸ Accessibility"
        case .noWindows:
            return "desktop control on, but no movable windows were found"
        case .applied(let moved, let regions):
            if moved == regions {
                return "moved \(moved) window\(moved == 1 ? "" : "s") into layout"
            }
            return "moved \(moved) of \(regions) region\(regions == 1 ? "" : "s") "
                + "(partial — open more windows to fill the layout)"
        case .failed(let reason):
            return "desktop control failed: \(reason)"
        }
    }
}
