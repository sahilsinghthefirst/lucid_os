// Tests for notes DTO decoding, the notes-command detector, and the overlay
// state's clipboard-backed notes flow.
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import XCTest
@testable import LucidOSApp

/// Fake clipboard so state tests don't touch the real pasteboard.
struct FakeClipboard: ClipboardReading {
    var text: String?
    var app: String? = "TestApp"
    func readText() -> String? { text }
    func frontmostAppName() -> String? { app }
}

final class NotesDTOTests: XCTestCase {

    func testNotePreviewDecodes() throws {
        let json = """
        {"note": "Research.md", "relative_path": "Research.md",
         "summary": "A short summary.", "key_points": ["a", "b"],
         "char_count": 128}
        """.data(using: .utf8)!
        let p = try JSONDecoder().decode(NotePreview.self, from: json)
        XCTAssertEqual(p.note, "Research.md")
        XCTAssertEqual(p.relativePath, "Research.md")
        XCTAssertEqual(p.keyPoints, ["a", "b"])
        XCTAssertEqual(p.charCount, 128)
    }

    func testNotesStatusDecodes() throws {
        let json = """
        {"notes_root": "/tmp/n", "default_note": "R.md", "configured": true,
         "notes_enabled": true, "auto_append": false, "is_default_root": false,
         "last_note_result": {"note": "R.md", "relative_path": "R.md",
           "created": true, "chars_written": 42}}
        """.data(using: .utf8)!
        let s = try JSONDecoder().decode(NotesStatus.self, from: json)
        XCTAssertEqual(s.notesRoot, "/tmp/n")
        XCTAssertTrue(s.configured)
        XCTAssertEqual(s.lastNoteResult?.charsWritten, 42)
        XCTAssertTrue(s.lastNoteResult?.created ?? false)
    }
}

final class NotesCommandDetectorTests: XCTestCase {
    func testDetectsNotesCommands() {
        for t in ["add this to notes", "save this excerpt", "add clipboard to notes",
                  "summarize this into notes", "jot this down"] {
            XCTAssertTrue(NotesCommandDetector.looksLikeNotesCommand(t), t)
        }
    }
    func testIgnoresNonNotesCommands() {
        for t in ["coding mode", "research mode", "two column layout", "dark mode"] {
            XCTAssertFalse(NotesCommandDetector.looksLikeNotesCommand(t), t)
        }
    }
}

@MainActor
final class NotesStateTests: XCTestCase {

    func testNotesCommandWithClipboardParksPendingWithPreview() async {
        let state = OverlayState()
        state.clipboard = FakeClipboard(text: "Some captured text.")
        state.promptText = "add this to notes"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertNotNil(state.pendingConfirmation)
        XCTAssertEqual(state.pendingConfirmation?.toolName, "capture_clipboard_to_note")
        XCTAssertNotNil(state.notePreview)
    }

    func testEmptyClipboardShowsMessageAndDoesNotPark() async {
        let state = OverlayState()
        state.clipboard = FakeClipboard(text: nil)   // empty clipboard
        state.promptText = "add this to notes"
        await state.submitPrompt(to: MockBackendClient())

        XCTAssertNil(state.pendingConfirmation)
        XCTAssertNil(state.notePreview)
        XCTAssertTrue(state.lastBackendMessage.lowercased().contains("clipboard"))
    }

    func testNonNotesCommandNeverReadsClipboard() async {
        // A clipboard that would crash the test if read.
        final class ExplodingClipboard: ClipboardReading {
            func readText() -> String? { XCTFail("must not read clipboard"); return nil }
            func frontmostAppName() -> String? { nil }
        }
        let state = OverlayState()
        state.clipboard = ExplodingClipboard()
        state.promptText = "coding mode"   // not a notes command
        await state.submitPrompt(to: MockBackendClient())
        XCTAssertEqual(state.activeProfile, "coding")
    }

    func testCancelClearsNotePreview() async {
        let state = OverlayState()
        let backend = MockBackendClient()
        state.clipboard = FakeClipboard(text: "text")
        state.promptText = "add this to notes"
        await state.submitPrompt(to: backend)
        XCTAssertNotNil(state.notePreview)

        await state.cancelPending(backend: backend)
        XCTAssertNil(state.pendingConfirmation)
        XCTAssertNil(state.notePreview)
    }

    func testRefreshStatusPicksUpNotes() async {
        let state = OverlayState()
        await state.refreshStatus(from: MockBackendClient())
        XCTAssertFalse(state.notesStatus.configured)  // mock is unconfigured
        XCTAssertEqual(state.notesStatus.defaultNote, "LucidOS.md")
    }
}
