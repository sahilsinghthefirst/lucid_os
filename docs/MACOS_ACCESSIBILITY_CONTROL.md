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

Windows are placed left→right, one per region, up to the number of regions.
More windows than regions → extras are left untouched. Fewer windows than
regions → partial success (open more windows to fill the layout).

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

## Requires on-device verification

- Whether the Cocoa→AX coordinate flip and top safe margin place windows
  correctly on a single display and on a multi-display / XREAL 32:9 setup.
- Real permission prompt UX and the enable→relaunch loop macOS may require.
- Per-app quirks: some apps refuse `kAXSizeAttribute`/`kAXPositionAttribute`
  or clamp sizes; report as partial rather than failing.
- Which of the manual smoke-test layout commands actually move windows.
