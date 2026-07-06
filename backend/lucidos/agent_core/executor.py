"""Executor V1: pending-action bookkeeping and state-only execution.

This is the first real execution path in LucidOS, deliberately scoped so its
only side effects are **backend in-memory state** (docs/SAFETY_MODEL.md):

- Layout tools (`set_layout`, `apply_custom_layout`) update
  ``RuntimeState.active_layout`` — no real windows move.
- Every other V1-safe tool is *recorded*, not performed (no desktop control
  in this sprint).
- ``run_shell_command`` is refused outright here even after user
  confirmation: shell execution stays disabled until a dedicated sprint.

Every execution re-checks the safety guard, so a blocked action can never
run even if something upstream mislabels it.
"""

from __future__ import annotations

import threading
import time
import uuid
from dataclasses import dataclass, field
from typing import Any

from lucidos.agent_core.safety_guard import ProposedAction, SafetyGuard
from lucidos.agent_core.tool_registry import ToolRegistry
from lucidos.layout_engine import get_preset

#: Tools whose execution mutates runtime state in this sprint.
_LAYOUT_TOOLS = frozenset({"set_layout", "apply_custom_layout"})

#: Tools that are never executed in this sprint, confirmation or not.
_EXECUTION_DISABLED_TOOLS = frozenset({"run_shell_command"})

#: Notes-write tools handled by the NotesService (docs/NOTES_CAPTURE_V0.md).
_NOTES_TOOLS = frozenset(
    {
        "capture_note",
        "capture_clipboard_to_note",
        "append_markdown_note",
        "create_markdown_note",
        "summarize_text_to_note",
    }
)


@dataclass(frozen=True)
class PendingAction:
    """A confirmation-required action parked until the user decides."""

    id: str
    tool: str
    arguments: dict[str, Any]
    side_effects: tuple[str, ...]
    created_at: float

    @staticmethod
    def new(
        tool: str, arguments: dict[str, Any], side_effects: tuple[str, ...]
    ) -> "PendingAction":
        return PendingAction(
            id=f"pending-{uuid.uuid4().hex[:12]}",
            tool=tool,
            arguments=arguments,
            side_effects=side_effects,
            created_at=time.time(),
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "tool": self.tool,
            "arguments": self.arguments,
            "side_effects": list(self.side_effects),
        }


class PendingActionStore:
    """Thread-safe store holding **at most one** pending action.

    A new pending action replaces any previous one — a stale confirm for the
    replaced action then fails with an unknown id, which is the safe outcome.
    """

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._current: PendingAction | None = None

    def put(self, action: PendingAction) -> None:
        with self._lock:
            self._current = action

    def current(self) -> PendingAction | None:
        with self._lock:
            return self._current

    def pop(self, action_id: str) -> PendingAction | None:
        """Remove and return the pending action iff the id matches."""
        with self._lock:
            if self._current is not None and self._current.id == action_id:
                action, self._current = self._current, None
                return action
            return None

    def clear(self) -> None:
        with self._lock:
            self._current = None


@dataclass(frozen=True)
class ExecutionResult:
    ok: bool
    executed: bool  # True only if state actually changed
    tool: str
    detail: str

    def to_dict(self) -> dict[str, Any]:
        return {
            "ok": self.ok,
            "executed": self.executed,
            "tool": self.tool,
            "detail": self.detail,
        }


@dataclass
class RuntimeState:
    """Mutable backend runtime state reported via /status."""

    active_layout: str = "none"
    active_profile: str = "none"
    readability_density: str = "balanced"
    last_command: str = ""
    last_action_result: dict[str, Any] | None = field(default=None)
    last_note_result: dict[str, Any] | None = field(default=None)


class Executor:
    """Executes validated actions with state-only side effects (V1)."""

    def __init__(
        self,
        registry: ToolRegistry,
        guard: SafetyGuard,
        state: RuntimeState,
        profiles: "ProfileRegistry | None" = None,
        notes: "NotesService | None" = None,
    ) -> None:
        self._registry = registry
        self._guard = guard
        self._state = state
        # Imported lazily to keep agent_core free of a profiles dependency at
        # import time; the profiles package depends only on layout_engine.
        if profiles is None:
            from lucidos.profiles import build_default_profiles

            profiles = build_default_profiles()
        self._profiles = profiles
        self._notes = notes  # None → notes tools return a safe "unconfigured"

    def execute(self, action: ProposedAction) -> ExecutionResult:
        # Defense in depth: re-validate at the moment of execution, even for
        # actions that were validated at proposal time.
        decision = self._guard.evaluate(action)
        if not decision.allowed:
            return self._finish(
                ExecutionResult(
                    ok=False,
                    executed=False,
                    tool=action.tool_name,
                    detail=f"Refused by safety guard: {decision.reason}",
                )
            )

        if action.tool_name in _EXECUTION_DISABLED_TOOLS:
            return self._finish(
                ExecutionResult(
                    ok=False,
                    executed=False,
                    tool=action.tool_name,
                    detail="Shell execution is disabled in this sprint, "
                    "even with confirmation",
                )
            )

        if action.tool_name == "apply_profile":
            return self._finish(self._execute_profile(action))

        if action.tool_name in _NOTES_TOOLS:
            return self._finish(self._execute_note(action))

        if action.tool_name in _LAYOUT_TOOLS:
            return self._finish(self._execute_layout(action))

        # Every other V1-safe tool: record only — no desktop control yet.
        return self._finish(
            ExecutionResult(
                ok=True,
                executed=False,
                tool=action.tool_name,
                detail=f"[stub] {action.tool_name} recorded; desktop "
                "control is not implemented in this sprint",
            )
        )

    def _execute_layout(self, action: ProposedAction) -> ExecutionResult:
        preset_name = action.arguments.get("preset")
        if action.tool_name == "set_layout":
            if not isinstance(preset_name, str):
                return ExecutionResult(
                    ok=False,
                    executed=False,
                    tool=action.tool_name,
                    detail="set_layout requires a 'preset' string argument",
                )
            try:
                get_preset(preset_name)
            except KeyError as exc:
                return ExecutionResult(
                    ok=False,
                    executed=False,
                    tool=action.tool_name,
                    detail=str(exc),
                )
            self._state.active_layout = preset_name
            return ExecutionResult(
                ok=True,
                executed=True,
                tool=action.tool_name,
                detail=f"Active layout set to {preset_name} "
                "(backend state only; no windows moved)",
            )

        # apply_custom_layout: accept and record the custom name; geometry
        # validation of model-generated layouts lands with the real router.
        self._state.active_layout = "custom_prompt_layout"
        return ExecutionResult(
            ok=True,
            executed=True,
            tool=action.tool_name,
            detail="Active layout set to custom_prompt_layout "
            "(backend state only; no windows moved)",
        )

    def _execute_profile(self, action: ProposedAction) -> ExecutionResult:
        profile_id = action.arguments.get("profile")
        profile = (
            self._profiles.get(profile_id)
            if isinstance(profile_id, str)
            else None
        )
        if profile is None:
            return ExecutionResult(
                ok=False,
                executed=False,
                tool="apply_profile",
                detail=f"Unknown profile {profile_id!r}",
            )
        # The profile's layout preset must be a real layout.
        try:
            get_preset(profile.layout_preset)
        except KeyError as exc:
            return ExecutionResult(
                ok=False,
                executed=False,
                tool="apply_profile",
                detail=str(exc),
            )
        self._state.active_profile = profile.id
        self._state.readability_density = profile.readability.density.value
        self._state.active_layout = profile.layout_preset
        return ExecutionResult(
            ok=True,
            executed=True,
            tool="apply_profile",
            detail=f"Applied {profile.name} profile "
            f"(layout {profile.layout_preset}, "
            f"{profile.readability.density.value} density; "
            "backend state only, no windows moved)",
        )

    def _execute_note(self, action: ProposedAction) -> ExecutionResult:
        if self._notes is None:
            return ExecutionResult(
                ok=False,
                executed=False,
                tool=action.tool_name,
                detail="Notes are not configured on this backend.",
            )
        from lucidos.notes import NoteRequest, NotesPathError

        args = action.arguments
        content = args.get("content")
        if not isinstance(content, str) or not content.strip():
            return ExecutionResult(
                ok=False,
                executed=False,
                tool=action.tool_name,
                detail="Nothing to capture: the text/selection is empty.",
            )
        request = NoteRequest(
            content=content,
            note=args.get("note") or args.get("note_title"),
            command=args.get("command"),
            source_app=args.get("source_app"),
            source_title=args.get("source_title"),
            source_url=args.get("source_url"),
        )
        try:
            result = self._notes.append(request)
        except NotesPathError as exc:
            return ExecutionResult(
                ok=False,
                executed=False,
                tool=action.tool_name,
                detail=f"Refused unsafe note path: {exc}",
            )
        except OSError as exc:
            return ExecutionResult(
                ok=False,
                executed=False,
                tool=action.tool_name,
                detail=f"Could not write note: {exc}",
            )
        self._state.last_note_result = result
        verb = "Created" if result["created"] else "Appended to"
        return ExecutionResult(
            ok=True,
            executed=True,
            tool=action.tool_name,
            detail=f"{verb} {result['relative_path']} "
            f"({result['chars_written']} chars).",
        )

    def _finish(self, result: ExecutionResult) -> ExecutionResult:
        self._state.last_action_result = result.to_dict()
        return result
