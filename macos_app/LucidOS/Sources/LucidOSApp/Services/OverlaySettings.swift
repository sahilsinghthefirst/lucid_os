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
    ///
    /// Resolution order (first wins): the `LUCIDOS_BACKEND_MODE` environment
    /// variable, then the persisted UserDefaults value, then "mock". The env
    /// var is the reliable dev switch for a bare `swift run` executable, where
    /// the UserDefaults domain is ambiguous (docs/LOCAL_BACKEND_IPC.md):
    ///   LUCIDOS_BACKEND_MODE=http swift run LucidOSApp
    static var backendModeName: String {
        get {
            if let env = ProcessInfo.processInfo
                .environment["LUCIDOS_BACKEND_MODE"], !env.isEmpty {
                return env.lowercased()
            }
            return defaults.string(forKey: Keys.backendMode) ?? "mock"
        }
        set { defaults.set(newValue, forKey: Keys.backendMode) }
    }

    /// Port the HTTPBackendClient connects to on 127.0.0.1. Same resolution
    /// order as backendModeName: `LUCIDOS_BACKEND_PORT` env var, then
    /// UserDefaults, then the default LucidOS port (4517).
    static var backendPort: Int {
        get {
            if let env = ProcessInfo.processInfo
                .environment["LUCIDOS_BACKEND_PORT"],
               let port = Int(env), port > 0 {
                return port
            }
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
