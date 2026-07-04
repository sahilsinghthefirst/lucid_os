import json
import threading
import urllib.error
import urllib.request

import pytest

from lucidos.ipc import DEFAULT_HOST, DEFAULT_PORT, create_server


@pytest.fixture(scope="module")
def server_url():
    # Port 0: OS-assigned ephemeral port so tests never collide with a
    # locally running `lucidos serve`.
    server = create_server(port=0)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    host, port = server.server_address[0], server.server_address[1]
    yield f"http://{host}:{port}"
    server.shutdown()
    server.server_close()


def _get(url: str):
    with urllib.request.urlopen(url, timeout=5) as response:
        return response.status, json.loads(response.read())


def _post(url: str, payload, raw: bytes | None = None):
    data = raw if raw is not None else json.dumps(payload).encode("utf-8")
    request = urllib.request.Request(
        url, data=data, headers={"Content-Type": "application/json"}
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def test_defaults_are_localhost_only():
    assert DEFAULT_HOST == "127.0.0.1"
    assert DEFAULT_PORT == 4517
    server = create_server(port=0)
    try:
        assert server.server_address[0] == "127.0.0.1"
    finally:
        server.server_close()


def test_health(server_url):
    status, body = _get(server_url + "/health")
    assert status == 200
    assert body == {"ok": True, "service": "lucidos-backend", "version": "dev"}


def test_status_shape(server_url):
    status, body = _get(server_url + "/status")
    assert status == 200
    assert body["active_model"] == "mock-local"
    assert body["active_provider"] == "mock"
    assert body["active_layout"] == "none"
    assert body["gaze_status"] == "simulated"
    assert body["emg_status"] == "simulated"
    assert body["silent_input_status"] == "typed"
    assert body["usage"] == {"kind": "estimate", "used": 0, "limit": None}
    assert isinstance(body["current_machine"], str) and body["current_machine"]


def test_layouts_come_from_layout_engine(server_url):
    status, body = _get(server_url + "/layouts")
    assert status == 200
    names = {layout["name"] for layout in body["layouts"]}
    assert {"two_column_16_9", "three_column", "research", "coding"} <= names
    first = body["layouts"][0]
    assert {"name", "description", "designed_for_aspect", "slots"} <= set(first)
    slot = first["slots"][0]
    assert {"name", "x", "y", "width", "height"} <= set(slot)


def test_tools_expose_declarations(server_url):
    status, body = _get(server_url + "/tools")
    assert status == 200
    by_name = {tool["name"]: tool for tool in body["tools"]}
    assert "set_layout" in by_name
    shell = by_name["run_shell_command"]
    assert shell["requires_confirmation"] is True
    assert shell["side_effects"]


@pytest.mark.parametrize(
    "text,expected_preset",
    [
        ("make a research layout", "research"),
        ("coding layout please", "coding"),
        ("two column layout", "two_column_16_9"),
        ("give me a three column layout", "three_column"),
    ],
)
def test_command_layout_routing(server_url, text, expected_preset):
    status, body = _post(server_url + "/command", {"text": text})
    assert status == 200
    assert body["ok"] is True
    assert body["command_id"].startswith("cmd-")
    assert len(body["actions"]) == 1
    action = body["actions"][0]
    assert action["tool"] == "set_layout"
    assert action["arguments"] == {"preset": expected_preset}
    assert action["requires_confirmation"] is False
    assert action["side_effects"]
    assert body["requires_confirmation"] is False


@pytest.mark.parametrize("text", ["list layouts", "list tools", "help"])
def test_command_informational(server_url, text):
    status, body = _post(server_url + "/command", {"text": text})
    assert status == 200
    assert body["ok"] is True
    assert body["actions"] == []
    assert body["message"]


def test_command_unknown_fallback(server_url):
    status, body = _post(server_url + "/command", {"text": "reticulate splines"})
    assert status == 200
    assert body["ok"] is True
    assert body["actions"] == []
    assert "don't understand" in body["message"]


def test_command_missing_text_field(server_url):
    status, body = _post(server_url + "/command", {"nope": 1})
    assert status == 400
    assert body["ok"] is False


def test_invalid_json_body(server_url):
    status, body = _post(server_url + "/command", None, raw=b"{not json")
    assert status == 400
    assert body["ok"] is False
    assert "JSON" in body["error"]


def test_confirm_is_a_stub_that_executes_nothing(server_url):
    status, body = _post(server_url + "/confirm", {"id": "pending-1"})
    assert status == 200
    assert body["ok"] is True
    assert body["id"] == "pending-1"
    assert body["executed"] is False


def test_cancel_is_a_stub(server_url):
    status, body = _post(server_url + "/cancel", {"id": "pending-2"})
    assert status == 200
    assert body == {
        "ok": True,
        "id": "pending-2",
        "executed": False,
        "detail": "[stub] action pending-2 cancelled; "
        "execution is not implemented in the V1 IPC stub",
    }


def test_confirm_requires_id(server_url):
    status, body = _post(server_url + "/confirm", {})
    assert status == 400
    assert body["ok"] is False


def test_unknown_get_route(server_url):
    with pytest.raises(urllib.error.HTTPError) as excinfo:
        _get(server_url + "/nope")
    assert excinfo.value.code == 404
    assert json.loads(excinfo.value.read())["ok"] is False


def test_unknown_post_route(server_url):
    status, body = _post(server_url + "/execute", {"id": "x"})
    assert status == 404
    assert body["ok"] is False
