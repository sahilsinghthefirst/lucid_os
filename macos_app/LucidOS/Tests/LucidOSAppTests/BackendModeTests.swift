// Tests for backend mode selection and offline resilience.
// Run on a Mac: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

final class BackendModeTests: XCTestCase {

    func testModeLabels() {
        XCTAssertEqual(BackendMode.mock.label, "Mock")
        let url = URL(string: "http://127.0.0.1:4517")!
        XCTAssertEqual(BackendMode.http(baseURL: url).label, "HTTP")
    }

    func testFactoryReturnsMatchingClientType() {
        XCTAssertTrue(makeBackendClient(mode: .mock) is MockBackendClient)
        let url = URL(string: "http://127.0.0.1:4517")!
        XCTAssertTrue(
            makeBackendClient(mode: .http(baseURL: url)) is HTTPBackendClient
        )
    }

    func testPendingActionDTODecodes() throws {
        let json = """
        {"id": "pending-abc123", "tool": "change_system_setting",
         "arguments": {"setting": "appearance", "value": "dark"},
         "side_effects": ["modifies a system setting"]}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(PendingActionDTO.self, from: json)
        XCTAssertEqual(dto.id, "pending-abc123")
        XCTAssertEqual(dto.tool, "change_system_setting")
        XCTAssertEqual(dto.arguments["value"]?.description, "dark")
        XCTAssertEqual(dto.side_effects, ["modifies a system setting"])
    }

    func testExecutionResultDTODecodes() throws {
        let json = """
        {"ok": true, "executed": true, "tool": "set_layout",
         "detail": "Active layout set to research"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(ExecutionResultDTO.self, from: json)
        XCTAssertTrue(dto.ok && dto.executed)
        XCTAssertEqual(dto.tool, "set_layout")
    }

    @MainActor
    func testOfflineHTTPBackendDoesNotCrashState() async {
        // Port 1 is essentially guaranteed closed: the client must throw
        // BackendError.offline and the state must degrade cleanly.
        let deadURL = URL(string: "http://127.0.0.1:1")!
        let client = HTTPBackendClient(baseURL: deadURL)
        let state = OverlayState()

        await state.refreshStatus(from: client)
        XCTAssertFalse(state.backendConnected)

        state.promptText = "research layout"
        await state.submitPrompt(to: client)
        XCTAssertFalse(state.backendConnected)
        XCTAssertTrue(state.suggestedActions.isEmpty)
        XCTAssertEqual(state.lastActionResult?.succeeded, false)
    }
}
