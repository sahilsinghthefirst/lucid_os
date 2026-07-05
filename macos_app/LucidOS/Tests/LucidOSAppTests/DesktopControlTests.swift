// Tests for the macOS desktop-control layer: settings default, region
// mapping, and the safety gate (disabled => no execution attempt).
// Run on a Mac: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
import CoreGraphics
@testable import LucidOSApp

// MARK: - Test doubles

/// Records whether window discovery was ever attempted.
final class SpyWindowDiscovery: WindowDiscovering {
    private(set) var callCount = 0
    var stubbed: [DiscoveredWindow] = []
    func visibleWindows(excludingPID excluded: pid_t) -> [DiscoveredWindow] {
        callCount += 1
        return stubbed
    }
}

/// Configurable permission double — never touches the real AX subsystem.
final class StubPermission: AccessibilityChecking {
    var trusted: Bool
    private(set) var promptCount = 0
    init(trusted: Bool) { self.trusted = trusted }
    func isTrusted() -> Bool { trusted }
    func promptForPermission() { promptCount += 1 }
}

// MARK: - Settings

final class DesktopControlSettingsTests: XCTestCase {
    private let key = "lucidos.desktopControlEnabled"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: key)
    }
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: key)
        super.tearDown()
    }

    func testDefaultsOff() {
        XCTAssertFalse(DesktopControlSettings.enabled)
    }

    func testPersists() {
        DesktopControlSettings.enabled = true
        XCTAssertTrue(DesktopControlSettings.enabled)
        DesktopControlSettings.enabled = false
        XCTAssertFalse(DesktopControlSettings.enabled)
    }
}

// MARK: - Region mapper

final class LayoutRegionMapperTests: XCTestCase {
    private let mapper = LayoutRegionMapper()
    private let bounds = CGRect(x: 0, y: 0, width: 3840, height: 1080)

    func testColumnCounts() {
        XCTAssertEqual(mapper.regions(for: "two_column_16_9", in: bounds).count, 2)
        XCTAssertEqual(mapper.regions(for: "three_column", in: bounds).count, 3)
        XCTAssertEqual(mapper.regions(for: "research", in: bounds).count, 3)
        XCTAssertEqual(mapper.regions(for: "coding", in: bounds).count, 3)
        XCTAssertEqual(mapper.regions(for: "ai_workspace", in: bounds).count, 3)
        XCTAssertEqual(mapper.regions(for: "reading", in: bounds).count, 1)
        XCTAssertEqual(mapper.regions(for: "focus", in: bounds).count, 1)
    }

    func testRegionsStayInsideBounds() {
        for preset in ["two_column_16_9", "three_column", "research", "coding",
                       "ai_workspace", "pdf_notes", "reading", "focus"] {
            for rect in mapper.regions(for: preset, in: bounds) {
                XCTAssertGreaterThanOrEqual(rect.minX, bounds.minX - 0.001)
                XCTAssertLessThanOrEqual(rect.maxX, bounds.maxX + 0.001)
                XCTAssertGreaterThan(rect.width, 0)
                XCTAssertEqual(rect.height, bounds.height, accuracy: 0.001)
            }
        }
    }

    func testTwoColumnHalvesTileFullWidthWithoutOverlap() {
        let regions = mapper.regions(for: "two_column_16_9", in: bounds)
        XCTAssertEqual(regions[0].minX, 0, accuracy: 0.001)
        XCTAssertEqual(regions[0].maxX, regions[1].minX, accuracy: 0.001)
        XCTAssertEqual(regions[1].maxX, bounds.maxX, accuracy: 0.001)
    }

    func testUnknownPresetFallsBackToTwoColumn() {
        XCTAssertEqual(mapper.regions(for: "nonsense", in: bounds).count, 2)
    }

    func testBoundsOffsetIsRespected() {
        let offset = CGRect(x: 100, y: 50, width: 1000, height: 800)
        let regions = mapper.regions(for: "two_column_16_9", in: offset)
        XCTAssertEqual(regions[0].minX, 100, accuracy: 0.001)
        XCTAssertEqual(regions[0].minY, 50, accuracy: 0.001)
    }
}

// MARK: - Executor safety gate

@MainActor
final class WindowLayoutExecutorTests: XCTestCase {

    func testDisabledMeansNoExecutionAttempt() async {
        let discovery = SpyWindowDiscovery()
        let permission = StubPermission(trusted: true)
        let executor = WindowLayoutExecutor(
            permission: permission,
            discovery: discovery,
            isEnabled: { false }   // desktop control OFF
        )

        let result = await executor.apply(preset: "research")

        XCTAssertEqual(result, .disabled)
        XCTAssertEqual(discovery.callCount, 0, "must not discover when disabled")
        XCTAssertFalse(result.succeeded)
    }

    func testEnabledButPermissionMissingDoesNotDiscover() async {
        let discovery = SpyWindowDiscovery()
        let executor = WindowLayoutExecutor(
            permission: StubPermission(trusted: false),
            discovery: discovery,
            isEnabled: { true }
        )

        let result = await executor.apply(preset: "research")

        XCTAssertEqual(result, .permissionMissing)
        XCTAssertEqual(discovery.callCount, 0, "must not discover without permission")
    }

    func testEnabledAndGrantedButNoWindows() async {
        let discovery = SpyWindowDiscovery()   // returns []
        let executor = WindowLayoutExecutor(
            permission: StubPermission(trusted: true),
            discovery: discovery,
            isEnabled: { true }
        )

        let result = await executor.apply(preset: "research")

        XCTAssertEqual(result, .noWindows)
        XCTAssertEqual(discovery.callCount, 1)
    }

    func testAccessibilityStatusReflectsEnableAndTrust() {
        let granted = WindowLayoutExecutor(
            permission: StubPermission(trusted: true),
            discovery: SpyWindowDiscovery(),
            isEnabled: { true }
        )
        XCTAssertEqual(granted.accessibilityStatus, .granted)

        let missing = WindowLayoutExecutor(
            permission: StubPermission(trusted: false),
            discovery: SpyWindowDiscovery(),
            isEnabled: { true }
        )
        XCTAssertEqual(missing.accessibilityStatus, .missing)

        let off = WindowLayoutExecutor(
            permission: StubPermission(trusted: true),
            discovery: SpyWindowDiscovery(),
            isEnabled: { false }
        )
        XCTAssertEqual(off.accessibilityStatus, .unknown)
    }

    func testRequestPermissionOnlyPromptsWhenAsked() {
        let permission = StubPermission(trusted: false)
        let executor = WindowLayoutExecutor(
            permission: permission,
            discovery: SpyWindowDiscovery(),
            isEnabled: { true }
        )
        XCTAssertEqual(permission.promptCount, 0)  // no prompt on construction
        executor.requestPermission()
        XCTAssertEqual(permission.promptCount, 1)
    }
}

// MARK: - Frontmost emphasis (focus preset)

final class FrontmostEmphasisTests: XCTestCase {
    private func window(_ app: String) -> DiscoveredWindow {
        DiscoveredWindow(
            appName: app, title: "",
            frame: CGRect(x: 0, y: 0, width: 100, height: 100),
            element: AXUIElementCreateApplication(getpid())
        )
    }

    func testFocusPutsFrontmostWindowFirst() {
        let windows = [window("Safari"), window("Terminal"), window("Xcode")]
        let out = WindowLayoutExecutor.windowsEmphasizingFrontmost(
            windows, preset: "focus", frontmostApp: "Xcode"
        )
        XCTAssertEqual(out.map { $0.appName }, ["Xcode", "Safari", "Terminal"])
    }

    func testFocusWithFrontmostAlreadyFirstIsUnchanged() {
        let windows = [window("Xcode"), window("Safari")]
        let out = WindowLayoutExecutor.windowsEmphasizingFrontmost(
            windows, preset: "focus", frontmostApp: "Xcode"
        )
        XCTAssertEqual(out.map { $0.appName }, ["Xcode", "Safari"])
    }

    func testNonFocusPresetIsUnchanged() {
        let windows = [window("Safari"), window("Terminal"), window("Xcode")]
        let out = WindowLayoutExecutor.windowsEmphasizingFrontmost(
            windows, preset: "coding", frontmostApp: "Xcode"
        )
        XCTAssertEqual(out.map { $0.appName }, ["Safari", "Terminal", "Xcode"])
    }

    func testFocusWithNoFrontmostMatchIsUnchanged() {
        let windows = [window("Safari"), window("Terminal")]
        let out = WindowLayoutExecutor.windowsEmphasizingFrontmost(
            windows, preset: "focus", frontmostApp: "Xcode"
        )
        XCTAssertEqual(out.map { $0.appName }, ["Safari", "Terminal"])
    }
}

// MARK: - Result summaries

final class DesktopControlResultTests: XCTestCase {
    func testSummaries() {
        XCTAssertTrue(DesktopControlResult.disabled.summary.contains("off"))
        XCTAssertTrue(DesktopControlResult.applied(moved: 3, regions: 3).succeeded)
        XCTAssertFalse(DesktopControlResult.applied(moved: 0, regions: 2).succeeded)
        XCTAssertTrue(
            DesktopControlResult.applied(moved: 1, regions: 3).summary.contains("partial")
        )
    }
}
