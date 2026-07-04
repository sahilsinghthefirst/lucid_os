"""Localhost HTTP IPC server for the macOS overlay.

Standard library only (http.server) — no frameworks. See
docs/LOCAL_BACKEND_IPC.md for the wire contract.

SECURITY (docs/SAFETY_MODEL.md):
- Binds to 127.0.0.1 by default. Binding to any other interface exposes the
  command API to the network and is NOT the V1 default; `lucidos serve`
  prints a loud warning if you do it anyway.
- This server never executes anything. It routes text through the stub
  command router (registry + safety guard) and returns *proposed* actions.
  /confirm and /cancel are acknowledgment stubs; real execution belongs to
  the macOS executor in a later sprint.
- No shell commands, no window control, no LLM/Ollama calls.
"""

from __future__ import annotations

import json
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from lucidos import __version__
from lucidos.agent_core import SafetyGuard, build_default_registry
from lucidos.agent_core.command_router import StubCommandRouter
from lucidos.layout_engine import list_presets

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 4517

MAX_BODY_BYTES = 64 * 1024  # commands are short; refuse anything huge

ROUTES = (
    "GET /health",
    "GET /status",
    "GET /layouts",
    "GET /tools",
    "POST /command",
    "POST /confirm",
    "POST /cancel",
)


def _status_payload() -> dict[str, Any]:
    return {
        "active_model": "mock-local",
        "active_provider": "mock",
        "active_layout": "none",
        "current_machine": socket.gethostname(),
        "gaze_status": "simulated",
        "emg_status": "simulated",
        "silent_input_status": "typed",
        "usage": {"kind": "estimate", "used": 0, "limit": None},
    }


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
            self._send_json(200, _status_payload())
        elif path == "/layouts":
            self._send_json(200, _layouts_payload())
        elif path == "/tools":
            self._send_json(200, _tools_payload(self.server.registry))
        else:
            self._send_error_json(404, f"Unknown route: GET {path}")

    def do_POST(self) -> None:  # noqa: N802
        path = self.path.split("?", 1)[0]
        if path == "/command":
            self._handle_command()
        elif path == "/confirm":
            self._handle_confirm_or_cancel(confirmed=True)
        elif path == "/cancel":
            self._handle_confirm_or_cancel(confirmed=False)
        else:
            self._send_error_json(404, f"Unknown route: POST {path}")

    # MARK: handlers

    def _handle_command(self) -> None:
        body = self._read_json_body()
        if body is None:
            return
        text = body.get("text")
        if not isinstance(text, str):
            self._send_error_json(400, "Field 'text' (string) is required")
            return
        response = self.server.router.route(text)
        self._send_json(200, response.to_dict())

    def _handle_confirm_or_cancel(self, confirmed: bool) -> None:
        body = self._read_json_body()
        if body is None:
            return
        action_id = body.get("id")
        if not isinstance(action_id, str) or not action_id:
            self._send_error_json(400, "Field 'id' (string) is required")
            return
        # Stub only: acknowledge, execute nothing. Real execution happens in
        # the macOS executor sprint, and only after the overlay's confirm UI.
        verb = "confirmed" if confirmed else "cancelled"
        self._send_json(
            200,
            {
                "ok": True,
                "id": action_id,
                "executed": False,
                "detail": f"[stub] action {action_id} {verb}; "
                "execution is not implemented in the V1 IPC stub",
            },
        )


class LucidHTTPServer(ThreadingHTTPServer):
    """ThreadingHTTPServer carrying the router/registry for the handler."""

    daemon_threads = True

    def __init__(self, host: str, port: int, verbose: bool = False) -> None:
        self.registry = build_default_registry()
        self.router = StubCommandRouter(self.registry, SafetyGuard(self.registry))
        self.verbose = verbose
        super().__init__((host, port), _Handler)


def create_server(
    host: str = DEFAULT_HOST, port: int = DEFAULT_PORT, verbose: bool = False
) -> LucidHTTPServer:
    """Create (but don't start) the IPC server. Defaults to localhost-only."""
    return LucidHTTPServer(host, port, verbose=verbose)
