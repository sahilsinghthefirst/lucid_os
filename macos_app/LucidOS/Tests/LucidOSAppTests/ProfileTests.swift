// Tests for the Swift profile models, DTO decoding, and window-role
// classification + assignment.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

final class ProfileDTOTests: XCTestCase {

    func testProfileSummaryDecodesBackendSnakeCase() throws {
        let json = """
        {"id": "research", "name": "Research", "layout_preset": "research",
         "readability_density": "balanced",
         "use_case": "Reading and summarizing."}
        """.data(using: .utf8)!
        let summary = try JSONDecoder().decode(ProfileSummary.self, from: json)
        XCTAssertEqual(summary.id, "research")
        XCTAssertEqual(summary.layoutPreset, "research")
        XCTAssertEqual(summary.readabilityDensity, .balanced)
        XCTAssertEqual(summary.name, "Research")
    }

    func testBuiltInCatalogHasSevenProfiles() {
        let ids = Set(ProfileCatalog.builtIn.map(\.id))
        XCTAssertEqual(ids, [
            "research", "coding", "reading", "focus",
            "ai_workspace", "debugging", "compact_travel",
        ])
    }

    func testCatalogLayoutLookup() {
        XCTAssertEqual(ProfileCatalog.layoutPreset(for: "coding"), "coding")
        XCTAssertEqual(ProfileCatalog.layoutPreset(for: "reading"), "reading")
        // Unknown → safe fallback.
        XCTAssertEqual(ProfileCatalog.layoutPreset(for: "ghost"), "two_column_16_9")
    }
}

final class WindowRoleClassifierTests: XCTestCase {
    private let c = WindowRoleClassifier()

    func testAppNameClassification() {
        XCTAssertEqual(c.role(app: "Safari"), .browser)
        XCTAssertEqual(c.role(app: "Google Chrome"), .browser)
        XCTAssertEqual(c.role(app: "Visual Studio Code"), .code)
        XCTAssertEqual(c.role(app: "Xcode"), .code)
        XCTAssertEqual(c.role(app: "Terminal"), .terminal)
        XCTAssertEqual(c.role(app: "iTerm2"), .terminal)
        XCTAssertEqual(c.role(app: "Obsidian"), .notes)
        XCTAssertEqual(c.role(app: "Preview"), .pdfReading)
        XCTAssertEqual(c.role(app: "ChatGPT"), .ai)
        XCTAssertEqual(c.role(app: "SomeRandomApp"), .other)
    }

    func testTitleRefinesBrowserToPdfOrAi() {
        XCTAssertEqual(c.role(app: "Safari", title: "paper.pdf"), .pdfReading)
        XCTAssertEqual(c.role(app: "Chrome", title: "ChatGPT — chat"), .ai)
        // Plain browser stays a browser.
        XCTAssertEqual(c.role(app: "Safari", title: "News"), .browser)
    }
}

final class WindowAssignmentTests: XCTestCase {

    func testCodingAssignsTerminalEditorDocsPositionally() {
        // Discovery order deliberately shuffled; assignment should place by
        // role: region0=terminal, region1=code, region2=browser.
        let roles: [WindowRole] = [.browser, .code, .terminal]
        let prefs = ProfileLayoutPlan.regionPreferences(for: "coding", regionCount: 3)
        let assignment = WindowAssignment.assign(roles: roles, regionPreferences: prefs)
        XCTAssertEqual(assignment[0], 2)  // terminal window
        XCTAssertEqual(assignment[1], 1)  // code window
        XCTAssertEqual(assignment[2], 0)  // browser window
    }

    func testResearchPrimaryRegionGetsBrowser() {
        // research regions: [notes, browser/pdf(primary), ai]
        let roles: [WindowRole] = [.ai, .browser, .notes]
        let prefs = ProfileLayoutPlan.regionPreferences(for: "research", regionCount: 3)
        let a = WindowAssignment.assign(roles: roles, regionPreferences: prefs)
        XCTAssertEqual(a[0], 2)  // notes
        XCTAssertEqual(a[1], 1)  // browser (primary center)
        XCTAssertEqual(a[2], 0)  // ai
    }

    func testFallbackFillWhenRolesMissing() {
        // No terminal/code/browser present: pass-2 fills in discovery order.
        let roles: [WindowRole] = [.other, .other]
        let prefs = ProfileLayoutPlan.regionPreferences(for: "coding", regionCount: 3)
        let a = WindowAssignment.assign(roles: roles, regionPreferences: prefs)
        // Two windows fill the first two regions; third stays empty.
        XCTAssertEqual(a[0], 0)
        XCTAssertEqual(a[1], 1)
        XCTAssertNil(a[2])
    }

    func testEachWindowUsedAtMostOnce() {
        let roles: [WindowRole] = [.code, .code, .terminal]
        let prefs = ProfileLayoutPlan.regionPreferences(for: "coding", regionCount: 3)
        let a = WindowAssignment.assign(roles: roles, regionPreferences: prefs)
        let used = a.compactMap { $0 }
        XCTAssertEqual(used.count, Set(used).count)  // no duplicates
    }

    func testGenericLayoutUsesDiscoveryOrder() {
        let roles: [WindowRole] = [.browser, .code]
        let prefs = ProfileLayoutPlan.regionPreferences(
            for: "two_column_16_9", regionCount: 2)
        let a = WindowAssignment.assign(roles: roles, regionPreferences: prefs)
        XCTAssertEqual(a, [0, 1])  // no role bias → in order
    }
}

final class HotkeyStatusTests: XCTestCase {
    func testGlobalFlagAndLabels() {
        XCTAssertTrue(HotkeyStatus.registered.isGlobal)
        XCTAssertFalse(HotkeyStatus.localOnlyFallback.isGlobal)
        XCTAssertFalse(HotkeyStatus.failed.isGlobal)
        XCTAssertFalse(HotkeyStatus.unavailable.isGlobal)
    }
}
