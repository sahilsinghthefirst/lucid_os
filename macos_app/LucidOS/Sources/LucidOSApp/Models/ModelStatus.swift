// Active model/provider status shown in the passive bar and dashboard.
// Mirrors backend/lucidos/model_providers — provider and model names are
// data from the backend, never hardcoded product decisions here.

import Foundation

struct ModelStatus: Codable, Equatable {
    var providerName: String   // e.g. "ollama"
    var modelName: String      // config value reported by the backend
    var isAvailable: Bool

    static let placeholder = ModelStatus(
        providerName: "ollama",
        modelName: "(configured model)",
        isAvailable: false
    )
}
