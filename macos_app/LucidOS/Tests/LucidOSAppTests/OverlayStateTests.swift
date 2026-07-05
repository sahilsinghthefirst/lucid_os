// Tests for the overlay's pure-logic layer (mode cycling, command flow,
// confirmation gating) against the mock backend, which mirrors the
// executor-sprint backend contract. CANNOT run in Linux CI — run locally:
// DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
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

    func testEmptyPromptIsIgnored() async {
        let state = OverlayState()
        state.promptText = "   "
        await state.submitPrompt(to: MockBackendClient())
        XCTAssertTrue(state.lastCommand.isEmpty)
        XCTAssertTrue(state.suggestedActions.isEmpty)
    }

    func testLayoutCommandExecutesAndUpdatesActiveLayout() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "make a research layout"
        await state.submitPrompt(to: backend)

        XCTAssertEqual(state.lastCommand, "make a research layout")
        XCTAssertTrue(state.promptText.isEmpty)
        // Executed directly — no confirmation, no pending card.
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.lastActionResult?.succeeded, true)
        // Status refresh picked up the new layout from the (stateful) mock.
        XCTAssertEqual(state.activeLayout, "research")
        XCTAssertFalse(state.lastBackendMessage.isEmpty)
    }

    func testConfirmationRequiredCommandParksPendingWithoutExecuting() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "switch to dark mode"
        await state.submitPrompt(to: backend)

        // Parked server-side and shown as a confirm card — nothing executed.
        let pending = state.pendingConfirmation
        XCTAssertNotNil(pending)
        XCTAssertTrue(pending!.requiresConfirmation)
        XCTAssertEqual(pending!.toolName, "change_system_setting")
        XCTAssertNil(state.lastActionResult)
    }

    func testConfirmPendingExecutesAndClears() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "dark mode"
        await state.submitPrompt(to: backend)
        XCTAssertNotNil(state.pendingConfirmation)

        await state.confirmPending(backend: backend)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.lastActionResult?.succeeded, true)
    }

    func testCancelPendingRefusesAction() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "dark mode"
        await state.submitPrompt(to: backend)
        XCTAssertNotNil(state.pendingConfirmation)

        await state.cancelPending(backend: backend)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.lastActionResult?.succeeded, false)
        XCTAssertEqual(state.lastActionResult?.detail, "Cancelled by user")
    }

    func testEscDismissClearsPendingCardLocally() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.promptText = "dark mode"
        await state.submitPrompt(to: backend)
        XCTAssertNotNil(state.pendingConfirmation)

        state.dismissToPassive()
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertEqual(state.mode, .passive)
    }

    func testStatusRefreshRestoresServerSidePending() async {
        let backend = MockBackendClient()
        // First state parks a pending action (stored "server-side" in mock).
        let first = OverlayState()
        first.promptText = "dark mode"
        await first.submitPrompt(to: backend)

        // A fresh state (relaunch) picks the pending action back up.
        let second = OverlayState()
        await second.refreshStatus(from: backend)
        XCTAssertNotNil(second.pendingConfirmation)
        XCTAssertEqual(
            second.pendingConfirmation?.id, first.pendingConfirmation?.id
        )
    }

    func testUnknownCommandIsInformationalOnly() async {
        let state = OverlayState()
        state.promptText = "reticulate splines"
        await state.submitPrompt(to: MockBackendClient())
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertNil(state.lastActionResult)
        XCTAssertFalse(state.lastBackendMessage.isEmpty)
    }
}
