from datetime import datetime
from pathlib import Path

import pytest

from lucidos.notes import NoteCapture, format_note_entry
from lucidos.notes.markdown_notes import append_note, resolve_note_path

CAPTURED_AT = datetime(2026, 7, 4, 15, 30)


def test_format_includes_required_fields():
    entry = format_note_entry(
        NoteCapture(
            content="XREAL ultrawide needs extended-display mode.",
            source_app="Safari",
            source_url="https://tutorials.xreal.com/",
            source_title="UltraWide Mode",
            original_excerpt="The glasses must function as an extended display.",
            captured_at=CAPTURED_AT,
        )
    )
    assert "## 2026-07-04 15:30" in entry
    assert "app: Safari" in entry
    assert "[UltraWide Mode](https://tutorials.xreal.com/)" in entry
    assert "extended-display mode" in entry
    assert "> The glasses must function" in entry


def test_format_minimal_capture():
    entry = format_note_entry(NoteCapture(content="Just a thought", captured_at=CAPTURED_AT))
    assert "Just a thought" in entry
    assert "Source" not in entry


def test_note_path_containment(tmp_path: Path):
    assert resolve_note_path(tmp_path, "research").name == "research.md"
    with pytest.raises(ValueError, match="escapes"):
        resolve_note_path(tmp_path, "../outside")


def test_append_creates_and_appends(tmp_path: Path):
    first = append_note(tmp_path, "log", NoteCapture(content="one", captured_at=CAPTURED_AT))
    append_note(tmp_path, "log", NoteCapture(content="two", captured_at=CAPTURED_AT))
    text = first.read_text(encoding="utf-8")
    assert text.count("## 2026-07-04") == 2
    assert "one" in text and "two" in text
