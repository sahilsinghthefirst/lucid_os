import json
import threading
import urllib.error
import urllib.request

import pytest

from lucidos.agent_core import SafetyGuard, build_default_registry
from lucidos.agent_core.command_router import StubCommandRouter
from lucidos.agent_core.executor import Executor, RuntimeState
from lucidos.agent_core.safety_guard import ProposedAction
from lucidos.ipc import create_server
from lucidos.profiles import build_default_profiles

REQUIRED_PROFILES = {
    "research", "coding", "reading", "focus",
    "ai_workspace", "debugging", "compact_travel",
}


# ---------------------------------------------------------------------------
# Registry + models
# ---------------------------------------------------------------------------


def test_registry_has_all_required_profiles():
    registry = build_default_profiles()
    ids = {p.id for p in registry.all()}
    assert REQUIRED_PROFILES <= ids


def test_each_profile_layout_preset_is_real():
    from lucidos.layout_engine import get_preset

    for profile in build_default_profiles().all():
        # Must not raise — every profile maps to a real layout preset.
        get_preset(profile.layout_preset)


def test_profile_summary_and_full_dicts():
    profile = build_default_profiles().get("research")
    assert profile is not None
    summary = profile.summary_dict()
    assert summary["id"] == "research"
    assert summary["layout_preset"] == "research"
    assert "readability_density" in summary
    full = profile.to_dict()
    assert full["readability"]["density"] == summary["readability_density"]
    assert "use_case" in full


def test_registry_rejects_duplicate_ids():
    from lucidos.profiles.registry import ProfileRegistry

    p = build_default_profiles().get("coding")
    with pytest.raises(ValueError, match="Duplicate"):
        ProfileRegistry([p, p])


# ---------------------------------------------------------------------------
# Executor
# ---------------------------------------------------------------------------


def _executor():
    registry = build_default_registry()
    state = RuntimeState()
    return Executor(registry, SafetyGuard(registry), state), state


def test_apply_profile_updates_state():
    executor, state = _executor()
    result = executor.execute(ProposedAction("apply_profile", {"profile": "coding"}))
    assert result.ok and result.executed
    assert state.active_profile == "coding"
    assert state.active_layout == "coding"
    assert state.readability_density == "balanced"


def test_apply_reading_profile_sets_readable_density():
    executor, state = _executor()
    executor.execute(ProposedAction("apply_profile", {"profile": "reading"}))
    assert state.active_profile == "reading"
    assert state.active_layout == "reading"
    assert state.readability_density == "readable"


def test_apply_unknown_profile_fails_without_changing_state():
    executor, state = _executor()
    result = executor.execute(ProposedAction("apply_profile", {"profile": "ghost"}))
    assert not result.ok and not result.executed
    assert state.active_profile == "none"
    assert state.active_layout == "none"


# ---------------------------------------------------------------------------
# Command router
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    "text,profile_id",
    [
        ("research mode", "research"),
        ("switch to coding profile", "coding"),
        ("reading mode", "reading"),
        ("make this readable", "reading"),
        ("focus mode", "focus"),
        ("ai workspace", "ai_workspace"),
        ("debugging mode", "debugging"),
        ("compact travel", "compact_travel"),
    ],
)
def test_router_recognizes_profile_phrases(text, profile_id):
    registry = build_default_registry()
    router = StubCommandRouter(registry, SafetyGuard(registry))
    response = router.route(text)
    assert response.actions
    action = response.actions[0]
    assert action.tool == "apply_profile"
    assert action.arguments == {"profile": profile_id}


def test_router_raw_layout_still_works():
    registry = build_default_registry()
    router = StubCommandRouter(registry, SafetyGuard(registry))
    response = router.route("three column layout")
    assert response.actions[0].tool == "set_layout"
    assert response.actions[0].arguments == {"preset": "three_column"}


# ---------------------------------------------------------------------------
# Endpoints
# ---------------------------------------------------------------------------


@pytest.fixture()
def server_url():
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
        url, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def test_get_profiles(server_url):
    status, body = _get(server_url + "/profiles")
    assert status == 200
    ids = {p["id"] for p in body["profiles"]}
    assert REQUIRED_PROFILES <= ids


def test_get_single_profile_and_404(server_url):
    status, body = _get(server_url + "/profiles/research")
    assert status == 200
    assert body["profile"]["layout_preset"] == "research"
    with pytest.raises(urllib.error.HTTPError) as excinfo:
        _get(server_url + "/profiles/ghost")
    assert excinfo.value.code == 404


def test_post_profile_applies_and_status_reflects(server_url):
    status, body = _post(server_url + "/profile", {"id": "debugging"})
    assert status == 200
    assert body["ok"] is True and body["executed"] is True
    assert body["active_profile"] == "debugging"
    assert body["active_layout"] == "debugging"
    assert body["readability_density"] == "compact"

    _, stat = _get(server_url + "/status")
    assert stat["active_profile"] == "debugging"
    assert stat["active_layout"] == "debugging"
    assert stat["readability_density"] == "compact"


def test_post_profile_unknown_404(server_url):
    status, body = _post(server_url + "/profile", {"id": "ghost"})
    assert status == 404
    assert body["ok"] is False


def test_command_profile_phrase_updates_status(server_url):
    status, body = _post(server_url + "/command", {"text": "research mode"})
    assert status == 200
    assert body["executed"] is True
    assert body["active_profile"] == "research"
    assert body["active_layout"] == "research"
    assert body["readability_density"] == "balanced"
