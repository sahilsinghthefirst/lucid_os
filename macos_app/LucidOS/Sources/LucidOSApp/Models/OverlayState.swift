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
    @Published var hotkeyStatus: HotkeyStatus = .unavailable

    // Backend connection
    @Published var backendLabel: String = "Mock"     // "Mock" / "HTTP"
    @Published var backendConnected: Bool = false

    // Backend-reported status
    @Published var modelStatus: ModelStatus = .placeholder
    @Published var activeLayout: String = "two_column_16_9"
    @Published var activeProfile: String = "none"
    @Published var readabilityDensity: ReadabilityDensity = .balanced
    @Published var availableProfiles: [ProfileSummary] = ProfileCatalog.builtIn
    /// Backend command router: "stub" or "llm · <provider> · <model> (…)".
    @Published var routerDescription: String = "stub"
    /// Notes configuration/status from the backend.
    @Published var notesStatus: NotesStatus = .unknown
    /// No-write preview for a parked notes-write action (shown on the card).
    @Published var notePreview: NotePreview?

    /// Clipboard reader for notes capture; injected on a Mac (AppDelegate).
    /// Nil → notes commands report that capture is unavailable.
    var clipboard: ClipboardReading?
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
    @Published var lastBackendMessage: String = ""
    @Published var lastActionResult: ActionResult?

    // Desktop control (real window movement). OFF by default; the toggle in
    // the dashboard is the master safety gate (docs/SAFETY_MODEL.md).
    @Published var desktopControlEnabled: Bool = DesktopControlSettings.enabled
    @Published var accessibilityStatus: AccessibilityStatus = .unknown
    @Published var desktopTargetDisplay: String = ""
    @Published var lastDesktopControlResult: String = ""

    /// Injected on a Mac (AppDelegate); nil in pure-logic/mock contexts, in
    /// which case layout commands only update state (no window movement).
    var desktopController: DesktopController?

    // MARK: - Mode intents

    func openCommandMode() { mode = .command }

    func dismissToPassive() {
        mode = .passive
        pendingConfirmation = nil
        notePreview = nil
    }

    func cycleMode() { mode = mode.next }

    // MARK: - Command flow intents

    /// Send the prompt to the backend and apply its decision:
    /// executed result, server-side pending action (confirm card), or
    /// informational message.
    func submitPrompt(to backend: BackendClient) async {
        let text = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        lastCommand = text
        promptText = ""
        notePreview = nil

        // Notes commands: attach the clipboard selection (only for notes
        // commands, so other commands never ship clipboard text). Empty
        // clipboard → a clear message, no network call.
        var note: NoteSource? = nil
        if NotesCommandDetector.looksLikeNotesCommand(text) {
            guard let clipboard else {
                lastBackendMessage = "Notes capture needs the clipboard, which "
                    + "isn't available here."
                return
            }
            guard let selection = clipboard.readText() else {
                lastBackendMessage = "Clipboard is empty or not text — copy "
                    + "something first, then try again."
                suggestedActions = []
                return
            }
            note = NoteSource(
                selection: selection, sourceApp: clipboard.frontmostAppName()
            )
        }

        do {
            let outcome = try await backend.sendCommand(text: text, note: note)
            backendConnected = true
            lastBackendMessage = outcome.message
            suggestedActions = outcome.suggestions
            notePreview = outcome.notePreview
            if let pending = outcome.pendingAction {
                // The backend parked this server-side; show the confirm
                // card immediately. Nothing executes until Confirm.
                pendingConfirmation = pending
            }
            if let profile = outcome.activeProfile { activeProfile = profile }
            if let density = outcome.readabilityDensity {
                readabilityDensity = density
            }
            if let result = outcome.executedResult {
                lastActionResult = result
                // Pick up the authoritative active_layout etc.
                await refreshStatus(from: backend)
                // A layout executed backend-side — optionally move real
                // windows (only if desktop control is enabled + permitted).
                if let preset = outcome.executedLayoutPreset {
                    await applyDesktopControl(preset: preset)
                }
            }
        } catch {
            if case BackendError.offline = error { backendConnected = false }
            suggestedActions = []
            lastBackendMessage = ""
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
        notePreview = nil
        do {
            lastActionResult = try await backend.confirmAction(id: action.id)
        } catch {
            lastActionResult = ActionResult(
                actionSummary: action.summary,
                succeeded: false,
                detail: error.localizedDescription
            )
        }
        await refreshStatus(from: backend)
    }

    func cancelPending(backend: BackendClient) async {
        guard let action = pendingConfirmation else { return }
        pendingConfirmation = nil
        notePreview = nil
        try? await backend.cancelAction(id: action.id)
        lastActionResult = ActionResult(
            actionSummary: action.summary,
            succeeded: false,
            detail: "Cancelled by user"
        )
        await refreshStatus(from: backend)
    }

    // MARK: - Profiles

    /// Apply a viewing profile by id (from the dashboard picker). Mirrors a
    /// profile command: updates state and, if desktop control is on, moves
    /// windows to the profile's layout.
    func applyProfile(id: String, backend: BackendClient) async {
        do {
            let outcome = try await backend.applyProfile(id: id)
            backendConnected = true
            lastBackendMessage = outcome.message
            if let profile = outcome.activeProfile { activeProfile = profile }
            if let density = outcome.readabilityDensity {
                readabilityDensity = density
            }
            if let result = outcome.executedResult { lastActionResult = result }
            await refreshStatus(from: backend)
            if let preset = outcome.executedLayoutPreset {
                await applyDesktopControl(preset: preset)
            }
        } catch {
            if case BackendError.offline = error { backendConnected = false }
            lastActionResult = ActionResult(
                actionSummary: "apply profile \(id)",
                succeeded: false,
                detail: "Backend error: \(error.localizedDescription)"
            )
        }
    }

    /// Load the profile list for the dashboard picker (falls back to the
    /// built-in catalog if the backend is unreachable).
    func loadProfiles(from backend: BackendClient) async {
        if let profiles = try? await backend.listProfiles(), !profiles.isEmpty {
            availableProfiles = profiles
        }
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
        if let profile = status.activeProfile { activeProfile = profile }
        if let density = status.readabilityDensity {
            readabilityDensity = density
        }
        if let router = status.routerDescription { routerDescription = router }
        if let notes = status.notes { notesStatus = notes }
        // Restore a server-side pending action (e.g. after relaunch) —
        // but never clobber a card the user is currently looking at.
        if let pending = status.pendingAction, pendingConfirmation == nil {
            pendingConfirmation = pending
        }
    }

    // MARK: - Desktop control intents

    /// Toggle the master desktop-control switch. Turning it on persists the
    /// setting and requests Accessibility permission (the only place we
    /// prompt); turning it off just persists (docs/SAFETY_MODEL.md).
    func setDesktopControl(enabled: Bool) {
        desktopControlEnabled = enabled
        DesktopControlSettings.enabled = enabled
        if enabled {
            desktopController?.requestPermission()
        }
        refreshDesktopControlStatus()
    }

    /// Refresh the dashboard's Accessibility / target-display lines (no prompt).
    func refreshDesktopControlStatus() {
        guard let controller = desktopController else {
            accessibilityStatus = .unknown
            desktopTargetDisplay = ""
            return
        }
        controller.refreshAccessibilityStatus()
        accessibilityStatus = controller.accessibilityStatus
        desktopTargetDisplay = controller.targetDisplaySummary
    }

    private func applyDesktopControl(preset: String) async {
        guard let controller = desktopController else {
            // No controller (e.g. mock/tests): state already updated.
            lastDesktopControlResult = DesktopControlResult.disabled.summary
            return
        }
        let result = await controller.apply(preset: preset)
        lastDesktopControlResult = result.summary
        accessibilityStatus = controller.accessibilityStatus
        desktopTargetDisplay = controller.targetDisplaySummary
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
