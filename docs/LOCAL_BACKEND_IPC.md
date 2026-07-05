# LucidOS — Local Backend IPC

The wire contract between the macOS overlay (`HTTPBackendClient`) and the
Python backend's localhost HTTP server (`lucidos serve`). Implemented in
`backend/lucidos/ipc/http_server.py`; stdlib only, no frameworks.

## Purpose

The safety boundary in LucidOS is a **process boundary**
(docs/ARCHITECTURE.md): the Python backend decides, the macOS app executes.
This server is the decision side's API. It **never executes anything** — it
returns *proposed* actions that already passed the tool registry and safety
guard; `/confirm` and `/cancel` are acknowledgment stubs until the macOS
executor sprint.

In V1 the command router behind `/command` is a deterministic keyword stub —
**no LLM is called**, no Ollama, no shell, no window control.

## Localhost-only policy

- Binds to **`127.0.0.1:4517`** by default. This is the V1 policy, not a
  suggestion: the API accepts natural-language commands, so exposing it to a
  network would let anyone on that network propose actions to your machine.
- `lucidos serve --host <other>` exists for LAN experiments but prints a loud
  **UNSAFE** warning and is not a supported V1 configuration.
- The Swift client hardcodes host `127.0.0.1` (`BackendMode.fromSettings()`);
  only the port is configurable.

## Running the pair

```bash
# Terminal 1 — backend (from the repo root, after `pip install -e .`)
lucidos serve --host 127.0.0.1 --port 4517

# Terminal 2 — overlay (on a Mac), HTTP mode via environment variable
cd macos_app/LucidOS
LUCIDOS_BACKEND_MODE=http swift run LucidOSApp
```

### Switching the backend mode (verified 2026-07-05 on macOS 26.5)

The overlay defaults to **Mock**. To point it at the local Python server, set
the mode by any of these (first match wins: env var → UserDefaults → "mock"):

- **Environment variable (recommended, reliable for `swift run`):**
  `LUCIDOS_BACKEND_MODE=http swift run LucidOSApp`
  Optionally `LUCIDOS_BACKEND_PORT=4517` (host is always pinned to
  `127.0.0.1`). Read in `OverlaySettings`.
- **Argument domain (also works):** pass the UserDefaults key as a launch
  argument — `swift run LucidOSApp -lucidos.backendMode http`. macOS's
  `NSArgumentDomain` maps `-key value` into `UserDefaults.standard`.

> ⚠️ The old instruction `defaults write lucidos.backendMode http` **does not
> work** and is not a valid command (it parses as *domain* `lucidos.backendMode`
> with a keyless value → `defaults` errors, "Rep argument is not a dictionary").
> A bare `swift run` executable also does **not** pick up a per-executable
> `defaults write <ProcName> …` domain. Use the env var (or the argument
> domain) above. Once the app is packaged as a real `.app`, its bundle id
> becomes the UserDefaults domain and a normal `defaults write <bundle-id>
> lucidos.backendMode http` will apply — a packaging-stage item.

Quick smoke test without the overlay:

```bash
curl http://127.0.0.1:4517/health
curl http://127.0.0.1:4517/layouts
curl -X POST http://127.0.0.1:4517/command \
  -H "Content-Type: application/json" \
  -d '{"text":"make a research layout"}'
```

## Routes

| Route | Purpose |
| --- | --- |
| `GET /health` | liveness check |
| `GET /status` | provider/model/layout/input status + usage estimate |
| `GET /layouts` | presets from the layout engine |
| `GET /tools` | safe tool registry declarations |
| `POST /command` | natural-language text → validated action plan |
| `POST /confirm` | acknowledge a pending action (stub; executes nothing) |
| `POST /cancel` | refuse a pending action (stub) |

Errors: unknown routes → `404 {"ok": false, "error": ...}`; invalid JSON,
missing fields, or oversized bodies (>64 KiB) → `400` with the same shape.

## Request/response examples

`GET /health`
```json
{"ok": true, "service": "lucidos-backend", "version": "dev"}
```

`GET /status`
```json
{
  "active_model": "mock-local",
  "active_provider": "mock",
  "active_layout": "none",
  "current_machine": "<hostname>",
  "gaze_status": "simulated",
  "emg_status": "simulated",
  "silent_input_status": "typed",
  "usage": {"kind": "estimate", "used": 0, "limit": null}
}
```

`GET /layouts` (truncated)
```json
{"layouts": [{"name": "two_column_16_9", "description": "…",
  "designed_for_aspect": "32:9",
  "slots": [{"name": "left", "x": 0.0, "y": 0.0, "width": 0.5, "height": 1.0}]}]}
```

`GET /tools` (truncated)
```json
{"tools": [{"name": "set_layout", "description": "…", "category": "layout",
  "requires_confirmation": false, "v1_safe": true,
  "side_effects": ["moves/resizes visible windows"]}]}
```

`POST /command` — request `{"text": "make a research layout"}`
```json
{
  "ok": true,
  "command_id": "cmd-e3fe15285bce",
  "message": "Switch to the research layout.",
  "actions": [
    {
      "tool": "set_layout",
      "arguments": {"preset": "research"},
      "requires_confirmation": false,
      "side_effects": ["moves/resizes visible windows"]
    }
  ],
  "requires_confirmation": false
}
```

Stub router phrases: `research layout`, `coding layout`, `two column layout`,
`three column layout`, `list layouts`, `list tools`, `help`; anything else
gets a polite unknown-command fallback with no actions.

`POST /confirm` — request `{"id": "cmd-…#0"}`
```json
{"ok": true, "id": "cmd-…#0", "executed": false,
 "detail": "[stub] action cmd-…#0 confirmed; execution is not implemented in the V1 IPC stub"}
```

`/cancel` mirrors `/confirm` with `cancelled` wording.

## Safety notes

- Every `/command` action names a registered tool and carries that tool's
  declared `requires_confirmation` and `side_effects` verbatim; the guard is
  consulted server-side before anything is returned.
- The server holds no credentials and calls no external services.
- The overlay must keep working when the server is down: `HTTPBackendClient`
  throws `BackendError.offline`, the dashboard flips to "offline", and the
  UI never blocks (all calls are async).

## Known limitations

- `/confirm`/`/cancel` don't track pending actions server-side yet — they
  echo the id. Real pending-action bookkeeping arrives with the executor.
- `/status` values are stub constants (`mock-local` etc.); they'll come from
  the provider layer once the model-backed router lands.
- No auth on the socket. Acceptable only because of the localhost-only bind;
  revisit (peer-credential or token handshake) before any LAN mode.

## Local Mac verification (2026-07-05, macOS 26.5 arm64)

The full Swift↔Python pair was verified on a real Mac this sprint:

- **Backend:** `pytest backend/tests` → **96 passed**. `lucidos serve` +
  `curl` of `/health /status /layouts /tools` and
  `POST /command {"text":"make a research layout"}` all returned the documented
  payloads.
- **Swift client decode:** every response DTO
  (`/command /status /layouts /tools /confirm`) decodes correctly against the
  live server — `set_layout {preset: research}` arrives as a `SuggestedAction`
  with `requires_confirmation=false` and the declared side effects.
- **URL construction:** `baseURL.appendingPathComponent("/command")` yields
  `http://127.0.0.1:4517/command` (no double slash) — verified.
- **Real overlay ↔ backend:** launching the built app with
  `LUCIDOS_BACKEND_MODE=http` produced a live `GET /status 200` in the
  server's verbose log — the overlay selects HTTP mode and connects.
- **Offline resilience:** with the server stopped, the overlay in HTTP mode
  still launches, shows its panel, and stays alive (no crash/freeze); the
  dashboard's connection line reads "offline". Covered by `BackendModeTests`
  and confirmed with the real app.

**Still manual (agent can't see/drive the GUI):** visually confirming the
on-screen rendering of the passive/command/dashboard chrome, typing a prompt
into the box and watching the suggestion render, and the live connected→offline
flip when opening the dashboard after stopping the server (the logic and the
HTTP round trip underneath are verified; the pixels are not).
