import pytest

from lucidos.model_providers import (
    AnthropicProvider,
    OllamaProvider,
    OpenAIProvider,
    ProviderNotConfiguredError,
)


class TestOllamaUrlHandling:
    def test_default_is_localhost(self):
        provider = OllamaProvider(model="test-model")
        assert provider.base_url == "http://localhost:11434"

    @pytest.mark.parametrize(
        "raw,expected",
        [
            ("http://localhost:11434", "http://localhost:11434"),
            ("http://localhost:11434/", "http://localhost:11434"),
            ("192.168.1.50", "http://192.168.1.50:11434"),
            ("192.168.1.50:9999", "http://192.168.1.50:9999"),
            ("https://ollama.lan:8443", "https://ollama.lan:8443"),
            ("ollama-box", "http://ollama-box:11434"),
        ],
    )
    def test_lan_url_normalization(self, raw, expected):
        assert OllamaProvider(model="m", base_url=raw).base_url == expected

    def test_endpoint_join(self):
        provider = OllamaProvider(model="m", base_url="192.168.1.50")
        assert provider.endpoint("/api/generate") == (
            "http://192.168.1.50:11434/api/generate"
        )
        assert provider.endpoint("api/tags") == (
            "http://192.168.1.50:11434/api/tags"
        )

    @pytest.mark.parametrize("raw", ["", "   ", "http://host:1234/extra/path"])
    def test_invalid_base_url_rejected(self, raw):
        with pytest.raises(ValueError):
            OllamaProvider(model="m", base_url=raw)

    def test_model_name_required(self):
        with pytest.raises(ValueError):
            OllamaProvider(model="")


@pytest.mark.parametrize(
    "provider_cls,env_var",
    [(OpenAIProvider, "OPENAI_API_KEY"), (AnthropicProvider, "ANTHROPIC_API_KEY")],
)
class TestPlaceholderProviders:
    def test_unconfigured_without_key(self, provider_cls, env_var, monkeypatch):
        monkeypatch.delenv(env_var, raising=False)
        provider = provider_cls(model="some-model")
        assert not provider.is_available()
        with pytest.raises(ProviderNotConfiguredError):
            provider.complete("hello")

    def test_placeholder_with_key(self, provider_cls, env_var, monkeypatch):
        monkeypatch.setenv(env_var, "test-key-not-real")
        provider = provider_cls(model="some-model")
        assert provider.is_available()
        with pytest.raises(NotImplementedError):
            provider.complete("hello")

    def test_model_name_required(self, provider_cls, env_var):
        with pytest.raises(ValueError):
            provider_cls(model="")
