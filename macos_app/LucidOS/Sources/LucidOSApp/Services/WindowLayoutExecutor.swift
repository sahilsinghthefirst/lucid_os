// Applies a LucidOS layout preset to real macOS windows.
//
// This is the ONLY component that moves windows, and only when:
//   1. Desktop Control is enabled (DesktopControlSettings.enabled), AND
//   2. Accessibility permission is granted.
// It never launches, closes, minimizes, or deletes anything, never types,
// and never clicks (docs/SAFETY_MODEL.md). It only sets window position/size.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import ApplicationServices

/// What OverlayState / the dashboard talk to. A protocol so tests can inject
/// a spy and so OverlayState needn't depend on AppKit directly.
@MainActor
protocol DesktopController: AnyObject {
    var accessibilityStatus: AccessibilityStatus { get }
    var targetDisplaySummary: String { get }
    /// Passive permission refresh (no prompt) for the dashboard.
    func refreshAccessibilityStatus()
    /// Show the system permission prompt — call only when the user enables.
    func requestPermission()
    /// Apply a layout preset to real windows (respecting the safety gate).
    func apply(preset: String) async -> DesktopControlResult
}

@MainActor
final class WindowLayoutExecutor: DesktopController {

    private let permission: AccessibilityChecking
    private let discovery: WindowDiscovering
    private let mapper: LayoutRegionMapper
    private let classifier = WindowRoleClassifier()
    private let isEnabled: () -> Bool

    /// Reserve this much of the screen top for the overlay's passive bar so
    /// moved windows never sit directly under it.
    private let topSafeMargin: CGFloat = 44

    init(
        permission: AccessibilityChecking,
        discovery: WindowDiscovering,
        mapper: LayoutRegionMapper = LayoutRegionMapper(),
        isEnabled: @escaping () -> Bool = { DesktopControlSettings.enabled }
    ) {
        self.permission = permission
        self.discovery = discovery
        self.mapper = mapper
        self.isEnabled = isEnabled
    }

    // MARK: - DesktopController

    var accessibilityStatus: AccessibilityStatus {
        guard isEnabled() else { return .unknown }
        return permission.isTrusted() ? .granted : .missing
    }

    var targetDisplaySummary: String {
        guard let screen = Self.targetScreen() else { return "no display" }
        let f = screen.frame
        return "\(screen.localizedName) \(Int(f.width))×\(Int(f.height))"
    }

    func refreshAccessibilityStatus() { /* computed on read; nothing cached */ }

    func requestPermission() {
        permission.promptForPermission()
    }

    func apply(preset: String) async -> DesktopControlResult {
        // Gate 1: master switch. No discovery, no AX, nothing.
        guard isEnabled() else { return .disabled }
        // Gate 2: permission.
        guard permission.isTrusted() else { return .permissionMissing }
        // Target the same screen the overlay uses.
        guard let screen = Self.targetScreen() else {
            return .failed("no target display")
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let windows = discovery.visibleWindows(excludingPID: ownPID)
        guard !windows.isEmpty else { return .noWindows }

        let bounds = Self.accessibilityBounds(for: screen, topMargin: topSafeMargin)
        let regions = mapper.regions(for: preset, in: bounds)
        guard !regions.isEmpty else { return .failed("no regions for preset") }

        // Focus emphasizes the app the user is actually working in: the
        // non-activating overlay leaves the user's real app frontmost, so put
        // its window first — otherwise focus would grab the leftmost window
        // (docs/VIEWING_PROFILES.md). Other presets keep discovery order.
        let ordered = Self.windowsEmphasizingFrontmost(
            windows, preset: preset,
            frontmostApp: NSWorkspace.shared.frontmostApplication?.localizedName
        )

        // Deterministic role-based assignment: classify each window, then map
        // roles → regions per the preset (e.g. coding: terminal|editor|docs).
        // Positional — a region with no assigned window is left empty
        // (partial layout), extra windows are left untouched.
        let roles = ordered.map { classifier.role(app: $0.appName, title: $0.title) }
        let preferences = ProfileLayoutPlan.regionPreferences(
            for: preset, regionCount: regions.count
        )
        let assignment = WindowAssignment.assign(
            roles: roles, regionPreferences: preferences
        )

        var moved = 0
        for (regionIndex, windowIndex) in assignment.enumerated() {
            guard let windowIndex else { continue }
            if Self.setFrame(regions[regionIndex], on: ordered[windowIndex].element) {
                moved += 1
            }
        }
        return .applied(moved: moved, regions: regions.count)
    }

    // MARK: - Window ordering

    /// For the single-region `focus` preset, move the frontmost app's window to
    /// the front so "focus mode" foregrounds what the user is working in rather
    /// than the leftmost window. All other presets are returned unchanged, so
    /// role-based assignment is unaffected. Pure/deterministic — unit-tested.
    nonisolated static func windowsEmphasizingFrontmost(
        _ windows: [DiscoveredWindow], preset: String, frontmostApp: String?
    ) -> [DiscoveredWindow] {
        guard preset == "focus", let front = frontmostApp,
              let index = windows.firstIndex(where: { $0.appName == front }),
              index != 0
        else { return windows }
        var reordered = windows
        reordered.insert(reordered.remove(at: index), at: 0)
        return reordered
    }

    // MARK: - Geometry

    /// The screen the overlay targets: the widest attached screen (a 32:9
    /// XREAL mode beats any laptop panel), falling back to main.
    static func targetScreen() -> NSScreen? {
        NSScreen.screens.max(by: { $0.frame.width < $1.frame.width })
            ?? NSScreen.main
    }

    /// The usable target area for `screen`, converted from Cocoa
    /// (bottom-left origin) to CoreGraphics/Accessibility (top-left origin)
    /// global coordinates, with the overlay's top strip removed.
    ///
    /// AX window positions live in the CG global space whose origin is the
    /// top-left of the *primary* display and whose y grows downward; NSScreen
    /// frames use Cocoa's bottom-left origin with y growing upward. The flip
    /// pivots around the primary display's height.
    static func accessibilityBounds(
        for screen: NSScreen, topMargin: CGFloat
    ) -> CGRect {
        // visibleFrame excludes the menu bar and Dock (Cocoa coords).
        var area = screen.visibleFrame
        // Remove a strip at the *top* for the passive bar. In Cocoa coords the
        // top edge is maxY, so shrink height from the top by lowering it.
        area.size.height = max(0, area.size.height - topMargin)
        area.origin.y = screen.visibleFrame.origin.y  // keep bottom anchored

        let primaryHeight = (NSScreen.screens.first ?? screen).frame.height
        let flippedY = primaryHeight - area.origin.y - area.size.height
        return CGRect(
            x: area.origin.x, y: flippedY,
            width: area.size.width, height: area.size.height
        )
    }

    /// Set a window's position and size via AX. Returns whether both writes
    /// succeeded. Read-free of any other capability.
    @discardableResult
    static func setFrame(_ rect: CGRect, on window: AXUIElement) -> Bool {
        var position = CGPoint(x: rect.minX, y: rect.minY)
        var size = CGSize(width: rect.width, height: rect.height)
        guard
            let positionValue = AXValueCreate(.cgPoint, &position),
            let sizeValue = AXValueCreate(.cgSize, &size)
        else { return false }

        // Set size first, then position: some apps clamp position against the
        // old size otherwise.
        let sizeError = AXUIElementSetAttributeValue(
            window, kAXSizeAttribute as CFString, sizeValue
        )
        let posError = AXUIElementSetAttributeValue(
            window, kAXPositionAttribute as CFString, positionValue
        )
        return sizeError == .success && posError == .success
    }
}
