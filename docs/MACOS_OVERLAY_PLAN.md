# LucidOS — macOS Overlay Plan

Design reference for the overlay app in `macos_app/LucidOS/`. The scaffold
implements the shell described here; items marked *(later)* are future
sprints. Everything requires local Mac/Xcode verification — nothing in this
plan has run on real macOS yet.

## Overlay modes

| Mode | Trigger | Contents | Footprint |
| --- | --- | --- | --- |
| **Passive** | default; Esc from anywhere | `LucidOS · provider/model · layout · 4 input-status dots` | single 28pt bar, top-center |
| **Command** | Option+Space, or click passive bar | prompt box, suggested actions, confirm/cancel card when needed | ≤640pt panel, screen center |
| **Expanded dashboard** | "Dashboard" from command mode | model/provider + availability, usage estimate, layout + machine + display, dummy gaze/EMG/silent panels, last command/result | ≤900pt grid, screen center |

Mode state lives in `OverlayState.mode`; transitions only through intent
methods (`openCommandMode`, `dismissToPassive`, `cycleMode`) so behavior
stays auditable.

## Window behavior

- `NSPanel`, `.borderless + .nonactivatingPanel`: the overlay can take
  keystrokes (prompt box) **without deactivating the user's work app**.
- `level = .statusBar`: above normal windows, below system UI.
- `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary,
  .stationary]`: present on every Space; behavior over full-screen apps
  needs hardware verification.
- Transparent (`isOpaque = false`, clear background, no shadow); the SwiftUI
  layer draws only the compact chrome, so the desktop stays visible and
  clickable everywhere else. *(later)* explicit click-through for the
  uncovered regions via `ignoresMouseEvents` toggling, verified on-device.
- Panel covers the full frame of the **workspace screen** and re-targets on
  `didChangeScreenParametersNotification` (glasses plug/unplug, ultrawide
  mode toggle).

## Permissions

| Permission | Needed for | Status |
| --- | --- | --- |
| Accessibility (AXUIElement) | moving/resizing other apps' windows (desktop control) | **used** — requested only when the user enables Desktop Control ([MACOS_ACCESSIBILITY_CONTROL.md](MACOS_ACCESSIBILITY_CONTROL.md)). Mac-verified 2026-07-05: no prompt at launch; gates hold; real window movement still needs a human to grant permission |
| Input Monitoring | true global hotkey while other apps are focused | later (hotkey hardening) |
| Screen Recording (maybe) | reading window titles/screen content for notes capture | later (notes capture) |
| Automation/AppleEvents (maybe) | per-app scripting fallbacks | later |

Rule: the overlay app holds all desktop permissions; the Python backend holds
none (process-boundary safety, docs/ARCHITECTURE.md). Desktop control is
gated by a master switch that defaults **off**; the Accessibility prompt fires
only when the user turns it on, never at launch.

## XREAL 32:9 placement strategy

- **Screen choice:** widest attached screen wins (3840px-wide 32:9 beats any
  laptop panel); falls back to the main display so development works without
  glasses. *(later)* explicit user picker + XREAL detection by display name.
- **Horizontal placement:** all interactive chrome stays in the center third
  of the 32:9 field — at 52–57° FOV the edges require head-turning; the
  center third is roughly one comfortable 16:9 monitor.
- **Passive bar:** top-center, ~28pt tall: visible at a glance, out of every
  layout preset's slot interiors.
- **Type:** ≥12pt effective, high contrast on dark translucent panels
  (`LucidTheme`); readability at 1m+ virtual distance is a hardware-
  verification item (docs/XREAL_WORKSPACE_NOTES.md §6).

## IPC plan with the Python backend

**Transport (implemented):** localhost HTTP on `127.0.0.1:4517`
(configurable via `OverlaySettings.backendPort`), JSON bodies — server in
`backend/lucidos/ipc/`, run with `lucidos serve`, full wire contract in
[LOCAL_BACKEND_IPC.md](LOCAL_BACKEND_IPC.md). HTTP first because it's
trivially debuggable (`curl`); a WebSocket/SSE channel can be added later if
status pushes need to be real-time. Never bound to non-loopback interfaces.

**Client seam (implemented, Mac-verified 2026-07-05):** `BackendClient`
protocol, with `MockBackendClient` (default) and `HTTPBackendClient` selected
via `BackendMode.fromSettings()`. Selection order is env var
(`LUCIDOS_BACKEND_MODE` = "mock"/"http") → UserDefaults
(`lucidos.backendMode`) → "mock"; the port is `LUCIDOS_BACKEND_PORT` →
`lucidos.backendPort` → 4517; host is always pinned to 127.0.0.1. The env var
is the reliable switch for a bare `swift run` (see LOCAL_BACKEND_IPC.md) —

```swift
sendCommand(text:)   // prompt → [SuggestedAction] (validated by backend)
listLayouts()        // backend layout_engine presets
listTools()          // backend tool registry (declared contract)
getStatus()          // provider/model, active layout, usage
confirmAction(id:)   // execute a suggested action (the confirm step)
cancelAction(id:)    // refuse a pending action
```

`MockBackendClient` (hardcoded sample data) remains the default;
`HTTPBackendClient` implements the same protocol against the stdlib Python
server. An offline server degrades cleanly: `BackendError.offline`, the
dashboard shows "offline", the overlay keeps running on last-known status.
The expanded dashboard re-runs `getStatus()` each time it opens
(`ExpandedDashboardView.task`), so the connected/offline line reflects reality
if the backend was started or stopped since launch.

**Safety invariants across the IPC boundary:**

- The Swift app never constructs actions; it renders what the backend
  validated (`SuggestedAction` carries tool name, arguments description, and
  declared side effects verbatim).
- `requiresConfirmation` actions are parked in `pendingConfirmation` and
  execute only from the ConfirmActionView's explicit Confirm; Cancel/Esc
  refuse. Enforced in `OverlayState` and covered by `OverlayStateTests`.
- No LLM calls, no Ollama calls, and no desktop control from the Swift app —
  those live behind the backend (and its executor, in a later sprint).

## Hotkeys

- V1 target: **Option+Space** → OPEN_COMMAND, **Esc** → CANCEL/dismiss —
  mirroring the backend's normalized input events.
- Scaffold ships a local `NSEvent` monitor (works while the overlay is key).
  A true global hotkey needs Carbon `RegisterEventHotKey` or a global
  monitor + Input Monitoring permission — deferred.

## Open questions for the first Mac run

1. Does `.nonactivatingPanel` + `canBecomeKey` give the prompt box focus
   without stealing app activation, as designed?
2. Is `.statusBar` the right level over full-screen apps on the XREAL
   display, or does `.fullScreenAuxiliary` need a different pairing?
3. Does the widest-screen heuristic pick the XREAL display in every
   ultrawide mode (21:9 vs 32:9 vs 16:18)?
4. HiDPI: what backing scale does macOS report for the glasses, and does the
   12pt minimum hold visually?
