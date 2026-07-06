"""Notes service: safe path handling, rich Markdown formatting, and writes.

All writes are constrained to the configured notes root
(docs/SAFETY_MODEL.md, docs/NOTES_CAPTURE_V0.md):
- only `.md` targets, path traversal blocked, no absolute escapes
- parent dirs are created only inside the root
- append-only (create-if-missing); files are never overwritten wholesale and
  never deleted
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any

from lucidos.notes.config import NotesConfig
from lucidos.notes.summarizer import Summary, summarize


class NotesPathError(ValueError):
    """A note path is unsafe (traversal, non-.md, or escapes the root)."""


@dataclass(frozen=True)
class NoteRequest:
    """Everything needed to preview or write one note entry."""

    content: str
    note: str | None = None            # note filename; None → default note
    command: str | None = None         # the user's command text
    source_app: str | None = None
    source_title: str | None = None
    source_url: str | None = None


@dataclass(frozen=True)
class NotePreview:
    note: str
    relative_path: str
    markdown: str
    summary: str
    key_points: tuple[str, ...]
    char_count: int

    def to_dict(self) -> dict[str, Any]:
        return {
            "note": self.note,
            "relative_path": self.relative_path,
            "markdown": self.markdown,
            "summary": self.summary,
            "key_points": list(self.key_points),
            "char_count": self.char_count,
        }


class NotesService:
    def __init__(self, config: NotesConfig) -> None:
        self._config = config

    @property
    def config(self) -> NotesConfig:
        return self._config

    # MARK: path safety

    def safe_path(self, note_name: str | None) -> Path:
        name = (note_name or self._config.default_note).strip()
        if not name:
            name = self._config.default_note
        if "\x00" in name:
            raise NotesPathError("note name contains a null byte")

        # Enforce .md: append if extensionless, reject other extensions.
        suffix = Path(name).suffix
        if suffix == "":
            name = f"{name}.md"
        elif suffix.lower() != ".md":
            raise NotesPathError(
                f"only .md notes are allowed, got {suffix!r}"
            )

        root = self._config.notes_root.resolve()
        target = (root / name).resolve()
        if target == root or (root != target and root not in target.parents):
            raise NotesPathError(
                f"note path {name!r} escapes the configured notes root"
            )
        return target

    def relative(self, target: Path) -> str:
        try:
            return str(target.resolve().relative_to(self._config.notes_root.resolve()))
        except ValueError:
            return target.name

    # MARK: preview (never writes)

    def preview(
        self, request: NoteRequest, now: datetime | None = None
    ) -> NotePreview:
        if not request.content.strip():
            raise ValueError("Nothing to capture: the text/selection is empty.")
        target = self.safe_path(request.note)
        summary = summarize(request.content)
        markdown = _format_entry(request, summary, now or datetime.now())
        return NotePreview(
            note=target.name,
            relative_path=self.relative(target),
            markdown=markdown,
            summary=summary.text,
            key_points=summary.key_points,
            char_count=len(markdown),
        )

    # MARK: append (writes, safely)

    def append(
        self, request: NoteRequest, now: datetime | None = None
    ) -> dict[str, Any]:
        if not request.content.strip():
            raise ValueError("Nothing to capture: the text/selection is empty.")
        target = self.safe_path(request.note)
        summary = summarize(request.content)
        entry = _format_entry(request, summary, now or datetime.now())

        # Parent dirs only inside the root (safe_path already guaranteed
        # containment).
        target.parent.mkdir(parents=True, exist_ok=True)
        created = not target.exists()
        with target.open("a", encoding="utf-8") as fh:
            if not created and target.stat().st_size > 0:
                fh.write("\n")
            fh.write(entry)

        written = entry.encode("utf-8")
        return {
            "note": target.name,
            "relative_path": self.relative(target),
            "created": created,
            "bytes_written": len(written),
            "chars_written": len(entry),
        }


def _format_entry(request: NoteRequest, summary: Summary, now: datetime) -> str:
    timestamp = now.strftime("%Y-%m-%d %H:%M")
    heading = request.command.strip() if request.command else "Captured note"
    lines: list[str] = [f"## {timestamp} — {heading}", ""]

    lines.append(f"- **Source app:** {request.source_app or 'unknown'}")
    if request.source_title and request.source_url:
        lines.append(
            f"- **Source:** [{request.source_title}]({request.source_url})"
        )
    else:
        lines.append(
            f"- **Source:** {request.source_url or request.source_title or 'unknown'}"
        )
    if request.command:
        lines.append(f'- **Command:** "{request.command.strip()}"')
    lines.append("")

    lines.append(f"**Summary** ({summary.method})")
    lines.append("")
    lines.append(summary.text or "(no summary)")
    lines.append("")

    if summary.key_points:
        lines.append("**Key points**")
        lines.append("")
        lines.extend(f"- {point}" for point in summary.key_points)
        lines.append("")

    # Original excerpt, collapsed (Obsidian renders the HTML details block).
    excerpt = request.content.strip()
    lines.append("<details>")
    lines.append("<summary>Original excerpt</summary>")
    lines.append("")
    lines.append("> " + excerpt.replace("\n", "\n> "))
    lines.append("")
    lines.append("</details>")
    lines.append("")

    lines.append("**Tags:** #lucidos <!-- add tags -->")
    lines.append("")
    return "\n".join(lines)
