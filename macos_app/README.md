# LucidOS macOS App (scaffold)

The SwiftUI/AppKit overlay app — the only process in LucidOS allowed to touch
the desktop. **Nothing here can be built or verified in a Linux environment;
all build/run work requires a local Mac with Xcode.**

## Planned structure

```text
macos_app/
  LucidOS/
    LucidOSApp.swift          # app entry, status-bar item
    Overlay/
      OverlayWindow.swift     # always-on-top transparent NSPanel
      PassiveBarView.swift    # mode 1: model / layout / input status
      CommandView.swift       # mode 2: prompt box + suggested actions
      DashboardView.swift     # mode 3: usage, layout controls, dummy panels
      ConfirmationCard.swift  # confirm/cancel for flagged actions
    Executor/
      ExecutorBridge.swift    # IPC to Python backend
      WindowControl.swift     # Accessibility API window frames/focus
      AppControl.swift        # NSWorkspace launch/activate
    Input/
      HotkeyManager.swift     # global hotkeys → normalized InputEvents
```

## Responsibilities

- Render the three overlay modes (passive bar / command / dashboard) — see
  `docs/V1_SCOPE.md`.
- Send prompt text to the backend; receive **validated** action plans back.
- Show the confirmation card (tool name, exact arguments, declared side
  effects) for any `requires_confirmation` action.
- Execute allowed actions via the Accessibility API and report results.
- Hold the Accessibility/Screen Recording entitlements — the Python backend
  never gets them.

## Verification status

| Item | Status |
| --- | --- |
| Xcode project | not created yet |
| Overlay window on Mac display | requires local Mac/Xcode verification |
| Overlay on XREAL ultrawide display | requires glasses + Mac verification |
| Accessibility window control | requires local Mac/Xcode verification |

First Mac-stage task is defined in `docs/ROADMAP.md` (Stage 1) and the next-
prompt suggestion in `docs/DEVLOG.md`.
