// Discovers movable on-screen app windows via the Accessibility API.
//
// SAFETY: read-only discovery. It only *reads* window attributes to build a
// list; it never moves, closes, or minimizes anything (that's the executor,
// and only when enabled). Requires Accessibility permission to return
// anything useful; without it AX calls simply yield nothing.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import AppKit
import ApplicationServices

/// One discovered window plus the AX handle needed to move it later.
struct DiscoveredWindow {
    let appName: String
    let title: String
    let frame: CGRect          // CoreGraphics top-left global coords
    let element: AXUIElement   // kAXWindow, target for position/size
}

protocol WindowDiscovering {
    /// Visible, non-minimized standard windows of regular apps, excluding the
    /// given process id (LucidOS itself).
    func visibleWindows(excludingPID excluded: pid_t) -> [DiscoveredWindow]
}

struct WindowDiscoveryService: WindowDiscovering {

    func visibleWindows(excludingPID excluded: pid_t) -> [DiscoveredWindow] {
        var result: [DiscoveredWindow] = []

        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != excluded {
            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            guard let windows = Self.copyWindows(of: appElement) else { continue }

            let appName = app.localizedName ?? "App \(app.processIdentifier)"
            for window in windows {
                guard Self.isEligible(window) else { continue }
                guard let frame = Self.frame(of: window) else { continue }
                result.append(
                    DiscoveredWindow(
                        appName: appName,
                        title: Self.title(of: window) ?? "",
                        frame: frame,
                        element: window
                    )
                )
            }
        }

        // Deterministic ordering: left-to-right by current x, then app name.
        return result.sorted {
            $0.frame.minX != $1.frame.minX
                ? $0.frame.minX < $1.frame.minX
                : $0.appName < $1.appName
        }
    }

    // MARK: - AX helpers

    private static func copyWindows(of appElement: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(
            appElement, kAXWindowsAttribute as CFString, &value
        )
        guard error == .success, let windows = value as? [AXUIElement] else {
            return nil
        }
        return windows
    }

    private static func isEligible(_ window: AXUIElement) -> Bool {
        // Skip minimized windows.
        if let minimized: Bool = attribute(window, kAXMinimizedAttribute),
           minimized {
            return false
        }
        // Keep only standard windows (skip sheets, popovers, drawers…).
        if let subrole: String = attribute(window, kAXSubroleAttribute),
           subrole != (kAXStandardWindowSubrole as String) {
            return false
        }
        return true
    }

    private static func title(of window: AXUIElement) -> String? {
        attribute(window, kAXTitleAttribute)
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        guard
            let positionValue = rawAXValue(window, kAXPositionAttribute),
            let sizeValue = rawAXValue(window, kAXSizeAttribute)
        else { return nil }

        var point = CGPoint.zero
        var size = CGSize.zero
        guard
            AXValueGetValue(positionValue, .cgPoint, &point),
            AXValueGetValue(sizeValue, .cgSize, &size),
            size.width > 1, size.height > 1
        else { return nil }

        return CGRect(origin: point, size: size)
    }

    /// Generic typed attribute read (String / Bool / NSNumber-bridged).
    private static func attribute<T>(
        _ element: AXUIElement, _ name: String
    ) -> T? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(
            element, name as CFString, &value
        )
        guard error == .success else { return nil }
        return value as? T
    }

    /// Read an attribute that is an AXValue (position/size).
    private static func rawAXValue(
        _ element: AXUIElement, _ name: String
    ) -> AXValue? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(
            element, name as CFString, &value
        )
        guard error == .success, let cf = value else { return nil }
        // AXValue is a CF type; verify then force-cast.
        guard CFGetTypeID(cf) == AXValueGetTypeID() else { return nil }
        return (cf as! AXValue)
    }
}
