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
