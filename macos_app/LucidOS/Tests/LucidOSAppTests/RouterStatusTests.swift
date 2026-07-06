// Tests for router/provider status decoding and state handling.
// Run on a Mac: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

final class RouterStatusDTOTests: XCTestCase {

    func testDecodesLLMRouter() throws {
        let json = """
        {"mode": "llm", "provider": "ollama", "model": "some-model",
         "availability": "available", "detail": "LLM router via ollama"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(RouterStatusDTO.self, from: json)
        XCTAssertEqual(dto.mode, "llm")
        XCTAssertEqual(dto.provider, "ollama")
        XCTAssertEqual(dto.description, "llm · ollama · some-model (available)")
    }

    func testDecodesStubRouterWithNulls() throws {
        let json = """
        {"mode": "stub", "provider": null, "model": null,
         "availability": "n/a", "detail": "stub router (default)"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(RouterStatusDTO.self, from: json)
        XCTAssertEqual(dto.description, "stub")
    }

    func testOfflineAvailabilityShowsInDescription() throws {
        let json = """
        {"mode": "llm", "provider": "ollama", "model": "m",
         "availability": "offline"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(RouterStatusDTO.self, from: json)
        XCTAssertTrue(dto.description.contains("offline"))
    }
}

@MainActor
final class RouterStateTests: XCTestCase {

    func testRefreshStatusPicksUpRouterDescription() async {
        let state = OverlayState()
        XCTAssertEqual(state.routerDescription, "stub")  // default
        await state.refreshStatus(from: MockBackendClient())
        XCTAssertEqual(state.routerDescription, "mock (no LLM)")
    }

    func testSafeErrorMessageDisplaysCleanly() async {
        // A backend safe error arrives as an informational outcome (ok:false
        // upstream → message, no actions). The overlay must show the message
        // and execute/park nothing.
        let state = OverlayState()
        state.promptText = "reticulate splines"
        await state.submitPrompt(to: MockBackendClient())
        XCTAssertFalse(state.lastBackendMessage.isEmpty)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertTrue(state.suggestedActions.isEmpty)
    }
}
