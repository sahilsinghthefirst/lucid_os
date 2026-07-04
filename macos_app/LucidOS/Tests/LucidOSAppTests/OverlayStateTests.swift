// Tests for the overlay's pure-logic layer (mode cycling, command flow,
// confirmation gating). CANNOT run in Linux CI — the target imports SwiftUI
// via OverlayState. Run locally with `swift test` in macos_app/LucidOS.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

@MainActor
final class OverlayStateTests: XCTestCase {

    func testModeCycleCoversAllThreeModes() {
        XCTAssertEqual(OverlayMode.passive.next, .command)
        XCTAssertEqual(OverlayMode.command.next, .expandedDashboard)
        XCTAssertEqual(OverlayMode.expandedDashboard.next, .passive)
    }

    func testOpenAndDismissCommandMode() {
        let state = OverlayState()
        XCTAssertEqual(state.mode, .passive)
        state.openCommandMode()
        XCTAssertEqual(state.mode, .command)
        state.dismissToPassive()
        XCTAssertEqual(state.mode, .passive)
    }

    func testSubmitPromptProducesSuggestions() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "three column layout please"
        await state.submitPrompt(to: backend)
        XCTAssertEqual(state.lastCommand, "three column layout please")
        XCTAssertTrue(state.promptText.isEmpty)
        XCTAssertFalse(state.suggestedActions.isEmpty)
        XCTAssertEqual(state.suggestedActions.first?.toolName, "set_layout")
    }

    func testEmptyPromptIsIgnored() async {
        let state = OverlayState()
        state.promptText = "   "
        await state.submitPrompt(to: MockBackendClient())
        XCTAssertTrue(state.lastCommand.isEmpty)
        XCTAssertTrue(state.suggestedActions.isEmpty)
    }

    func testConfirmationRequiredActionIsParkedNotExecuted() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "open a shell"
        await state.submitPrompt(to: backend)

        guard let shellAction = state.suggestedActions.first else {
            return XCTFail("expected a suggestion")
        }
        XCTAssertTrue(shellAction.requiresConfirmation)

        await state.select(action: shellAction, backend: backend)
        // Parked for confirmation — nothing executed yet.
        XCTAssertEqual(state.pendingConfirmation, shellAction)
        XCTAssertNil(state.lastActionResult)
    }

    func testCancelPendingRefusesAction() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "shell"
        await state.submitPrompt(to: backend)
        if let action = state.suggestedActions.first {
            await state.select(action: action, backend: backend)
        }

        await state.cancelPending(backend: backend)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.lastActionResult?.succeeded, false)
        XCTAssertEqual(state.lastActionResult?.detail, "Cancelled by user")
    }

    func testConfirmPendingExecutes() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "shell"
        await state.submitPrompt(to: backend)
        if let action = state.suggestedActions.first {
            await state.select(action: action, backend: backend)
        }

        await state.confirmPending(backend: backend)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.lastActionResult?.succeeded, true)
    }

    func testEscDismissClearsPendingConfirmation() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "shell"
        await state.submitPrompt(to: backend)
        if let action = state.suggestedActions.first {
            await state.select(action: action, backend: backend)
        }
        XCTAssertNotNil(state.pendingConfirmation)

        state.dismissToPassive()
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.mode, .passive)
    }
}
