// Mock backend with hardcoded sample data — the only data source in this
// sprint. No LLM calls, no Ollama, no desktop control (sprint rules).
//
// The sample data intentionally mirrors the real backend's presets
// (backend/lucidos/layout_engine) and tools (backend/lucidos/agent_core) so
// the UI looks truthful and the swap to HTTPBackendClient is invisible.

import Foundation

final class MockBackendClient: BackendClient {

    func sendCommand(text: String) async throws -> [SuggestedAction] {
        // Trivial keyword routing so the demo overlay feels alive; the real
        // command router lives in the Python backend, never here.
        let lowered = text.lowercased()
        if lowered.contains("three") || lowered.contains("3") {
            return [Self.suggestLayout("three_column")]
        }
        if lowered.contains("coding") || lowered.contains("code") {
            return [Self.suggestLayout("coding")]
        }
        if lowered.contains("note") {
            return [
                SuggestedAction(
                    id: "mock-capture-note",
                    toolName: "capture_note",
                    summary: "Capture a note to your vault",
                    argumentsDescription: "content: \"\(text)\"",
                    sideEffects: ["writes Markdown inside the configured notes folder"],
                    requiresConfirmation: false
                )
            ]
        }
        if lowered.contains("shell") || lowered.contains("terminal") {
            return [
                SuggestedAction(
                    id: "mock-shell",
                    toolName: "run_shell_command",
                    summary: "Run a shell command",
                    argumentsDescription: "command: \"echo hello\"",
                    sideEffects: ["executes an arbitrary user-approved shell command"],
                    requiresConfirmation: true  // exercises ConfirmActionView
                )
            ]
        }
        return [Self.suggestLayout("two_column_16_9")]
    }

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
        BackendStatus(
            modelStatus: ModelStatus(
                providerName: "ollama",
                modelName: "mock-model (sample data)",
                isAvailable: false
            ),
            activeLayout: "two_column_16_9",
            usage: UsageStatus(
                requestsThisSession: 3,
                promptTokens: 1200,
                completionTokens: 450,
                lastError: nil
            )
        )
    }

    func confirmAction(id: String) async throws -> ActionResult {
        ActionResult(
            actionSummary: id,
            succeeded: true,
            detail: "[mock] action recorded, nothing executed"
        )
    }

    func cancelAction(id: String) async throws {
        // Mock: nothing to cancel.
    }

    private static func suggestLayout(_ preset: String) -> SuggestedAction {
        SuggestedAction(
            id: "mock-set-layout-\(preset)",
            toolName: "set_layout",
            summary: "Switch to \(preset)",
            argumentsDescription: "preset: \"\(preset)\"",
            sideEffects: ["moves/resizes visible windows"],
            requiresConfirmation: false
        )
    }
}
