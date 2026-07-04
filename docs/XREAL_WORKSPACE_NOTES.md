# XREAL Workspace Notes

Research notes on the display/workspace capabilities of LucidOS's target
hardware. Compiled 2026-07 from official XREAL sources where possible (product
pages, tutorials.xreal.com, press releases) plus reputable coverage. Everything
here should be treated as *pre-hardware* knowledge: see the verification
section at the bottom.

## 1. XREAL One Pro

- Optics: 0.55" Sony micro-OLED per eye, **1920×1080 per eye**, up to 120 Hz.
- Field of view: **57°** — the widest in the One Series.
- Virtual screen: up to ~171" in standard mode; XREAL markets up to ~310"
  equivalent in 32:9 ultrawide mode.
- On-board **X1 spatial computing chip**: native 3DoF (anchored or
  head-following screen), screen size/distance adjustment, and ultrawide modes
  are computed *on the glasses* — no host software required.
- Connects over USB-C DisplayPort Alt Mode; behaves as an external monitor on
  macOS.

Sources: [XREAL One Pro product page](https://us.shop.xreal.com/products/xreal-one-pro),
[Notebookcheck launch coverage](https://www.notebookcheck.net/Xreal-One-Pro-AR-glasses-launch-with-virtual-171-inch-display-Bose-audio-and-optional-12-MP-camera.928200.0.html),
[One Series press release](https://www.prnewswire.com/news-releases/introducing-xreal-one-series-worlds-first-cinematic-ar-glasses-with-x1-independent-spatial-computing-chip-for-complete-spatial-screen-control-302322181.html).

## 2. XREAL 1S

- Newer One-Series member: **1200p per eye** (up from 1080p), **52° FOV**,
  120 Hz, same X1 chip.
- Adjustable screen distance 1–10 m; virtual screen 31"–500" equivalent.
- Native 3DoF (anchored/follow), REAL 3D real-time 2D→3D conversion.
- Default aspect 16:10, with **16:18, 21:9, and 32:9** ultrawide modes.
- Same USB-C DP Alt Mode connectivity; also positioned with the "Neo Power
  Hub" accessory for console/handheld use (not relevant to the Mac path).
- Caveat: with 3D mode active in ultrawide, resolution caps at 1080p.

Sources: [XREAL 1S product page](https://us.shop.xreal.com/products/xreal-1s),
[1S press release](https://www.prnewswire.com/news-releases/xreal-expands-its-dominant-one-series-ar-ecosystem-with-new-1s-glasses-boasting-1200p-optics-and-neo-power-hub-302651929.html),
[Tom's Guide 1S review](https://www.tomsguide.com/computing/smart-glasses/xreal-1s-review).

## 3. XREAL Eye (camera module)

- Ultra-light (~1.35 g) clip-on **12 MP RGB camera + tracking module**,
  designed exclusively for the One Series (One, One Pro, 1S).
- Upgrades the glasses from native 3DoF to **native 6DoF spatial anchoring**
  (~3 ms motion-to-photon latency claimed, working with the X1 chip).
- Also does first-person photo/video capture.
- Known limitation (per XREAL): tracking degrades in low light, outdoors, or
  when surroundings are far away.
- **Relevance to LucidOS:** V1 does not use Eye at all (the Mac just sees a
  monitor). Eye matters for Stage 2+ gaze/head-targeting research and for any
  future native XREAL runtime work.

Sources: [xreal.com/eye](https://www.xreal.com/eye),
[UploadVR on Eye 6DoF](https://www.uploadvr.com/xreal-one-glasses-become-6dof-with-xreal-eye-camera-xreal-beam-pro/).

## 4. Ultrawide / 32:9 mode (One Series)

From the official tutorial
([tutorials.xreal.com — UltraWide Mode](https://tutorials.xreal.com/docs/glasses/one-series/osd/ultrawide-mode/)):

- Three spatial-screen formats: **21:9** (best device compatibility), **32:9**
  (needs stronger video output from the host), and **16:18** (tall stacked
  mode).
- Enabled from the glasses' own OSD menu (X button → Spatial Screen), i.e. the
  glasses request the ultrawide resolution from the host as a display mode —
  **no host app required**.
- **Mac computers are an officially supported host** (along with iPad,
  Windows, Steam Deck, DeX). iPhones, consoles, and plain Android phones are
  not.
- The host must treat the glasses as an **extended display, not mirrored**,
  for ultrawide to work.
- Not all hosts emit a true 32:9 signal; XREAL warns the full effect depends
  on the host's video output capability.
- Screen size, distance (min 1 m), and power-off memory (auto-restore the
  chosen ratio) are configurable on-glasses.

**Design implication for LucidOS:** the layout engine should treat the
workspace as a generic rectangle and carry presets for 32:9, 21:9 and 16:9 —
whichever mode macOS actually exposes, we tile within it.

## 5. Can One Pro + Eye and 1S + Eye share one software path?

**Yes, for everything LucidOS V1 cares about.**

- Both are One-Series devices on the same X1 chip, same OSD feature set, same
  ultrawide modes, same Eye accessory, same USB-C DP Alt Mode behavior.
- To macOS, both simply present as an external display with whatever
  resolution/aspect the user selected on-glasses. LucidOS V1 never talks to
  the glasses directly, so the differences (57° vs 52° FOV, 1080p vs 1200p
  panel, virtual screen size) only affect *how much workspace is comfortably
  readable*, which is a layout-tuning concern, not a code-path concern.
- Divergence risk appears only in later stages (native SDK work, Eye camera
  access), where per-device capabilities may differ.

## 6. Unknown / requires hardware verification

- The exact display modes macOS 14/15 offers when a One Pro / 1S is attached
  in each ultrawide setting (does the Mac see a real 3840×1080 32:9 mode? at
  what refresh rate? HiDPI options?).
- Whether 32:9 works reliably on Apple Silicon Macs across OS versions, or
  whether 21:9 is the practical ceiling on some machines.
- Real-world text readability of a 3-column layout at 52°/57° FOV (affects
  minimum slot widths in presets).
- Behavior of macOS window management (Spaces, full-screen, Stage Manager)
  on the glasses display.
- Anchored-mode (3DoF) stability during typing/head motion for long work
  sessions; whether Eye-based 6DoF anchoring is usable while the glasses act
  as a plain monitor, or is app/SDK-gated.
- Eye module: what data (if any) is host-accessible without the XREAL SDK.
- Power/thermals for all-day tethered use from a MacBook.

## 7. Cannot be tested in this Linux cloud environment

- Anything above — no glasses, no Mac, no GUI in this container.
- macOS overlay behavior, Accessibility-API window control, display-mode
  enumeration.
- Ollama LAN connectivity to a real host.
- All of this is deferred to the **local Mac/Xcode verification stage**; the
  backend logic (layout math, registry, guard, providers, notes formatting)
  is what this environment *can* and does test.
