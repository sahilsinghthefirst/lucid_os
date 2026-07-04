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
