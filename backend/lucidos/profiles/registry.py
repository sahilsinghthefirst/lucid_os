"""The built-in viewing profiles and a registry to look them up.

Profiles are hardcoded in V1. User-created profiles are deferred but not
blocked: the registry is a plain container, so a future store can load extra
profiles from disk and pass them in.
"""

from __future__ import annotations

from lucidos.profiles.models import (
    ReadabilityDensity,
    ViewingProfile,
)


class ProfileRegistry:
    def __init__(self, profiles: list[ViewingProfile]) -> None:
        self._by_id: dict[str, ViewingProfile] = {}
        for profile in profiles:
            if profile.id in self._by_id:
                raise ValueError(f"Duplicate profile id {profile.id!r}")
            self._by_id[profile.id] = profile

    def all(self) -> list[ViewingProfile]:
        return list(self._by_id.values())

    def get(self, profile_id: str) -> ViewingProfile | None:
        return self._by_id.get(profile_id)

    def has(self, profile_id: str) -> bool:
        return profile_id in self._by_id


def build_default_profiles() -> ProfileRegistry:
    """The seven built-in profiles (docs/VIEWING_PROFILES.md)."""
    return ProfileRegistry(
        [
            ViewingProfile(
                id="research",
                name="Research",
                layout_preset="research",
                readability=ReadabilityDensity.BALANCED.settings,
                active_region_emphasis="reading",
                overlay_preference="passive",
                desktop_control_preference="prefer_on",
                use_case="Reading and summarizing: browser/PDF large, "
                "notes and AI side panels.",
            ),
            ViewingProfile(
                id="coding",
                name="Coding",
                layout_preset="coding",
                readability=ReadabilityDensity.BALANCED.settings,
                active_region_emphasis="editor",
                overlay_preference="passive",
                desktop_control_preference="prefer_on",
                use_case="Code editor primary, terminal secondary, "
                "browser/docs/AI side panel.",
            ),
            ViewingProfile(
                id="reading",
                name="Reading",
                layout_preset="reading",
                readability=ReadabilityDensity.READABLE.settings,
                active_region_emphasis="document",
                overlay_preference="minimal",
                desktop_control_preference="prefer_on",
                use_case="One large readable document region, minimal side "
                "panel, larger-text readability bias.",
            ),
            ViewingProfile(
                id="focus",
                name="Focus",
                layout_preset="focus",
                readability=ReadabilityDensity.FOCUS.settings,
                active_region_emphasis="main",
                overlay_preference="minimal",
                desktop_control_preference="prefer_on",
                use_case="One dominant active app, minimal overlay, "
                "least clutter.",
            ),
            ViewingProfile(
                id="ai_workspace",
                name="AI Workspace",
                layout_preset="ai_workspace",
                readability=ReadabilityDensity.BALANCED.settings,
                active_region_emphasis="main",
                overlay_preference="passive",
                desktop_control_preference="prefer_on",
                use_case="Primary work app, AI panel, notes/actions panel.",
            ),
            ViewingProfile(
                id="debugging",
                name="Debugging",
                layout_preset="debugging",
                readability=ReadabilityDensity.COMPACT.settings,
                active_region_emphasis="editor",
                overlay_preference="passive",
                desktop_control_preference="prefer_on",
                use_case="Editor + terminal/logs + browser/docs.",
            ),
            ViewingProfile(
                id="compact_travel",
                name="Compact Travel",
                layout_preset="compact_travel",
                readability=ReadabilityDensity.READABLE.settings,
                active_region_emphasis="main",
                overlay_preference="minimal",
                desktop_control_preference="unchanged",
                use_case="Fewer regions, bigger readable areas, "
                "lower density.",
            ),
        ]
    )
