"""Provider interface.

Model names are configuration values passed to constructors — never
hardcoded (AGENTS.md rule). API keys come from the environment at runtime
and are never written anywhere.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass


class ProviderNotAvailableError(RuntimeError):
    """The provider is configured but unreachable (e.g. Ollama not running)."""


class ProviderNotConfiguredError(RuntimeError):
    """The provider is missing required configuration (e.g. no API key)."""


@dataclass(frozen=True)
class Usage:
    prompt_tokens: int | None = None
    completion_tokens: int | None = None


@dataclass(frozen=True)
class ProviderResponse:
    text: str
    model: str
    provider: str
    usage: Usage = Usage()


class ModelProvider(ABC):
    """Base class for all LLM providers."""

    #: Short identifier shown in the overlay status bar, e.g. "ollama".
    name: str

    @abstractmethod
    def is_available(self) -> bool:
        """Cheap health check. Must never raise."""

    @abstractmethod
    def complete(self, prompt: str, system: str | None = None) -> ProviderResponse:
        """Run a completion.

        Raises ProviderNotConfiguredError / ProviderNotAvailableError on
        failure; the command router turns those into safe overlay errors and
        never executes ambiguous actions.
        """
