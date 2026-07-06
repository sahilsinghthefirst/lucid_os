# LucidOS macOS App

The SwiftUI/AppKit overlay — the only process in LucidOS allowed to touch the
desktop, and the entire visible surface of the product.

**Nothing here can be built or verified in a Linux environment; all build/run
work requires a local Mac with Xcode.** This scaffold has never been compiled
— expect a small pass of fix-ups on the first local build.

## Purpose

LucidOS V1 is not a native XREAL app. The XREAL One Pro / 1S glasses act as an
external (up to 32:9 ultrawide) monitor; this app renders a transparent,
always-on-top overlay across that same desktop. Natural-language commands go
to the Python backend; validated actions come back; anything flagged
`requires_confirmation` renders an explicit confirm/cancel card before
execution (docs/SAFETY_MODEL.md).

## Architecture

```text
LucidOS/                        Swift Package (open in Xcode or `swift build`)
  Package.swift
  Sources/LucidOSApp/
    LucidOSApp.swift            @main entry; Settings placeholder scene
    AppDelegate.swift           lifecycle; owns controller, state, hotkeys
    OverlayPanel.swift          borderless non-activating NSPanel, statusBar
                                level, joins all Spaces
    OverlayWindowController.swift  hosts SwiftUI root; widest-screen (XREAL)
                                placement heuristic; screen-change tracking
    Models/                     pure state: OverlayMode (passive/command/
                                dashboard), OverlayState (single observable
                                source of truth), InputDeviceState,
                                ModelStatus, UsageStatus, SuggestedAction
    Views/                      RootOverlayView + one view per mode +
                                PromptBox, SuggestedActions, ConfirmAction,
                                InputStatusPanel (dummy gaze/EMG/silent),
                                UsageStatus
    Services/                   BackendClient (Mock + HTTP) + BackendMode,
                                desktop control (DesktopControlSettings,
                                AccessibilityPermissionService,
                                WindowDiscoveryService, LayoutRegionMapper,
                                WindowRoleClassifier, WindowAssignment,
                                WindowLayoutExecutor), GlobalHotkey +
                                HotkeyService, OverlaySettings (UserDefaults)
    Design/LucidTheme.swift     glassy/dark tokens, ultrawide-readable type
  Tests/LucidOSAppTests/        OverlayStateTests (swift test, Mac only)
```

Design details, mode behavior, and the backend IPC plan live in
[docs/MACOS_OVERLAY_PLAN.md](../docs/MACOS_OVERLAY_PLAN.md).

## How the overlay works on XREAL

The glasses present as an external monitor over USB-C DP Alt Mode; the user
enables 21:9/32:9 ultrawide from the glasses' own OSD menu, and macOS extends
the desktop onto it. The overlay:

1. Targets the **widest attached screen** (a 32:9 mode beats any laptop
   panel) and covers its full frame with a transparent, click-through-mostly
   panel.
2. Draws only compact chrome: passive bar top-center, command panel in the
   center third (~one 16:9 monitor's width — no head-turning), dashboard
   centered.
3. Re-targets automatically when displays change (glasses plugged/unplugged,
   ultrawide toggled).

Everything also works on a plain Mac display — glasses enhance, never gate.

## Local Mac build instructions (placeholder)

First Mac-stage run should verify each step and update this section:

```bash
cd macos_app/LucidOS
swift build            # or: open Package.swift  (Xcode 15+, macOS 14 SDK)
swift test             # OverlayStateTests
swift run LucidOSApp   # overlay appears on the widest screen
```

- Option+Space → command mode (now a **global** Carbon hotkey — works from
  any app; local monitor kept for Esc + fallback); Esc → passive.
- **Viewing profiles:** type "research mode" / "coding mode" / "reading
  mode" / "focus mode" / "ai workspace" / "debugging mode" / "compact
  travel" / "make this readable", or use the dashboard picker. See
  [docs/VIEWING_PROFILES.md](../docs/VIEWING_PROFILES.md).
- **Router modes (backend-side):** the Python backend routes commands with
  the deterministic stub by default; set `LUCIDOS_ROUTER_MODE=llm` (+
  `LUCIDOS_OLLAMA_MODEL=<model>`) on `lucidos serve` to enable the LLM
  router. The dashboard's Model panel shows which is active
  ([docs/LLM_ROUTER_V0.md](../docs/LLM_ROUTER_V0.md)). The Swift app never
  calls LLMs directly.
- **Notes capture:** copy some text, then type "add this to notes" / "save
  this excerpt" / "summarize this into notes". The overlay reads the
  clipboard, shows a confirm card with a note preview, and writes on Confirm.
  Point it at your vault with `LUCIDOS_NOTES_ROOT` (+ `LUCIDOS_DEFAULT_NOTE`)
  on `lucidos serve`; otherwise notes go to a labelled temp dev folder. See
  [docs/NOTES_CAPTURE_V0.md](../docs/NOTES_CAPTURE_V0.md).
- **Backend modes:** Mock (default) or HTTP to the local Python server.
  Start the backend from the repo root (after `pip install -e ".[dev]"`):
  `lucidos serve --host 127.0.0.1 --port 4517`. Then launch the overlay in
  HTTP mode with the environment variable:
  `LUCIDOS_BACKEND_MODE=http swift run LucidOSApp` (optionally
  `LUCIDOS_BACKEND_PORT=4517`; host is always `127.0.0.1`). The prompt box then
  talks to the server — full details and the alternate argument-domain switch
  in [docs/LOCAL_BACKEND_IPC.md](../docs/LOCAL_BACKEND_IPC.md). If the server is
  down the dashboard shows "offline" and the overlay keeps working.
- To make a distributable .app: create a macOS App target in Xcode and add
  this package as a local dependency, or wrap the executable with an
  Info.plist (`LSUIElement = YES` to stay out of the Dock).
- No entitlements needed in this sprint; Accessibility comes with the real
  executor (see permissions section of MACOS_OVERLAY_PLAN.md).

## Known Linux-cloud limitations

- **Cannot compile Swift/SwiftUI/AppKit here** — no macOS SDK. This scaffold
  is unverified source; the first `swift build` on a Mac may surface typos
  or API-availability fixes.
- Overlay behavior (panel level, Spaces, non-activation, focus handling),
  hotkeys, and XREAL display detection are all **requires local Mac/Xcode
  verification**.
- The Python backend (`backend/`) is the testable-on-Linux half; its tests
  run in this environment.

## Verification status

Last verified on macOS 26.5 (arm64), 2026-07-05 — see `docs/DEVLOG.md`.
`swift test` needs Xcode's toolchain for XCTest:
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`.

| Item | Status |
| --- | --- |
| Swift Package scaffold | ✅ compiles clean (0 warnings) on CLT + Xcode toolchains |
| `swift build` / `swift test` | ✅ builds; **8/8 `OverlayStateTests` pass** (XCTest via Xcode toolchain) |
| Overlay window on Mac display | ✅ launches, stays alive; panel on-screen at `.statusBar` level (always-on-top), full-frame; non-activating (frontmost app unchanged) — all probed programmatically |
| Visual rendering of the three modes | ⚠️ not eyeballed — agent can't screenshot; needs a human to view passive/command/dashboard + Esc |
| Option+Space hotkey | ✅ global hotkey implemented (Carbon) — see the Global hotkey row |
| Overlay on XREAL ultrawide display | requires glasses + Mac verification (only a single built-in display was present) |
| Accessibility window control | ✅ implemented + gated (see Desktop control row) |
| Backend IPC (HTTP client) | ✅ verified on a Mac (2026-07-05): overlay in `LUCIDOS_BACKEND_MODE=http` connects to `lucidos serve` (live `GET /status 200`); every response DTO decodes; offline degrades cleanly. Prompt-submit *rendering* still needs a human eyeball. |
| Executor confirm flow (pending → confirm/cancel) | ✅ verified on a Mac (2026-07-05): 110 pytest + live curl walk-through; real `OverlayState`+`HTTPBackendClient` drove research-executes-and-updates, dark-mode-parks-with-real-id, confirm/cancel-resolve-and-clear, and pending-card-restore. Clicking the on-screen Confirm/Cancel buttons still needs a human eyeball. |
| Desktop control (real window movement) | ⚙️ partially verified on a Mac (2026-07-05): clean build (after a `kAXTrustedCheckOptionPrompt` fix) + **33/33 tests**; real `AXIsProcessTrusted()`, coordinate math, and **both safety gates** (OFF → no discovery; ON+untrusted → `permissionMissing`) verified without crashing; no Accessibility prompt at launch. ⚠️ **Actual window movement still needs a human** to grant Accessibility and watch windows move (agent can't grant permission or see the screen). See [docs/MACOS_ACCESSIBILITY_CONTROL.md](../docs/MACOS_ACCESSIBILITY_CONTROL.md). |
| Global hotkey (Option+Space from any app) | ⚙️ partially verified on a Mac (2026-07-05): `GlobalHotkey.register()` returns `true` (Carbon `RegisterEventHotKey`, no permission needed) and re-registers cleanly; app registers it at launch. ⚠️ **Still needs a human** to press Option+Space while another app is focused and confirm command mode opens, the prompt focuses without stealing activation, and Esc returns focus. |
| Viewing profiles | ✅ verified on a Mac (2026-07-05): 135 pytest + live curl (`/profiles`, `/profiles/{id}`, `POST /profile`); real `OverlayState`+`HTTPBackendClient` decoded all 7 profiles + `ReadabilityDensity`; "coding mode"/"make this readable"/`applyProfile` drive `active_profile`/layout/density. `focus` now emphasizes the frontmost app. ⚠️ Role→region window arrangement on screen needs a human with Desktop Control on. See [docs/VIEWING_PROFILES.md](../docs/VIEWING_PROFILES.md). |
| Viewing / readability profiles | backend verified on Linux (135 pytest + live smoke: /profiles, /profile, phrase routing); Swift models/role-assignment/dashboard **require local Mac/Xcode verification**. |
| Deterministic window-role assignment | pure logic unit-tested; real placement (which window lands where) **requires local Mac/Xcode verification**. |
| LLM router status (dashboard) | ✅ verified on a Mac (2026-07-06): 165 pytest + 56 swift tests; real `HTTPBackendClient` decodes `/status.router` → dashboard shows `router: stub` and (Ollama offline) `router: llm · ollama · <model> (offline)`; offline provider → safe error, nothing executed. Live adversarial safety run passed (rm -rf blocked, unknown tools rejected, shell/system-setting parked for confirm). ⚠️ **Live run through a real Ollama model skipped — Ollama not installed.** See [docs/LLM_ROUTER_V0.md](../docs/LLM_ROUTER_V0.md). |
| Notes capture (clipboard → Markdown) | ✅ verified end-to-end on a Mac (2026-07-06): 200 pytest + 65 swift tests; the **real** `ClipboardService` + `OverlayState` + `HTTPBackendClient` against a live server did `pbcopy` → "add this to notes" → confirm → **wrote `/tmp/lucidos-notes/Research.md`** (correct Markdown); cancel/empty-clipboard/traversal all safe; default-root labelled. ⚠️ On-screen confirm-card/notes-panel rendering still needs a human eyeball. See [docs/NOTES_CAPTURE_V0.md](../docs/NOTES_CAPTURE_V0.md). |
