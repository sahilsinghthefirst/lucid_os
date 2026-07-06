# LucidOS — LLM Router V0

The first model-backed command router: an LLM translates flexible language
("make this easier to read", "I want to debug code") into structured actions.
**The model only plans — it never controls the computer.** Everything it
proposes is validated against the tool registry and safety guard before the
executor (with its own guard re-check) touches even backend state.

## Opt-in, fail-safe

The stub router remains the default and the fallback. The LLM path activates
only when fully configured via environment:

| Variable | Values | Default |
| --- | --- | --- |
| `LUCIDOS_ROUTER_MODE` | `stub` \| `llm` | `stub` |
| `LUCIDOS_MODEL_PROVIDER` | `ollama` \| `openai` \| `anthropic` | `ollama` |
| `LUCIDOS_OLLAMA_BASE_URL` | URL (local or LAN) | `http://127.0.0.1:11434` |
| `LUCIDOS_OLLAMA_MODEL` | model name (**required** for llm+ollama) | — |
| `LUCIDOS_OPENAI_MODEL` / `LUCIDOS_ANTHROPIC_MODEL` | placeholder model names | — |

Any misconfiguration (unknown mode/provider, missing model name) **falls back
to the stub router** with the reason recorded in `/status.router.detail` —
behavior is unchanged unless the LLM path is deliberately turned on. No API
keys are read by the router config; the OpenAI/Anthropic providers remain
placeholders that construct keyless and fail safe on use
(docs/MODEL_PROVIDER_PLAN.md).

```bash
# stub (default; identical to previous sprints)
lucidos serve

# LLM via local Ollama
LUCIDOS_ROUTER_MODE=llm LUCIDOS_MODEL_PROVIDER=ollama \
LUCIDOS_OLLAMA_MODEL=<your-model> lucidos serve

# LLM via LAN Ollama
LUCIDOS_ROUTER_MODE=llm LUCIDOS_OLLAMA_MODEL=<model> \
LUCIDOS_OLLAMA_BASE_URL=http://192.168.1.50:11434 lucidos serve
```

## How a command flows

```text
"make this a coding setup"
  → LLMCommandRouter builds the prompt:
      system rules (router_prompts.py)
      + tool ALLOWLIST from the registry (names, schemas, side effects)
      + profile summaries
      + current state (active layout/profile/density)
      + the user's text
  → provider.complete() (Ollama JSON mode)
  → strict JSON parse (one ```json fence tolerated)
      invalid → ONE repair retry with the invalid reply quoted
      still invalid → safe error, nothing planned
  → validation of every action:
      unknown tool → rejected
      guard-blocked → rejected
      requires_confirmation ← registry + guard, NEVER the model
  → CommandResponse (same wire shape as the stub router)
  → existing /command handling: safe actions execute state-only,
    confirmation-required actions park as pending
  → executor re-checks the guard again at execution time
```

The model's `requires_confirmation` field is parsed and **ignored** — a model
cannot talk an action out of confirmation. Messages are instructed to state
intent, not completion; only the executor's result says what actually
happened.

## Prompt design

Prompts live in `backend/lucidos/agent_core/router_prompts.py`, not inline in
router logic (AGENTS.md rule). The system prompt requires: allowlisted tools
only, single JSON object only, no invented tools, no shell/system requests,
prefer profiles over raw layouts, no confirmation prose (tool metadata
handles it), and never claiming an action was performed. `REPAIR_PROMPT`
drives the single retry.

## Status surface

`GET /status` now includes:

```json
"router": {"mode": "llm", "provider": "ollama", "model": "<model>",
           "availability": "available", "detail": "LLM router via ollama"}
```

`availability` is `available`/`offline` (live provider probe),
`unknown` (probe failed unexpectedly), or `n/a` (stub). The overlay dashboard
shows this as `router: llm · ollama · <model> (available)`. `lucidos serve`
prints the same at startup.

## Safety summary

- Closed vocabulary: the model can only name registry tools; unknown tools
  are rejected before anything else happens.
- Double guard: the router guard-checks at plan time, the executor
  guard-checks again at execution time.
- Confirmation is metadata-driven (registry + guard), not model-driven.
- Invalid/ambiguous output never executes — one repair retry, then a safe
  error message.
- Provider offline/unconfigured → safe error; stub mode never touches a
  provider at all.
- Desktop Control gates are untouched: real window movement still requires
  the master switch ON + Accessibility, regardless of router mode.
- Swift never calls an LLM; only the Python backend talks to providers.

## Notes tools

The allowlist includes the notes-write tools (docs/NOTES_CAPTURE_V0.md). The
system prompt adds a notes rule: the model may name a notes tool and at most a
note filename, but must **not** invent filesystem paths, must **not** put the
captured text in `content` (LucidOS injects the trusted clipboard selection
itself), and must **not** claim a note was saved. Notes writes still require
confirmation and stay inside the configured notes root regardless of what the
model proposes.

## Known limitations (V0)

- Single-action plans (`MAX_ACTIONS = 1`), matching the executor loop.
- The provider call is synchronous inside the request thread; a slow model
  delays that /command response (threads keep other routes responsive).
- `availability` probes the provider on every /status call (fast on
  localhost; up to ~2 s worst case for an unreachable LAN host).
- Quality depends on the local model; small models may need the repair
  retry often. The stub router remains the deterministic fallback.
- No conversation memory — each command is routed independently.

## Local Mac verification (2026-07-06, macOS 26.5 arm64)

- **Backend:** `pytest backend/tests` → **165 passed** (incl. 30
  `test_llm_router.py` with a scripted `FakeProvider`). Clean build; **56
  `swift test` pass** (incl. `RouterStatusTests`).
- **Stub mode (default):** `/status.router` = `{mode: stub, availability:
  n/a}`; "research mode" / "make this readable" route to `apply_profile`
  exactly as before — unchanged.
- **Fail-safe config:** `LUCIDOS_ROUTER_MODE=llm` with no `LUCIDOS_OLLAMA_MODEL`
  → falls back to the stub, reason in `detail`. `llm` + `ollama` + a model with
  **Ollama offline** → `/status.router` = `{mode: llm, provider: ollama, model:
  <m>, availability: offline}`, and `POST /command` returns a **safe error with
  0 actions, nothing executed**.
- **Swift dashboard string** (decoded by the real `HTTPBackendClient` against
  the live server): stub → `router: stub`; llm-offline → `router: llm · ollama ·
  <model> (offline)`.
- **Safety (live adversarial run on the real `LLMCommandRouter` +
  `FakeProvider`):** "rm -rf" → guard-**blocked**; `delete_files` / `send_email`
  / `purchase` / `format_disk` → **unknown-tool rejected**; a generic shell
  command and `change_system_setting` → **parked for confirmation** (not run;
  shell execution stays disabled downstream). No unsafe command executes.
- **CLI:** `lucidos serve` now flushes its startup banner, so `Router: llm ·
  ollama · <model> (…)` is visible immediately even when stdout is redirected.

**Skipped / still manual:** **Ollama is not installed on this machine**, so a
live end-to-end run of the ten flexible phrasings through a *real* model (and
its JSON reliability) was **not** performed — needs a Mac with Ollama + a pulled
model. Real window movement in Desktop-Control-ON mode still needs a human with
Accessibility granted (unchanged from prior sprints).
