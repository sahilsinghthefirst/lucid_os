# LucidOS — Devlog

Running log of development sprints. Every substantial agent/human run appends
an entry here (newest first). Required by AGENTS.md.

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
