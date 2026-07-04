"""Ollama provider: local (localhost:11434) or LAN host.

URL/config handling is real and unit-tested; the live HTTP call is a thin
urllib request so V1 has zero runtime dependencies. Live calls obviously
require a reachable Ollama server and are not exercised in CI.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request

from lucidos.model_providers.base import (
    ModelProvider,
    ProviderNotAvailableError,
    ProviderResponse,
    Usage,
)

DEFAULT_BASE_URL = "http://localhost:11434"


class OllamaProvider(ModelProvider):
    name = "ollama"

    def __init__(
        self,
        model: str,
        base_url: str = DEFAULT_BASE_URL,
        timeout_seconds: float = 60.0,
    ) -> None:
        if not model:
            raise ValueError("Ollama model name is required (config value)")
        self.model = model
        self.base_url = self._normalize_base_url(base_url)
        self.timeout_seconds = timeout_seconds

    @staticmethod
    def _normalize_base_url(base_url: str) -> str:
        """Accept 'host', 'host:port', or full URLs; return 'http://host:port'."""
        url = base_url.strip().rstrip("/")
        if not url:
            raise ValueError("Ollama base_url must be non-empty")
        if not url.startswith(("http://", "https://")):
            url = f"http://{url}"
        scheme, rest = url.split("://", 1)
        if "/" in rest:
            raise ValueError(
                f"Ollama base_url should be scheme://host[:port], got {base_url!r}"
            )
        if ":" not in rest:
            rest = f"{rest}:11434"
        return f"{scheme}://{rest}"

    def endpoint(self, path: str) -> str:
        return f"{self.base_url}/{path.lstrip('/')}"

    def is_available(self) -> bool:
        try:
            with urllib.request.urlopen(
                self.endpoint("/api/tags"), timeout=2.0
            ) as response:
                return response.status == 200
        except (urllib.error.URLError, OSError, ValueError):
            return False

    def complete(self, prompt: str, system: str | None = None) -> ProviderResponse:
        payload: dict = {
            "model": self.model,
            "prompt": prompt,
            "stream": False,
            # Structured output first: the command router expects JSON.
            "format": "json",
        }
        if system:
            payload["system"] = system

        request = urllib.request.Request(
            self.endpoint("/api/generate"),
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(
                request, timeout=self.timeout_seconds
            ) as response:
                body = json.loads(response.read().decode("utf-8"))
        except (urllib.error.URLError, OSError) as exc:
            raise ProviderNotAvailableError(
                f"Ollama at {self.base_url} is unreachable: {exc}"
            ) from exc

        return ProviderResponse(
            text=body.get("response", ""),
            model=self.model,
            provider=self.name,
            usage=Usage(
                prompt_tokens=body.get("prompt_eval_count"),
                completion_tokens=body.get("eval_count"),
            ),
        )
