"""Deterministic fallback summarizer — no LLM required.

V0 summarization is intentionally dumb and safe: it trims the text and takes
the first few sentences as a summary, and turns the leading lines/sentences
into bullet "key points". It is clearly labelled as a deterministic fallback
so nobody mistakes it for model output. When an LLM provider is configured,
a future version can swap in model summarization behind the same interface —
but tests never require a live model.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

_SENTENCE_SPLIT = re.compile(r"(?<=[.!?])\s+")

FALLBACK_LABEL = "deterministic fallback summary"


@dataclass(frozen=True)
class Summary:
    text: str
    key_points: tuple[str, ...]
    method: str = FALLBACK_LABEL


def summarize(text: str, max_sentences: int = 2, max_points: int = 4) -> Summary:
    """Trim and extract a short summary + a few key-point bullets."""
    cleaned = " ".join(text.split())
    if not cleaned:
        return Summary(text="", key_points=())

    sentences = [s.strip() for s in _SENTENCE_SPLIT.split(cleaned) if s.strip()]
    summary_text = " ".join(sentences[:max_sentences]) if sentences else cleaned

    # Key points: prefer non-empty original lines; fall back to sentences.
    raw_lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    candidates = raw_lines if len(raw_lines) > 1 else sentences
    key_points = tuple(_trim_point(p) for p in candidates[:max_points])

    return Summary(text=summary_text, key_points=key_points)


def _trim_point(point: str, limit: int = 140) -> str:
    point = " ".join(point.split())
    if len(point) <= limit:
        return point
    return point[: limit - 1].rstrip() + "…"
