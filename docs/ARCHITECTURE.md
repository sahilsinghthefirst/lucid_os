# LucidOS — Architecture

## System overview

LucidOS V1 has two halves:

1. **`macos_app/`** — a SwiftUI/AppKit overlay that owns everything the user
   sees and every real interaction with macOS (window moves, app focus,
   clipboard). Mac-only, built with Xcode.
2. **`backend/`** — a pure-Python package that owns everything that must be
   *correct and testable*: command routing, the tool registry, the safety
   guard, layout math, provider abstraction, notes formatting, and input event
   normalization. Linux-safe: it runs and tests anywhere, with no macOS
   dependency.

The split is deliberate: all decision logic lives where CI can test it; the
macOS layer is a thin executor + renderer.

```text
        user intent (typed prompt, later gaze/EMG/silent speech)
                            │
                            ▼
                 ┌─────────────────────┐
                 │   input_fusion      │  normalize to InputEvents
                 └─────────┬───────────┘
                           ▼
                 ┌─────────────────────┐
                 │ agent_core          │
                 │  command_router     │  prompt → structured action plan
                 │  tool_registry      │  declared tools only
                 │  safety_guard       │  block / require-confirmation
                 └─────────┬───────────┘
                           │  (validated ProposedAction)
              confirmation │ via overlay if required
                           ▼
                 ┌─────────────────────┐
                 │ desktop_control     │  macOS executor (stubbed in V1
                 │ (macos_app bridge)  │  backend; real impl in Swift)
                 └─────────┬───────────┘
                           ▼
                 overlay feedback + status dashboard
```

The core loop, always:

```text
user intent → command router → structured action plan → safety validation
→ user confirmation if needed → tool execution → overlay feedback
```

## Backend modules (`backend/lucidos/`)

### `agent_core/`
- **`tool_registry`** — `ToolSpec` (name, description, input schema,
  `requires_confirmation`, `v1_safe`, expected side effects) and a
  `ToolRegistry` that is the *only* source of executable actions. The LLM can
  never name an action that isn't registered.
- **`safety_guard`** — evaluates every `ProposedAction` against the block list
  and confirmation list in [SAFETY_MODEL.md](SAFETY_MODEL.md). Returns a
  `SafetyDecision`: blocked / needs-confirmation / allowed.
- **`command_router`** — deterministic keyword stub router (default and
  fallback), emitting guard-validated `PlannedAction`s.
- **`llm_router` + `router_prompts` + `router_factory`** — the opt-in LLM
  router (Router V0): same `route()` contract, prompts kept in their own
  module, strict-JSON output with one repair retry, unknown/blocked tools
  rejected, confirmation derived from registry+guard (never the model),
  env-driven selection with fail-safe stub fallback
  ([LLM_ROUTER_V0.md](LLM_ROUTER_V0.md)).
- **`executor`** — `PendingAction` + single-slot `PendingActionStore`
  (stale ids fail safe), `RuntimeState` (active_layout / active_profile /
  readability_density / last_command / last_action_result), and an
  `Executor` that re-checks the safety guard at execution time. V1 side
  effects are in-memory state only: layout tools update `active_layout`,
  `apply_profile` also sets active_profile/readability_density, everything
  else is recorded-not-performed, shell execution refused.
- **`profiles`** (`lucidos.profiles`) — `ViewingProfile` +
  `ReadabilitySettings` + `ProfileRegistry` with the seven built-ins; the
  product layer that maps a profile to a layout preset + readability density
  (docs/VIEWING_PROFILES.md).
- **`notes`** (`lucidos.notes`) — `NotesConfig` (env-driven root/default),
  `NotesService` (safe `.md`-only, traversal-blocked, append-only writes +
  no-write preview), a rich Markdown formatter, and a deterministic fallback
  summarizer. The executor handles the notes-write tools; content is the
  trusted clipboard selection, injected server-side, never the model
  (docs/NOTES_CAPTURE_V0.md).

### `layout_engine/`
- `Rect` in normalized coordinates (0.0–1.0) so presets are
  resolution-independent.
- `LayoutPreset` = named slots, each a normalized rect, tagged with the aspect
  ratio it was designed for (32:9 first-class, degrades to any display).
- `resolve(preset, width, height)` converts to pixel rects for the executor.
- Custom layout-by-prompt: the model emits a preset-shaped JSON structure that
  is validated exactly like a built-in preset before use.

### `model_providers/`
- `ModelProvider` ABC: `name`, `is_available()`, `complete(prompt, system)`
  returning a `ProviderResponse` (text, model, provider, usage).
- `OllamaProvider` — localhost/LAN base URL handling; the real V1 path.
- `OpenAIProvider`, `AnthropicProvider` — placeholders; config plumbing only.
- Model names are config, never hardcoded. See
  [MODEL_PROVIDER_PLAN.md](MODEL_PROVIDER_PLAN.md).

### `desktop_control/`
- Backend-side **stubs only** in V1. Real execution belongs to the macOS app
  via Accessibility APIs. Each stub documents the intended macOS
  implementation and its safety class. Nothing in this package may perform a
  real side effect while stubbed.

### `notes/`
- Markdown note formatting for Obsidian/local folders: timestamp, source app,
  URL/title, summary, optional excerpt. Pure string/path logic → fully
  testable on Linux.

### `input_fusion/`
- `InputEventType` enum (OPEN_COMMAND, CONFIRM, CANCEL, SELECT, BACK,
  SCROLL_UP, SCROLL_DOWN, NEXT_WINDOW, PREVIOUS_WINDOW) and `InputSource` enum
  (KEYBOARD real; GAZE / EMG / SILENT_SPEECH stubs).
- Every future input device is just a new producer of the same events — the
  rest of the system never changes.

### `cli`
- `lucidos` console command: prints layout presets and the safe-tool registry.
  Exists so humans and CI can inspect the contract without a Mac.

## macOS app (`macos_app/LucidOS/`)

Swift Package scaffold (SwiftUI + AppKit), unverified source — **build/run
requires a local Mac with Xcode**, not possible in Linux CI. Full design in
[MACOS_OVERLAY_PLAN.md](MACOS_OVERLAY_PLAN.md).

- **Overlay window** — borderless, non-activating, transparent `NSPanel` at
  status-bar level, joined to all Spaces; targets the widest attached screen
  (XREAL ultrawide heuristic) and re-targets on display changes.
- **Three modes** (`OverlayState.mode`): passive status bar / command
  (prompt box + suggested actions + confirm/cancel card) / expanded
  dashboard (status, usage, dummy gaze/EMG/silent panels).
- **State** — single observable `OverlayState`; mutations only through
  intent methods; confirmation-required actions park in
  `pendingConfirmation` and execute only from an explicit Confirm.
- **Backend seam** — `BackendClient` protocol
  (`sendCommand/listLayouts/listTools/getStatus/confirmAction/cancelAction`),
  implemented by `MockBackendClient` (default) and `HTTPBackendClient`.
- **Desktop control** — real window movement for layout commands via the
  Accessibility API, behind a `DesktopController` protocol
  (`WindowLayoutExecutor` + `WindowDiscoveryService` +
  `LayoutRegionMapper` + `AccessibilityPermissionService`). Gated by a
  master switch that **defaults off** (`DesktopControlSettings`) and by
  Accessibility permission; only moves/resizes windows. Window→region
  assignment is deterministic by role (`WindowRoleClassifier` +
  `WindowAssignment` + `ProfileLayoutPlan`), no LLM. See
  [MACOS_ACCESSIBILITY_CONTROL.md](MACOS_ACCESSIBILITY_CONTROL.md).
- **Global hotkey** — Option+Space via Carbon `RegisterEventHotKey`
  (`GlobalHotkey` + `HotkeyService`), reported as `HotkeyStatus`; opens
  command mode from any app without stealing activation. No event tap / Input
  Monitoring.
- **Profiles** — `ProfileCatalog` mirrors the backend profiles; the dashboard
  picks them and `OverlayState` applies them (driving desktop control when
  on). See [VIEWING_PROFILES.md](VIEWING_PROFILES.md).
- *(later sprints)* app launching; notes capture; app-level font/zoom.

## Process boundary (V1 decision)

Backend runs as a local Python process (`lucidos serve`); the macOS app talks
to it over localhost HTTP (`127.0.0.1:4517`, JSON — wire contract in
[LOCAL_BACKEND_IPC.md](LOCAL_BACKEND_IPC.md), implemented in
`backend/lucidos/ipc/`). Only the macOS app has entitlements to touch the
desktop; the backend can only *return* validated action plans — its
`/confirm` endpoint is an acknowledgment stub until the executor sprint. This
makes the safety boundary a process boundary, not just a code convention.

## Testing strategy

- Everything in `backend/` is testable on Linux with `pytest`
  (`backend/tests/`).
- Safety guard tests must cover **every** blocked category.
- Layout tests verify normalized geometry and pixel resolution at 32:9
  (e.g. 3840×1080) and 16:9.
- macOS-dependent behavior is exercised only in the future Mac stage.

## Style rules

- No file mixes UI, provider, and desktop-control concerns.
- Prompts (system/router/safety) live in separate files, not inline strings
  scattered through logic.
- Simple, explicit code over clever abstractions.
