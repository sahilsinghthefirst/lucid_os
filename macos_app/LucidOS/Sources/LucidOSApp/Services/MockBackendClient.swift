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
    private var pendingAction: SuggestedAction?

    // MARK: - Commands

    func sendCommand(text: String) async throws -> CommandOutcome {
        let lowered = text.lowercased()

        if let preset = Self.matchLayout(in: lowered) {
            lock.lock()
            activeLayout = preset
            lock.unlock()
            return CommandOutcome(
                message: "Switch to the \(preset) layout.",
                suggestions: [],
                pendingAction: nil,
                executedResult: ActionResult(
                    actionSummary: "set_layout(\(preset))",
                    succeeded: true,
                    detail: "[mock] active layout set to \(preset) "
                        + "(no windows moved)"
                )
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
            lock.lock()
            pendingAction = pending
            lock.unlock()
            return CommandOutcome(
                message: pending.summary + " — requires your confirmation.",
                suggestions: [],
                pendingAction: pending,
                executedResult: nil
            )
        }

        if lowered.contains("note") {
            return CommandOutcome(
                message: "Captured a note to your vault.",
                suggestions: [],
                pendingAction: nil,
                executedResult: ActionResult(
                    actionSummary: "capture_note",
                    succeeded: true,
                    detail: "[mock] note recorded, nothing written"
                )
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
        lock.lock()
        let pending = pendingAction
        pendingAction = nil
        lock.unlock()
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
        lock.lock()
        if pendingAction?.id == id { pendingAction = nil }
        lock.unlock()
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
        lock.lock()
        let layout = activeLayout
        let pending = pendingAction
        lock.unlock()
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
            pendingAction: pending
        )
    }

    private static func matchLayout(in lowered: String) -> String? {
        if lowered.contains("research") { return "research" }
        if lowered.contains("coding") || lowered.contains("code") { return "coding" }
        if lowered.contains("three") || lowered.contains("3 col") { return "three_column" }
        if lowered.contains("two") || lowered.contains("2 col") { return "two_column_16_9" }
        return nil
    }
}
