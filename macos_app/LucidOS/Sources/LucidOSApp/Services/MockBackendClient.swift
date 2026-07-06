// Mock backend with hardcoded sample data — the default data source.
// No LLM calls, no Ollama, no desktop control.
//
// Mirrors the executor-sprint behavior of the real backend
// (docs/LOCAL_BACKEND_IPC.md): safe layout commands "execute" by updating
// mock state, confirmation-required commands park a pending action that
// confirm/cancel resolves, and everything else is informational.

import Foundation

/// @unchecked Sendable: all mutable state is guarded by `lock`.
final class MockBackendClient: BackendClient, @unchecked Sendable {

    private let lock = NSLock()
    private var activeLayout = "none"
    private var activeProfile = "none"
    private var readabilityDensity: ReadabilityDensity = .balanced
    private var pendingAction: SuggestedAction?

    // MARK: - Commands

    func sendCommand(text: String, note: NoteSource?) async throws -> CommandOutcome {
        let lowered = text.lowercased()

        // Notes first (mirror the backend router).
        if NotesCommandDetector.looksLikeNotesCommand(lowered) {
            guard let note, !note.selection.isEmpty else {
                return CommandOutcome(
                    message: "Nothing to capture: copy some text first, then "
                        + "try again.",
                    suggestions: [], pendingAction: nil, executedResult: nil
                )
            }
            let preview = NotePreview(
                note: "LucidOS.md", relativePath: "LucidOS.md",
                summary: String(note.selection.prefix(80)),
                keyPoints: [], charCount: note.selection.count
            )
            let pending = SuggestedAction(
                id: "mock-note-\(UUID().uuidString.prefix(8))",
                toolName: "capture_clipboard_to_note",
                summary: "Capture selection to LucidOS.md (mock)",
                argumentsDescription: "note: LucidOS.md",
                sideEffects: ["writes Markdown inside the configured notes folder only"],
                requiresConfirmation: true
            )
            lock.withLock { pendingAction = pending }
            return CommandOutcome(
                message: "Capture the current selection to your notes "
                    + "(requires your confirmation).",
                suggestions: [], pendingAction: pending, executedResult: nil,
                notePreview: preview
            )
        }

        // Profiles next (mirror the backend router): "research mode" applies
        // the profile, not just the raw "research" layout.
        if let profileID = Self.matchProfile(in: lowered) {
            return applyProfileInternal(id: profileID)
        }

        if let preset = Self.matchLayout(in: lowered) {
            lock.withLock { activeLayout = preset }
            return CommandOutcome(
                message: "Switch to the \(preset) layout.",
                suggestions: [],
                pendingAction: nil,
                executedResult: ActionResult(
                    actionSummary: "set_layout(\(preset))",
                    succeeded: true,
                    detail: "[mock] active layout set to \(preset)"
                ),
                executedLayoutPreset: preset
            )
        }

        if lowered.contains("dark mode") || lowered.contains("light mode")
            || lowered.contains("shell") {
            let isShell = lowered.contains("shell")
            let pending = SuggestedAction(
                id: "mock-pending-\(UUID().uuidString.prefix(8))",
                toolName: isShell ? "run_shell_command" : "change_system_setting",
                summary: isShell
                    ? "Run a shell command (mock)"
                    : "Switch system appearance (mock)",
                argumentsDescription: isShell
                    ? "command: \"echo hello\""
                    : "setting: appearance, value: "
                        + (lowered.contains("dark") ? "dark" : "light"),
                sideEffects: isShell
                    ? ["executes an arbitrary user-approved shell command"]
                    : ["modifies a system setting"],
                requiresConfirmation: true
            )
            lock.withLock { pendingAction = pending }
            return CommandOutcome(
                message: pending.summary + " — requires your confirmation.",
                suggestions: [],
                pendingAction: pending,
                executedResult: nil
            )
        }

        return CommandOutcome(
            message: "[mock] I don't understand \"\(text)\" yet. Try a "
                + "layout command, 'dark mode', or 'note …'.",
            suggestions: [],
            pendingAction: nil,
            executedResult: nil
        )
    }

    func confirmAction(id: String) async throws -> ActionResult {
        let pending = lock.withLock { () -> SuggestedAction? in
            let current = pendingAction
            pendingAction = nil
            return current
        }
        guard let pending, pending.id == id else {
            return ActionResult(
                actionSummary: id,
                succeeded: false,
                detail: "[mock] no pending action with id \(id)"
            )
        }
        return ActionResult(
            actionSummary: pending.summary,
            succeeded: true,
            detail: "[mock] \(pending.toolName) recorded, not executed"
        )
    }

    func cancelAction(id: String) async throws {
        lock.withLock {
            if pendingAction?.id == id { pendingAction = nil }
        }
    }

    // MARK: - Profiles

    func listProfiles() async throws -> [ProfileSummary] {
        ProfileCatalog.builtIn
    }

    func applyProfile(id: String) async throws -> CommandOutcome {
        applyProfileInternal(id: id)
    }

    private func applyProfileInternal(id: String) -> CommandOutcome {
        guard let profile = ProfileCatalog.profile(for: id) else {
            return CommandOutcome(
                message: "[mock] unknown profile \(id)",
                suggestions: [], pendingAction: nil, executedResult: nil
            )
        }
        lock.withLock {
            activeProfile = profile.id
            activeLayout = profile.layoutPreset
            readabilityDensity = profile.readabilityDensity
        }
        return CommandOutcome(
            message: "Applied the \(profile.name) profile.",
            suggestions: [],
            pendingAction: nil,
            executedResult: ActionResult(
                actionSummary: "apply_profile(\(profile.id))",
                succeeded: true,
                detail: "[mock] applied \(profile.name) "
                    + "(layout \(profile.layoutPreset))"
            ),
            executedLayoutPreset: profile.layoutPreset,
            activeProfile: profile.id,
            readabilityDensity: profile.readabilityDensity
        )
    }

    // MARK: - Introspection

    func listLayouts() async throws -> [LayoutSummary] {
        [
            LayoutSummary(name: "two_column_16_9", description: "Two 16:9 halves of a 32:9 workspace."),
            LayoutSummary(name: "three_column", description: "Three equal columns."),
            LayoutSummary(name: "coding", description: "Editor center, terminal left, docs right."),
            LayoutSummary(name: "research", description: "Reading center, notes right, sources left."),
            LayoutSummary(name: "ai_workspace", description: "Main app center, AI chat right, context left."),
            LayoutSummary(name: "pdf_notes", description: "Document left half, notes right half."),
            LayoutSummary(name: "custom_prompt_layout", description: "Model-generated layout template."),
        ]
    }

    func listTools() async throws -> [ToolSummary] {
        [
            ToolSummary(
                name: "set_layout",
                description: "Apply a named layout preset.",
                requiresConfirmation: false,
                sideEffects: ["moves/resizes visible windows"]
            ),
            ToolSummary(
                name: "capture_note",
                description: "Append a Markdown note to the configured folder.",
                requiresConfirmation: false,
                sideEffects: ["writes Markdown inside the configured notes folder"]
            ),
            ToolSummary(
                name: "run_shell_command",
                description: "Run a shell command (always confirmed).",
                requiresConfirmation: true,
                sideEffects: ["executes an arbitrary user-approved shell command"]
            ),
        ]
    }

    func getStatus() async throws -> BackendStatus {
        let (layout, pending, profile, density) = lock.withLock {
            (activeLayout, pendingAction, activeProfile, readabilityDensity)
        }
        return BackendStatus(
            modelStatus: ModelStatus(
                providerName: "mock",
                modelName: "mock-model (sample data)",
                isAvailable: true
            ),
            activeLayout: layout,
            usage: UsageStatus(
                requestsThisSession: 3,
                promptTokens: 1200,
                completionTokens: 450,
                lastError: nil
            ),
            pendingAction: pending,
            activeProfile: profile,
            readabilityDensity: density,
            routerDescription: "mock (no LLM)",
            notes: NotesStatus(
                notesRoot: "(mock — no writes)", defaultNote: "LucidOS.md",
                configured: false, notesEnabled: true, autoAppend: false,
                isDefaultRoot: true, lastNoteResult: nil
            )
        )
    }

    private static func matchProfile(in lowered: String) -> String? {
        let phrases: [(String, String)] = [
            ("research mode", "research"), ("research profile", "research"),
            ("coding mode", "coding"), ("coding profile", "coding"),
            ("reading mode", "reading"), ("make this readable", "reading"),
            ("make it readable", "reading"),
            ("focus mode", "focus"),
            ("ai workspace", "ai_workspace"), ("ai mode", "ai_workspace"),
            ("debugging mode", "debugging"), ("debug mode", "debugging"),
            ("compact travel", "compact_travel"), ("travel mode", "compact_travel"),
        ]
        return phrases.first(where: { lowered.contains($0.0) })?.1
    }

    private static func matchLayout(in lowered: String) -> String? {
        if lowered.contains("research") { return "research" }
        if lowered.contains("coding") || lowered.contains("code") { return "coding" }
        if lowered.contains("three") || lowered.contains("3 col") { return "three_column" }
        if lowered.contains("two") || lowered.contains("2 col") { return "two_column_16_9" }
        return nil
    }
}
