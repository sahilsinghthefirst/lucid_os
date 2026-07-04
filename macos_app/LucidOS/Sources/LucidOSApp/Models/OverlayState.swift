// Single observable state object for the whole overlay UI.
//
// Views read this; mutations happen through the small set of intent methods
// below so state changes stay auditable. The backend is the source of truth
// for everything except pure UI state (mode, prompt text).

import Foundation

@MainActor
final class OverlayState: ObservableObject {

    // UI state
    @Published var mode: OverlayMode = .passive
    @Published var promptText: String = ""

    // Backend connection
    @Published var backendLabel: String = "Mock"     // "Mock" / "HTTP"
    @Published var backendConnected: Bool = false

    // Backend-reported status
    @Published var modelStatus: ModelStatus = .placeholder
    @Published var activeLayout: String = "two_column_16_9"
    @Published var currentMachine: String = ProcessInfo.processInfo.hostName
    @Published var currentDisplayDescription: String = "unknown display"
    @Published var usage: UsageStatus = .empty

    // Input modalities (keyboard real, others stubs — V1)
    @Published var keyboardState: InputDeviceState = .keyboardDefault
    @Published var gazeState: InputDeviceState = .gazeStub
    @Published var emgState: InputDeviceState = .emgStub
    @Published var silentSpeechState: InputDeviceState = .silentSpeechStub

    // Command flow
    @Published var suggestedActions: [SuggestedAction] = []
    @Published var pendingConfirmation: SuggestedAction?
    @Published var lastCommand: String = ""
    @Published var lastActionResult: ActionResult?

    // MARK: - Mode intents

    func openCommandMode() { mode = .command }

    func dismissToPassive() {
        mode = .passive
        pendingConfirmation = nil
    }

    func cycleMode() { mode = mode.next }

    // MARK: - Command flow intents

    /// Send the prompt to the backend and surface its validated suggestions.
    func submitPrompt(to backend: BackendClient) async {
        let text = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        lastCommand = text
        promptText = ""
        do {
            suggestedActions = try await backend.sendCommand(text: text)
            backendConnected = true
        } catch {
            if case BackendError.offline = error { backendConnected = false }
            suggestedActions = []
            lastActionResult = ActionResult(
                actionSummary: text,
                succeeded: false,
                detail: "Backend error: \(error.localizedDescription)"
            )
        }
    }

    /// User picked a suggestion. Confirmation-required actions are parked in
    /// pendingConfirmation for ConfirmActionView; nothing executes without
    /// the explicit confirm (docs/SAFETY_MODEL.md).
    func select(action: SuggestedAction, backend: BackendClient) async {
        if action.requiresConfirmation {
            pendingConfirmation = action
            return
        }
        await execute(action: action, backend: backend)
    }

    func confirmPending(backend: BackendClient) async {
        guard let action = pendingConfirmation else { return }
        pendingConfirmation = nil
        do {
            lastActionResult = try await backend.confirmAction(id: action.id)
        } catch {
            lastActionResult = ActionResult(
                actionSummary: action.summary,
                succeeded: false,
                detail: error.localizedDescription
            )
        }
    }

    func cancelPending(backend: BackendClient) async {
        guard let action = pendingConfirmation else { return }
        pendingConfirmation = nil
        try? await backend.cancelAction(id: action.id)
        lastActionResult = ActionResult(
            actionSummary: action.summary,
            succeeded: false,
            detail: "Cancelled by user"
        )
    }

    // MARK: - Status refresh

    func refreshStatus(from backend: BackendClient) async {
        // Offline backend must never crash or block the overlay: mark the
        // connection state and keep the last known status on screen.
        guard let status = try? await backend.getStatus() else {
            backendConnected = false
            return
        }
        backendConnected = true
        modelStatus = status.modelStatus
        activeLayout = status.activeLayout
        usage = status.usage
    }

    private func execute(action: SuggestedAction, backend: BackendClient) async {
        do {
            lastActionResult = try await backend.confirmAction(id: action.id)
        } catch {
            lastActionResult = ActionResult(
                actionSummary: action.summary,
                succeeded: false,
                detail: error.localizedDescription
            )
        }
    }
}
