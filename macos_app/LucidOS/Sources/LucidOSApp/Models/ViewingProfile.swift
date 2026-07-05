// Viewing profiles on the Swift side — mirror of the backend profile model
// (docs/VIEWING_PROFILES.md). The overlay lists them, shows the active one,
// and (when Desktop Control is on) drives window layout from the profile's
// layout preset.

import Foundation

enum ReadabilityDensity: String, Codable, Equatable {
    case compact
    case balanced
    case readable
    case focus

    var label: String { rawValue.capitalized }
}

/// Lightweight profile entry from GET /profiles (backend summary_dict).
struct ProfileSummary: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var layoutPreset: String
    var readabilityDensity: ReadabilityDensity
    var useCase: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case layoutPreset = "layout_preset"
        case readabilityDensity = "readability_density"
        case useCase = "use_case"
    }
}

/// Built-in profiles, mirrored client-side so Mock mode and the offline
/// dashboard have data without the backend. The HTTP client uses the
/// backend's list instead.
enum ProfileCatalog {
    static let builtIn: [ProfileSummary] = [
        ProfileSummary(id: "research", name: "Research", layoutPreset: "research",
                       readabilityDensity: .balanced,
                       useCase: "Browser/PDF large, notes + AI side panels."),
        ProfileSummary(id: "coding", name: "Coding", layoutPreset: "coding",
                       readabilityDensity: .balanced,
                       useCase: "Editor primary, terminal, browser/docs/AI side."),
        ProfileSummary(id: "reading", name: "Reading", layoutPreset: "reading",
                       readabilityDensity: .readable,
                       useCase: "One large readable document, minimal sides."),
        ProfileSummary(id: "focus", name: "Focus", layoutPreset: "focus",
                       readabilityDensity: .focus,
                       useCase: "One dominant app, minimal overlay."),
        ProfileSummary(id: "ai_workspace", name: "AI Workspace",
                       layoutPreset: "ai_workspace", readabilityDensity: .balanced,
                       useCase: "Work app + AI panel + notes/actions."),
        ProfileSummary(id: "debugging", name: "Debugging", layoutPreset: "debugging",
                       readabilityDensity: .compact,
                       useCase: "Editor + terminal/logs + browser/docs."),
        ProfileSummary(id: "compact_travel", name: "Compact Travel",
                       layoutPreset: "compact_travel", readabilityDensity: .readable,
                       useCase: "Fewer regions, bigger readable areas."),
    ]

    static func layoutPreset(for id: String) -> String {
        builtIn.first(where: { $0.id == id })?.layoutPreset ?? "two_column_16_9"
    }

    static func profile(for id: String) -> ProfileSummary? {
        builtIn.first(where: { $0.id == id })
    }
}
