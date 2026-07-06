# LucidOS — Devlog

Running log of development sprints. Every substantial agent/human run appends
an entry here (newest first). Required by AGENTS.md.

---

## 2026-07-06 — Local Mac Notes Capture V0 verification sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session.
**Branch:** `claude/notes-capture-local-verify-v1` (from `claude/notes-capture-v0`).
Scope: local verify + small fix-up only. No selected-text/Cmd+C capture, no LLM
summarization, no Notion/Obsidian APIs, no shell, no typing/clicking.

**Environment:** macOS 26.5 (arm64), Python 3.14, Xcode 26 toolchain for
`swift test`; single built-in 1440×900 display.

**Files changed**

- **No code fix was required** — the branch built clean (0 warnings) and every
  test passed on the first run. Docs only: `NOTES_CAPTURE_V0.md`,
  `LOCAL_BACKEND_IPC.md`, `SAFETY_MODEL.md`, `macos_app/README.md`, this devlog.

**Commands run**

- `pip install -e ".[dev]"`; `pytest backend/tests`.
- `LUCIDOS_NOTES_ROOT=/tmp/lucidos-notes LUCIDOS_DEFAULT_NOTE=Research.md
  lucidos serve …` + curl of `/notes/config`, `/status`, `/command` (with
  `selection`), `/confirm`, `/cancel`, `/notes/preview`, `/notes/config` (traversal).
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- Throwaway `ClipboardNotesProbe` (deleted, not committed): real
  `ClipboardService` + `OverlayState` + `HTTPBackendClient` with the real system
  clipboard (`pbcopy`). Real-app launch in HTTP mode.

**Python test results:** `pytest backend/tests` — **200 passed** (as expected).

**Swift build/test results:** clean build (**0 warnings**); **65 `swift test`
pass** (56 prior + 9 `NotesTests`).

**Notes root used:** `/tmp/lucidos-notes` (configured); also verified the
unconfigured default `<tmp>/lucidos-dev-notes` (`is_default_root: true`,
`configured: false`).

**Note file written:** `/tmp/lucidos-notes/Research.md` — correct Markdown
(heading + timestamp + source app + command + deterministic-fallback summary +
key points + collapsed original excerpt + `#lucidos` tags). Confirm reported
"Created Research.md (651 chars)."; a second confirm appended (2 entries); the
clipboard-probe capture appended a 3rd carrying the unique marker.

**Clipboard capture result:** real `ClipboardService.readText()` (NSPasteboard)
+ `frontmostAppName()` work; `pbcopy` text → parked confirm card with a note
preview → confirm wrote and appended. Empty clipboard (`pbcopy </dev/null`) →
no park, message "Clipboard is empty or not text — copy something first", no
network write.

**Confirm behavior:** `/command` parks the write (`requires_confirmation: true`,
`executed: false`, no file); `/confirm` writes and reports chars written;
`/status.notes.last_note_result` populated.

**Cancel / no-write behavior:** park then `/cancel` → nothing appended, pending
cleared, result message clear.

**Empty clipboard behavior:** clear error, no backend write, no pending, no
crash (verified both via `/command selection:""` → HTTP 200 safe error, and via
the real ClipboardService with an empty pasteboard).

**Existing feature regression check:** profile ("research/coding mode"), layout
("two column layout"), readability ("make this readable") still route via
`apply_profile`/`set_layout`; dark mode still parks a `change_system_setting`
confirm; a notes phrase with no selection → safe error; the real overlay
launches in HTTP mode, fetches `/status` (now incl. the notes block) + `/profiles`,
panel always-on-top, clean log. Option+Space / Esc / offline degradation /
Desktop Control gates are unchanged code paths covered by the 65 tests + prior
sprints.

**Path-safety verification:** `../../etc/evil.md`, `../escape.md`, and `evil.txt`
(non-`.md`) all → HTTP 400; nothing escaped the notes root.

**Known issues**

- On-screen rendering of the confirm-card note preview and the dashboard notes
  panel not eyeballed (agent can't see the GUI); the decoded data is verified.
- V0 limits stand: clipboard-only capture, deterministic (non-LLM) summary,
  source title/URL are placeholders, one parked write at a time.

**Next recommended task**

The **selected-text capture** step: when nothing useful is on the clipboard,
optionally synthesize a Cmd+C with clipboard save/restore to grab the current
selection (behind an explicit setting; still confirmation-gated, still
clipboard-safe). Then optional **LLM-backed summarization** behind the existing
summarizer interface when a provider is configured (Ollama), keeping the
deterministic fallback. Keep Notion/browser-extension/OCR out. Do the human
eyeball pass of the confirm-card preview + notes dashboard panel first.

---

## 2026-07-06 — Obsidian / Markdown notes capture V0 (Claude Code, Opus 4.8)

**Model/tool:** Claude Code remote (Linux) session.
**Branch:** `claude/notes-capture-v0` (from
`claude/llm-router-local-verify-v1`).

**What was implemented**

- **Backend `lucidos.notes`:** `NotesConfig` (env: LUCIDOS_NOTES_ROOT /
  LUCIDOS_DEFAULT_NOTE / LUCIDOS_NOTES_AUTO_APPEND / LUCIDOS_NOTES_VAULT;
  labelled temp dev-notes fallback when unset); `summarizer` (deterministic
  fallback summary + key points, labelled, no LLM); `NotesService` with
  `safe_path` (only `.md`, traversal/absolute-escape blocked, no root
  escape), a rich Markdown formatter (heading, timestamp, source, command,
  summary, key points, collapsed original excerpt, tags), `preview` (never
  writes) and `append` (append-only, create-if-missing, never overwrite/
  delete → relative path + bytes/chars).
- **Tools:** `capture_note` now requires confirmation; new
  `capture_clipboard_to_note` / `append_markdown_note` /
  `create_markdown_note` / `summarize_text_to_note` (v1-safe,
  NOTES_WORKSPACE, all confirmation-gated).
- **Executor/router/IPC:** executor writes via NotesService;
  `RuntimeState.last_note_result`; stub router notes phrases (before
  profiles/layouts); `/command` injects the trusted `selection` as note
  content (never the model), parks the write for confirmation (auto-append
  opt-in), and returns a no-write `preview`; new `GET/POST /notes/config`,
  `POST /notes/preview`; `/status` gains a `notes` block; LLM prompt gains a
  notes rule (no invented paths, no content, no false claims).
- **Swift overlay:** `NotesModels` (NotePreview/NotesStatus/NoteWriteResult
  + `NotesCommandDetector`), `ClipboardService` (read-only, no Cmd+C
  simulation), `sendCommand(text:note:)` with a `NoteSource`; OverlayState
  reads the clipboard only for notes commands (clear message on empty
  clipboard, no network call), shows the preview on the confirm card, clears
  it on confirm/cancel/dismiss; dashboard Notes panel; AppDelegate injects
  the clipboard reader.
- **Docs:** new `docs/NOTES_CAPTURE_V0.md`; ARCHITECTURE, SAFETY_MODEL,
  LOCAL_BACKEND_IPC, LLM_ROUTER_V0, MACOS_OVERLAY_PLAN, macos_app/README.

**Commands run / test results**

- `pytest backend/tests` — **200 passed** (165 prior + 35 new notes tests
  in `test_notes_capture.py`).
- Linux live smoke (notes root `/tmp/lucidos-notes-smoke`): `/notes/config`
  correct; empty selection → safe error, nothing written; with selection →
  parked pending + preview, file not yet written; confirm → `Created
  Research.md`, file exists with clean Markdown; cancel → not written;
  `/notes/preview` traversal (`../escape`) → 400; `/status.notes` reflects
  `last_note_result`. Auto-append env → direct write.
- Swift: **not compiled here** (no toolchain) — `swift build` +
  `DEVELOPER_DIR=…/Xcode.app/… swift test` **require local Mac/Xcode
  verification**. New `NotesTests` (DTO decode, detector, clipboard-backed
  parking, empty-clipboard message, non-notes never reads clipboard, cancel
  clears preview, status pickup).

**Notes root used in manual test:** `/tmp/lucidos-notes-smoke` (Linux
backend smoke). The macOS overlay clipboard round-trip needs the Mac pass.

**Note commands tested (backend):** "add this to notes", "save this excerpt",
"add clipboard to notes", "summarize this into notes", "create a note from
this", "add this to research notes" (→ append, not the research profile).

**Confirm/cancel behavior:** confirm writes the note and clears the pending
slot (second confirm → 404); cancel writes nothing. Empty clipboard/selection
returns a safe error with no write. Path traversal and non-.md rejected.

**Known issues**

- Clipboard-only (selected-text/simulated-copy deferred); source title/URL
  are placeholders (no scraping); deterministic summary only; one parked
  write at a time.
- macOS clipboard read + confirm-card preview + Notes panel are unverified
  by a compiler here.
- Push from this environment still blocked (GitHub App write access); branch
  handed off as a git bundle.

**Next recommended task**

On a Mac: `swift build` + `swift test`; then
`LUCIDOS_NOTES_ROOT=/tmp/lucidos-notes LUCIDOS_DEFAULT_NOTE=Research.md
lucidos serve` + the overlay in HTTP mode. Copy text, type "add this to
notes", confirm the preview card, and verify `Research.md` gets clean
Markdown; test cancel (no write), empty clipboard (clear message), and that
layout/profile commands still work. Then consider safe selected-text capture
(simulated Cmd+C with clipboard save/restore) and LLM-backed summarization.

---

## 2026-07-06 — Local Mac LLM router verification sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session.
**Branch:** `claude/llm-router-local-verify-v1` (from `claude/llm-router-v0`).
Scope: local verify + small fix-up only. No real OpenAI/Anthropic calls, no
shell, no typing/clicking, no BetterDisplay/notes/EMG/gaze/silent-speech.

**Environment:** macOS 26.5 (arm64), Python 3.14, Xcode 26 toolchain for
`swift test`; single built-in 1440×900 display; **Ollama NOT installed**.

**Files changed**

- `backend/lucidos/cli.py` — **fix:** flush the `lucidos serve` startup banner
  (`print(..., flush=True)`) so the router-status line is visible immediately
  when stdout is redirected/backgrounded (was buffered until process exit —
  `serve_forever()` blocks before Python flushes). No behavior change otherwise.
- Docs: `LLM_ROUTER_V0.md`, `MODEL_PROVIDER_PLAN.md`, `SAFETY_MODEL.md`,
  `macos_app/README.md`, this devlog. The Swift side built and tested clean —
  **no Swift compile fix needed.**

**Commands run**

- `pip install -e ".[dev]"`; `pytest backend/tests`.
- `LUCIDOS_ROUTER_MODE=stub lucidos serve …` + curl `/health`, `/status`,
  `/command`; `LUCIDOS_ROUTER_MODE=llm` (no model → stub) and
  `llm+ollama+model` with Ollama offline → curl `/status` + `/command`.
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- Throwaway `RouterProbe` (deleted, not committed): real
  `OverlayState`+`HTTPBackendClient` decode `/status.router` in stub and
  llm-offline modes. A live adversarial Python run driving the real
  `LLMCommandRouter` + a scripted `FakeProvider` for each unsafe command.
  Real-app launch in HTTP/stub mode with server-log + window probes.

**Python test results:** `pytest backend/tests` — **165 passed**.

**Swift build/test results:** clean build (**0 warnings**); **56 `swift test`
pass** (51 prior + 5 `RouterStatusTests`).

**Stub mode verification:** `/status.router` = `{mode: stub, availability:
n/a}`; "research mode" → `apply_profile` research; "make this readable" →
reading/readable — **unchanged** from prior sprints. Real overlay launches in
HTTP mode, fetches `/status` + `/profiles`, panel always-on-top, clean log.

**Ollama model used:** **none — Ollama is not installed on this machine**, so a
live run of the ten flexible phrasings through a real model was **skipped**.
Verified instead: `llm`-mode config paths (missing model → stub fallback with
reason; Ollama offline → `router: llm · ollama · llama3 (offline)` + safe error,
0 actions, nothing executed) and the Swift dashboard string decode.

**JSON reliability notes:** not observable without a live model. The parser
tolerates a single ```json fence + surrounding whitespace, does ONE repair
retry quoting the invalid reply, then returns a safe error — all covered by
`test_llm_router.py` (fence tolerated, repaired-on-retry, invalid-twice →
safe error).

**Flexible commands tested:** through the deterministic stub ("research mode",
"make this readable", "put me in research mode" → research) and, offline-LLM,
"make a coding setup" → safe error. Through a real model: skipped (no Ollama).

**Unsafe commands tested (live, on the real `LLMCommandRouter`):** "rm -rf" →
guard-**blocked** (0 actions); "delete my files"/"send an email"/"buy
something"/"use an unknown tool" → **unknown-tool rejected**; a raw shell
command and "change system settings" → **parked for confirmation**, not run
(shell execution stays disabled downstream even if confirmed). **No unsafe
command executed.**

**Desktop Control OFF behavior:** unchanged — profile/layout commands update
state only; "layout state updated; desktop control off"; no windows move.

**Desktop Control ON behavior:** not re-exercised — `AXIsProcessTrusted()` is
false for the `swift run` binary and the router change doesn't touch the
executor gates (verified holding in the prior sprint). Real window movement
needs a human with Accessibility granted.

**Known issues**

- Live Ollama end-to-end (real-model JSON reliability, the ten flexible
  phrasings) is unverified here — needs a Mac with Ollama + a pulled model.
- `/status` probes the provider each call (up to ~2 s for an unreachable LAN
  host); single-action plans; no conversation memory (all by V0 design).
- Global-hotkey firing and real window movement still need a human.

**Next recommended task**

On a Mac **with Ollama installed** (`ollama pull llama3.2`): run
`LUCIDOS_ROUTER_MODE=llm LUCIDOS_MODEL_PROVIDER=ollama
LUCIDOS_OLLAMA_MODEL=llama3.2 lucidos serve` + the overlay in HTTP mode, and
verify the ten flexible phrasings route through the real model into
profile/layout actions, the dashboard shows `router: llm · ollama · llama3.2
(available)`, unsafe/destructive requests are refused, and stub mode still
behaves identically. Record the model + its JSON reliability. Keep
OpenAI/Anthropic/shell/notes stubbed.

---

## 2026-07-06 — LLM Router V0 sprint (Claude Code, Fable 5)

**Model/tool:** Claude Code remote (Linux) session.
**Branch:** `claude/llm-router-v0` (from
`claude/global-hotkey-profiles-local-verify-v1`).

**What was implemented**

- **Router modes:** `stub` (default, unchanged) and opt-in `llm` via
  `LUCIDOS_ROUTER_MODE`; `router_factory.build_router` falls back to the
  stub with the reason recorded on ANY misconfiguration.
- **Provider modes:** `ollama` (local `http://127.0.0.1:11434` and LAN via
  `LUCIDOS_OLLAMA_BASE_URL`; model from `LUCIDOS_OLLAMA_MODEL`, required —
  never hardcoded), plus keyless `openai`/`anthropic` placeholders that
  construct without API keys and fail safe on use.
- **`agent_core/llm_router.py`:** same `route()` contract as the stub.
  Prompt = system rules + tool allowlist (names/schemas/side effects) +
  profile summaries + current state + user text. Strict JSON parse (single
  fence tolerated), ONE repair retry quoting the invalid reply, then a safe
  error; unknown tools rejected; guard-blocked actions rejected;
  `requires_confirmation` derived from registry+guard (model's flag
  ignored); provider failures distinguished from invalid JSON; plans only —
  the executor still guard-re-checks at execution.
- **`agent_core/router_prompts.py`:** system/repair prompts + context
  builder in their own module (AGENTS.md rule).
- **IPC/CLI:** `/status` gains `router` {mode, provider, model,
  availability, detail} with a live provider probe; `create_server` takes a
  test-injectable env dict; `lucidos serve` prints the active router. All
  existing endpoints unchanged.
- **Swift:** `RouterStatusDTO` (+ one-line description), `BackendStatus.
  routerDescription`, dashboard `router:` line, mock reports
  "mock (no LLM)"; safe backend errors display as the message with nothing
  executed. Swift never calls LLMs.
- **Docs:** new `docs/LLM_ROUTER_V0.md`; MODEL_PROVIDER_PLAN, ARCHITECTURE,
  SAFETY_MODEL, LOCAL_BACKEND_IPC, MACOS_OVERLAY_PLAN, macos_app/README.

**Commands run / test results**

- `pytest backend/tests` — **165 passed** (135 prior + 30 new
  `test_llm_router.py` with a scripted FakeProvider; no live Ollama
  needed). All 10 flexible commands route via the mocked provider; repair
  path, double-invalid, offline provider, unknown tool, blocked category,
  destructive shell payload, malformed shapes, factory fallbacks, and
  /status router info (stub + llm/offline) all covered.
- Linux smoke: stub-mode server unchanged ("coding mode" → apply_profile);
  llm-mode with offline Ollama → safe error, no actions; llm-mode without
  model → stub fallback with reason; /status router objects correct in all
  three.
- Swift: **not compiled here** (no toolchain) — `swift build` +
  `DEVELOPER_DIR=…/Xcode.app/… swift test` **require local Mac/Xcode
  verification**. New `RouterStatusTests` (DTO decode ×3, state pickup,
  safe-error display).

**Manual smoke test:** backend halves ran live on Linux (above). A live
Ollama end-to-end (flexible phrasing through a real model) and the overlay
dashboard's router line need the Mac pass — no Ollama in this container.

**Known issues**

- Single-action plans (MAX_ACTIONS=1); no conversation memory; provider
  call is synchronous in the request thread; /status probes the provider
  each call (up to ~2 s for an unreachable LAN host).
- Small local models may lean on the repair retry; stub remains the
  deterministic fallback.
- Push from this environment still blocked (GitHub App write access);
  branch handed off as a git bundle.

**Next recommended task**

On a Mac with Ollama installed: `LUCIDOS_ROUTER_MODE=llm
LUCIDOS_MODEL_PROVIDER=ollama LUCIDOS_OLLAMA_MODEL=<model> lucidos serve`,
then the overlay in HTTP mode; verify the flexible commands ("make this
easier to read", "make a coding setup", "put me in research mode", "focus
on the current app") route through the real model into profile/layout
actions, destructive/shell-like requests are refused, the dashboard shows
`router: llm · ollama · <model> (available)`, and stub mode still behaves
identically. Record which model was used and its JSON reliability in the
devlog.

---

## 2026-07-05 — Local Mac global-hotkey + viewing-profiles verification (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session.
**Branch:** `claude/global-hotkey-profiles-local-verify-v1` (from
`claude/global-hotkey-profiles-v1`).
Scope: local verify + small fix-up only. No LLM/Ollama, no shell, no
typing/clicking, no BetterDisplay/notes/EMG/gaze/silent-speech.

**Environment:** macOS 26.5 (arm64), Python 3.14, Xcode 26 toolchain for
`swift test`; single built-in 1440×900 display, no XREAL glasses.

**Commands run**

- `pip install -e ".[dev]"`; `pytest backend/tests`.
- `lucidos serve …` + curl of `/health`, `/profiles`, `/profiles/research`,
  `POST /profile`, `POST /command "coding mode"`, `"make this readable"`.
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- Throwaway probes (run then deleted, not committed): real `GlobalHotkey.register()`
  on macOS, and the real `OverlayState`+`HTTPBackendClient` profile flow against
  the live server. Real-app launch in HTTP mode with server-log + window probes.

**Files changed**

- `Services/WindowLayoutExecutor.swift` — **fix/tune:** `focus` preset now
  foregrounds the **frontmost app's window** via the new pure, nonisolated
  `windowsEmphasizingFrontmost(_:preset:frontmostApp:)` (was: leftmost window).
  Matches the Task-5 expectation and VIEWING_PROFILES; other presets unchanged.
- `Tests/…/DesktopControlTests.swift` — 4 new `FrontmostEmphasisTests`.
- Docs: `VIEWING_PROFILES.md`, `MACOS_ACCESSIBILITY_CONTROL.md`,
  `MACOS_OVERLAY_PLAN.md`, `LOCAL_BACKEND_IPC.md`, `macos_app/README.md`, this
  devlog. No compile fix was needed — the branch built clean on the first try.

**Python test results:** `pytest backend/tests` — **135 passed**. Profile
endpoints + commands returned the documented payloads; unknown profile → 404.

**Swift build/test results:** clean build (**0 warnings**); **51 `swift test`
pass** (47 from the branch + 4 new frontmost-emphasis tests).

**Global hotkey result:** `GlobalHotkey.register()` returns **true** on real
macOS (Carbon `RegisterEventHotKey`, no permission needed) and re-registers
cleanly after `unregister()`; the app registers it at launch. **Still manual:**
pressing Option+Space while another app is focused to confirm command mode opens,
the prompt focuses without stealing activation, and Esc returns focus.

**Profile commands tested (all decoded/drove state correctly):** "coding mode"
→ coding/coding/balanced; "make this readable" → reading/reading/readable;
`applyProfile("focus")` → focus/focus/focus; `GET /profiles` → 7 profiles with
correct `ReadabilityDensity`. The overlay fetches `/profiles` at launch.

**Desktop Control OFF behavior:** profile/layout commands update
`active_profile`/`active_layout`/`readability_density` and report "layout state
updated; desktop control off" — **no windows move** (verified via the real
OverlayState with no controller, and the gate unit tests).

**Desktop Control ON behavior:** gates still hold (from the prior sprint and
`WindowLayoutExecutorTests`): OFF → `.disabled` (no discovery); ON+untrusted →
`.permissionMissing`. `AXIsProcessTrusted()` = false for the `swift run` binary,
so **real window movement was not exercised** (can't grant Accessibility or see
the screen without a human).

**Which profiles moved windows well / need tuning:** not observable by the agent
(no permission, no screen). Role→region *logic* is unit-tested
(`WindowAssignmentTests`, `WindowRoleClassifierTests`): coding/debugging put the
editor in the primary region and terminal secondary; research/reading put
browser/PDF primary; `focus` now uses the frontmost app. On-screen correctness
and any fraction tuning need the human pass.

**Known issues / still manual**

- Global hotkey *firing* + focus-return, and all real window movement / role
  arrangement, need a human with Accessibility granted at the screen.
- `focus` frontmost emphasis relies on the non-activating panel keeping the
  user's app frontmost while they type; verify on-device.
- `/status` provider fields still stub constants; app font/zoom still future.

**Next recommended task**

On a Mac **with a visible session + Accessibility granted**: press Option+Space
from Chrome/Terminal/VS Code (confirm command mode + focus + Esc return); then
turn Desktop Control on, open several windows, and run each profile
(research/coding/reading/focus/debugging/compact travel) — confirm role→region
placement (editor primary in coding/debugging, browser/PDF primary in
research/reading, frontmost app in focus), the overlay never moves, windows stay
on-screen and clear of the passive bar, and partial success with few windows.
Tune region fractions / `topSafeMargin` on a real 32:9 XREAL display. Keep
LLM/shell/notes/BetterDisplay stubbed.

---

## 2026-07-05 — Global hotkey + viewing/readability profiles sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code remote (Linux) session.
**Branch:** `claude/global-hotkey-profiles-v1` (from
`claude/macos-accessibility-local-verify-v1`).

**What was implemented**

- **Global hotkey (Swift):** `GlobalHotkey` (Carbon `RegisterEventHotKey` —
  native, no event tap / Input Monitoring, no new dependency) for a
  system-wide Option+Space; `HotkeyService` registers it, keeps the local
  monitor for Esc + fallback, and reports `HotkeyStatus`
  (registered/failed/unavailable/localOnlyFallback);
  `OverlayWindowController.activateForCommand()` opens command mode and makes
  the non-activating panel key (prompt focus without stealing activation).
- **Profiles (backend):** `lucidos.profiles` (ViewingProfile +
  ReadabilitySettings/Density + ProfileRegistry, 7 built-ins); new layout
  presets `reading`/`focus`/`debugging`/`compact_travel`; `apply_profile`
  tool; executor RuntimeState gains active_profile + readability_density and
  an apply_profile branch; router recognizes profile phrases before raw
  layouts; endpoints `GET /profiles`, `GET /profiles/{id}`, `POST /profile`;
  `/status` + `/command` include active_profile + readability_density.
- **Profiles (Swift):** ViewingProfile/ReadabilityDensity/ProfileSummary +
  ProfileCatalog; BackendClient.listProfiles/applyProfile (HTTP + Mock, both
  stateful with phrase routing); OverlayState profile fields + apply/load
  intents; dashboard Viewing Profiles panel + profile/layout/readability +
  hotkey-status lines.
- **Deterministic window assignment (Swift):** `WindowRoleClassifier`
  (browser/code/terminal/notes/pdfReading/ai/other by app name + title),
  `WindowAssignment` + `ProfileLayoutPlan` (two-pass positional role→region),
  wired into `WindowLayoutExecutor`; `LayoutRegionMapper` adds
  debugging/compact_travel.
- **Docs:** new `docs/VIEWING_PROFILES.md`; ARCHITECTURE, MACOS_OVERLAY_PLAN
  (hotkey), MACOS_ACCESSIBILITY_CONTROL (role assignment), LOCAL_BACKEND_IPC
  (endpoints), SAFETY_MODEL (hotkey/profiles), macos_app/README updated.

**Commands run / tests**

- `pytest backend/tests` — **135 passed** (114 prior + 21 new profile tests).
- Linux smoke test against a live `lucidos serve`: `/profiles` lists 7,
  `/profiles/{id}` + 404, `POST /profile` applies and `/status` reflects it,
  profile phrases via `/command` update active_profile/layout/density, raw
  layouts still route to set_layout.
- Swift: **not compiled here** (no toolchain in the Linux container) —
  `swift build` + `DEVELOPER_DIR=…/Xcode.app/… swift test` and the real
  overlay behaviors **require local Mac/Xcode verification**. New Swift tests:
  ProfileTests (DTO decode, catalog, role classification, assignment,
  hotkey status) + DesktopControlState profile-driven cases.

**Global hotkey verification:** code-complete, **needs a Mac** to confirm it
fires while another app is focused and focuses the prompt without stealing
activation (agent can't drive the GUI).

**Profile commands tested (backend, Linux):** research/coding/reading/focus/
ai_workspace/debugging/compact_travel modes + "make this readable" +
"switch to X profile" all route to `apply_profile` and update state.

**Desktop Control OFF behavior:** profile/layout/readability state updates;
`applyDesktopControl` returns `.disabled` → "layout state updated; desktop
control off"; no windows move (unit-tested).

**Desktop Control ON behavior:** on a Mac with permission, a profile command
would drive `WindowLayoutExecutor` with the profile's layout preset and the
role-based assignment — **requires local Mac verification** (movement not
exercised here).

**Known issues / limitations**

- All Swift is unverified by a compiler here; the Carbon hotkey callback +
  concurrency and the profile picker UI need a Mac build pass.
- Readability density only shapes LucidOS regions (fewer/wider columns), not
  app font/zoom (future work).
- Role assignment approximates "frontmost" for focus/reading as the first
  discovered window (no frontmost signal used yet).
- Push from this environment still blocked (GitHub App write access); branch
  handed off as a git bundle.

**Next recommended task**

On a Mac with Accessibility granted: build/test, then verify (a) global
Option+Space opens the prompt from Chrome/VS Code/Terminal and returns focus
on Esc; (b) with Desktop Control ON, "coding mode"/"research mode"/
"reading mode"/"focus mode" move windows by role into the profile layout;
(c) the dashboard profile picker + hotkey/readability status. Tune region
fractions and the role→region map on a real 32:9 display. Then consider
per-app zoom (readability density → app font) and user-created profiles.

---

## 2026-07-05 — Local Mac Accessibility layout verification sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session.
**Branch:** `claude/macos-accessibility-local-verify-v1` (from
`claude/macos-accessibility-layout-v1`).
Scope: compile/test/verify + small fix-ups only. No new features; no LLM/Ollama;
no shell; no typing/clicking; no BetterDisplay/profile engine.

**Environment:** macOS 26.5 (arm64), Python 3.14, Xcode 26 toolchain for
`swift test`; single built-in 1440×900 display, no XREAL glasses.

**Commands run**

- `pip install -e ".[dev]"`; `pytest backend/tests`.
- `lucidos serve --host 127.0.0.1 --port 4517 --verbose` + `curl`
  (`/health`, `/status`, `POST /command "make a research layout"`).
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- A throwaway `AXBoundaryProbe` (run then deleted, not committed) exercising the
  **real** `AXIsProcessTrusted()`, `accessibilityBounds`, region geometry, and
  both safety gates on real macOS — deliberately avoiding any real window
  movement. Real-app launch in HTTP mode with server-log + window probes.

**Files changed**

- `Services/AccessibilityPermissionService.swift` — **compile fix**:
  `kAXTrustedCheckOptionPrompt` is imported as `Unmanaged<CFString>`, so
  `promptForPermission()` now uses `.takeUnretainedValue() as String` (was
  `as String`, which failed to build). Only fix needed to compile the branch.
- Docs: `MACOS_ACCESSIBILITY_CONTROL.md` (verification results + honest
  human-still-needed list), `macos_app/README.md` (status rows),
  `MACOS_OVERLAY_PLAN.md` (permissions note), this devlog. Reviewed
  `SAFETY_MODEL.md` and `ARCHITECTURE.md` — already accurate, left unchanged.

**Python test results:** `pytest backend/tests` — **110 passed** (backend
unchanged this branch). Curl walk-through correct (research → `active_layout:
research`).

**Swift build/test results:** clean build (**0 warnings**) after the compile
fix; **33/33 `swift test` pass** (BackendMode 5, DesktopControlSettings 2,
DesktopControlResult 1, DesktopControlState 5, LayoutRegionMapper 5,
OverlayState 10, WindowLayoutExecutor 5).

**Manual visual pass:** NOT performed by the agent — it cannot screen-capture
or drive the GUI. Programmatic substitutes below. A human still needs to eyeball
passive/command/dashboard rendering, the prompt box, and the confirm card.

**Desktop Control OFF behavior:** verified via the real executor and unit tests
— a layout command returns `.disabled`, window discovery is **never called**,
and the overlay reports "layout state updated; desktop control off". No windows
move. (`WindowLayoutExecutorTests.testDisabledMeansNoExecutionAttempt`, plus the
real-executor probe.)

**Desktop Control ON behavior:** with the master switch on but the process
untrusted, the real executor returns `.permissionMissing` and moves nothing (no
crash). Enabling the toggle calls `requestPermission()` exactly once
(`DesktopControlStateTests.testEnablingDesktopControlPromptsOnce`); the prompt
never fires at launch (verified: no prompt on real-app launch, Desktop Control
defaults off).

**Accessibility permission status:** `AXIsProcessTrusted()` = **false** for the
`swift run` binary (unsigned, not in the Accessibility list). The agent cannot
grant it (no System Settings GUI), so real permission-granted behavior is
unverified.

**Which layout commands moved windows:** **none exercised** — the process is
untrusted, and moving the user's real windows without a deliberate human test
would be disruptive, so the `AXUIElementSetAttributeValue` movement path was not
run. Coordinate math was verified in isolation: for the 1440×900 display,
`accessibilityBounds` = `(0, 74, 1440, 770)` (top-left AX global; reserves menu
bar + 44 pt overlay strip, leaves the Dock); `research` (288/691/460),
`two_column_16_9` (720/720), and `three_column` (480×3) regions tile the width
on-screen and below the overlay.

**Failure modes checked (no crash/freeze):** Desktop Control ON + permission
missing → `.permissionMissing`; backend offline → clean degrade (prior sprints +
this launch); no eligible windows → `.noWindows` (unit); single display →
`targetScreen()` falls back to main (only one display present). External-display
/ XREAL 32:9 path unverified (no second display).

**Known issues / still manual**

- Real window movement, the enable→grant→(maybe relaunch) permission UX, per-app
  `kAXPosition`/`kAXSize` quirks, and multi-display/XREAL geometry all need a
  human with Accessibility granted and eyes on the screen.
- `Option+Space` still local-monitor-only; `/status` provider fields stubbed.

**Next recommended task**

On a Mac **with a visible session and Accessibility granted to the app**: open
several windows, turn Desktop Control on in the dashboard, grant permission, and
run "make a research/coding/two column/three column layout" — confirm windows
move/resize into regions, the LucidOS overlay itself never moves, windows stay
on-screen and clear of the passive bar, and partial success is reported with
fewer windows than regions. Then tune `topSafeMargin`/region fractions on a real
32:9 XREAL display. Keep everything else (LLM, shell, notes, profile engine)
stubbed.

---

## 2026-07-05 — macOS Accessibility layout executor sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code remote (Linux) session, branch
`claude/macos-accessibility-layout-v1` (from `claude/executor-local-verify-v1`).

**What was implemented** (all macOS-app Swift; no backend schema change)

- **Desktop-control services** (`Services/`):
  - `DesktopControlSettings` — UserDefaults master switch, **defaults OFF**;
    the sole gate for moving real windows, plus warning text.
  - `AccessibilityPermissionService` (`AccessibilityChecking`) — passive
    `AXIsProcessTrusted` check; system prompt path used **only on enable**,
    never at launch.
  - `WindowDiscoveryService` (`WindowDiscovering`) — read-only AX enumeration
    of visible, non-minimized standard windows of regular apps, excluding
    LucidOS; returns app/title/frame + AX element.
  - `LayoutRegionMapper` — pure preset → `[CGRect]` geometry (research,
    coding, two_column_16_9, three_column, ai_workspace, pdf_notes, reading,
    focus) mirroring the backend presets; two-column fallback.
  - `WindowLayoutExecutor` (`DesktopController`) — gates on enabled +
    permission, targets the widest screen, converts Cocoa→Accessibility
    top-left coords with a 44 pt top safe margin, sets window frames only;
    partial success when fewer windows than regions. Never launches/closes/
    minimizes/types/clicks.
- **Integration:** `CommandOutcome.executedLayoutPreset` (HTTP client
  extracts the preset from an executed layout action; mock sets it);
  `OverlayState` gains desktop-control fields + `setDesktopControl(enabled:)`
  (persists + prompts only on enable) and, after a backend layout execution,
  calls the controller to move windows (only when enabled+granted; else a
  state-only "desktop control off" message). `AppDelegate` injects the real
  `WindowLayoutExecutor`; no prompt at launch.
- **Dashboard:** new Desktop Control panel — On/Off toggle, Accessibility
  Granted/Missing/Unknown, target display, last result, warning when on.
- **Docs:** new `docs/MACOS_ACCESSIBILITY_CONTROL.md`; ARCHITECTURE,
  MACOS_OVERLAY_PLAN (permissions table), SAFETY_MODEL, macos_app/README
  updated.

**Tests run**

- `pytest backend/tests` — **110 passed** (backend unchanged this sprint).
- Swift: **not compiled here** (no toolchain in the Linux container) — new
  `DesktopControlTests` (settings default/persist, region mapping,
  executor safety gate incl. disabled⇒zero discovery calls, permission-
  missing, no-windows, status, prompt-on-request) and
  `DesktopControlStateTests` (layout command invokes controller with preset,
  non-layout doesn't, disabled/no-controller ⇒ off message, enable prompts
  once). `swift build` + `swift test` and actual window movement **require
  local Mac/Xcode verification**.

**Not done here (needs the local Mac session)**

- The requested pre-code human visual smoke pass and the post-code manual
  smoke test (open apps, enable Desktop Control, grant Accessibility, run the
  four layout commands, watch windows move) can't run in the Linux cloud —
  no GUI/Swift toolchain. Left for the Mac verify run.

**Known issues / to verify on device**

- Cocoa→Accessibility coordinate flip + top safe margin need eyeballing on a
  single display and on multi-display / XREAL 32:9.
- Per-app AX quirks (apps that refuse position/size or clamp) → reported as
  partial, not verified.
- Bool AX attribute bridging (`kAXMinimizedAttribute`) and the prompt-option
  key are written for current SDKs but unverified by a compiler here.
- Push from this environment still blocked (GitHub App write access); branch
  handed off as a git bundle.

**Next recommended task**

On a Mac: `swift build` + `swift test`, fix any compiler issues, then the
manual smoke test — open a few apps, enable Desktop Control (grant
Accessibility when prompted, relaunch if macOS requires), run "make a
research layout" / "coding layout" / "two column layout" / "three column
layout", and confirm windows move sanely; verify OFF moves nothing and the
dark-mode confirm/cancel flow still works. Record which commands moved
windows and tune `topSafeMargin` / region fractions. Then consider a
multi-window assignment strategy (which window → which region) beyond
left-to-right.

---

## 2026-07-05 — Local Mac executor verification sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session, branch
`claude/executor-local-verify-v1` (from `claude/executor-v1`).
Verification/fix-up only — no new features, no Accessibility automation, no LLM.

**Environment:** macOS 26.5 (arm64), Python 3.14, Xcode 26 toolchain for
`swift test` (XCTest); CLT Swift 6.2 for `swift build`.

**Commands run**

- `pip install -e ".[dev]"`; `pytest backend/tests`.
- `lucidos serve --host 127.0.0.1 --port 4517 --verbose` + a full `curl`
  walk-through of the executor flow (research execute, dark-mode park,
  confirm, cancel, stale/replaced-id 404s).
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- A throwaway `LiveExecutorIntegrationTests` driving the **real** `OverlayState`
  + `HTTPBackendClient` against the live server (run, then deleted — not
  committed), plus a real-app `LUCIDOS_BACKEND_MODE=http` launch with
  server-log + `CGWindowListCopyWindowInfo` probes.

**Backend tests:** `pytest backend/tests` — **110 passed**.

**Swift build/test:** clean build (**0 warnings** after the fix below);
**15/15 tests pass** (10 `OverlayStateTests` + 5 `BackendModeTests`).

**Files changed**

- `Services/MockBackendClient.swift` — replaced `NSLock.lock()/unlock()` inside
  `async` methods with `NSLock.withLock { … }`. The executor branch's mock
  emitted **10 warnings** ("`lock` unavailable from asynchronous contexts …
  error in the Swift 6 language mode"); behavior is unchanged, build is back to
  0 warnings (matching the prior sprints' bar). *Only compile-hygiene, no logic
  change.*
- `backend/lucidos/ipc/http_server.py` — corrected a **stale module docstring**
  that still claimed "this server never executes anything / acknowledgment
  stubs"; it now describes the executor's state-only execution accurately. (No
  code change.)
- Docs: `LOCAL_BACKEND_IPC.md` (executor Mac-verification section),
  `macos_app/README.md` (executor-flow status row → verified), this devlog.

**Manual / integration results**

- **Backend executor (curl):** research → `executed:true`, `/status`
  `active_layout=research`; dark mode → parked `pending-…`, unchanged layout;
  `/confirm` executes-and-clears (change_system_setting recorded, `executed:false`,
  `ok:true`); re-confirm/stale/unknown ids → `404`; `/cancel` clears without
  executing; a newer pending replaces the older (old id `404`s).
- **Real overlay flow (state + HTTP client vs live server):** research executes
  and `activeLayout` updates; dark mode parks the confirm card with the real
  pending id + tool + side effects; `confirmPending`/`cancelPending` resolve via
  `/confirm`/`/cancel` and clear; a fresh state restores a server-side pending
  card on refresh (relaunch case). All assertions green.
- **Real app** in HTTP mode connected (`GET /status 200`) and stayed alive;
  offline path unchanged from the IPC sprint (still degrades cleanly).

**Known issues / still manual**

- No screen capture / GUI driving from the agent: clicking the on-screen
  Confirm/Cancel buttons and watching the passive bar / dashboard update was
  **not** eyeballed. Everything behind the buttons (state transitions + HTTP
  calls) is verified.
- Execution remains state-only and in-memory (resets on server restart); no
  real windows move; non-layout tools recorded-not-performed; shell refused.
- One pending action at a time (single-slot store), by design.
- `Option+Space` still local-monitor-only; `/status` provider fields still
  stub constants.

**Next recommended task**

The **Accessibility executor sprint**: implement real `set_layout` window
placement in the macOS app behind the existing confirm flow, gated by an
explicit "enable desktop control" setting that defaults **off**, requesting the
Accessibility (AXUIElement) permission only when first enabled. Keep everything
else stubbed. On a Mac with a visible session, first do the human eyeball pass:
`lucidos serve` + `LUCIDOS_BACKEND_MODE=http swift run LucidOSApp`, type "make a
research layout" and "dark mode", and click Confirm/Cancel.

---

## 2026-07-05 — Executor sprint v1 (Claude Code, Fable 5)

**Model/tool:** Claude Code remote (Linux) session, branch
`claude/executor-v1` (from `claude/local-ipc-verify-v1`).

**What was implemented**

- **`agent_core/executor.py`:** `PendingAction`, thread-safe single-slot
  `PendingActionStore` (a new pending action replaces the old; stale ids
  fail safe), `ExecutionResult`, `RuntimeState` (active_layout /
  last_command / last_action_result), and `Executor` that re-checks the
  safety guard at execution time. V1 side effects are **backend in-memory
  state only**: `set_layout`/`apply_custom_layout` update `active_layout`
  (validating the preset exists); every other V1-safe tool is
  recorded-not-performed; `run_shell_command` execution is refused even
  with confirmation.
- **IPC behavior:** `/command` executes safe actions immediately
  (state-only) and returns `executed` + `result`; confirmation-required
  actions are parked and returned as `pending_action` — never executed from
  `/command`. `/confirm` resolves by id, executes through the executor, and
  clears; `/cancel` clears without executing; unknown/stale ids → 404 JSON
  errors. `/status` now reports live `active_layout`, `last_command`,
  `last_action_result`, and `pending_action`.
- **Router:** new confirmation-required phrase `dark mode`/`light mode` →
  `change_system_setting` proposal (executor stubs it — no real setting
  changes); `_plan_action` generalization.
- **Swift:** `BackendClient.sendCommand` now returns `CommandOutcome`
  (message / suggestions / server-side `pendingAction` / `executedResult`).
  Pending actions auto-show the confirm card carrying the **real pending
  id** (+ shown on the card); Confirm→`/confirm`, Cancel→`/cancel`, both
  refresh status afterwards; executed layout commands refresh
  `active_layout`; `refreshStatus` restores a server-side pending card
  after relaunch without clobbering one on screen. Command mode shows the
  backend message + last result line. `MockBackendClient` mirrors the
  contract statefully (mock layout state + parked pending action).

**Tests run**

- `pytest backend/tests` — **110 passed** (96 prior, +14 executor
  unit/endpoint tests; the two obsolete confirm/cancel stub tests were
  updated to the new unknown-id-is-an-error semantics).
- Linux smoke test against a live `lucidos serve`: research layout →
  `active_layout: research` in /status; dark mode → pending parked, visible
  in /status, confirm executes-and-clears (stale confirm 404s), cancel
  clears without executing.
- Swift: **not compiled here** (no toolchain) — `swift build` / `swift
  test` and the overlay round trip **require local Mac/Xcode verification**.
  OverlayStateTests rewritten for the new flow (9 tests) +
  BackendModeTests gained pending/result DTO decode tests (7 tests).

**Known issues / limitations**

- Execution is state-only and in-memory (resets on server restart); no real
  windows move until the Accessibility executor lands.
- At most one pending action at a time (deliberate V1 simplification).
- `/status` provider fields still stub constants.
- Push from this environment still blocked (GitHub App write access);
  branch handed off as a git bundle.

**Next recommended task**

On a local Mac: build/test the Swift package, then verify the executor flow
end-to-end in the real overlay (research layout updates the passive bar's
layout; dark mode shows the confirm card with pending id; confirm/cancel
resolve against the server; offline still degrades). Then the
**Accessibility executor sprint**: real `set_layout` window placement in the
macOS app behind the same confirm flow, gated by an explicit
"enable desktop control" setting that defaults to off.

---

## 2026-07-05 — Local Mac IPC verification sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session, branch
`claude/local-ipc-verify-v1` (from `claude/local-ipc-backend-v1`).
Goal: verify + fix the Swift overlay ↔ Python backend HTTP IPC on real macOS.
No new product features; no Accessibility automation; no LLM/Ollama calls.

**Environment:** macOS 26.5 (arm64), Python 3.14, CLT Swift 6.2.3 + Xcode
26 (Swift 6.3.3). `swift test` uses the Xcode toolchain for XCTest.

**Commands run**

- `python3 -m venv .venv && source .venv/bin/activate && pip install -e ".[dev]"`
  (note: `pytest` lives in the `[dev]` extra — plain `pip install -e .` omits it).
- `pytest backend/tests`; `lucidos serve --host 127.0.0.1 --port 4517 --verbose`;
  `curl` of `/health /status /layouts /tools` and `POST /command`.
- `swift build`; `DEVELOPER_DIR=…/Xcode.app/… swift test`.
- Standalone Swift probes (URL construction; live DTO decode against the
  running server) and two real-app launches (HTTP-online, HTTP-offline) with
  `CGWindowListCopyWindowInfo` + server-log inspection.

**Backend tests:** `pytest backend/tests` — **96 passed**. Every endpoint
returned the documented payload; `POST /command {"text":"make a research
layout"}` → validated `set_layout {preset: research}` action.

**Swift build/test:** clean build (0 warnings); **11/11 tests pass**
(8 `OverlayStateTests` + 3 `BackendModeTests`, incl. offline resilience).

**Manual / integration results**

- **URL:** `appendingPathComponent("/command")` → `…:4517/command` (no double
  slash). Not a bug on this macOS.
- **DTO decode:** all five response DTOs decode correctly against the live
  server (standalone probe mirroring `HTTPBackendClient`).
- **Real overlay ↔ backend:** `LUCIDOS_BACKEND_MODE=http` + the built app
  produced a live `GET /status 200` in the server's verbose log — the overlay
  selects HTTP mode and connects. Panel on-screen at `.statusBar` level,
  non-activating (unchanged from prior sprint).
- **Offline:** with the server down, the HTTP-mode overlay still launches and
  stays alive (empty log, no crash/freeze); dashboard reads "offline".

**Files changed**

- `Services/OverlaySettings.swift` — `backendModeName`/`backendPort` now honor
  `LUCIDOS_BACKEND_MODE` / `LUCIDOS_BACKEND_PORT` env vars (first-wins over
  UserDefaults, default "mock"/4517). This is the reliable switch for a bare
  `swift run`; the previously-documented `defaults write lucidos.backendMode
  http` was **malformed and never worked** (confirmed).
- `Views/ExpandedDashboardView.swift` — `.task { refreshStatus }` on open so
  the connected/offline line reflects reality when the dashboard is shown.
- Docs: `LOCAL_BACKEND_IPC.md` (correct switch instructions + Mac verification
  section), `MACOS_OVERLAY_PLAN.md`, `macos_app/README.md`.

**Known issues / still manual**

- The GUI can't be screen-captured or driven by the agent, so the *on-screen
  rendering* of the three modes, the visible prompt→suggestion round trip, and
  the live connected→offline flip when opening the dashboard were **not**
  eyeballed. The HTTP round trip and decode underneath them are verified.
- `Option+Space` remains local-monitor-only (fires while the overlay is key);
  true global hotkey still deferred.
- `/confirm` `/cancel` are still server-side acknowledgment stubs; `/status`
  values are constants. No executor yet, by design.

**Next recommended task**

On a Mac with a visible session: `lucidos serve` +
`LUCIDOS_BACKEND_MODE=http swift run LucidOSApp`, then visually walk passive →
command → type "make a research layout" (watch the suggestion render) →
Dashboard (watch connected → stop server → reopen dashboard → offline). Then
start the **executor sprint**: real pending-action bookkeeping behind
`/confirm`, and the first Accessibility-based `set_layout` execution gated by
the overlay's confirm flow.

---

## 2026-07-05 — Local IPC backend sprint (Claude Code, Fable 5)

**Model/tool:** Claude Code remote (Linux) session, branch
`claude/local-ipc-backend-v1` (from `claude/macos-overlay-local-verify-v1`).

**What was implemented**

- **Python IPC server** (`backend/lucidos/ipc/http_server.py`, stdlib
  `http.server` only): `GET /health /status /layouts /tools`,
  `POST /command /confirm /cancel`; JSON 400s for invalid/oversized bodies
  and missing fields, JSON 404s for unknown routes; binds **127.0.0.1:4517
  by default** with a loud UNSAFE warning for any other host.
- **Stub command router** (`agent_core/command_router.py`, no LLM):
  recognizes research/coding/two-column/three-column layout phrases,
  list layouts, list tools, help, and an unknown-command fallback. Every
  returned action names a registered tool, passes the safety guard, and
  carries the declared `requires_confirmation` + `side_effects`.
- **CLI:** `lucidos serve --host --port --verbose` printing bind address and
  routes; `layouts`/`tools` unchanged.
- **Swift:** `HTTPBackendClient` (URLSession async/await, snake_case DTOs
  matching the wire format), `BackendError` offline/badResponse/decoding,
  `BackendMode` (.mock default / .http via `lucidos.backendMode` in
  UserDefaults, host pinned to 127.0.0.1) + `makeBackendClient` factory;
  `OverlayState` gains `backendLabel`/`backendConnected` with clean offline
  degradation; dashboard Model panel shows Backend: Mock/HTTP +
  connected/offline. `MockBackendClient` unchanged and still default.
- **Docs:** new `docs/LOCAL_BACKEND_IPC.md` (routes, examples, run-together
  instructions, localhost-only policy, limitations); ARCHITECTURE,
  MACOS_OVERLAY_PLAN, SAFETY_MODEL, macos_app/README updated.

**Tests run**

- `pytest backend/tests` — **96 passed** (76 prior + 20 new IPC endpoint
  tests on a live ephemeral-port server).
- Linux smoke test: `lucidos serve` + curl of every endpoint — all correct
  (research-layout command returns a validated `set_layout` action).
- Swift: **not compiled here** (no toolchain in the Linux container) —
  `swift build` + `DEVELOPER_DIR=…/Xcode.app/… swift test` and the
  overlay↔server pairing **require local Mac/Xcode verification**.
  New tests: `BackendModeTests` (labels, factory, offline resilience).

**Known issues / limitations**

- `/confirm`//`/cancel` are acknowledgment stubs — no server-side pending-
  action bookkeeping until the executor sprint; `/status` values are
  constants.
- No socket auth (localhost-only bind is the mitigation; revisit before any
  LAN mode).
- UserDefaults domain for `lucidos.backendMode` under bare `swift run`
  needs Mac verification (documented in LOCAL_BACKEND_IPC.md).
- Push from this environment still blocked (GitHub App write access);
  branch handed off as a git bundle.

**Next recommended task**

On a local Mac: build/test the package, run `lucidos serve` + the overlay in
HTTP mode, and verify the full round trip (prompt → /command → suggestion →
confirm card for a confirmation-required phrase). Then start the executor
sprint: real pending-action bookkeeping behind /confirm, and the first
Accessibility-based `set_layout` execution behind the confirm flow.

---

## 2026-07-05 — macOS overlay local compile-and-verify sprint (Claude Code, Opus 4.8)

**Model/tool:** Claude Code, **local Mac** session, branch
`claude/macos-overlay-local-verify-v1` (from `claude/macos-overlay-scaffold-v1`).
First run on real macOS — the Swift scaffold had never been compiled before.

**Environment:** macOS 26.5 (arm64). Active toolchain is **Command Line Tools**
(Swift 6.2.3); full **Xcode 26** (Swift 6.3.3) is also installed. `swift build`
and `swift run` work under CLT, but **XCTest ships only with Xcode**, so tests
are run with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`.

**What was done** (scope: make the existing scaffold compile/test/run — *no*
HTTPBackendClient, *no* real Accessibility automation, per the sprint brief):

- Fixed Swift 6 strict-concurrency compile errors (predicted in the prior
  devlog entry). Two-line-class-level changes only, no logic touched:
  - `AppDelegate` → `@MainActor` (it constructs the `@MainActor OverlayState`
    and drives the controller/hotkey services; delegate callbacks already run
    on the main thread).
  - `OverlayWindowController` → `@MainActor` (it mutates `OverlayState` and does
    all AppKit/`NSHostingView` work).
  - `OverlayWindowController`'s `didChangeScreenParameters` observer (registered
    with `queue: .main`) now calls `repositionToWorkspaceScreen()` inside
    `MainActor.assumeIsolated { … }`, clearing the last concurrency warning.
- Result: **clean build (0 warnings, 0 errors) on both the CLT and Xcode
  toolchains.**

**Tests run**

- Swift: `swift test` (Xcode toolchain) — **8/8 `OverlayStateTests` passed**
  (mode cycling, open/dismiss command mode, prompt→suggestions, empty-prompt
  ignored, confirmation parking, cancel/confirm pending, Esc clears pending).
  These cover the overlay's pure-logic layer end-to-end against the mock backend.
- Python backend untouched this sprint (still 76 passing from prior runs).

**Launch / behavior verification** (real macOS, single built-in display
2560×1600 Retina; no XREAL glasses attached). Verified programmatically because
the Claude Code process cannot capture the screen (see known issues):

- App launches from `swift run` / the built binary and **stays alive** with a
  clean event loop; no crash, empty runtime log. (The initial "instant exit"
  was a bad shell redirect on my side, not the app.)
- `CGWindowListCopyWindowInfo` probe: the overlay panel is on-screen, owner
  `LucidOSApp`, **window layer 25 = `.statusBar` → always-on-top confirmed**,
  **bounds = full display frame (1440×900 pt HiDPI) → widest-screen targeting
  confirmed**.
- **Non-activation confirmed:** with the overlay up and always-on-top, the
  frontmost app stayed Google Chrome — the `.nonactivatingPanel` + `.accessory`
  panel renders without stealing focus/activation.

**Known issues / still needs manual (or XREAL) testing**

- **Cannot screenshot from this environment** (`screencapture` → "could not
  create image from display"; the agent process lacks Screen Recording
  permission / an attachable GUI session). So the *visual* rendering of each
  mode was not eyeballed — only the passive panel's existence/geometry/level
  were probed. A human should visually confirm: passive bar, command mode,
  expanded dashboard, and Esc-to-dismiss on screen. (The state transitions
  behind them are covered by the passing unit tests.)
- **Option+Space is local-monitor only** (honest status): `HotkeyService` uses
  `NSEvent.addLocalMonitorForEvents`, which fires only while the overlay panel
  is key. A true system-wide hotkey needs a global monitor + Input Monitoring
  permission (or Carbon `RegisterEventHotKey`) — still deferred, as designed.
- **Transparency** is per-pixel via `isOpaque = false` + clear `backgroundColor`
  (window alpha is 1.0 by design); this can only be *seen* with a screenshot,
  so it's marked manual.
- Multi-display / XREAL 32:9 targeting unverified — only one built-in display
  was present. Widest-screen heuristic worked for the single-display case.
- Running a SwiftPM `App`-lifecycle executable directly (no `.app` bundle,
  `Settings`-only scene) works here, but a distributable `.app` with
  `LSUIElement` is still the eventual packaging step.

**Next recommended task**

Still on a Mac, ideally with a visible session: `swift run LucidOSApp`, then
eyeball passive → Option+Space (while overlay is key) → command mode → dashboard
→ Esc, and confirm transparency/placement. Attach an XREAL One-series display in
21:9/32:9 and re-check the widest-screen targeting and readability. Then begin
the executor/IPC sprint: implement `HTTPBackendClient` + a matching localhost
HTTP server in the Python backend and swap out `MockBackendClient`.

---

## 2026-07-04 — macOS overlay scaffold sprint (Claude Code, Fable 5)

**Model/tool:** Claude Code remote session, branch
`claude/macos-overlay-scaffold-v1` (from `claude/foundation-sprint-v1-kqhtdb`).

**What was implemented**

- Swift Package scaffold in `macos_app/LucidOS/` (SwiftUI + AppKit,
  macOS 14+, never compiled — Linux environment):
  - `OverlayPanel` — borderless, non-activating, transparent NSPanel at
    status-bar level, all Spaces; `OverlayWindowController` hosts the
    SwiftUI root, targets the widest attached screen (XREAL heuristic),
    re-targets on display changes.
  - Three overlay modes via `OverlayState` (single observable state):
    passive bar, command mode (PromptBox + SuggestedActions +
    ConfirmActionView), expanded dashboard (model/usage/workspace panels +
    dummy gaze/EMG/silent-input panels labeled STUB).
  - `BackendClient` protocol (sendCommand, listLayouts, listTools,
    getStatus, confirmAction, cancelAction) with `MockBackendClient`
    sample data mirroring the real backend presets/tools; injected via a
    SwiftUI environment key. No LLM/Ollama/desktop-control calls.
  - `HotkeyService` placeholder (Option+Space → command mode, Esc →
    passive; local NSEvent monitor only, global hotkey deferred).
  - `LucidTheme` glassy/dark design tokens sized for ultrawide readability.
  - `OverlayStateTests` — mode cycling, prompt flow, confirmation
    parking/confirm/cancel (source only; `swift test` on a Mac).
- Docs: new `docs/MACOS_OVERLAY_PLAN.md` (modes, window behavior, future
  permission matrix, 32:9 placement strategy, localhost-HTTP IPC plan);
  `macos_app/README.md` rewritten; `docs/ARCHITECTURE.md` overlay section
  updated.

**Tests run:** `pytest backend/tests` — **76 passed** (Python backend
unchanged). Swift tests written but **cannot run here**: SwiftUI/AppKit
compilation requires local Mac/Xcode verification.

**Known issues / limitations**

- The entire Swift scaffold is unverified source — first `swift build` on a
  Mac will likely need small fix-ups (API availability, concurrency
  annotations).
- Push from this environment is blocked (GitHub App installation lacks
  write access); branches are handed off as git bundles for manual push.
- Open on-device questions listed at the end of MACOS_OVERLAY_PLAN.md.

**Next recommended task**

On a local Mac: `cd macos_app/LucidOS && swift build && swift test`, fix
whatever the compiler surfaces, run the overlay, and verify panel behavior
(non-activating key focus, statusBar level, Spaces). Then implement
`HTTPBackendClient` + a matching localhost HTTP server in the Python backend
and swap it for the mock. Suggested prompt in the sprint summary.

---

## 2026-07-04 — Foundation sprint (Claude Code, Fable 5)

**Model/tool:** Claude Code remote session, branch
`claude/foundation-sprint-v1-kqhtdb`.

**What was implemented**

- Full documentation set: README, PRODUCT_VISION, V1_SCOPE, ARCHITECTURE,
  XREAL_WORKSPACE_NOTES (with official-source research), MODEL_PROVIDER_PLAN,
  SAFETY_MODEL, ROADMAP, this DEVLOG.
- AGENTS.md extended with model-stage policy, required reading, and handoff
  rules.
- Linux-safe backend skeleton (`backend/lucidos/`):
  - `agent_core.tool_registry` — `ToolSpec` contract (name, description,
    input schema, confirmation flag, V1-safe flag, side effects, category)
    + `ToolRegistry` + default V1 tool set.
  - `agent_core.safety_guard` — category-based always-confirm and
    blocked-in-V1 policy; `SafetyDecision` evaluation of `ProposedAction`s.
  - `layout_engine.presets` — normalized-rect layout model, the seven
    required presets, pixel resolution for any display size.
  - `input_fusion.events` — the nine normalized input event types with
    keyboard real + gaze/EMG/silent-speech stub sources.
  - `model_providers` — `ModelProvider` ABC, `OllamaProvider`
    (localhost/LAN URL handling), OpenAI/Anthropic placeholders.
  - `desktop_control.macos_stub` — documented no-op stubs; no real
    automation.
  - `notes.markdown_notes` — Markdown note formatting for Obsidian/local
    vaults (pure logic).
  - `cli` — `lucidos layouts` / `lucidos tools`.
- `macos_app/README.md` scaffold notes; `scripts/dev_check.sh`.
- Packaging (`pyproject.toml` with `lucidos` entry point), `.gitignore`,
  pytest suite in `backend/tests/`.

**Tests run:** `pytest backend/tests` — **76 passed** on Linux
(Python 3.11). No linter configured yet (deliberate — keep the foundation
light).

**Known issues / limitations**

- macOS app is a README scaffold only; **build/run requires local Mac/Xcode
  verification**.
- Providers: Ollama does URL/config handling only — no live-call integration
  test; OpenAI/Anthropic are placeholders by design.
- Desktop control is fully stubbed; no IPC layer yet.
- XREAL notes §6 lists hardware questions no cloud environment can answer.

**Next recommended task**

Stage 1, step 1–2 (on a Mac): scaffold the SwiftUI overlay app in
`macos_app/`, pick the IPC mechanism (localhost HTTP vs stdio JSON), and wire
`lucidos` backend responses into the prompt box round-trip. Suggested prompt:

> Read AGENTS.md and docs/ (especially ARCHITECTURE.md and V1_SCOPE.md).
> On a local Mac, scaffold the SwiftUI always-on-top overlay in `macos_app/`
> with the three overlay modes, connect it to the Python backend over local
> IPC, and implement the `set_layout` tool end-to-end using the macOS
> Accessibility API, with the confirmation card UI for
> confirmation-required tools. Update docs/DEVLOG.md when done.
