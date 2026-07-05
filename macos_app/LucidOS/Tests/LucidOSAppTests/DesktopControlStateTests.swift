// Tests that OverlayState drives desktop control correctly: layout commands
// invoke the controller, the enable toggle prompts once, and results surface.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

/// Records how OverlayState drives desktop control.
@MainActor
final class SpyDesktopController: DesktopController {
    var accessibilityStatus: AccessibilityStatus = .granted
    var targetDisplaySummary: String = "Test Display 3840×1080"
    private(set) var appliedPresets: [String] = []
    private(set) var permissionRequests = 0
    var result: DesktopControlResult = .applied(moved: 2, regions: 2)

    func refreshAccessibilityStatus() {}
    func requestPermission() { permissionRequests += 1 }
    func apply(preset: String) async -> DesktopControlResult {
        appliedPresets.append(preset)
        return result
    }
}

@MainActor
final class DesktopControlStateTests: XCTestCase {

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: "lucidos.desktopControlEnabled")
    }
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "lucidos.desktopControlEnabled")
        super.tearDown()
    }

    func testLayoutCommandInvokesControllerWithPreset() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        state.desktopController = controller

        state.promptText = "make a research layout"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertEqual(controller.appliedPresets, ["research"])
        XCTAssertFalse(state.lastDesktopControlResult.isEmpty)
        XCTAssertEqual(state.accessibilityStatus, .granted)
    }

    func testNonLayoutCommandDoesNotInvokeController() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        state.desktopController = controller

        // "dark mode" parks a pending action; it is not a layout execution.
        state.promptText = "dark mode"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertTrue(controller.appliedPresets.isEmpty)
        XCTAssertNotNil(state.pendingConfirmation)
    }

    func testDisabledControllerReportsOffMessage() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        controller.result = .disabled
        state.desktopController = controller

        state.promptText = "coding layout"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertEqual(controller.appliedPresets, ["coding"])
        XCTAssertTrue(state.lastDesktopControlResult.contains("off"))
    }

    func testNoControllerLeavesStateOnlyMessage() async {
        let state = OverlayState()   // desktopController == nil
        state.promptText = "two column layout"
        await state.submitPrompt(to: MockBackendClient())
        // No crash; a state-only message is set.
        XCTAssertTrue(state.lastDesktopControlResult.contains("off"))
    }

    func testProfileCommandDrivesLayoutExecutorWithProfilePreset() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        state.desktopController = controller

        // "coding mode" applies the coding profile → coding layout preset.
        state.promptText = "coding mode"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertEqual(state.activeProfile, "coding")
        XCTAssertEqual(controller.appliedPresets, ["coding"])
        XCTAssertEqual(state.readabilityDensity, .balanced)
    }

    func testApplyProfileIntentInvokesController() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        state.desktopController = controller

        await state.applyProfile(id: "reading", backend: MockBackendClient())

        XCTAssertEqual(state.activeProfile, "reading")
        XCTAssertEqual(controller.appliedPresets, ["reading"])
        XCTAssertEqual(state.readabilityDensity, .readable)
    }

    func testDesktopControlOffProfileUpdatesStateButNoMovement() async {
        let state = OverlayState()
        let controller = SpyDesktopController()
        controller.result = .disabled   // desktop control off
        state.desktopController = controller

        await state.applyProfile(id: "focus", backend: MockBackendClient())

        // State updated…
        XCTAssertEqual(state.activeProfile, "focus")
        // …controller was asked, but reported disabled (no windows moved).
        XCTAssertEqual(controller.appliedPresets, ["focus"])
        XCTAssertTrue(state.lastDesktopControlResult.contains("off"))
    }

    func testEnablingDesktopControlPromptsOnce() {
        let state = OverlayState()
        let controller = SpyDesktopController()
        state.desktopController = controller

        state.setDesktopControl(enabled: true)
        XCTAssertTrue(state.desktopControlEnabled)
        XCTAssertTrue(DesktopControlSettings.enabled)
        XCTAssertEqual(controller.permissionRequests, 1)

        // Turning off must not prompt.
        state.setDesktopControl(enabled: false)
        XCTAssertFalse(DesktopControlSettings.enabled)
        XCTAssertEqual(controller.permissionRequests, 1)
    }
}
