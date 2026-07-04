// User settings for the overlay, persisted via UserDefaults.
//
// Deliberately tiny in this sprint; grows alongside the settings UI.
// Never store secrets here — API keys stay in the keychain/environment on
// the backend side (docs/SAFETY_MODEL.md).

import Foundation

struct OverlaySettings {
    private static let defaults = UserDefaults.standard

    private enum Keys {
        static let backendPort = "lucidos.backendPort"
        static let backendMode = "lucidos.backendMode"
        static let preferWidestScreen = "lucidos.preferWidestScreen"
    }

    /// "mock" (default) or "http" — see BackendMode.fromSettings().
    static var backendModeName: String {
        get { defaults.string(forKey: Keys.backendMode) ?? "mock" }
        set { defaults.set(newValue, forKey: Keys.backendMode) }
    }

    /// Port the future HTTPBackendClient will connect to on 127.0.0.1.
    static var backendPort: Int {
        get {
            let value = defaults.integer(forKey: Keys.backendPort)
            return value == 0 ? 4517 : value  // default LucidOS port
        }
        set { defaults.set(newValue, forKey: Keys.backendPort) }
    }

    /// Whether the overlay auto-targets the widest screen (XREAL heuristic).
    static var preferWidestScreen: Bool {
        get {
            defaults.object(forKey: Keys.preferWidestScreen) as? Bool ?? true
        }
        set { defaults.set(newValue, forKey: Keys.preferWidestScreen) }
    }
}
