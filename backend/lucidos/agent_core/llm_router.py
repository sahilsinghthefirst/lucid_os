"""LLM command router V0: model proposes, LucidOS validates.

The model receives the user's text plus the tool allowlist, profiles, and
current state, and must return strict JSON naming allowlisted tools only
(router_prompts.py). Everything it returns is re-validated here:

- unknown tools → rejected, nothing executes
- guard-blocked actions → rejected, nothing executes
- requires_confirmation comes from the REGISTRY + GUARD, never from the model
- invalid JSON → one repair retry, then a safe error (nothing ambiguous runs)
- provider offline/unconfigured → safe error, stub-identical wire shape

The router only *plans*; execution still goes through the executor and its
own guard re-check (docs/SAFETY_MODEL.md). The LLM never touches the
computer.
"""

from __future__ import annotations

import json
import uuid
from typing import Any

from lucidos.agent_core.command_router import CommandResponse, PlannedAction
from lucidos.agent_core.executor import RuntimeState
from lucidos.agent_core.router_prompts import (
    REPAIR_PROMPT,
    ROUTER_SYSTEM_PROMPT,
    build_router_context,
)
from lucidos.agent_core.safety_guard import ProposedAction, SafetyGuard
from lucidos.agent_core.tool_registry import ToolRegistry
from lucidos.model_providers.base import ModelProvider

MAX_ACTIONS = 1  # V0: single-action plans, matching the executor loop


class LLMCommandRouter:
    """Drop-in replacement for StubCommandRouter (same route() contract)."""

    def __init__(
        self,
        registry: ToolRegistry,
        guard: SafetyGuard,
        profiles: Any,
        provider: ModelProvider,
        state: RuntimeState | None = None,
    ) -> None:
        self._registry = registry
        self._guard = guard
        self._profiles = profiles
        self._provider = provider
        self._state = state or RuntimeState()

    # MARK: route

    def route(self, text: str) -> CommandResponse:
        command_id = f"cmd-{uuid.uuid4().hex[:12]}"
        if not text.strip():
            return self._error(command_id, "Empty command.")

        context = build_router_context(
            text=text,
            tools=self._tool_allowlist(),
            profiles=[p.summary_dict() for p in self._profiles.all()],
            status={
                "active_layout": self._state.active_layout,
                "active_profile": self._state.active_profile,
                "readability_density": self._state.readability_density,
            },
        )

        parsed, failure = self._complete_json(context)
        if parsed is None:
            return self._error(command_id, failure or "Router error.")
        return self._validate(command_id, parsed)

    # MARK: model call + JSON handling

    _PROVIDER_ERROR = (
        "The model provider is unavailable or not configured, so nothing "
        "was planned or executed. Check the provider (e.g. is Ollama "
        "running?) or switch back to the stub router."
    )
    _INVALID_JSON_ERROR = (
        "The model did not return valid JSON (even after one repair "
        "attempt), so nothing was planned or executed. Try rephrasing, or "
        "switch to the stub router."
    )

    def _complete_json(
        self, context: str
    ) -> tuple[dict[str, Any] | None, str | None]:
        """Ask the model for JSON; one repair retry on invalid output.

        Returns (parsed, None) on success, (None, safe_error) on failure.
        """
        first = self._safe_complete(context)
        if first is None:
            return None, self._PROVIDER_ERROR
        parsed = _parse_json_object(first)
        if parsed is not None:
            return parsed, None

        repair_context = (
            f"{context}\n\nYOUR PREVIOUS (INVALID) REPLY:\n{first}\n\n"
            f"{REPAIR_PROMPT}"
        )
        second = self._safe_complete(repair_context)
        if second is None:
            return None, self._PROVIDER_ERROR
        parsed = _parse_json_object(second)
        if parsed is None:
            return None, self._INVALID_JSON_ERROR
        return parsed, None

    def _safe_complete(self, prompt: str) -> str | None:
        try:
            response = self._provider.complete(
                prompt, system=ROUTER_SYSTEM_PROMPT
            )
            return response.text
        except Exception:
            # Provider offline/unconfigured/not-implemented: fail safe. The
            # caller reports the router-level error; details land in logs
            # only, never in executed actions.
            return None

    # MARK: validation

    def _validate(
        self, command_id: str, parsed: dict[str, Any]
    ) -> CommandResponse:
        raw_actions = parsed.get("actions")
        message = parsed.get("message")
        if not isinstance(raw_actions, list) or not isinstance(message, str):
            return self._error(
                command_id,
                "The model reply was missing 'actions' or 'message'; "
                "nothing was executed.",
            )

        if not raw_actions:
            # Informational reply — allowed and safe.
            return CommandResponse(
                ok=True, command_id=command_id, message=message
            )

        planned: list[PlannedAction] = []
        for raw in raw_actions[:MAX_ACTIONS]:
            if not isinstance(raw, dict):
                return self._error(
                    command_id, "Malformed action in model reply; rejected."
                )
            tool = raw.get("tool")
            arguments = raw.get("arguments")
            if not isinstance(tool, str) or not isinstance(arguments, dict):
                return self._error(
                    command_id, "Malformed action in model reply; rejected."
                )

            spec = self._registry.get(tool)
            if spec is None:
                return self._error(
                    command_id,
                    f"The model requested an unknown tool {tool!r}; "
                    "rejected, nothing executed.",
                )

            decision = self._guard.evaluate(ProposedAction(tool, arguments))
            if not decision.allowed:
                return self._error(
                    command_id,
                    f"Blocked by safety guard: {decision.reason}. "
                    "Nothing was executed.",
                )

            # Trust the registry + guard for confirmation, NEVER the model.
            planned.append(
                PlannedAction(
                    tool=tool,
                    arguments=arguments,
                    requires_confirmation=decision.requires_confirmation,
                    side_effects=spec.side_effects,
                )
            )

        return CommandResponse(
            ok=True,
            command_id=command_id,
            message=message,
            actions=tuple(planned),
        )

    # MARK: helpers

    def _tool_allowlist(self) -> list[dict[str, Any]]:
        return [
            {
                "name": tool.name,
                "description": tool.description,
                "input_schema": tool.input_schema,
                "requires_confirmation": tool.requires_confirmation,
                "side_effects": list(tool.side_effects),
            }
            for tool in self._registry.list_v1_safe_tools()
        ]

    @staticmethod
    def _error(command_id: str, message: str) -> CommandResponse:
        return CommandResponse(ok=False, command_id=command_id, message=message)


def _parse_json_object(text: str) -> dict[str, Any] | None:
    """Parse the model output as a JSON object.

    Tolerates surrounding whitespace and a single ```json fence (models add
    them despite instructions); anything else is invalid.
    """
    cleaned = text.strip()
    if cleaned.startswith("```"):
        # Strip a leading fence line and a trailing fence.
        lines = cleaned.splitlines()
        if lines and lines[0].startswith("```"):
            lines = lines[1:]
        if lines and lines[-1].strip() == "```":
            lines = lines[:-1]
        cleaned = "\n".join(lines).strip()
    try:
        parsed = json.loads(cleaned)
    except json.JSONDecodeError:
        return None
    return parsed if isinstance(parsed, dict) else None
