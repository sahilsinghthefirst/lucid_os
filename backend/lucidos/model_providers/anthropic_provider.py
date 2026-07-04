"""Anthropic provider placeholder.

V1 ships the interface and config plumbing only; implementation lands in a
later sprint (docs/MODEL_PROVIDER_PLAN.md). The API key is read from the
ANTHROPIC_API_KEY environment variable at runtime and never stored or logged.
"""

from __future__ import annotations

import os

from lucidos.model_providers.base import (
    ModelProvider,
    ProviderNotConfiguredError,
    ProviderResponse,
)

API_KEY_ENV_VAR = "ANTHROPIC_API_KEY"


class AnthropicProvider(ModelProvider):
    name = "anthropic"

    def __init__(self, model: str) -> None:
        if not model:
            raise ValueError("Anthropic model name is required (config value)")
        self.model = model

    def is_available(self) -> bool:
        # Placeholder: configured-key check only, no network probe yet.
        return bool(os.environ.get(API_KEY_ENV_VAR))

    def complete(self, prompt: str, system: str | None = None) -> ProviderResponse:
        if not os.environ.get(API_KEY_ENV_VAR):
            raise ProviderNotConfiguredError(
                f"Set {API_KEY_ENV_VAR} to use the Anthropic provider"
            )
        raise NotImplementedError(
            "AnthropicProvider is a V1 placeholder; implementation is "
            "scheduled for a later sprint (see docs/MODEL_PROVIDER_PLAN.md)"
        )
