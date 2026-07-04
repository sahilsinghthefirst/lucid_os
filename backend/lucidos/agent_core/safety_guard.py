"""Safety guard: category-based block/confirm policy.

Implements the policy in docs/SAFETY_MODEL.md. Every proposed action is
evaluated here before anything else may happen to it. The guard cannot be
talked out of a decision by model output: it looks only at the registered
tool's category and declaration, never at natural-language justification.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any

from lucidos.agent_core.tool_registry import ToolCategory, ToolRegistry

#: Categories that are always blocked in V1, with no confirmation override.
BLOCKED_IN_V1: frozenset[ToolCategory] = frozenset(
    {
        ToolCategory.PURCHASE,
        ToolCategory.PASSWORD_ENTRY,
        ToolCategory.CREDENTIAL_ACCESS,
        ToolCategory.DESTRUCTIVE_COMMAND,
        ToolCategory.MASS_FILE_OPERATION,
        ToolCategory.DELETE_OUTSIDE_TEMP,
        ToolCategory.AUTONOMOUS_BROWSING,
    }
)

#: Categories that always require user confirmation, even if a specific tool
#: forgot to set requires_confirmation.
ALWAYS_CONFIRM: frozenset[ToolCategory] = frozenset(
    {
        ToolCategory.SHELL_COMMAND,
        ToolCategory.FILE_EDIT_OUTSIDE_WORKSPACE,
        ToolCategory.SEND_MESSAGE,
        ToolCategory.SEND_EMAIL,
        ToolCategory.SUBMIT_FORM,
        ToolCategory.INSTALL_SOFTWARE,
        ToolCategory.EXTERNAL_AGENT,
        ToolCategory.UNCONFIGURED_NETWORK,
        ToolCategory.SYSTEM_SETTINGS,
    }
)

#: Shell substrings that mark a command as destructive regardless of the
#: tool's category. Deliberately blunt: false positives are acceptable,
#: false negatives are not. TODO(v1): replace with a real command parser
#: before shell execution is implemented on macOS.
DESTRUCTIVE_COMMAND_MARKERS: tuple[str, ...] = (
    "rm -rf",
    "rm -fr",
    "mkfs",
    "diskutil erase",
    "dd if=",
    "shutdown",
    ":(){",  # fork bomb
    "> /dev/",
    "sudo rm",
    "killall",
    "launchctl unload",
)


@dataclass(frozen=True)
class ProposedAction:
    """A structured action proposed by the model (never executed directly)."""

    tool_name: str
    arguments: dict[str, Any] = field(default_factory=dict)


@dataclass(frozen=True)
class SafetyDecision:
    allowed: bool
    requires_confirmation: bool
    reason: str


class SafetyGuard:
    def __init__(self, registry: ToolRegistry) -> None:
        self._registry = registry

    def evaluate(self, action: ProposedAction) -> SafetyDecision:
        spec = self._registry.get(action.tool_name)

        if spec is None:
            return SafetyDecision(
                allowed=False,
                requires_confirmation=False,
                reason=(
                    f"Unknown tool {action.tool_name!r}: only registered "
                    "tools may be proposed"
                ),
            )

        if not spec.v1_safe:
            return SafetyDecision(
                allowed=False,
                requires_confirmation=False,
                reason=f"Tool {spec.name!r} is not V1-safe",
            )

        if spec.category in BLOCKED_IN_V1:
            return SafetyDecision(
                allowed=False,
                requires_confirmation=False,
                reason=(
                    f"Category {spec.category.value!r} is blocked entirely "
                    "in V1"
                ),
            )

        if spec.category is ToolCategory.SHELL_COMMAND:
            command = str(action.arguments.get("command", ""))
            marker = _destructive_marker(command)
            if marker is not None:
                return SafetyDecision(
                    allowed=False,
                    requires_confirmation=False,
                    reason=(
                        f"Destructive shell command blocked (matched "
                        f"{marker!r})"
                    ),
                )

        needs_confirmation = (
            spec.requires_confirmation or spec.category in ALWAYS_CONFIRM
        )
        return SafetyDecision(
            allowed=True,
            requires_confirmation=needs_confirmation,
            reason=(
                "Allowed; user confirmation required"
                if needs_confirmation
                else "Allowed"
            ),
        )


def _destructive_marker(command: str) -> str | None:
    lowered = command.lower()
    for marker in DESTRUCTIVE_COMMAND_MARKERS:
        if marker in lowered:
            return marker
    return None
