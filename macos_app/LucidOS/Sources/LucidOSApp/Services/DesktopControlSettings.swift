// Desktop-control on/off setting, persisted in UserDefaults.
//
// SAFETY (docs/SAFETY_MODEL.md): this is the master gate for LucidOS moving
// real windows. It defaults to **off** and is only ever turned on by an
// explicit user action in the dashboard. Nothing about window control runs
// while this is false, and enabling it is what triggers the (only) request
// for Accessibility permission.

import Foundation

enum DesktopControlSettings {
    private static let defaults = UserDefaults.standard
    private static let enabledKey = "lucidos.desktopControlEnabled"

    /// Master switch. Defaults to false; never flipped on implicitly.
    static var enabled: Bool {
        get { defaults.bool(forKey: enabledKey) }  // absent → false
        set { defaults.set(newValue, forKey: enabledKey) }
    }

    /// Warning shown next to the toggle when it is on.
    static let warningText =
        "When enabled, LucidOS may move and resize visible windows for "
        + "layout commands. It never closes, minimizes, or deletes windows, "
        + "and never types or clicks."
}
