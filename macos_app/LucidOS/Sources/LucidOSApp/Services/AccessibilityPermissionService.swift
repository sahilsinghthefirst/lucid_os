// Accessibility permission checking for desktop control.
//
// SAFETY: never prompts at launch. `currentStatus()` is a passive check
// (AXIsProcessTrusted, no prompt). `requestPermission()` — which shows the
// system prompt and opens System Settings — is called ONLY when the user
// turns Desktop Control on (docs/SAFETY_MODEL.md).
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import ApplicationServices
import Foundation

/// Seam so the executor and tests don't depend on the real AX subsystem.
protocol AccessibilityChecking {
    /// Passive check — must NOT show a prompt.
    func isTrusted() -> Bool
    /// Show the system permission prompt (used only on enable).
    func promptForPermission()
}

struct AccessibilityPermissionService: AccessibilityChecking {

    func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    func promptForPermission() {
        // kAXTrustedCheckOptionPrompt shows the system dialog and adds the
        // app to the Accessibility list (unchecked) if not present. This is
        // the ONE place we pass the prompt option. On current SDKs the
        // constant is a CFString, bridged to String for the options dict.
        let promptKey = kAXTrustedCheckOptionPrompt as String
        let options = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// User-facing instructions when permission is missing.
    static let instructions =
        "Open System Settings ▸ Privacy & Security ▸ Accessibility, enable "
        + "LucidOS, then toggle Desktop Control off and on again (macOS may "
        + "require relaunching the app)."
}
