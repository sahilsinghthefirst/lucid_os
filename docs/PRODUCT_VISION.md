# LucidOS — Product Vision

## One-liner

LucidOS turns lightweight AR display glasses into a private, AI-native,
ultrawide multi-monitor workstation — controlled by natural language now, and
by gaze, EMG gestures, and silent speech later.

## The problem

Display glasses like the XREAL One Series already give you a huge private
virtual monitor anywhere. But today they are *just a monitor*: you still manage
windows with a mouse, arrange layouts by hand, and switch contexts manually.
The display got futuristic; the interaction model didn't.

Meanwhile, LLMs are good enough to understand "put my editor on the left,
docs on the right, and a terminal in the corner" — but no product safely
connects that understanding to real desktop control.

## The vision

A **spatial workstation OS layer** where:

1. **The glasses are your monitors.** A 32:9 (or wider) virtual workspace,
   private to you, available anywhere your laptop goes.
2. **Language is your window manager.** You describe the workspace you want;
   LucidOS arranges it. Presets for coding, research, writing, and AI work are
   one sentence away.
3. **The AI is a controller, not an operator.** LucidOS never gives the model
   the keyboard. The model proposes structured actions from a safe tool
   registry; the user (and a safety guard) stay in the loop for anything
   consequential.
4. **Knowledge is captured where you already keep it.** Selections, summaries,
   and sources flow into local Markdown / Obsidian notes on command.
5. **Input evolves beyond the keyboard.** The architecture reserves first-class
   seats for gaze/head targeting (XREAL Eye + 6DoF), EMG wristband gestures,
   and silent-speech input — added as they mature, without re-architecting.

## Why macOS-first

- XREAL One-series glasses behave as an external ultrawide monitor over
  USB-C/DisplayPort on a Mac — no SDK or custom firmware required to get the
  core experience.
- macOS has strong, well-documented accessibility and scripting APIs
  (Accessibility API, AppleScript/JXA, `NSWorkspace`) for safe window and app
  control.
- The primary user's daily driver is a Mac.

## Why AI-native (and not "AI-operated")

Full computer-use agents are impressive but unpredictable. LucidOS takes the
opposite bet: a **small, auditable set of desktop tools** with declared side
effects, plus a safety guard and confirmation flow. This is slower to expand
but trustworthy from day one — you can let it run on the machine you do real
work on.

## Product principles

1. **Private by default.** Local models (Ollama) are first-class; cloud APIs
   are optional. Notes stay in local files.
2. **The user is the root authority.** No purchases, no credentials, no
   destructive actions — ever in V1; confirmation for anything that leaves a
   mark.
3. **Degrade gracefully.** Everything must work on a plain Mac display, so the
   product is usable before (and without) the glasses.
4. **Input-agnostic core.** Commands arrive as normalized events
   (OPEN_COMMAND, CONFIRM, SELECT, …) regardless of whether they came from a
   hotkey, gaze dwell, an EMG twitch, or silent speech.
5. **Don't overbuild.** Ship the overlay + layouts + safe tools first. Every
   future input modality starts life as a dummy panel and a stub event source.

## Where this goes (beyond V1)

- **Stage 2:** gaze/head targeting via XREAL Eye 6DoF; window focus follows
  attention.
- **Stage 3:** EMG wristband micro-gestures for confirm/cancel/scroll without
  hands on the keyboard.
- **Stage 4:** silent-speech command entry — a fully private, zero-sound
  command channel.
- **Stage 5:** multi-device spatial continuity (Mac + phone + future native
  XREAL runtime).

See [ROADMAP.md](ROADMAP.md) for staging details and
[V1_SCOPE.md](V1_SCOPE.md) for the hard boundary around V1.
