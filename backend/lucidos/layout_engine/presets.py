"""Layout presets in normalized coordinates.

All geometry is normalized to the unit square (0.0-1.0) so presets are
independent of the physical display: the same preset tiles a 32:9 XREAL
ultrawide, a 21:9 mode, or a plain MacBook panel. `resolve()` converts to
pixel rects for the executor.

The seven required V1 presets are defined in docs/V1_SCOPE.md.
"""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Rect:
    """Normalized rectangle: origin top-left, all values in 0.0-1.0."""

    x: float
    y: float
    width: float
    height: float

    def __post_init__(self) -> None:
        for name in ("x", "y", "width", "height"):
            value = getattr(self, name)
            if not 0.0 <= value <= 1.0:
                raise ValueError(f"Rect.{name}={value} outside 0.0-1.0")
        if self.x + self.width > 1.0 + 1e-9:
            raise ValueError("Rect extends past right edge")
        if self.y + self.height > 1.0 + 1e-9:
            raise ValueError("Rect extends past bottom edge")


@dataclass(frozen=True)
class PixelRect:
    x: int
    y: int
    width: int
    height: int


@dataclass(frozen=True)
class Slot:
    """A named region of the workspace a window can be assigned to."""

    name: str
    rect: Rect


@dataclass(frozen=True)
class LayoutPreset:
    name: str
    description: str
    designed_for_aspect: str  # e.g. "32:9"; informational, not enforced
    slots: tuple[Slot, ...]

    def slot_names(self) -> list[str]:
        return [slot.name for slot in self.slots]


def _columns(names: list[str]) -> tuple[Slot, ...]:
    """Equal-width full-height columns, left to right."""
    width = 1.0 / len(names)
    return tuple(
        Slot(name, Rect(x=i * width, y=0.0, width=width, height=1.0))
        for i, name in enumerate(names)
    )


_PRESETS: dict[str, LayoutPreset] = {}


def _register(preset: LayoutPreset) -> None:
    _PRESETS[preset.name] = preset


_register(
    LayoutPreset(
        name="two_column_16_9",
        description="Two 16:9 halves of a 32:9 workspace.",
        designed_for_aspect="32:9",
        slots=_columns(["left", "right"]),
    )
)

_register(
    LayoutPreset(
        name="three_column",
        description="Three equal columns (~10.67:9 each on a 32:9 display).",
        designed_for_aspect="32:9",
        slots=_columns(["left", "center", "right"]),
    )
)

_register(
    LayoutPreset(
        name="coding",
        description="Wide editor center, terminal left, docs/browser right.",
        designed_for_aspect="32:9",
        slots=(
            Slot("terminal", Rect(0.0, 0.0, 0.22, 1.0)),
            Slot("editor", Rect(0.22, 0.0, 0.50, 1.0)),
            Slot("reference", Rect(0.72, 0.0, 0.28, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="research",
        description="Reading pane center-left, notes right, sources far left.",
        designed_for_aspect="32:9",
        slots=(
            Slot("sources", Rect(0.0, 0.0, 0.20, 1.0)),
            Slot("reading", Rect(0.20, 0.0, 0.48, 1.0)),
            Slot("notes", Rect(0.68, 0.0, 0.32, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="ai_workspace",
        description=(
            "Main work app center, AI chat right, context/monitor panel left."
        ),
        designed_for_aspect="32:9",
        slots=(
            Slot("context", Rect(0.0, 0.0, 0.18, 1.0)),
            Slot("main", Rect(0.18, 0.0, 0.52, 1.0)),
            Slot("assistant", Rect(0.70, 0.0, 0.30, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="pdf_notes",
        description="PDF/reader on the left half, notes on the right half.",
        designed_for_aspect="32:9",
        slots=(
            Slot("document", Rect(0.0, 0.0, 0.55, 1.0)),
            Slot("notes", Rect(0.55, 0.0, 0.45, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="reading",
        description="One large centered reading region, minimal sides.",
        designed_for_aspect="32:9",
        slots=(Slot("document", Rect(0.20, 0.0, 0.60, 1.0)),),
    )
)

_register(
    LayoutPreset(
        name="focus",
        description="One dominant centered region; least clutter.",
        designed_for_aspect="32:9",
        slots=(Slot("main", Rect(0.25, 0.0, 0.50, 1.0)),),
    )
)

_register(
    LayoutPreset(
        name="debugging",
        description="Editor primary, terminal/logs, browser/docs.",
        designed_for_aspect="32:9",
        slots=(
            Slot("editor", Rect(0.0, 0.0, 0.45, 1.0)),
            Slot("logs", Rect(0.45, 0.0, 0.25, 1.0)),
            Slot("reference", Rect(0.70, 0.0, 0.30, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="compact_travel",
        description="Two wide readable regions; fewer, bigger areas.",
        designed_for_aspect="any",
        slots=(
            Slot("main", Rect(0.0, 0.0, 0.62, 1.0)),
            Slot("side", Rect(0.62, 0.0, 0.38, 1.0)),
        ),
    )
)

_register(
    LayoutPreset(
        name="custom_prompt_layout",
        description=(
            "Template for model-generated layouts: starts as a single "
            "full-workspace slot; the command router replaces the slots with "
            "validated geometry from the user's prompt."
        ),
        designed_for_aspect="any",
        slots=(Slot("main", Rect(0.0, 0.0, 1.0, 1.0)),),
    )
)


def list_presets() -> list[LayoutPreset]:
    return list(_PRESETS.values())


def get_preset(name: str) -> LayoutPreset:
    try:
        return _PRESETS[name]
    except KeyError:
        known = ", ".join(sorted(_PRESETS))
        raise KeyError(f"Unknown preset {name!r}; known presets: {known}") from None


def resolve(preset: LayoutPreset, width: int, height: int) -> dict[str, PixelRect]:
    """Convert a preset's normalized slots to pixel rects for a display."""
    if width <= 0 or height <= 0:
        raise ValueError("Display dimensions must be positive")
    return {
        slot.name: PixelRect(
            x=round(slot.rect.x * width),
            y=round(slot.rect.y * height),
            width=round(slot.rect.width * width),
            height=round(slot.rect.height * height),
        )
        for slot in preset.slots
    }
