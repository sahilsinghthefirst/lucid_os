# LucidOS — Model Provider Plan

## Goals

1. One abstraction, many providers: local Ollama first, cloud APIs optional.
2. No hardcoded model names anywhere — models are config values.
3. Structured JSON output is the contract between model and command router.
4. Provider failures degrade safely: the overlay shows an error; no ambiguous
   action is ever executed.

## Provider interface

`backend/lucidos/model_providers/base.py` defines:

- `ModelProvider` (ABC)
  - `name: str`
  - `is_available() -> bool` — cheap health check, never raises.
  - `complete(prompt, system=None) -> ProviderResponse`
- `ProviderResponse` — `text`, `model`, `provider`, `usage`
  (prompt/completion token counts when the provider reports them; used by the
  overlay's usage dashboard).
- `ProviderNotAvailableError` / `ProviderNotConfiguredError` for uniform error
  handling in the router.

## Providers

### Ollama (V1 working path — wired to the LLM router as of Router V0)

- Default local endpoint: `http://127.0.0.1:11434`
  (`LUCIDOS_OLLAMA_BASE_URL`).
- LAN mode: configurable host/IP and port for running models on a beefier
  machine on the same network.
- Model name from `LUCIDOS_OLLAMA_MODEL` (required to enable the LLM
  router; never hardcoded).
- Endpoints used: `/api/generate` with `format: json` (and later
  `/api/chat`), `/api/tags` for availability/model listing.
- URL handling (scheme, host, port, trailing slashes) is pure logic and is
  unit-tested on Linux. Live calls require a reachable Ollama server and are
  not part of the CI suite; the router uses a FakeProvider in tests.

### OpenAI (placeholder in V1)

- Config: `OPENAI_API_KEY` environment variable, model name from config.
- V1 ships the class, config plumbing, and clear
  `ProviderNotConfiguredError` / `NotImplementedError` behavior — no live
  calls. Implementation lands in a later sprint.

### Anthropic (placeholder in V1)

- Config: `ANTHROPIC_API_KEY` environment variable, model name from config.
- Same placeholder policy as OpenAI.

**Key handling rule:** API keys come only from the environment/keychain at
runtime. Never written to files, logs, commits, or docs.

## Structured output contract

The command router asks every provider for a JSON action plan:

```json
{
  "actions": [
    {"tool": "set_layout", "arguments": {"preset": "three_column"}}
  ],
  "explanation": "Switching to the three-column research layout."
}
```

Rules (from AGENTS.md — **implemented in Router V0**, see
[LLM_ROUTER_V0.md](LLM_ROUTER_V0.md)):

- Prefer structured JSON output (Ollama `format: json`, OpenAI/Anthropic
  native JSON/tool-calling when implemented).
- If a model returns invalid JSON: retry **once** with a stricter repair
  prompt (`router_prompts.REPAIR_PROMPT`).
- If still invalid: show a safe error in the overlay. **Never** guess or
  execute an ambiguous action.
- Every action in the plan must name a registered tool and pass the safety
  guard; unknown tools are rejected outright. `requires_confirmation` comes
  from the registry + guard, never from the model.

## Selection & configuration

- Active provider + model are user config (config file in a later sprint;
  constructor args today).
- The overlay's passive status bar always shows the active provider/model.
- Fallback order (e.g. Ollama-LAN → Ollama-local) is a config decision, not
  automatic — no silent switching to a cloud provider.

## Usage dashboard plan

- Each `ProviderResponse.usage` feeds a per-session accumulator.
- Overlay dashboard shows: active provider/model, requests this session,
  rough token counts, last-error state.
- Cost estimation for cloud providers is a later-sprint feature (needs price
  tables kept in config, not code).

## Ollama setup & status notes (LLM Router V0)

To use the LLM router with local Ollama:

```bash
# 1. Install Ollama (https://ollama.com) and pull a small model, e.g.:
ollama pull llama3.2            # or any installed model — check `ollama list`
# 2. Run the backend in LLM mode (model name is required, never hardcoded):
LUCIDOS_ROUTER_MODE=llm LUCIDOS_MODEL_PROVIDER=ollama \
  LUCIDOS_OLLAMA_MODEL=llama3.2 lucidos serve --host 127.0.0.1 --port 4517
# LAN Ollama: add LUCIDOS_OLLAMA_BASE_URL=http://<host>:11434
```

`/status.router.availability` performs a live provider probe:
`available` (Ollama reachable), `offline` (unreachable — commands return a safe
error, nothing executes), `unknown` (probe error), or `n/a` (stub mode). The
overlay dashboard shows `router: llm · ollama · <model> (<availability>)`.

**Verification note (2026-07-06):** stub mode, the missing-model→stub fallback,
and the Ollama-offline→safe-error paths are Mac-verified. A **live run through a
real Ollama model was skipped — Ollama is not installed on the test machine**;
it needs a Mac with Ollama + a pulled model (see docs/LLM_ROUTER_V0.md).
