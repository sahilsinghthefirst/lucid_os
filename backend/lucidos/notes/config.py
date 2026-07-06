"""Notes configuration — where notes live and how writing behaves.

Local-first and explicit (docs/NOTES_CAPTURE_V0.md): the notes root comes from
LUCIDOS_NOTES_ROOT; if unset, a clearly-labelled dev folder under the system
temp dir is used so nothing is written to a surprising location. Writing
requires confirmation by default; auto-append is an opt-in override.
"""

from __future__ import annotations

import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

DEFAULT_NOTE = "LucidOS.md"


def _default_root() -> Path:
    # A visible, clearly-labelled dev location — never the user's real vault
    # unless they set LUCIDOS_NOTES_ROOT.
    return Path(tempfile.gettempdir()) / "lucidos-dev-notes"


@dataclass
class NotesConfig:
    notes_root: Path
    default_note: str = DEFAULT_NOTE
    vault_name: str | None = None
    auto_append: bool = False
    is_default_root: bool = False

    @classmethod
    def from_env(cls, env: dict[str, str]) -> "NotesConfig":
        raw_root = (env.get("LUCIDOS_NOTES_ROOT") or "").strip()
        if raw_root:
            root = Path(raw_root).expanduser()
            is_default = False
        else:
            root = _default_root()
            is_default = True

        default_note = (env.get("LUCIDOS_DEFAULT_NOTE") or "").strip() or DEFAULT_NOTE
        auto = (env.get("LUCIDOS_NOTES_AUTO_APPEND") or "").strip().lower() in (
            "1", "true", "yes", "on",
        )
        return cls(
            notes_root=root,
            default_note=default_note,
            vault_name=(env.get("LUCIDOS_NOTES_VAULT") or "").strip() or None,
            auto_append=auto,
            is_default_root=is_default,
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "notes_root": str(self.notes_root),
            "default_note": self.default_note,
            "vault_name": self.vault_name,
            "auto_append": self.auto_append,
            "is_default_root": self.is_default_root,
            # `configured` is the signal the dashboard uses to warn.
            "configured": not self.is_default_root,
            "notes_enabled": True,
        }
