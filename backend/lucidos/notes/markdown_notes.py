"""Markdown note formatting for Obsidian/local vaults.

Pure formatting + path-containment logic, fully testable on Linux. Actual
file writes only ever target paths inside the configured notes folder
(enforced here, and again by the safety guard's category policy).
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from pathlib import Path


@dataclass(frozen=True)
class NoteCapture:
    """One captured note entry (docs/V1_SCOPE.md notes requirements)."""

    content: str
    source_app: str | None = None
    source_url: str | None = None
    source_title: str | None = None
    original_excerpt: str | None = None
    captured_at: datetime | None = None


def format_note_entry(capture: NoteCapture) -> str:
    """Render a capture as a Markdown section to append to a note."""
    timestamp = (capture.captured_at or datetime.now()).strftime("%Y-%m-%d %H:%M")
    lines = [f"## {timestamp}", ""]

    source_bits = []
    if capture.source_app:
        source_bits.append(f"app: {capture.source_app}")
    if capture.source_title and capture.source_url:
        source_bits.append(f"[{capture.source_title}]({capture.source_url})")
    elif capture.source_url:
        source_bits.append(capture.source_url)
    elif capture.source_title:
        source_bits.append(capture.source_title)
    if source_bits:
        lines.append(f"*Source: {' — '.join(source_bits)}*")
        lines.append("")

    lines.append(capture.content.strip())

    if capture.original_excerpt:
        lines.append("")
        lines.append("> " + capture.original_excerpt.strip().replace("\n", "\n> "))

    lines.append("")
    return "\n".join(lines)


def resolve_note_path(notes_folder: Path, note_name: str) -> Path:
    """Resolve a note path, refusing anything outside the notes folder."""
    if not note_name.endswith(".md"):
        note_name = f"{note_name}.md"
    folder = notes_folder.resolve()
    target = (folder / note_name).resolve()
    if folder != target and folder not in target.parents:
        raise ValueError(
            f"Note path {note_name!r} escapes the configured notes folder"
        )
    return target


def append_note(notes_folder: Path, note_name: str, capture: NoteCapture) -> Path:
    """Append a capture to a note, creating the note if needed."""
    target = resolve_note_path(notes_folder, note_name)
    target.parent.mkdir(parents=True, exist_ok=True)
    entry = format_note_entry(capture)
    with target.open("a", encoding="utf-8") as fh:
        if target.stat().st_size > 0:
            fh.write("\n")
        fh.write(entry)
    return target
