// Backend client protocol — the seam between the Swift overlay and the
// Python backend (docs/MACOS_OVERLAY_PLAN.md, "IPC plan").
//
// This sprint ships only MockBackendClient. A later sprint adds
// HTTPBackendClient speaking JSON to the Python process on
// http://127.0.0.1:<port> (localhost only, never remote). The protocol is
// async-throws so the mock and the real client are interchangeable.

import Foundation

/// Snapshot of backend status for the passive bar and dashboard.
struct BackendStatus: Codable, Equatable {
    var modelStatus: ModelStatus
    var activeLayout: String
    var usage: UsageStatus
    /// Server-side pending action awaiting confirm/cancel, if any
    /// (executor sprint). Lets the overlay restore the confirm card even
    /// after a relaunch.
    var pendingAction: SuggestedAction? = nil
    /// Active viewing profile / readability density (profiles sprint).
    var activeProfile: String? = nil
    var readabilityDensity: ReadabilityDensity? = nil
    /// One-line router/provider description ("stub" or
    /// "llm · ollama · <model> (available)") — LLM router sprint.
    var routerDescription: String? = nil
    /// Notes configuration/status (notes sprint).
    var notes: NotesStatus? = nil
}

/// Layout preset summary as reported by the backend layout engine.
struct LayoutSummary: Codable, Equatable, Identifiable {
    var id: String { name }
    var name: String
    var description: String
}

/// Tool summary as reported by the backend registry (declared contract only;
/// the Swift side never defines tools).
struct ToolSummary: Codable, Equatable, Identifiable {
    var id: String { name }
    var name: String
    var description: String
    var requiresConfirmation: Bool
    var sideEffects: [String]
}

/// Optional note source attached to a command (clipboard capture).
struct NoteSource: Sendable, Equatable {
    var selection: String
    var sourceApp: String?
}

protocol BackendClient: Sendable {
    /// Natural-language prompt → what the backend decided (executed result,
    /// server-side pending action, suggestions, or an informational message).
    /// `note` carries the clipboard selection for notes commands (nil
    /// otherwise — non-notes commands never ship clipboard text).
    func sendCommand(text: String, note: NoteSource?) async throws -> CommandOutcome
    func listLayouts() async throws -> [LayoutSummary]
    func listTools() async throws -> [ToolSummary]
    /// Available viewing profiles (profiles sprint).
    func listProfiles() async throws -> [ProfileSummary]
    /// Apply a viewing profile by id; returns the same shape as a command.
    func applyProfile(id: String) async throws -> CommandOutcome
    func getStatus() async throws -> BackendStatus
    /// Execute a previously suggested action (the confirm step for
    /// confirmation-required actions; direct execution for safe ones).
    func confirmAction(id: String) async throws -> ActionResult
    func cancelAction(id: String) async throws
}

extension BackendClient {
    /// Convenience for callers that never capture notes.
    func sendCommand(text: String) async throws -> CommandOutcome {
        try await sendCommand(text: text, note: nil)
    }
}
