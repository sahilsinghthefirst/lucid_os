"""Profile data model.

A ViewingProfile answers "what should my workspace be for this kind of work?"
— it picks a layout preset, a readability density, and carries placeholders
for the model/notes/desktop-control preferences that later sprints will honor.
Readability settings exist to fight the "giant virtual screen, tiny text"
problem: in V1 they only shape LucidOS's own regions (fewer/wider columns),
never app font sizes (that's future app-specific zoom work).
"""

from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
from typing import Any


class ReadabilityDensity(str, Enum):
    COMPACT = "compact"      # many regions, tightest packing
    BALANCED = "balanced"    # default
    READABLE = "readable"    # fewer, wider regions, bigger areas
    FOCUS = "focus"          # one dominant region

    @property
    def settings(self) -> "ReadabilitySettings":
        return _DENSITY_SETTINGS[self]


@dataclass(frozen=True)
class ReadabilitySettings:
    """How readable/dense the workspace should feel.

    `active_region_scale` biases the primary region larger; the Swift layout
    executor may use it later. `minimum_region_width_ratio` and
    `preferred_column_count` cap how much a layout is allowed to subdivide.
    App-level font/zoom control is explicitly future work.
    """

    density: ReadabilityDensity
    active_region_scale: float
    minimum_region_width_ratio: float
    preferred_column_count: int
    overlay_compactness: str  # "compact" | "balanced" | "minimal"

    def to_dict(self) -> dict[str, Any]:
        return {
            "density": self.density.value,
            "active_region_scale": self.active_region_scale,
            "minimum_region_width_ratio": self.minimum_region_width_ratio,
            "preferred_column_count": self.preferred_column_count,
            "overlay_compactness": self.overlay_compactness,
        }


_DENSITY_SETTINGS: dict[ReadabilityDensity, ReadabilitySettings] = {
    ReadabilityDensity.COMPACT: ReadabilitySettings(
        ReadabilityDensity.COMPACT, 1.0, 0.18, 3, "compact"
    ),
    ReadabilityDensity.BALANCED: ReadabilitySettings(
        ReadabilityDensity.BALANCED, 1.15, 0.22, 3, "balanced"
    ),
    ReadabilityDensity.READABLE: ReadabilitySettings(
        ReadabilityDensity.READABLE, 1.3, 0.3, 2, "balanced"
    ),
    ReadabilityDensity.FOCUS: ReadabilitySettings(
        ReadabilityDensity.FOCUS, 1.6, 0.5, 1, "minimal"
    ),
}


@dataclass(frozen=True)
class ViewingProfile:
    """A named way of arranging the workspace for a kind of work."""

    id: str
    name: str
    layout_preset: str
    readability: ReadabilitySettings
    active_region_emphasis: str          # which region is primary, e.g. "editor"
    overlay_preference: str              # "passive" | "command" | "minimal"
    desktop_control_preference: str      # "prefer_on" | "prefer_off" | "unchanged"
    use_case: str
    model_provider_preference: str | None = None  # placeholder (future)
    notes_target: str | None = None               # placeholder (future)

    def summary_dict(self) -> dict[str, Any]:
        """Lightweight entry for the /profiles list."""
        return {
            "id": self.id,
            "name": self.name,
            "layout_preset": self.layout_preset,
            "readability_density": self.readability.density.value,
            "use_case": self.use_case,
        }

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "name": self.name,
            "layout_preset": self.layout_preset,
            "readability": self.readability.to_dict(),
            "active_region_emphasis": self.active_region_emphasis,
            "overlay_preference": self.overlay_preference,
            "desktop_control_preference": self.desktop_control_preference,
            "use_case": self.use_case,
            "model_provider_preference": self.model_provider_preference,
            "notes_target": self.notes_target,
        }
