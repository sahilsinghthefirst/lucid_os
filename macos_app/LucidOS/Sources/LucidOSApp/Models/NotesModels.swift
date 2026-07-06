// Notes capture models mirrored from the backend (docs/NOTES_CAPTURE_V0.md).

import Foundation

/// A no-write preview of a note entry, for the confirm card.
struct NotePreview: Codable, Equatable {
    var note: String
    var relativePath: String
    var summary: String
    var keyPoints: [String]
    var charCount: Int

    enum CodingKeys: String, CodingKey {
        case note
        case relativePath = "relative_path"
        case summary
        case keyPoints = "key_points"
        case charCount = "char_count"
    }
}

/// Backend notes configuration/status for the dashboard.
struct NotesStatus: Codable, Equatable {
    var notesRoot: String
    var defaultNote: String
    var configured: Bool
    var notesEnabled: Bool
    var autoAppend: Bool
    var isDefaultRoot: Bool
    var lastNoteResult: NoteWriteResult?

    enum CodingKeys: String, CodingKey {
        case notesRoot = "notes_root"
        case defaultNote = "default_note"
        case configured
        case notesEnabled = "notes_enabled"
        case autoAppend = "auto_append"
        case isDefaultRoot = "is_default_root"
        case lastNoteResult = "last_note_result"
    }

    static let unknown = NotesStatus(
        notesRoot: "(unknown)", defaultNote: "LucidOS.md", configured: false,
        notesEnabled: false, autoAppend: false, isDefaultRoot: true,
        lastNoteResult: nil
    )
}

struct NoteWriteResult: Codable, Equatable {
    var note: String
    var relativePath: String
    var created: Bool
    var charsWritten: Int

    enum CodingKeys: String, CodingKey {
        case note
        case relativePath = "relative_path"
        case created
        case charsWritten = "chars_written"
    }
}

/// Local heuristic: does this prompt likely want to capture a note? Only when
/// it does do we read the clipboard, so non-notes commands never ship
/// clipboard text to the backend.
enum NotesCommandDetector {
    private static let needles = [
        "note", "notes", "excerpt", "clipboard", "jot", "capture this",
        "save this", "summarize this",
    ]
    static func looksLikeNotesCommand(_ text: String) -> Bool {
        let lower = text.lowercased()
        return needles.contains { lower.contains($0) }
    }
}
