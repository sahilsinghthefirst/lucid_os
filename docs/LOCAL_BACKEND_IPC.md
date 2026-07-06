# LucidOS — Local Backend IPC

The wire contract between the macOS overlay (`HTTPBackendClient`) and the
Python backend's localhost HTTP server (`lucidos serve`). Implemented in
`backend/lucidos/ipc/http_server.py`; stdlib only, no frameworks.

## Purpose

The safety boundary in LucidOS is a **process boundary**
(docs/ARCHITECTURE.md): the Python backend decides; real desktop execution
belongs to the macOS app. This server is the decision side's API.

As of the **executor sprint**, the backend has its first real execution
path, deliberately limited to **backend in-memory state**:

- Safe, no-confirmation actions (the layout tools) execute immediately from
  `/command` — `active_layout` changes in `RuntimeState`; **no real windows
  move**.
- Confirmation-required actions are **parked server-side** as a pending
  action and returned in the response; they execute only via `/confirm`
  (or are dropped via `/cancel`). Nothing confirmation-required ever runs
  from `/command`.
- Non-layout tools are *recorded, not performed* even when confirmed;
  `run_shell_command` execution is refused outright this sprint.
- The executor re-checks the safety guard at execution time (defense in
  depth) — blocked categories can never run.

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
| `GET /profiles` | viewing profiles (id, name, layout preset, density, use case) |
| `GET /profiles/{id}` | one profile's full detail (404 if unknown) |
| `GET /notes/config` | notes config (root, default note, configured, auto_append) |
| `POST /command` | text → validated plan; executes safe actions (state-only), parks confirmation-required ones; `selection` attaches note content for notes commands |
| `POST /profile` | apply a viewing profile by id (state-only; 404 if unknown) |
| `POST /notes/config` | set `default_note` / `auto_append` (validated) |
| `POST /notes/preview` | render a note entry from `{selection, note?, source_*}` — **never writes** |
| `POST /confirm` | execute the pending action by id and clear it |
| `POST /cancel` | drop the pending action by id without executing |

`/command` accepts optional `selection` (+ `source_app`/`source_title`/
`source_url`) for notes commands; the server injects `selection` as the note
content, parks the write for confirmation, and returns a no-write `preview`.
`/status` includes a `notes` block. Full flow in
[NOTES_CAPTURE_V0.md](NOTES_CAPTURE_V0.md).

`/status` and `/command` responses include `active_profile` and
`readability_density` (and `/command` also `active_layout`). `POST /profile`
example:

```json
// request {"id": "debugging"}
{"ok": true, "message": "Applied Debugging profile (...)", "executed": true,
 "active_profile": "debugging", "active_layout": "debugging",
 "readability_density": "compact",
 "result": {"ok": true, "executed": true, "tool": "apply_profile", "detail": "..."}}
```

Profiles are documented in [VIEWING_PROFILES.md](VIEWING_PROFILES.md).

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
  "usage": {"kind": "estimate", "used": 0, "limit": null},
  "last_command": "make a research layout",
  "last_action_result": {"ok": true, "executed": true, "tool": "set_layout",
                         "detail": "Active layout set to research (backend state only; no windows moved)"},
  "pending_action": null
}
```

`active_layout`, `last_command`, `last_action_result`, and `pending_action`
are live runtime state; the provider fields are still stub constants. As of
Router V0, `/status` also carries a `router` object —
`{"mode": "stub|llm", "provider": …, "model": …, "availability":
"available|offline|unknown|n/a", "detail": …}` — describing the active
command router ([LLM_ROUTER_V0.md](LLM_ROUTER_V0.md)); `/command` behavior
and wire shape are identical in both modes. If a
confirmation is pending, `pending_action` carries
`{id, tool, arguments, side_effects}` so the overlay can restore its confirm
card (e.g. after a relaunch).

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

`POST /command` — request `{"text": "make a research layout"}` (safe →
executed immediately, state-only):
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
  "requires_confirmation": false,
  "executed": true,
  "result": {"ok": true, "executed": true, "tool": "set_layout",
             "detail": "Active layout set to research (backend state only; no windows moved)"},
  "pending_action": null
}
```

`POST /command` — request `{"text": "dark mode"}` (confirmation-required →
parked, **not executed**):
```json
{
  "ok": true,
  "command_id": "cmd-1a2b3c4d5e6f",
  "message": "Switch system appearance to dark (requires your confirmation).",
  "actions": [
    {
      "tool": "change_system_setting",
      "arguments": {"setting": "appearance", "value": "dark"},
      "requires_confirmation": true,
      "side_effects": ["modifies a system setting"]
    }
  ],
  "requires_confirmation": true,
  "executed": false,
  "result": null,
  "pending_action": {
    "id": "pending-58ecfaeabd72",
    "tool": "change_system_setting",
    "arguments": {"setting": "appearance", "value": "dark"},
    "side_effects": ["modifies a system setting"]
  }
}
```

At most one action is pending at a time; a newer confirmation-required
command replaces the previous pending action (whose id then fails safe).

Stub router phrases: `research layout`, `coding layout`, `two column layout`,
`three column layout`, `dark mode` / `light mode` (confirmation-required),
`list layouts`, `list tools`, `help`; anything else gets a polite
unknown-command fallback with no actions.

`POST /confirm` — request `{"id": "pending-58ecfaeabd72"}`
```json
{"ok": true, "id": "pending-58ecfaeabd72", "executed": false,
 "detail": "[stub] change_system_setting recorded; desktop control is not implemented in this sprint",
 "result": {"ok": true, "executed": false, "tool": "change_system_setting", "detail": "…"}}
```
(`executed` is `true` only when state actually changed — e.g. confirming a
layout action. Non-layout tools are recorded, not performed, in V1.)

`POST /cancel` — request `{"id": "pending-…"}`
```json
{"ok": true, "id": "pending-…", "executed": false,
 "detail": "Action pending-… (change_system_setting) cancelled by user",
 "result": {"ok": true, "executed": false, "tool": "change_system_setting", "detail": "…"}}
```

Unknown or stale ids on either endpoint →
`404 {"ok": false, "error": "No pending action with id '…'"}`.

## Safety notes

- Every `/command` action names a registered tool and carries that tool's
  declared `requires_confirmation` and `side_effects` verbatim; the guard is
  consulted server-side before anything is returned.
- The server holds no credentials and calls no external services.
- The overlay must keep working when the server is down: `HTTPBackendClient`
  throws `BackendError.offline`, the dashboard flips to "offline", and the
  UI never blocks (all calls are async).

## Known limitations

- Execution is **state-only**: `active_layout` changes in backend memory;
  no windows move until the macOS Accessibility executor lands. State is
  in-memory and resets when the server restarts.
- Non-layout tools are recorded, not performed, even after confirmation;
  shell execution is refused outright this sprint.
- `/status` provider fields are still stub constants (`mock-local` etc.).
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

## Local Mac executor verification (2026-07-05, macOS 26.5 arm64)

The executor sprint's confirm/cancel flow was verified end-to-end on a Mac:

- **Backend:** `pytest backend/tests` → **110 passed**. Live `curl` walk-through:
  - `make a research layout` → `executed: true`, `result.tool = set_layout`;
    `/status` then reports `active_layout: research`, `last_command`, and the
    matching `last_action_result`.
  - `dark mode` → `executed: false`, `pending_action` parked with a
    `pending-…` id; `/status` shows the pending action, `active_layout`
    unchanged.
  - `/confirm` with that id → executes (recorded; `change_system_setting` is a
    stub, so `executed: false`, `ok: true`) and clears; re-confirming the same
    id → `404`.
  - `/cancel` with a fresh pending id → clears without executing; unknown id →
    `404`. Parking a second confirmation-required command replaces the first,
    whose id then `404`s (single-slot store).
- **Real overlay flow (drove `OverlayState` + `HTTPBackendClient` against the
  live server):** research layout executes and `state.activeLayout` becomes
  `research`; `dark mode` parks the confirm card carrying the real `pending-…`
  id, tool `change_system_setting`, and its side effects; `confirmPending`
  resolves against `/confirm` and clears; `cancelPending` resolves against
  `/cancel` and clears; a fresh `OverlayState` restores a server-side pending
  card on `refreshStatus` (relaunch case). All green.
- **Real app in HTTP mode** connected (live `GET /status 200`) and stayed alive.

**Still manual (no GUI drive):** visually clicking Confirm/Cancel on the card
and watching `active_layout` update in the passive bar / dashboard. The state
transitions and the HTTP calls behind the buttons are verified above.

## Local Mac profile verification (2026-07-05, macOS 26.5 arm64)

Profile endpoints + client verified against a live `lucidos serve`:

- `GET /profiles` → 7 profiles; `GET /profiles/research` → full detail;
  `POST /profile {"id":"research"}` → `active_profile/active_layout=research`,
  `readability_density=balanced`; unknown id → `404` on both routes.
- `POST /command "coding mode"` → `apply_profile`, coding/coding/balanced;
  `"make this readable"` → reading/reading/readable.
- Swift `HTTPBackendClient.listProfiles/applyProfile/sendCommand` decode every
  profile DTO (including the `ReadabilityDensity` enum) correctly; the overlay
  fetches `GET /profiles` at launch.

## Local Mac notes verification (2026-07-06, macOS 26.5 arm64)

Notes endpoints verified end-to-end against a live `lucidos serve`
(`LUCIDOS_NOTES_ROOT=/tmp/lucidos-notes`): `GET /notes/config` + `/status.notes`
report the configured root; `POST /command` with a `selection` parks a
`capture_clipboard_to_note` write and returns a no-write `preview`; `/confirm`
writes the Markdown file, `/cancel` writes nothing; empty selection → safe error
(no park); `../..`/absolute/non-`.md` note names → HTTP 400. Full details and
the real-clipboard round trip in [NOTES_CAPTURE_V0.md](NOTES_CAPTURE_V0.md).
