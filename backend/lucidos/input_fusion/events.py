"""Normalized input events.

Every input modality — keyboard today; gaze, EMG, and silent speech later —
produces the same nine event types. The rest of LucidOS never knows or cares
which device an event came from, which is what lets future hardware land
without re-architecting.

Only the keyboard source is real in V1. The other sources are stubs that
exist so the overlay's dummy panels and tests have something to talk to.
"""

from __future__ import annotations

import time
from dataclasses import dataclass, field
from enum import Enum


class InputEventType(str, Enum):
    OPEN_COMMAND = "OPEN_COMMAND"
    CONFIRM = "CONFIRM"
    CANCEL = "CANCEL"
    SELECT = "SELECT"
    BACK = "BACK"
    SCROLL_UP = "SCROLL_UP"
    SCROLL_DOWN = "SCROLL_DOWN"
    NEXT_WINDOW = "NEXT_WINDOW"
    PREVIOUS_WINDOW = "PREVIOUS_WINDOW"


class InputSource(str, Enum):
    KEYBOARD = "keyboard"  # real in V1
    GAZE_STUB = "gaze_stub"  # Stage 2: XREAL Eye head/gaze targeting
    EMG_STUB = "emg_stub"  # Stage 3: EMG wristband micro-gestures
    SILENT_SPEECH_STUB = "silent_speech_stub"  # Stage 4


@dataclass(frozen=True)
class InputEvent:
    type: InputEventType
    source: InputSource
    timestamp: float = field(default_factory=time.time)


class StubEventSource:
    """A fake device that emits normalized events on demand.

    Used by tests and by the overlay's dummy gaze/EMG/silent-speech panels to
    demonstrate the input-fusion path before real hardware exists.

    Safety note: stub sources must never be able to emit CONFIRM for a
    confirmation-required action in a real session; the overlay only accepts
    CONFIRM from the KEYBOARD source in V1.
    """

    def __init__(self, source: InputSource) -> None:
        self.source = source
        self._queue: list[InputEvent] = []

    def emit(self, event_type: InputEventType) -> InputEvent:
        event = InputEvent(type=event_type, source=self.source)
        self._queue.append(event)
        return event

    def drain(self) -> list[InputEvent]:
        events, self._queue = self._queue, []
        return events
