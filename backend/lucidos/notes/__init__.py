"""Notes capture: Obsidian/local Markdown formatting + safe writes."""

from lucidos.notes.config import NotesConfig
from lucidos.notes.markdown_notes import NoteCapture, format_note_entry
from lucidos.notes.notes_service import (
    NotePreview,
    NoteRequest,
    NotesPathError,
    NotesService,
)
from lucidos.notes.summarizer import Summary, summarize

__all__ = [
    "NoteCapture",
    "NotePreview",
    "NoteRequest",
    "NotesConfig",
    "NotesPathError",
    "NotesService",
    "Summary",
    "format_note_entry",
    "summarize",
]
