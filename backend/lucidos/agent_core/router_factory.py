"""Router selection: stub (default) or LLM, from environment config.

Environment variables (no secrets — API keys stay in the provider layer's
own env vars and are never read here):

- LUCIDOS_ROUTER_MODE=stub|llm            (default: stub)
- LUCIDOS_MODEL_PROVIDER=ollama|openai|anthropic   (default: ollama)
- LUCIDOS_OLLAMA_BASE_URL=http://127.0.0.1:11434   (default shown)
- LUCIDOS_OLLAMA_MODEL=<model-name>       (required for llm+ollama)
- LUCIDOS_OPENAI_MODEL / LUCIDOS_ANTHROPIC_MODEL   (placeholder providers)

Fail-safe policy: any misconfiguration (unknown mode/provider, missing model
name) falls back to the stub router with the reason recorded in RouterStatus
— behavior stays unchanged unless the LLM path is fully configured.
"""

from __future__ import annotations

import os
from dataclasses import dataclass

from lucidos.agent_core.command_router import StubCommandRouter
from lucidos.agent_core.executor import RuntimeState
from lucidos.agent_core.llm_router import LLMCommandRouter
from lucidos.agent_core.safety_guard import SafetyGuard
from lucidos.agent_core.tool_registry import ToolRegistry
from lucidos.model_providers import (
    AnthropicProvider,
    ModelProvider,
    OllamaProvider,
    OpenAIProvider,
)

DEFAULT_OLLAMA_BASE_URL = "http://127.0.0.1:11434"


@dataclass(frozen=True)
class RouterStatus:
    """What /status reports about the router (docs/LLM_ROUTER_V0.md)."""

    mode: str                 # "stub" | "llm"
    provider: str | None      # "ollama" | "openai" | "anthropic" | None
    model: str | None
    detail: str               # why we're in this mode (e.g. fallback reason)

    def to_dict(self, provider_obj: ModelProvider | None) -> dict:
        if provider_obj is None:
            availability = "n/a"
        else:
            try:
                availability = (
                    "available" if provider_obj.is_available() else "offline"
                )
            except Exception:
                availability = "unknown"
        return {
            "mode": self.mode,
            "provider": self.provider,
            "model": self.model,
            "availability": availability,
            "detail": self.detail,
        }


@dataclass(frozen=True)
class BuiltRouter:
    router: object            # StubCommandRouter | LLMCommandRouter
    status: RouterStatus
    provider: ModelProvider | None


def build_router(
    registry: ToolRegistry,
    guard: SafetyGuard,
    profiles,
    state: RuntimeState,
    env: dict[str, str] | None = None,
) -> BuiltRouter:
    """Build the configured router; fall back to stub on any config problem."""
    env = dict(os.environ if env is None else env)

    def stub(detail: str) -> BuiltRouter:
        return BuiltRouter(
            router=StubCommandRouter(registry, guard, profiles),
            status=RouterStatus(
                mode="stub", provider=None, model=None, detail=detail
            ),
            provider=None,
        )

    mode = env.get("LUCIDOS_ROUTER_MODE", "stub").strip().lower()
    if mode in ("", "stub"):
        return stub("stub router (default)")
    if mode != "llm":
        return stub(f"unknown LUCIDOS_ROUTER_MODE {mode!r}; using stub")

    provider_name = env.get("LUCIDOS_MODEL_PROVIDER", "ollama").strip().lower()
    provider: ModelProvider

    if provider_name == "ollama":
        model = env.get("LUCIDOS_OLLAMA_MODEL", "").strip()
        if not model:
            return stub(
                "LUCIDOS_ROUTER_MODE=llm but LUCIDOS_OLLAMA_MODEL is not "
                "set; using stub"
            )
        base_url = env.get(
            "LUCIDOS_OLLAMA_BASE_URL", DEFAULT_OLLAMA_BASE_URL
        ).strip() or DEFAULT_OLLAMA_BASE_URL
        try:
            provider = OllamaProvider(model=model, base_url=base_url)
        except ValueError as exc:
            return stub(f"invalid Ollama config: {exc}; using stub")
    elif provider_name == "openai":
        model = env.get("LUCIDOS_OPENAI_MODEL", "").strip()
        if not model:
            return stub("LUCIDOS_OPENAI_MODEL is not set; using stub")
        provider = OpenAIProvider(model=model)  # placeholder (no live calls)
    elif provider_name == "anthropic":
        model = env.get("LUCIDOS_ANTHROPIC_MODEL", "").strip()
        if not model:
            return stub("LUCIDOS_ANTHROPIC_MODEL is not set; using stub")
        provider = AnthropicProvider(model=model)  # placeholder
    else:
        return stub(
            f"unknown LUCIDOS_MODEL_PROVIDER {provider_name!r}; using stub"
        )

    router = LLMCommandRouter(registry, guard, profiles, provider, state)
    return BuiltRouter(
        router=router,
        status=RouterStatus(
            mode="llm",
            provider=provider.name,
            model=getattr(provider, "model", None),
            detail=f"LLM router via {provider.name}",
        ),
        provider=provider,
    )
