// Deterministic window-role classification — no LLM.
//
// Maps a window to a role by app name first, window title second. Used to
// assign windows to layout regions more intelligently than raw left-to-right
// order (docs/VIEWING_PROFILES.md, "deterministic window assignment").
//
// Pure logic (no AppKit) so it is fully unit-testable.

import Foundation

enum WindowRole: String, Equatable, CaseIterable {
    case browser
    case code
    case terminal
    case notes
    case pdfReading
    case ai
    case other
}

struct WindowRoleClassifier {

    // App-name → role (lowercased substring match). Order doesn't matter;
    // each set is disjoint enough for V1.
    private static let appRoles: [(needle: String, role: WindowRole)] = [
        // Browsers
        ("safari", .browser), ("chrome", .browser), ("arc", .browser),
        ("firefox", .browser), ("brave", .browser),
        // Code editors / IDEs
        ("xcode", .code), ("visual studio code", .code), ("code", .code),
        ("cursor", .code), ("zed", .code),
        // Terminals
        ("terminal", .terminal), ("iterm", .terminal), ("warp", .terminal),
        // Notes
        ("obsidian", .notes), ("notion", .notes), ("notes", .notes),
        // PDF / reading
        ("preview", .pdfReading), ("acrobat", .pdfReading),
        ("adobe", .pdfReading),
        // AI apps
        ("chatgpt", .ai), ("claude", .ai),
    ]

    // Title hints (checked only when the app name is ambiguous, e.g. a
    // browser window showing a PDF or an AI chat).
    private static let titleRoles: [(needle: String, role: WindowRole)] = [
        (".pdf", .pdfReading),
        ("chatgpt", .ai),
        ("claude", .ai),
    ]

    func role(app: String, title: String = "") -> WindowRole {
        let appLower = app.lowercased()
        let baseRole = Self.appRoles.first { appLower.contains($0.needle) }?.role

        // For browsers, let a strong title hint refine to pdf/ai.
        if baseRole == .browser || baseRole == nil {
            let titleLower = title.lowercased()
            if let hinted = Self.titleRoles.first(where: {
                titleLower.contains($0.needle)
            })?.role {
                return hinted
            }
        }
        return baseRole ?? .other
    }
}
