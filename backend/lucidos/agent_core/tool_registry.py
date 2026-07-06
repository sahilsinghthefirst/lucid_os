"""Safe tool registry.

The registry is the closed vocabulary of everything the LLM may propose.
Every tool must fully declare its contract (see docs/SAFETY_MODEL.md); the
registry rejects incomplete declarations at registration time, and the safety
guard evaluates proposals against tool categories.

No tool in this module performs a real side effect in V1: execution is the
macOS app's job, and the backend stubs in `lucidos.desktop_control` are no-ops
with TODOs.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any


class ToolCategory(str, Enum):
    """Safety-relevant category of a tool.

    The safety guard's confirm/block policy operates on categories, so a new
    tool inherits the correct policy from its category rather than relying on
    reviewer vigilance.
    """

    # Generally safe in V1 (no confirmation by default)
    LAYOUT = "layout"
    WINDOW_FOCUS = "window_focus"
    NOTES_WORKSPACE = "notes_workspace"
    READ_ONLY = "read_only"

    # Always require confirmation (docs/SAFETY_MODEL.md)
    SHELL_COMMAND = "shell_command"
    FILE_EDIT_OUTSIDE_WORKSPACE = "file_edit_outside_workspace"
    SEND_MESSAGE = "send_message"
    SEND_EMAIL = "send_email"
    SUBMIT_FORM = "submit_form"
    INSTALL_SOFTWARE = "install_software"
    EXTERNAL_AGENT = "external_agent"
    UNCONFIGURED_NETWORK = "unconfigured_network"
    SYSTEM_SETTINGS = "system_settings"

    # Blocked entirely in V1 (docs/SAFETY_MODEL.md)
    PURCHASE = "purchase"
    PASSWORD_ENTRY = "password_entry"
    CREDENTIAL_ACCESS = "credential_access"
    DESTRUCTIVE_COMMAND = "destructive_command"
    MASS_FILE_OPERATION = "mass_file_operation"
    DELETE_OUTSIDE_TEMP = "delete_outside_temp"
    AUTONOMOUS_BROWSING = "autonomous_browsing"


@dataclass(frozen=True)
class ToolSpec:
    """Full declaration of a tool, as required by docs/SAFETY_MODEL.md."""

    name: str
    description: str
    input_schema: dict[str, Any]
    requires_confirmation: bool
    v1_safe: bool
    side_effects: tuple[str, ...]
    category: ToolCategory

    def __post_init__(self) -> None:
        if not self.name or not self.name.strip():
            raise ValueError("Tool name must be non-empty")
        if not self.description or not self.description.strip():
            raise ValueError(f"Tool {self.name!r}: description must be non-empty")
        if not isinstance(self.input_schema, dict):
            raise ValueError(f"Tool {self.name!r}: input_schema must be a dict")
        if not self.side_effects:
            raise ValueError(
                f"Tool {self.name!r}: side_effects must be declared "
                "(use ('none',) for pure reads)"
            )


class ToolRegistry:
    """The only source of executable actions.

    An action naming a tool not present here is rejected before it reaches
    the safety guard.
    """

    def __init__(self) -> None:
        self._tools: dict[str, ToolSpec] = {}

    def register(self, spec: ToolSpec) -> None:
        if spec.name in self._tools:
            raise ValueError(f"Tool {spec.name!r} is already registered")
        self._tools[spec.name] = spec

    def get(self, name: str) -> ToolSpec | None:
        return self._tools.get(name)

    def has(self, name: str) -> bool:
        return name in self._tools

    def list_tools(self) -> list[ToolSpec]:
        return sorted(self._tools.values(), key=lambda t: t.name)

    def list_v1_safe_tools(self) -> list[ToolSpec]:
        return [t for t in self.list_tools() if t.v1_safe]


def build_default_registry() -> ToolRegistry:
    """The V1 tool set.

    Execution is stubbed everywhere (see lucidos.desktop_control); these
    declarations define the contract the macOS executor will implement.
    """
    registry = ToolRegistry()

    registry.register(
        ToolSpec(
            name="set_layout",
            description="Apply a named layout preset to the current workspace.",
            input_schema={
                "type": "object",
                "properties": {"preset": {"type": "string"}},
                "required": ["preset"],
            },
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("moves/resizes visible windows",),
            category=ToolCategory.LAYOUT,
        )
    )
    registry.register(
        ToolSpec(
            name="apply_custom_layout",
            description=(
                "Apply a custom layout described by the user's prompt, after "
                "the layout engine validates the model-generated geometry."
            ),
            input_schema={
                "type": "object",
                "properties": {"layout": {"type": "object"}},
                "required": ["layout"],
            },
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("moves/resizes visible windows",),
            category=ToolCategory.LAYOUT,
        )
    )
    registry.register(
        ToolSpec(
            name="focus_window",
            description="Bring a window of a running app to the foreground.",
            input_schema={
                "type": "object",
                "properties": {
                    "app": {"type": "string"},
                    "window_title": {"type": "string"},
                },
                "required": ["app"],
            },
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("changes which window has focus",),
            category=ToolCategory.WINDOW_FOCUS,
        )
    )
    registry.register(
        ToolSpec(
            name="list_windows",
            description="List currently open apps and windows.",
            input_schema={"type": "object", "properties": {}},
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("none",),
            category=ToolCategory.READ_ONLY,
        )
    )
    registry.register(
        ToolSpec(
            name="apply_profile",
            description=(
                "Apply a viewing profile: set the active profile, readability "
                "density, and workspace layout (backend state only)."
            ),
            input_schema={
                "type": "object",
                "properties": {"profile": {"type": "string"}},
                "required": ["profile"],
            },
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("switches the viewing profile and workspace layout",),
            category=ToolCategory.LAYOUT,
        )
    )
    registry.register(
        ToolSpec(
            name="capture_note",
            description=(
                "Append a Markdown note (summary, source, timestamp) to the "
                "configured notes folder, or create a new note there."
            ),
            input_schema={
                "type": "object",
                "properties": {
                    "note_title": {"type": "string"},
                    "content": {"type": "string"},
                    "source_app": {"type": "string"},
                    "source_url": {"type": "string"},
                },
                "required": ["content"],
            },
            requires_confirmation=True,  # writes a file
            v1_safe=True,
            side_effects=("writes Markdown inside the configured notes folder",),
            category=ToolCategory.NOTES_WORKSPACE,
        )
    )
    # Notes capture V0 tools (docs/NOTES_CAPTURE_V0.md). All write inside the
    # configured notes root only, and all require confirmation by default.
    _note_schema = {
        "type": "object",
        "properties": {
            "note": {"type": "string", "description": "note filename (.md)"},
            "content": {"type": "string"},
            "command": {"type": "string"},
            "source_app": {"type": "string"},
            "source_title": {"type": "string"},
            "source_url": {"type": "string"},
        },
    }
    for _name, _desc in (
        (
            "capture_clipboard_to_note",
            "Capture the current clipboard text as a Markdown note entry in "
            "the configured notes folder.",
        ),
        (
            "append_markdown_note",
            "Append a Markdown note entry to an existing (or new) note in the "
            "configured notes folder.",
        ),
        (
            "create_markdown_note",
            "Create/append a Markdown note entry in the configured notes "
            "folder.",
        ),
        (
            "summarize_text_to_note",
            "Summarize the captured text and append it as a Markdown note "
            "entry in the configured notes folder.",
        ),
    ):
        registry.register(
            ToolSpec(
                name=_name,
                description=_desc,
                input_schema=_note_schema,
                requires_confirmation=True,  # default: writes require confirm
                v1_safe=True,
                side_effects=(
                    "writes Markdown inside the configured notes folder only",
                ),
                category=ToolCategory.NOTES_WORKSPACE,
            )
        )
    registry.register(
        ToolSpec(
            name="open_app",
            description="Launch or activate a macOS application by name.",
            input_schema={
                "type": "object",
                "properties": {"app": {"type": "string"}},
                "required": ["app"],
            },
            requires_confirmation=False,
            v1_safe=True,
            side_effects=("launches an application",),
            category=ToolCategory.WINDOW_FOCUS,
        )
    )
    registry.register(
        ToolSpec(
            name="run_shell_command",
            description=(
                "Run a shell command. Always requires explicit user "
                "confirmation; destructive commands are blocked by the "
                "safety guard before confirmation is even offered."
            ),
            input_schema={
                "type": "object",
                "properties": {"command": {"type": "string"}},
                "required": ["command"],
            },
            requires_confirmation=True,
            v1_safe=True,
            side_effects=("executes an arbitrary user-approved shell command",),
            category=ToolCategory.SHELL_COMMAND,
        )
    )
    registry.register(
        ToolSpec(
            name="change_system_setting",
            description=(
                "Change a macOS system setting (e.g. display arrangement). "
                "Always requires confirmation."
            ),
            input_schema={
                "type": "object",
                "properties": {
                    "setting": {"type": "string"},
                    "value": {"type": "string"},
                },
                "required": ["setting", "value"],
            },
            requires_confirmation=True,
            v1_safe=True,
            side_effects=("modifies a system setting",),
            category=ToolCategory.SYSTEM_SETTINGS,
        )
    )

    return registry
