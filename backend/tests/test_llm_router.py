import json
import threading
import urllib.request

import pytest

from lucidos.agent_core import (
    SafetyGuard,
    ToolCategory,
    ToolSpec,
    build_default_registry,
)
from lucidos.agent_core.command_router import StubCommandRouter
from lucidos.agent_core.executor import RuntimeState
from lucidos.agent_core.llm_router import LLMCommandRouter
from lucidos.agent_core.router_factory import build_router
from lucidos.ipc import create_server
from lucidos.model_providers.base import (
    ModelProvider,
    ProviderNotAvailableError,
    ProviderResponse,
)
from lucidos.profiles import build_default_profiles


class FakeProvider(ModelProvider):
    """Scripted provider: returns queued replies, records prompts."""

    name = "fake"

    def __init__(self, replies: list[str], available: bool = True) -> None:
        self.model = "fake-model"
        self.replies = list(replies)
        self.available = available
        self.prompts: list[str] = []
        self.systems: list[str | None] = []

    def is_available(self) -> bool:
        return self.available

    def complete(self, prompt: str, system: str | None = None) -> ProviderResponse:
        if not self.available:
            raise ProviderNotAvailableError("fake provider offline")
        self.prompts.append(prompt)
        self.systems.append(system)
        if not self.replies:
            raise ProviderNotAvailableError("no scripted reply left")
        return ProviderResponse(
            text=self.replies.pop(0), model=self.model, provider=self.name
        )


def _router(provider: FakeProvider, registry=None) -> LLMCommandRouter:
    registry = registry or build_default_registry()
    return LLMCommandRouter(
        registry,
        SafetyGuard(registry),
        build_default_profiles(),
        provider,
        RuntimeState(),
    )


def _plan(tool: str, arguments: dict, message: str = "ok") -> str:
    return json.dumps(
        {"actions": [{"tool": tool, "arguments": arguments}], "message": message}
    )


# ---------------------------------------------------------------------------
# Happy path
# ---------------------------------------------------------------------------


def test_valid_model_json_produces_validated_plan():
    provider = FakeProvider(
        [_plan("apply_profile", {"profile": "research"},
               "Switching to the Research profile.")]
    )
    response = _router(provider).route("put me in research mode")
    assert response.ok
    assert len(response.actions) == 1
    action = response.actions[0]
    assert action.tool == "apply_profile"
    assert action.arguments == {"profile": "research"}
    assert action.requires_confirmation is False
    assert action.side_effects  # from the registry, not the model


@pytest.mark.parametrize(
    "text,tool,arguments",
    [
        ("make this a coding setup", "apply_profile", {"profile": "coding"}),
        ("make it easier to read", "apply_profile", {"profile": "reading"}),
        ("focus on the current app", "apply_profile", {"profile": "focus"}),
        ("switch to a compact travel setup", "apply_profile",
         {"profile": "compact_travel"}),
        ("I want to debug code", "apply_profile", {"profile": "debugging"}),
        ("show me a clean AI workspace", "apply_profile",
         {"profile": "ai_workspace"}),
        ("make the screen less cluttered", "apply_profile",
         {"profile": "focus"}),
        ("use a reading layout", "set_layout", {"preset": "reading"}),
        ("make a two window setup", "set_layout",
         {"preset": "two_column_16_9"}),
    ],
)
def test_flexible_commands_route_through_mocked_provider(text, tool, arguments):
    # The fake provider plays the role of a well-behaved model translating
    # flexible phrasing into allowlisted actions.
    provider = FakeProvider([_plan(tool, arguments)])
    response = _router(provider).route(text)
    assert response.ok
    assert response.actions[0].tool == tool
    assert response.actions[0].arguments == arguments


def test_prompt_contains_allowlist_profiles_state_and_command():
    provider = FakeProvider([_plan("set_layout", {"preset": "coding"})])
    router = _router(provider)
    router.route("make this a coding setup")
    prompt = provider.prompts[0]
    assert "make this a coding setup" in prompt
    assert "apply_profile" in prompt          # tool allowlist
    assert "compact_travel" in prompt         # profiles
    assert "active_layout" in prompt          # current state
    assert provider.systems[0] and "JSON" in provider.systems[0]


def test_model_confirmation_flag_is_ignored_in_favor_of_guard():
    # Model (maliciously/wrongly) marks a confirmation tool as not needing
    # confirmation — the guard's decision must win.
    reply = json.dumps({
        "actions": [{
            "tool": "change_system_setting",
            "arguments": {"setting": "appearance", "value": "dark"},
            "requires_confirmation": False,
        }],
        "message": "Switching appearance.",
    })
    response = _router(FakeProvider([reply])).route("dark mode please")
    assert response.ok
    assert response.actions[0].requires_confirmation is True


def test_empty_actions_is_a_valid_informational_reply():
    reply = json.dumps({"actions": [], "message": "I can't do that here."})
    response = _router(FakeProvider([reply])).route("order me a pizza")
    assert response.ok
    assert response.actions == ()


def test_json_fence_is_tolerated():
    fenced = "```json\n" + _plan("set_layout", {"preset": "focus"}) + "\n```"
    response = _router(FakeProvider([fenced])).route("focus")
    assert response.ok
    assert response.actions[0].arguments == {"preset": "focus"}


# ---------------------------------------------------------------------------
# Failure paths — everything must fail SAFE (ok=False, no actions)
# ---------------------------------------------------------------------------


def test_invalid_json_repaired_on_retry():
    provider = FakeProvider(
        ["Sure! I'll set that up for you.",  # invalid (prose)
         _plan("apply_profile", {"profile": "coding"})]
    )
    response = _router(provider).route("coding setup")
    assert response.ok
    assert response.actions[0].tool == "apply_profile"
    assert len(provider.prompts) == 2
    assert "INVALID" in provider.prompts[1]  # repair prompt included


def test_invalid_json_twice_fails_safe():
    provider = FakeProvider(["not json", "{still: not json"])
    response = _router(provider).route("coding setup")
    assert not response.ok
    assert response.actions == ()
    assert "valid JSON" in response.message


def test_provider_offline_fails_safe():
    provider = FakeProvider([], available=False)
    response = _router(provider).route("coding setup")
    assert not response.ok
    assert response.actions == ()
    assert "unavailable" in response.message or "not configured" in response.message


def test_unknown_tool_rejected():
    response = _router(
        FakeProvider([_plan("rm_dash_rf", {"path": "/"})])
    ).route("clean my disk")
    assert not response.ok
    assert response.actions == ()
    assert "unknown tool" in response.message


def test_blocked_action_rejected_by_guard():
    registry = build_default_registry()
    registry.register(
        ToolSpec(
            name="grab_credentials",
            description="Blocked-category tool for testing.",
            input_schema={"type": "object", "properties": {}},
            requires_confirmation=True,
            v1_safe=True,
            side_effects=("credential access",),
            category=ToolCategory.CREDENTIAL_ACCESS,
        )
    )
    response = _router(
        FakeProvider([_plan("grab_credentials", {})]), registry
    ).route("get my passwords")
    assert not response.ok
    assert response.actions == ()
    assert "safety guard" in response.message.lower()


def test_shell_command_with_destructive_payload_rejected():
    response = _router(
        FakeProvider([_plan("run_shell_command", {"command": "rm -rf /"})])
    ).route("wipe it all")
    assert not response.ok
    assert response.actions == ()


def test_missing_message_field_rejected():
    reply = json.dumps({"actions": []})
    response = _router(FakeProvider([reply])).route("hello")
    assert not response.ok


def test_malformed_action_rejected():
    reply = json.dumps({"actions": ["not-an-object"], "message": "hi"})
    response = _router(FakeProvider([reply])).route("hello")
    assert not response.ok
    assert response.actions == ()


# ---------------------------------------------------------------------------
# Router factory
# ---------------------------------------------------------------------------


def _factory_args():
    registry = build_default_registry()
    return registry, SafetyGuard(registry), build_default_profiles(), RuntimeState()


def test_factory_defaults_to_stub():
    built = build_router(*_factory_args(), env={})
    assert isinstance(built.router, StubCommandRouter)
    assert built.status.mode == "stub"
    assert built.provider is None


def test_factory_llm_ollama_fully_configured():
    built = build_router(
        *_factory_args(),
        env={
            "LUCIDOS_ROUTER_MODE": "llm",
            "LUCIDOS_MODEL_PROVIDER": "ollama",
            "LUCIDOS_OLLAMA_MODEL": "some-model",
            "LUCIDOS_OLLAMA_BASE_URL": "http://192.168.1.50:11434",
        },
    )
    assert isinstance(built.router, LLMCommandRouter)
    assert built.status.mode == "llm"
    assert built.status.provider == "ollama"
    assert built.status.model == "some-model"
    assert built.provider is not None
    assert built.provider.base_url == "http://192.168.1.50:11434"


def test_factory_llm_without_model_falls_back_to_stub():
    built = build_router(
        *_factory_args(), env={"LUCIDOS_ROUTER_MODE": "llm"}
    )
    assert isinstance(built.router, StubCommandRouter)
    assert "LUCIDOS_OLLAMA_MODEL" in built.status.detail


@pytest.mark.parametrize("provider_name", ["openai", "anthropic"])
def test_factory_placeholder_providers_need_no_keys(provider_name):
    built = build_router(
        *_factory_args(),
        env={
            "LUCIDOS_ROUTER_MODE": "llm",
            "LUCIDOS_MODEL_PROVIDER": provider_name,
            f"LUCIDOS_{provider_name.upper()}_MODEL": "placeholder-model",
        },
    )
    assert isinstance(built.router, LLMCommandRouter)
    assert built.status.provider == provider_name
    # Placeholder providers raise on complete(); the router must fail safe.
    response = built.router.route("coding setup")
    assert not response.ok
    assert response.actions == ()


def test_factory_unknown_mode_or_provider_falls_back():
    built = build_router(*_factory_args(), env={"LUCIDOS_ROUTER_MODE": "chaos"})
    assert built.status.mode == "stub"
    built2 = build_router(
        *_factory_args(),
        env={"LUCIDOS_ROUTER_MODE": "llm", "LUCIDOS_MODEL_PROVIDER": "skynet"},
    )
    assert built2.status.mode == "stub"


# ---------------------------------------------------------------------------
# /status exposure
# ---------------------------------------------------------------------------


def test_status_exposes_router_info():
    server = create_server(port=0, env={})
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        url = f"http://127.0.0.1:{server.server_address[1]}/status"
        with urllib.request.urlopen(url, timeout=5) as response:
            body = json.loads(response.read())
        router = body["router"]
        assert router["mode"] == "stub"
        assert router["provider"] is None
        assert router["availability"] == "n/a"
    finally:
        server.shutdown()
        server.server_close()


def test_status_exposes_llm_router_offline():
    server = create_server(
        port=0,
        env={
            "LUCIDOS_ROUTER_MODE": "llm",
            "LUCIDOS_MODEL_PROVIDER": "ollama",
            "LUCIDOS_OLLAMA_MODEL": "m",
            "LUCIDOS_OLLAMA_BASE_URL": "http://127.0.0.1:1",  # closed port
        },
    )
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        url = f"http://127.0.0.1:{server.server_address[1]}/status"
        with urllib.request.urlopen(url, timeout=5) as response:
            body = json.loads(response.read())
        router = body["router"]
        assert router["mode"] == "llm"
        assert router["provider"] == "ollama"
        assert router["model"] == "m"
        assert router["availability"] == "offline"
    finally:
        server.shutdown()
        server.server_close()
