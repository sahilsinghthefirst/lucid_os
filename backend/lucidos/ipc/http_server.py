"""Localhost HTTP IPC server for the macOS overlay.

Standard library only (http.server) — no frameworks. See
docs/LOCAL_BACKEND_IPC.md for the wire contract.

SECURITY (docs/SAFETY_MODEL.md):
- Binds to 127.0.0.1 by default. Binding to any other interface exposes the
  command API to the network and is NOT the V1 default; `lucidos serve`
  prints a loud warning if you do it anyway.
- Execution is deliberately limited to **backend in-memory state** (executor
  sprint). Safe actions run from /command and update RuntimeState only (e.g.
  active_layout); confirmation-required actions are parked and run only via
  /confirm; /cancel drops them. The executor re-checks the safety guard and
  performs no real desktop side effects — no windows move, no settings change.
- No shell commands, no window control, no LLM/Ollama calls.
"""

from __future__ import annotations

import json
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from lucidos import __version__
from lucidos.agent_core import SafetyGuard, build_default_registry
from lucidos.agent_core.router_factory import build_router
from lucidos.agent_core.executor import (
    Executor,
    PendingAction,
    PendingActionStore,
    RuntimeState,
)
from lucidos.agent_core.safety_guard import ProposedAction
from lucidos.layout_engine import list_presets
from lucidos.notes import NoteRequest, NotesConfig, NotesService
from lucidos.profiles import build_default_profiles

#: Notes-write tools whose content is injected server-side from the trusted
#: selection/clipboard (never from the model).
_NOTES_WRITE_TOOLS = frozenset(
    {
        "capture_note",
        "capture_clipboard_to_note",
        "append_markdown_note",
        "create_markdown_note",
        "summarize_text_to_note",
    }
)

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 4517

MAX_BODY_BYTES = 64 * 1024  # commands are short; refuse anything huge

ROUTES = (
    "GET /health",
    "GET /status",
    "GET /layouts",
    "GET /tools",
    "GET /profiles",
    "GET /profiles/{id}",
    "GET /notes/config",
    "POST /command",
    "POST /profile",
    "POST /notes/config",
    "POST /notes/preview",
    "POST /confirm",
    "POST /cancel",
)


def _status_payload(server: "LucidHTTPServer") -> dict[str, Any]:
    pending = server.pending.current()
    return {
        "active_model": "mock-local",
        "active_provider": "mock",
        "active_layout": server.state.active_layout,
        "active_profile": server.state.active_profile,
        "readability_density": server.state.readability_density,
        "current_machine": socket.gethostname(),
        "gaze_status": "simulated",
        "emg_status": "simulated",
        "silent_input_status": "typed",
        "usage": {"kind": "estimate", "used": 0, "limit": None},
        "last_command": server.state.last_command,
        "last_action_result": server.state.last_action_result,
        "pending_action": pending.to_dict() if pending else None,
        "router": server.router_status.to_dict(server.provider),
        "notes": {
            **server.notes.config.to_dict(),
            "last_note_result": server.state.last_note_result,
        },
    }


def _profiles_payload(server: "LucidHTTPServer") -> dict[str, Any]:
    return {"profiles": [p.summary_dict() for p in server.profiles.all()]}


def _layouts_payload() -> dict[str, Any]:
    return {
        "layouts": [
            {
                "name": preset.name,
                "description": preset.description,
                "designed_for_aspect": preset.designed_for_aspect,
                "slots": [
                    {
                        "name": slot.name,
                        "x": slot.rect.x,
                        "y": slot.rect.y,
                        "width": slot.rect.width,
                        "height": slot.rect.height,
                    }
                    for slot in preset.slots
                ],
            }
            for preset in list_presets()
        ]
    }


def _tools_payload(registry) -> dict[str, Any]:
    return {
        "tools": [
            {
                "name": tool.name,
                "description": tool.description,
                "category": tool.category.value,
                "requires_confirmation": tool.requires_confirmation,
                "v1_safe": tool.v1_safe,
                "side_effects": list(tool.side_effects),
            }
            for tool in registry.list_tools()
        ]
    }


class _Handler(BaseHTTPRequestHandler):
    # Injected by create_server via the server instance.
    server: "LucidHTTPServer"

    # Quiet by default; the CLI enables logging.
    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        if self.server.verbose:
            super().log_message(format, *args)

    # MARK: responses

    def _send_json(self, status: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _send_error_json(self, status: int, message: str) -> None:
        self._send_json(status, {"ok": False, "error": message})

    def _read_json_body(self) -> dict[str, Any] | None:
        """Parse the request body as a JSON object; None (+400 sent) on error."""
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = -1
        if length < 0 or length > MAX_BODY_BYTES:
            self._send_error_json(400, "Invalid or oversized request body")
            return None
        raw = self.rfile.read(length) if length else b""
        try:
            parsed = json.loads(raw.decode("utf-8")) if raw else {}
        except (json.JSONDecodeError, UnicodeDecodeError):
            self._send_error_json(400, "Request body is not valid JSON")
            return None
        if not isinstance(parsed, dict):
            self._send_error_json(400, "Request body must be a JSON object")
            return None
        return parsed

    # MARK: routing

    def do_GET(self) -> None:  # noqa: N802 (http.server naming)
        path = self.path.split("?", 1)[0]
        if path == "/health":
            self._send_json(
                200,
                {"ok": True, "service": "lucidos-backend", "version": "dev"},
            )
        elif path == "/status":
            self._send_json(200, _status_payload(self.server))
        elif path == "/layouts":
            self._send_json(200, _layouts_payload())
        elif path == "/tools":
            self._send_json(200, _tools_payload(self.server.registry))
        elif path == "/profiles":
            self._send_json(200, _profiles_payload(self.server))
        elif path.startswith("/profiles/"):
            self._handle_get_profile(path[len("/profiles/"):])
        elif path == "/notes/config":
            self._send_json(200, {"notes": self.server.notes.config.to_dict()})
        else:
            self._send_error_json(404, f"Unknown route: GET {path}")

    def do_POST(self) -> None:  # noqa: N802
        path = self.path.split("?", 1)[0]
        if path == "/command":
            self._handle_command()
        elif path == "/profile":
            self._handle_profile()
        elif path == "/notes/config":
            self._handle_notes_config()
        elif path == "/notes/preview":
            self._handle_notes_preview()
        elif path == "/confirm":
            self._handle_confirm_or_cancel(confirmed=True)
        elif path == "/cancel":
            self._handle_confirm_or_cancel(confirmed=False)
        else:
            self._send_error_json(404, f"Unknown route: POST {path}")

    def _handle_get_profile(self, profile_id: str) -> None:
        profile = self.server.profiles.get(profile_id)
        if profile is None:
            self._send_error_json(404, f"Unknown profile {profile_id!r}")
            return
        self._send_json(200, {"profile": profile.to_dict()})

    # MARK: handlers

    def _handle_command(self) -> None:
        body = self._read_json_body()
        if body is None:
            return
        text = body.get("text")
        if not isinstance(text, str):
            self._send_error_json(400, "Field 'text' (string) is required")
            return

        server = self.server
        response = server.router.route(text)
        server.state.last_command = text
        payload = response.to_dict()
        payload["executed"] = False
        payload["result"] = None
        payload["pending_action"] = None
        payload["preview"] = None

        if response.actions:
            # V1 plans carry a single action (router invariant).
            action = response.actions[0]
            arguments = dict(action.arguments)

            if action.tool in _NOTES_WRITE_TOOLS:
                # The note CONTENT is the trusted selection/clipboard sent by
                # the overlay — never invented by the model. Empty → safe
                # error, nothing parked.
                selection = body.get("selection")
                if not isinstance(selection, str) or not selection.strip():
                    payload["ok"] = False
                    payload["requires_confirmation"] = False
                    payload["message"] = (
                        "Nothing to capture: copy some text to the clipboard "
                        "first, then try again."
                    )
                    self._finish_command(payload)
                    return
                arguments["content"] = selection
                for key in ("source_app", "source_title", "source_url"):
                    value = body.get(key)
                    if isinstance(value, str) and value:
                        arguments[key] = value
                arguments.setdefault("command", text)
                payload["preview"] = self._note_preview(arguments)

            if response.requires_confirmation and not (
                action.tool in _NOTES_WRITE_TOOLS
                and server.notes.config.auto_append
            ):
                # Park it; NOTHING executes from /command for these. (Notes
                # writes park too, unless auto-append is explicitly enabled.)
                pending = PendingAction.new(
                    tool=action.tool,
                    arguments=arguments,
                    side_effects=action.side_effects,
                )
                server.pending.put(pending)
                payload["pending_action"] = pending.to_dict()
            else:
                result = server.executor.execute(
                    ProposedAction(action.tool, arguments)
                )
                payload["executed"] = result.executed
                payload["result"] = result.to_dict()

        self._finish_command(payload)

    def _finish_command(self, payload: dict[str, Any]) -> None:
        # Always surface the resulting state so the overlay can update the
        # active profile/layout and drive desktop control without a second
        # round trip.
        server = self.server
        payload["active_layout"] = server.state.active_layout
        payload["active_profile"] = server.state.active_profile
        payload["readability_density"] = server.state.readability_density
        self._send_json(200, payload)

    def _note_preview(self, arguments: dict[str, Any]) -> dict[str, Any] | None:
        try:
            preview = self.server.notes.preview(
                NoteRequest(
                    content=arguments.get("content", ""),
                    note=arguments.get("note") or arguments.get("note_title"),
                    command=arguments.get("command"),
                    source_app=arguments.get("source_app"),
                    source_title=arguments.get("source_title"),
                    source_url=arguments.get("source_url"),
                )
            )
            return preview.to_dict()
        except (ValueError, OSError):
            return None

    def _handle_profile(self) -> None:
        body = self._read_json_body()
        if body is None:
            return
        profile_id = body.get("id")
        if not isinstance(profile_id, str) or not profile_id:
            self._send_error_json(400, "Field 'id' (string) is required")
            return
        server = self.server
        if server.profiles.get(profile_id) is None:
            self._send_error_json(404, f"Unknown profile {profile_id!r}")
            return
        result = server.executor.execute(
            ProposedAction("apply_profile", {"profile": profile_id})
        )
        self._send_json(
            200,
            {
                "ok": result.ok,
                "message": result.detail,
                "executed": result.executed,
                "active_profile": server.state.active_profile,
                "active_layout": server.state.active_layout,
                "readability_density": server.state.readability_density,
                "result": result.to_dict(),
            },
        )

    def _handle_notes_config(self) -> None:
        body = self._read_json_body()
        if body is None:
            return
        config = self.server.notes.config
        # Only default_note and auto_append are settable at runtime; the
        # notes_root is env-configured to avoid an API that could redirect
        # writes to an arbitrary location (docs/NOTES_CAPTURE_V0.md).
        if "default_note" in body:
            note = body.get("default_note")
            if not isinstance(note, str) or not note.strip():
                self._send_error_json(400, "default_note must be a non-empty string")
                return
            try:
                self.server.notes.safe_path(note)  # validate .md + containment
            except Exception as exc:  # NotesPathError
                self._send_error_json(400, f"invalid default_note: {exc}")
                return
            config.default_note = note.strip()
        if "auto_append" in body:
            config.auto_append = bool(body.get("auto_append"))
        self._send_json(200, {"notes": config.to_dict()})

    def _handle_notes_preview(self) -> None:
        body = self._read_json_body()
        if body is None:
            return
        selection = body.get("selection") or body.get("content")
        if not isinstance(selection, str) or not selection.strip():
            self._send_error_json(
                400, "Nothing to preview: 'selection' text is required."
            )
            return
        request = NoteRequest(
            content=selection,
            note=body.get("note"),
            command=body.get("command"),
            source_app=body.get("source_app"),
            source_title=body.get("source_title"),
            source_url=body.get("source_url"),
        )
        try:
            preview = self.server.notes.preview(request)
        except Exception as exc:  # NotesPathError / ValueError
            self._send_error_json(400, f"Cannot preview note: {exc}")
            return
        # Preview NEVER writes.
        self._send_json(200, {"preview": preview.to_dict()})

    def _handle_confirm_or_cancel(self, confirmed: bool) -> None:
        body = self._read_json_body()
        if body is None:
            return
        action_id = body.get("id")
        if not isinstance(action_id, str) or not action_id:
            self._send_error_json(400, "Field 'id' (string) is required")
            return

        server = self.server
        pending = server.pending.pop(action_id)
        if pending is None:
            self._send_error_json(
                404, f"No pending action with id {action_id!r}"
            )
            return

        if confirmed:
            result = server.executor.execute(
                ProposedAction(pending.tool, pending.arguments)
            )
            self._send_json(
                200,
                {
                    "ok": result.ok,
                    "id": action_id,
                    "executed": result.executed,
                    "detail": result.detail,
                    "result": result.to_dict(),
                },
            )
        else:
            detail = f"Action {action_id} ({pending.tool}) cancelled by user"
            server.state.last_action_result = {
                "ok": True,
                "executed": False,
                "tool": pending.tool,
                "detail": detail,
            }
            self._send_json(
                200,
                {
                    "ok": True,
                    "id": action_id,
                    "executed": False,
                    "detail": detail,
                    "result": server.state.last_action_result,
                },
            )


class LucidHTTPServer(ThreadingHTTPServer):
    """ThreadingHTTPServer carrying the router/registry for the handler."""

    daemon_threads = True

    def __init__(
        self,
        host: str,
        port: int,
        verbose: bool = False,
        env: dict[str, str] | None = None,
    ) -> None:
        resolved_env = dict(os.environ if env is None else env)
        self.registry = build_default_registry()
        guard = SafetyGuard(self.registry)
        self.profiles = build_default_profiles()
        self.notes = NotesService(NotesConfig.from_env(resolved_env))
        self.state = RuntimeState()
        self.pending = PendingActionStore()
        self.executor = Executor(
            self.registry, guard, self.state, self.profiles, self.notes
        )
        # Router: stub by default; LLM only when fully configured via env
        # (LUCIDOS_ROUTER_MODE etc. — see agent_core/router_factory.py).
        built = build_router(
            self.registry, guard, self.profiles, self.state, env=resolved_env
        )
        self.router = built.router
        self.router_status = built.status
        self.provider = built.provider
        self.verbose = verbose
        super().__init__((host, port), _Handler)


def create_server(
    host: str = DEFAULT_HOST,
    port: int = DEFAULT_PORT,
    verbose: bool = False,
    env: dict[str, str] | None = None,
) -> LucidHTTPServer:
    """Create (but don't start) the IPC server. Defaults to localhost-only.

    `env` overrides process environment for router selection (tests pass
    explicit dicts so unit tests never depend on the real environment).
    """
    return LucidHTTPServer(host, port, verbose=verbose, env=env)
