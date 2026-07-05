# LucidOS — macOS Accessibility Desktop Control

How LucidOS moves real macOS windows for layout commands, and the safety
gates around it. Implemented entirely in the macOS app
(`macos_app/LucidOS/Sources/LucidOSApp/Services/`) — the Python backend never
touches windows (process-boundary safety, docs/ARCHITECTURE.md).

**Status:** all code in this sprint is Mac-only and **requires local
Mac/Xcode verification** — it has not been compiled or run in the Linux
cloud environment.

## What it does

When you run a layout command ("make a research layout", "coding layout",
"two column layout", "three column layout"), the backend executes the layout
(state-only), and — **only if Desktop Control is enabled** — the overlay then
moves and resizes your visible app windows into that layout's regions on the
workspace display.

It **only** moves/resizes windows. It never launches, closes, minimizes, or
deletes windows, never types, and never clicks (docs/SAFETY_MODEL.md).

## Safety gates (both required to move a window)

1. **Desktop Control = On.** A master switch in the dashboard, persisted in
   UserDefaults (`lucidos.desktopControlEnabled`), **defaulting to OFF**. It
   is only ever turned on by an explicit user toggle. `DesktopControlSettings`.
2. **Accessibility permission granted.** Moving other apps' windows requires
   the macOS Accessibility permission. LucidOS checks it passively
   (`AXIsProcessTrusted`) and only shows the system prompt **when you turn
   Desktop Control on** — never at launch. `AccessibilityPermissionService`.

If Desktop Control is off, a layout command updates state and the overlay
says *"layout state updated; desktop control off"* — no windows move. If it's
on but permission is missing, the overlay explains how to grant it and moves
nothing.

## Components

| Component | Responsibility |
| --- | --- |
| `DesktopControlSettings` | UserDefaults master switch (default off) + warning text |
| `AccessibilityPermissionService` | passive trust check; prompt only on enable |
| `WindowDiscoveryService` | read-only AX enumeration of visible, non-minimized standard windows of regular apps, excluding LucidOS |
| `LayoutRegionMapper` | pure preset → `[CGRect]` region geometry |
| `WindowLayoutExecutor` | gates on enabled+permission, targets the widest screen, converts coordinates, sets window frames; returns a `DesktopControlResult` |

The executor is exposed to the overlay through the `DesktopController`
protocol, so `OverlayState` (and tests) don't depend on AppKit directly.

## Flow

```text
"make a research layout"
  → backend /command executes set_layout (state-only), returns preset
  → overlay updates active_layout (as before)
  → if Desktop Control ON and permission granted:
       WindowLayoutExecutor.apply(preset:)
         → discover visible windows (excluding LucidOS)
         → map preset → regions on the widest screen (with top safe margin)
         → set each window's position/size (first N windows → N regions)
         → result: moved M of N regions  (partial if fewer windows)
  → if OFF: "layout state updated; desktop control off" (no movement)
```

Confirmation-required flows (e.g. "dark mode") are unchanged: they still park
a pending action and wait for Confirm/Cancel. Layout commands are **not**
confirmation-required — the explicit Desktop Control switch is the safety
gate for actual window movement.

## Supported layout presets

`research`, `coding`, `two_column_16_9`, `three_column`, `ai_workspace`,
`pdf_notes`, plus the single-window `reading` and `focus`. Column fractions
mirror `backend/lucidos/layout_engine/presets.py`. Unknown presets fall back
to a two-column split.

Windows are assigned to regions **by role**, not raw order
(`WindowRoleClassifier` + `WindowAssignment` + `ProfileLayoutPlan`): each
preset declares preferred roles per region (e.g. coding →
terminal | editor | browser), a first pass claims the best-matching window
per region, and a second pass fills any empty region with leftover windows in
discovery order. The `focus` preset is special-cased to foreground the
**frontmost app's window** (`windowsEmphasizingFrontmost`) so "focus mode"
emphasizes what you're working in, not the leftmost window. Deterministic, no
LLM. More windows than regions → extras left untouched. Fewer windows than
regions → partial success. Full rules in
[VIEWING_PROFILES.md](VIEWING_PROFILES.md).

## Coordinate handling

`NSScreen` frames use Cocoa's bottom-left origin (y up); the Accessibility
API positions windows in CoreGraphics global coordinates with a top-left
origin (y down). `WindowLayoutExecutor.accessibilityBounds(for:topMargin:)`
converts the target screen's `visibleFrame` (menu bar / Dock excluded) into
that top-left space, removing a top strip (`topSafeMargin`, 44 pt) so moved
windows never sit under the overlay's passive bar. This is a prime candidate
for on-device tuning (see below).

## Dashboard

Expanded dashboard gains a **Desktop Control** panel:

- Desktop Control: **Off/On** toggle (turning on requests permission)
- Accessibility: **Granted / Missing / Unknown**
- target display summary
- last desktop-control result
- warning (shown when on): *"When enabled, LucidOS may move and resize
  visible windows for layout commands…"*

## Not in this sprint

No app launching, no window closing/minimizing, no shell, no typing/clicking,
no private APIs, no LLM/Ollama, no EMG/gaze/silent-speech, no multi-display
region tuning beyond "widest screen".

## Local Mac verification (2026-07-05, macOS 26.5 arm64)

Machine-verified on a real Mac this sprint (no glasses; single built-in
1440×900 display):

- **Build/tests:** one compile fix — `kAXTrustedCheckOptionPrompt` is imported
  as `Unmanaged<CFString>`, so `promptForPermission()` now uses
  `.takeUnretainedValue() as String`. After that, `swift build` is clean
  (0 warnings) and **all 33 `swift test` cases pass** (settings default-off,
  region geometry, executor gates, OverlayState wiring).
- **Real Accessibility check:** `AXIsProcessTrusted()` runs and returns `false`
  for the unsigned `swift run` binary (as expected) — the app is not trusted
  until a human grants it.
- **Coordinate math on the real screen:** `accessibilityBounds` for the
  1440×900 display returned `(0, 74, 1440, 770)` — reserving the 30 pt menu bar
  + 44 pt overlay strip at the top and leaving the Dock at the bottom, in
  top-left AX global space. `research`/`two_column_16_9`/`three_column` regions
  tile the width and stay on-screen and below the overlay.
- **Both safety gates hold on real macOS:** with Desktop Control **off**,
  `apply()` returns `.disabled` and window discovery is **never called**; with
  it on but permission **missing**, `apply()` returns `.permissionMissing` and
  moves nothing — no crash on either path.
- **Launch safety:** the overlay launches in HTTP mode, connects to the backend
  (`GET /status 200`), shows its always-on-top panel, and **does not trigger an
  Accessibility prompt at launch** (Desktop Control defaults off; the prompt
  fires only from the enable toggle).

## Still requires a human at the screen (agent cannot do)

The agent cannot see the screen, drive the GUI, or grant Accessibility in
System Settings, so these remain manual:

- Granting Accessibility permission and watching **real windows actually move**
  for `research` / `coding` / `two column` / `three column` — the movement code
  path (`AXUIElementSetAttributeValue` position/size) was **not** exercised,
  because the process is untrusted and moving the user's real windows without a
  deliberate human test would be disruptive.
- The permission-prompt UX and the enable→relaunch loop macOS may require.
- Visual correctness of the Cocoa→AX flip / top margin on a **multi-display /
  XREAL 32:9** setup (only one display was present).
- Per-app quirks: some apps refuse `kAXSizeAttribute`/`kAXPositionAttribute` or
  clamp sizes; those should surface as partial success, not a crash.
