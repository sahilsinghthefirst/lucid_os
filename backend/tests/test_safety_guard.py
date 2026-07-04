import pytest

from lucidos.agent_core import (
    ProposedAction,
    SafetyGuard,
    ToolCategory,
    ToolRegistry,
    ToolSpec,
    build_default_registry,
)
from lucidos.agent_core.safety_guard import ALWAYS_CONFIRM, BLOCKED_IN_V1


def _tool(name: str, category: ToolCategory, **overrides) -> ToolSpec:
    kwargs = dict(
        name=name,
        description=f"Test tool {name}.",
        input_schema={"type": "object", "properties": {}},
        requires_confirmation=False,
        v1_safe=True,
        side_effects=("test",),
        category=category,
    )
    kwargs.update(overrides)
    return ToolSpec(**kwargs)


def test_unknown_tool_rejected():
    guard = SafetyGuard(build_default_registry())
    decision = guard.evaluate(ProposedAction("not_a_real_tool"))
    assert not decision.allowed
    assert "Unknown tool" in decision.reason


def test_not_v1_safe_rejected():
    registry = ToolRegistry()
    registry.register(_tool("future_tool", ToolCategory.READ_ONLY, v1_safe=False))
    decision = SafetyGuard(registry).evaluate(ProposedAction("future_tool"))
    assert not decision.allowed


@pytest.mark.parametrize("category", sorted(BLOCKED_IN_V1))
def test_every_blocked_category_is_rejected(category):
    registry = ToolRegistry()
    registry.register(_tool("blocked_tool", category))
    decision = SafetyGuard(registry).evaluate(ProposedAction("blocked_tool"))
    assert not decision.allowed
    assert "blocked" in decision.reason


@pytest.mark.parametrize("category", sorted(ALWAYS_CONFIRM))
def test_every_confirm_category_requires_confirmation(category):
    # requires_confirmation deliberately left False: the category policy
    # must force it regardless of the tool's own declaration.
    registry = ToolRegistry()
    registry.register(_tool("confirm_tool", category))
    decision = SafetyGuard(registry).evaluate(ProposedAction("confirm_tool"))
    assert decision.allowed
    assert decision.requires_confirmation


def test_safe_tool_passes_without_confirmation():
    guard = SafetyGuard(build_default_registry())
    decision = guard.evaluate(
        ProposedAction("set_layout", {"preset": "three_column"})
    )
    assert decision.allowed
    assert not decision.requires_confirmation


@pytest.mark.parametrize(
    "command",
    [
        "rm -rf /",
        "sudo rm important.txt",
        "dd if=/dev/zero of=/dev/disk0",
        "mkfs.ext4 /dev/sda1",
        ":(){ :|:& };:",
    ],
)
def test_destructive_shell_commands_blocked_even_with_confirmation(command):
    guard = SafetyGuard(build_default_registry())
    decision = guard.evaluate(ProposedAction("run_shell_command", {"command": command}))
    assert not decision.allowed


def test_benign_shell_command_allowed_but_needs_confirmation():
    guard = SafetyGuard(build_default_registry())
    decision = guard.evaluate(ProposedAction("run_shell_command", {"command": "ls"}))
    assert decision.allowed
    assert decision.requires_confirmation
