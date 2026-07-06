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
    "Try a profile: 'research mode', 'coding mode', 'reading mode', "
    "'focus mode', 'ai workspace', 'debugging mode', 'compact travel', "
    "'make this readable'. Or a raw layout: 'two column layout', "
    "'three column layout'. Also 'dark mode' (requires confirmation), "
    "'list layouts', 'list tools', 'help'."
)

# Notes phrases → (tool, note hint). Checked FIRST so "add this to research
# notes" captures a note (rather than applying the research profile). The
# note *content* is injected server-side from the clipboard/selection, never
# invented by the router (docs/NOTES_CAPTURE_V0.md). First match wins.
_NOTES_PHRASES: tuple[tuple[str, str, str | None], ...] = (
    ("add clipboard to notes", "capture_clipboard_to_note", None),
    ("add this to my research notes", "append_markdown_note", "Research"),
    ("add this to research notes", "append_markdown_note", "Research"),
    ("summarize this into notes", "summarize_text_to_note", None),
    ("summarize into notes", "summarize_text_to_note", None),
    ("make a concise note", "summarize_text_to_note", None),
    ("save this excerpt", "append_markdown_note", None),
    ("create a note from this selection", "create_markdown_note", None),
    ("create a note from this", "create_markdown_note", None),
    ("add this to lucidos notes", "capture_clipboard_to_note", None),
    ("add this to notes", "capture_clipboard_to_note", None),
)


# Profile phrases → profile id. Checked BEFORE raw layout keywords so
# "research mode" applies the profile (not just the layout). First match wins.
_PROFILE_KEYWORDS: tuple[tuple[str, str], ...] = (
    ("research mode", "research"),
    ("research profile", "research"),
    ("coding mode", "coding"),
    ("coding profile", "coding"),
    ("reading mode", "reading"),
    ("make this readable", "reading"),
    ("make it readable", "reading"),
    ("focus mode", "focus"),
    ("ai workspace", "ai_workspace"),
    ("ai mode", "ai_workspace"),
    ("debugging mode", "debugging"),
    ("debug mode", "debugging"),
    ("compact travel", "compact_travel"),
    ("travel mode", "compact_travel"),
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

    def __init__(
        self,
        registry: ToolRegistry,
        guard: SafetyGuard,
        profiles: "Any | None" = None,
    ) -> None:
        self._registry = registry
        self._guard = guard
        if profiles is None:
            from lucidos.profiles import build_default_profiles

            profiles = build_default_profiles()
        self._profiles = profiles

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

        # Notes first: "add this to research notes" captures a note rather
        # than applying the research profile.
        for phrase, tool, note_hint in _NOTES_PHRASES:
            if phrase in normalized:
                return self._plan_note(command_id, tool, note_hint)

        # Profiles next: "research mode" applies the profile, not just the
        # raw "research" layout.
        for phrase, profile_id in _PROFILE_KEYWORDS:
            if phrase in normalized and self._profiles.has(profile_id):
                return self._plan_profile(command_id, profile_id)

        for keyword, preset in _LAYOUT_KEYWORDS:
            if keyword in normalized:
                return self._plan_layout(command_id, preset)

        # Confirmation-required path (exercises the pending-action flow):
        # appearance changes go through change_system_setting, which the
        # executor only stubs in V1 — safe end to end.
        if "dark mode" in normalized or "light mode" in normalized:
            value = "dark" if "dark" in normalized else "light"
            return self._plan_action(
                command_id,
                tool="change_system_setting",
                arguments={"setting": "appearance", "value": value},
                message=f"Switch system appearance to {value} "
                "(requires your confirmation).",
            )

        return CommandResponse(
            ok=True,
            command_id=command_id,
            message=f"I don't understand {text!r} yet (stub router). "
            + HELP_TEXT,
        )

    def _plan_layout(self, command_id: str, preset: str) -> CommandResponse:
        return self._plan_action(
            command_id,
            tool="set_layout",
            arguments={"preset": preset},
            message=f"Switch to the {preset} layout.",
        )

    def _plan_note(
        self, command_id: str, tool: str, note_hint: str | None
    ) -> CommandResponse:
        arguments: dict[str, Any] = {}
        if note_hint:
            arguments["note"] = note_hint
        return self._plan_action(
            command_id,
            tool=tool,
            arguments=arguments,
            message="Capture the current selection to your notes "
            "(requires your confirmation).",
        )

    def _plan_profile(self, command_id: str, profile_id: str) -> CommandResponse:
        profile = self._profiles.get(profile_id)
        name = profile.name if profile is not None else profile_id
        return self._plan_action(
            command_id,
            tool="apply_profile",
            arguments={"profile": profile_id},
            message=f"Apply the {name} profile.",
        )

    def _plan_action(
        self,
        command_id: str,
        tool: str,
        arguments: dict[str, Any],
        message: str,
    ) -> CommandResponse:
        action = ProposedAction(tool, arguments)
        decision = self._guard.evaluate(action)
        if not decision.allowed:
            # The router must never return an action the guard rejected.
            return CommandResponse(
                ok=False,
                command_id=command_id,
                message=f"Blocked by safety guard: {decision.reason}",
            )
        spec = self._registry.get(tool)
        assert spec is not None  # guard already rejected unknown tools
        return CommandResponse(
            ok=True,
            command_id=command_id,
            message=message,
            actions=(
                PlannedAction(
                    tool=tool,
                    arguments=arguments,
                    requires_confirmation=decision.requires_confirmation,
                    side_effects=spec.side_effects,
                ),
            ),
        )
