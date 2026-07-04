"""Input fusion: every input device normalizes to the same event stream."""

from lucidos.input_fusion.events import (
    InputEvent,
    InputEventType,
    InputSource,
    StubEventSource,
)

__all__ = ["InputEvent", "InputEventType", "InputSource", "StubEventSource"]
