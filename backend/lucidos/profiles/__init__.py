"""Viewing/readability profiles — the product layer above raw layouts.

A profile bundles a layout preset with readability settings and use-case
metadata (docs/VIEWING_PROFILES.md). Pure data + a registry; no LLM, no I/O.
"""

from lucidos.profiles.models import (
    ReadabilityDensity,
    ReadabilitySettings,
    ViewingProfile,
)
from lucidos.profiles.registry import ProfileRegistry, build_default_profiles

__all__ = [
    "ProfileRegistry",
    "ReadabilityDensity",
    "ReadabilitySettings",
    "ViewingProfile",
    "build_default_profiles",
]
