// Backend mode selection: mock (default) or HTTP to the local Python server.
//
// Persisted choice lives in UserDefaults ("lucidos.backendMode" = "mock" |
// "http") so switching needs no rebuild:
//   defaults write <bundle-or-swiftpm domain> lucidos.backendMode http
// Default stays "mock" until the HTTP path is verified end-to-end on a Mac.

import Foundation

enum BackendMode: Equatable {
    case mock
    case http(baseURL: URL)

    /// Human label for the dashboard ("Backend: Mock / HTTP").
    var label: String {
        switch self {
        case .mock: return "Mock"
        case .http: return "HTTP"
        }
    }

    /// Resolve the configured mode from settings (localhost-only by policy).
    static func fromSettings() -> BackendMode {
        guard OverlaySettings.backendModeName == "http" else { return .mock }
        var components = URLComponents()
        components.scheme = "http"
        components.host = "127.0.0.1"  // never remote (docs/SAFETY_MODEL.md)
        components.port = OverlaySettings.backendPort
        guard let url = components.url else { return .mock }
        return .http(baseURL: url)
    }
}

func makeBackendClient(mode: BackendMode) -> BackendClient {
    switch mode {
    case .mock:
        return MockBackendClient()
    case .http(let baseURL):
        return HTTPBackendClient(baseURL: baseURL)
    }
}
