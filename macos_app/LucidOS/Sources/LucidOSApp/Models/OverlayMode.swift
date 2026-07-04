// The three overlay modes (docs/V1_SCOPE.md).
//
// Pure Swift — no AppKit/SwiftUI imports, testable off-Mac in principle.

import Foundation

enum OverlayMode: String, CaseIterable, Codable {
    /// Tiny always-visible status bar: model, layout, input status.
    case passive
    /// Prompt box + suggested actions + confirm/cancel.
    case command
    /// Full dashboard: provider/usage status, layout controls, dummy
    /// gaze/EMG/silent-speech panels, last command/result.
    case expandedDashboard

    var next: OverlayMode {
        switch self {
        case .passive: return .command
        case .command: return .expandedDashboard
        case .expandedDashboard: return .passive
        }
    }
}
