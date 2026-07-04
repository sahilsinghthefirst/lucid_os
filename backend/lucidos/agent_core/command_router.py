"""Stub command router: natural-language text → validated action plan.

V1-IPC-sprint scope: deterministic keyword routing only. No LLM is called —
this is the safe placeholder the overlay talks to until the model-backed
router lands (docs/MODEL_PROVIDER_PLAN.md). Every action it emits names a
registered tool and is passed through the safety guard before being returned,
so the wire contract already matches the real router's.
"""

from __future__ import annotations

import uuid
from dataclasses import dataclass, field
from typing import Any

from lucidos.agent_core.safety_guard import ProposedAction, SafetyGuard
from lucidos.agent_core.tool_registry import ToolRegistry
from lucidos.layout_engine import list_presets

HELP_TEXT = (
    "Try: 'research layout', 'coding layout', 'two column layout', "
    "'three column layout', 'list layouts', 'list tools', or 'help'."
)


@dataclass(frozen=True)
class PlannedAction:
    """One validated action in a command response (wire-format friendly)."""

    tool: str
    arguments: dict[str, Any]
    requires_confirmation: bool
    side_effects: tuple[str, ...]

    def to_dict(self) -> dict[str, Any]:
        return {
            "tool": self.tool,
            "arguments": self.arguments,
            "requires_confirmation": self.requires_confirmation,
            "side_effects": list(self.side_effects),
        }


@dataclass(frozen=True)
class CommandResponse:
    ok: bool
    command_id: str
    message: str
    actions: tuple[PlannedAction, ...] = ()

    @property
    def requires_confirmation(self) -> bool:
        return any(a.requires_confirmation for a in self.actions)

    def to_dict(self) -> dict[str, Any]:
        return {
            "ok": self.ok,
            "command_id": self.command_id,
            "message": self.message,
            "actions": [a.to_dict() for a in self.actions],
            "requires_confirmation": self.requires_confirmation,
        }


# Keyword → layout preset. Checked in order; first match wins.
_LAYOUT_KEYWORDS: tuple[tuple[str, str], ...] = (
    ("research", "research"),
    ("coding", "coding"),
    ("code", "coding"),
    ("two column", "two_column_16_9"),
    ("2 column", "two_column_16_9"),
    ("three column", "three_column"),
    ("3 column", "three_column"),
)


class StubCommandRouter:
    """Deterministic router over the registry + guard. No LLM, no execution."""

    def __init__(self, registry: ToolRegistry, guard: SafetyGuard) -> None:
        self._registry = registry
        self._guard = guard

    def route(self, text: str) -> CommandResponse:
        command_id = f"cmd-{uuid.uuid4().hex[:12]}"
        normalized = " ".join(text.lower().split())

        if not normalized:
            return CommandResponse(
                ok=False,
                command_id=command_id,
                message="Empty command. " + HELP_TEXT,
            )

        if "list layout" in normalized or normalized == "layouts":
            names = ", ".join(p.name for p in list_presets())
            return CommandResponse(
                ok=True,
                command_id=command_id,
                message=f"Available layouts: {names}",
            )

        if "list tool" in normalized or normalized == "tools":
            names = ", ".join(t.name for t in self._registry.list_tools())
            return CommandResponse(
                ok=True,
                command_id=command_id,
                message=f"Registered tools: {names}",
            )

        if "help" in normalized:
            return CommandResponse(
                ok=True, command_id=command_id, message=HELP_TEXT
            )

        for keyword, preset in _LAYOUT_KEYWORDS:
            if keyword in normalized:
                return self._plan_layout(command_id, preset)

        return CommandResponse(
            ok=True,
            command_id=command_id,
            message=f"I don't understand {text!r} yet (stub router). "
            + HELP_TEXT,
        )

    def _plan_layout(self, command_id: str, preset: str) -> CommandResponse:
        action = ProposedAction("set_layout", {"preset": preset})
        decision = self._guard.evaluate(action)
        if not decision.allowed:
            # Cannot happen for set_layout today, but the router must never
            # return an action the guard rejected.
            return CommandResponse(
                ok=False,
                command_id=command_id,
                message=f"Blocked by safety guard: {decision.reason}",
            )
        spec = self._registry.get("set_layout")
        assert spec is not None  # registered in build_default_registry
        return CommandResponse(
            ok=True,
            command_id=command_id,
            message=f"Switch to the {preset} layout.",
            actions=(
                PlannedAction(
                    tool="set_layout",
                    arguments={"preset": preset},
                    requires_confirmation=decision.requires_confirmation,
                    side_effects=spec.side_effects,
                ),
            ),
        )
