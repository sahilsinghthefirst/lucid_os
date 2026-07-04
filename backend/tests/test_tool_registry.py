import pytest

from lucidos.agent_core import ToolCategory, ToolRegistry, ToolSpec, build_default_registry


def _spec(**overrides) -> ToolSpec:
    kwargs = dict(
        name="example",
        description="An example tool.",
        input_schema={"type": "object", "properties": {}},
        requires_confirmation=False,
        v1_safe=True,
        side_effects=("none",),
        category=ToolCategory.READ_ONLY,
    )
    kwargs.update(overrides)
    return ToolSpec(**kwargs)


def test_register_and_get():
    registry = ToolRegistry()
    spec = _spec()
    registry.register(spec)
    assert registry.get("example") is spec
    assert registry.has("example")


def test_duplicate_registration_rejected():
    registry = ToolRegistry()
    registry.register(_spec())
    with pytest.raises(ValueError, match="already registered"):
        registry.register(_spec())


@pytest.mark.parametrize(
    "overrides",
    [
        {"name": ""},
        {"name": "   "},
        {"description": ""},
        {"side_effects": ()},
    ],
)
def test_incomplete_declaration_rejected(overrides):
    with pytest.raises(ValueError):
        _spec(**overrides)


def test_default_registry_contract():
    registry = build_default_registry()
    tools = {t.name for t in registry.list_tools()}
    assert {"set_layout", "focus_window", "capture_note", "run_shell_command"} <= tools

    # Every tool fully declares its contract by construction; spot-check
    # the always-confirm declarations made it through.
    shell = registry.get("run_shell_command")
    assert shell is not None and shell.requires_confirmation

    settings = registry.get("change_system_setting")
    assert settings is not None and settings.requires_confirmation


def test_v1_safe_listing():
    registry = build_default_registry()
    assert all(t.v1_safe for t in registry.list_v1_safe_tools())
