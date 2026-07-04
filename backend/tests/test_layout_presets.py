import pytest

from lucidos.layout_engine import Rect, get_preset, list_presets, resolve

REQUIRED_PRESETS = {
    "two_column_16_9",
    "three_column",
    "coding",
    "research",
    "ai_workspace",
    "pdf_notes",
    "custom_prompt_layout",
}


def test_all_required_presets_exist():
    names = {p.name for p in list_presets()}
    assert REQUIRED_PRESETS <= names


def test_unknown_preset_raises():
    with pytest.raises(KeyError, match="Unknown preset"):
        get_preset("nope")


@pytest.mark.parametrize("preset", list_presets(), ids=lambda p: p.name)
def test_slots_stay_inside_unit_square(preset):
    for slot in preset.slots:
        r = slot.rect
        assert 0.0 <= r.x and r.x + r.width <= 1.0 + 1e-9
        assert 0.0 <= r.y and r.y + r.height <= 1.0 + 1e-9


@pytest.mark.parametrize(
    "name,expected_columns", [("two_column_16_9", 2), ("three_column", 3)]
)
def test_tiling_modes_cover_full_width(name, expected_columns):
    preset = get_preset(name)
    assert len(preset.slots) == expected_columns
    total_width = sum(slot.rect.width for slot in preset.slots)
    assert total_width == pytest.approx(1.0)


def test_two_column_halves_are_16_9_on_32_9_display():
    frames = resolve(get_preset("two_column_16_9"), 3840, 1080)
    for frame in frames.values():
        assert frame.width / frame.height == pytest.approx(16 / 9, rel=1e-3)


def test_resolve_pixel_geometry():
    frames = resolve(get_preset("three_column"), 3840, 1080)
    assert frames["left"].x == 0
    assert frames["center"].x == 1280
    assert frames["right"].x == 2560
    assert all(f.height == 1080 for f in frames.values())


def test_resolve_rejects_bad_dimensions():
    with pytest.raises(ValueError):
        resolve(get_preset("coding"), 0, 1080)


def test_rect_validation():
    with pytest.raises(ValueError):
        Rect(0.8, 0.0, 0.5, 1.0)  # extends past right edge
    with pytest.raises(ValueError):
        Rect(-0.1, 0.0, 0.5, 1.0)
