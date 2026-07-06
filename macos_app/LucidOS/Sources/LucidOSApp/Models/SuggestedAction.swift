// A structured action proposed by the backend command router.
//
// Mirrors backend ProposedAction + SafetyDecision: the Swift app never
// invents actions; it renders what the backend validated, and anything with
// requiresConfirmation must go through ConfirmActionView before execution
// (docs/SAFETY_MODEL.md).

import Foundation

struct SuggestedAction: Codable, Equatable, Identifiable {
    var id: String
    var toolName: String
    var summary: String            // human-readable, e.g. "Switch to three_column"
    var argumentsDescription: String
    var sideEffects: [String]      // declared by the tool, shown verbatim
    var requiresConfirmation: Bool
}

/// Result of the most recent executed (or refused) action, for the dashboard.
struct ActionResult: Codable, Equatable {
    var actionSummary: String
    var succeeded: Bool
    var detail: String
}

/// Everything the backend said about one submitted command.
///
/// Executor-sprint contract (docs/LOCAL_BACKEND_IPC.md):
/// - `pendingAction` set → the backend parked a confirmation-required
///   action server-side; the overlay must show the confirm card and resolve
///   it via /confirm or /cancel with `pendingAction.id`.
/// - `executedResult` set → the backend already executed a safe action
///   (state-only in V1); nothing further to confirm.
/// - neither → informational reply; `message` is the content.
struct CommandOutcome: Equatable {
    var message: String
    var suggestions: [SuggestedAction]
    var pendingAction: SuggestedAction?
    var executedResult: ActionResult?
    /// When the backend executed a layout tool, the preset it applied — the
    /// signal for the overlay to (optionally) move real windows via the
    /// desktop controller. Nil for non-layout or non-executed outcomes.
    var executedLayoutPreset: String? = nil
    /// Active profile / readability density after this command, when known.
    var activeProfile: String? = nil
    var readabilityDensity: ReadabilityDensity? = nil
    /// No-write preview for a parked notes-write action (notes sprint).
    var notePreview: NotePreview? = nil
}
