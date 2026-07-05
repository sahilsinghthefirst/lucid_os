import json
import threading
import urllib.error
import urllib.request

import pytest

from lucidos.agent_core import (
    ProposedAction,
    SafetyGuard,
    ToolCategory,
    ToolRegistry,
    ToolSpec,
    build_default_registry,
)
from lucidos.agent_core.executor import (
    Executor,
    PendingAction,
    PendingActionStore,
    RuntimeState,
)
from lucidos.ipc import create_server


# ---------------------------------------------------------------------------
# Unit level: store + executor
# ---------------------------------------------------------------------------


def _executor(registry=None):
    registry = registry or build_default_registry()
    state = RuntimeState()
    return Executor(registry, SafetyGuard(registry), state), state


def test_pending_store_pop_semantics():
    store = PendingActionStore()
    action = PendingAction.new("set_layout", {"preset": "coding"}, ("fx",))
    store.put(action)
    assert store.current() == action
    assert store.pop("wrong-id") is None
    assert store.current() == action  # wrong id must not clear it
    assert store.pop(action.id) == action
    assert store.current() is None
    assert store.pop(action.id) is None  # already resolved


def test_pending_store_replaces_previous():
    store = PendingActionStore()
    first = PendingAction.new("set_layout", {"preset": "coding"}, ("fx",))
    second = PendingAction.new("set_layout", {"preset": "research"}, ("fx",))
    store.put(first)
    store.put(second)
    assert store.pop(first.id) is None  # stale id fails safe
    assert store.pop(second.id) == second


def test_executor_set_layout_updates_state_only():
    executor, state = _executor()
    result = executor.execute(ProposedAction("set_layout", {"preset": "research"}))
    assert result.ok and result.executed
    assert state.active_layout == "research"
    assert state.last_action_result == result.to_dict()


def test_executor_rejects_unknown_preset():
    executor, state = _executor()
    result = executor.execute(ProposedAction("set_layout", {"preset": "nope"}))
    assert not result.ok and not result.executed
    assert state.active_layout == "none"


def test_executor_refuses_blocked_action():
    registry = build_default_registry()
    registry.register(
        ToolSpec(
            name="steal_passwords",
            description="Blocked-category tool for testing.",
            input_schema={"type": "object", "properties": {}},
            requires_confirmation=True,
            v1_safe=True,
            side_effects=("credential access",),
            category=ToolCategory.CREDENTIAL_ACCESS,
        )
    )
    executor, state = _executor(registry)
    result = executor.execute(ProposedAction("steal_passwords", {}))
    assert not result.ok and not result.executed
    assert "safety guard" in result.detail.lower()


def test_executor_refuses_shell_even_though_registered():
    executor, _ = _executor()
    result = executor.execute(
        ProposedAction("run_shell_command", {"command": "ls"})
    )
    assert not result.ok and not result.executed
    assert "disabled" in result.detail


def test_executor_stubs_non_layout_tools():
    executor, state = _executor()
    result = executor.execute(ProposedAction("open_app", {"app": "Safari"}))
    assert result.ok and not result.executed
    assert "[stub]" in result.detail
    assert state.active_layout == "none"


# ---------------------------------------------------------------------------
# Endpoint level: pending flow over HTTP
# ---------------------------------------------------------------------------


@pytest.fixture()
def server_url():
    # Function-scoped: every test gets a fresh runtime state.
    server = create_server(port=0)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    host, port = server.server_address[0], server.server_address[1]
    yield f"http://{host}:{port}"
    server.shutdown()
    server.server_close()


def _get(url):
    with urllib.request.urlopen(url, timeout=5) as response:
        return response.status, json.loads(response.read())


def _post(url, payload):
    request = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def test_safe_layout_command_executes_and_updates_status(server_url):
    status, body = _post(server_url + "/command", {"text": "research layout"})
    assert status == 200
    assert body["executed"] is True
    assert body["result"]["ok"] is True
    assert body["pending_action"] is None

    status, state = _get(server_url + "/status")
    assert state["active_layout"] == "research"
    assert state["last_command"] == "research layout"
    assert state["last_action_result"]["executed"] is True
    assert state["pending_action"] is None


def test_confirmation_required_command_parks_pending(server_url):
    status, body = _post(server_url + "/command", {"text": "dark mode"})
    assert status == 200
    assert body["requires_confirmation"] is True
    assert body["executed"] is False
    pending = body["pending_action"]
    assert pending["id"].startswith("pending-")
    assert pending["tool"] == "change_system_setting"
    assert pending["arguments"] == {"setting": "appearance", "value": "dark"}
    assert pending["side_effects"]

    # Nothing executed; pending visible in /status.
    status, state = _get(server_url + "/status")
    assert state["pending_action"]["id"] == pending["id"]
    assert state["last_action_result"] is None


def test_confirm_executes_and_clears_pending(server_url):
    _, body = _post(server_url + "/command", {"text": "dark mode"})
    pending_id = body["pending_action"]["id"]

    status, confirm = _post(server_url + "/confirm", {"id": pending_id})
    assert status == 200
    assert confirm["ok"] is True
    assert confirm["id"] == pending_id
    # change_system_setting is stub-executed: recorded, not performed.
    assert confirm["executed"] is False
    assert "[stub]" in confirm["detail"]

    # Cleared: second confirm fails, status shows no pending.
    status, again = _post(server_url + "/confirm", {"id": pending_id})
    assert status == 404
    _, state = _get(server_url + "/status")
    assert state["pending_action"] is None
    assert state["last_action_result"]["tool"] == "change_system_setting"


def test_cancel_clears_pending_without_executing(server_url):
    _, body = _post(server_url + "/command", {"text": "dark mode"})
    pending_id = body["pending_action"]["id"]

    status, cancel = _post(server_url + "/cancel", {"id": pending_id})
    assert status == 200
    assert cancel["ok"] is True
    assert cancel["executed"] is False
    assert "cancelled" in cancel["detail"]

    _, state = _get(server_url + "/status")
    assert state["pending_action"] is None
    assert "cancelled" in state["last_action_result"]["detail"]

    # Confirm after cancel: gone.
    status, _ = _post(server_url + "/confirm", {"id": pending_id})
    assert status == 404


def test_unknown_pending_id_returns_clear_error(server_url):
    status, body = _post(server_url + "/confirm", {"id": "pending-ghost"})
    assert status == 404
    assert body["ok"] is False
    assert "pending-ghost" in body["error"]


def test_new_pending_replaces_old_over_http(server_url):
    _, first = _post(server_url + "/command", {"text": "dark mode"})
    _, second = _post(server_url + "/command", {"text": "light mode"})
    first_id = first["pending_action"]["id"]
    second_id = second["pending_action"]["id"]

    status, _ = _post(server_url + "/confirm", {"id": first_id})
    assert status == 404  # stale id fails safe
    status, confirm = _post(server_url + "/confirm", {"id": second_id})
    assert status == 200
    assert confirm["ok"] is True


def test_informational_command_touches_no_state(server_url):
    _, body = _post(server_url + "/command", {"text": "list layouts"})
    assert body["executed"] is False
    assert body["pending_action"] is None
    _, state = _get(server_url + "/status")
    assert state["active_layout"] == "none"
    assert state["pending_action"] is None
