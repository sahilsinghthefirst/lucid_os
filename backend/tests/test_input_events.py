from lucidos.input_fusion import InputEventType, InputSource, StubEventSource

REQUIRED_EVENTS = {
    "OPEN_COMMAND",
    "CONFIRM",
    "CANCEL",
    "SELECT",
    "BACK",
    "SCROLL_UP",
    "SCROLL_DOWN",
    "NEXT_WINDOW",
    "PREVIOUS_WINDOW",
}


def test_all_nine_event_types_exist():
    assert {e.value for e in InputEventType} == REQUIRED_EVENTS


def test_stub_sources_exist_for_future_modalities():
    assert {s.value for s in InputSource} == {
        "keyboard",
        "gaze_stub",
        "emg_stub",
        "silent_speech_stub",
    }


def test_stub_source_emits_normalized_events():
    source = StubEventSource(InputSource.EMG_STUB)
    event = source.emit(InputEventType.CONFIRM)
    assert event.type is InputEventType.CONFIRM
    assert event.source is InputSource.EMG_STUB
    assert event.timestamp > 0

    drained = source.drain()
    assert drained == [event]
    assert source.drain() == []
