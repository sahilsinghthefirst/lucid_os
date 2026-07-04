# LucidOS — Roadmap

## Stage 0 — Foundation sprint ✅ (this repo state)

- Docs: vision, scope, architecture, XREAL research, provider plan, safety
  model, roadmap, devlog.
- Linux-safe backend skeleton: tool registry, safety guard, layout presets,
  input event stubs, provider interfaces (Ollama URL handling; OpenAI /
  Anthropic placeholders), `lucidos` CLI.
- Tests + packaging (`pyproject.toml`).
- AGENTS.md for future agent runs.

## Stage 1 — V1: macOS overlay + language-controlled layouts

*Requires local Mac/Xcode; XREAL glasses optional (normal display works).*

1. SwiftUI always-on-top overlay: passive bar → command mode → dashboard.
2. Backend ⇄ app IPC (localhost) and the executor bridge with Accessibility
   window control.
3. Command router: prompt → JSON action plan (Ollama live), JSON-repair retry,
   safe error surface.
4. Layout apply: presets end-to-end on a real display, then on glasses in
   ultrawide mode.
5. Notes capture writing real Markdown into a configured Obsidian vault.
6. Confirmation UI + audit log.
7. Usage/model status dashboard; dummy gaze/EMG/silent-speech panels.
8. Hardware verification pass: everything in
   [XREAL_WORKSPACE_NOTES.md §6](XREAL_WORKSPACE_NOTES.md).

## Stage 2 — Attention: gaze/head targeting

- XREAL Eye + 6DoF research: what's accessible on-device vs SDK-gated.
- Head-pointer targeting of layout slots (focus follows attention).
- `input_fusion` gains a real GAZE source emitting the same 9 event types.

## Stage 3 — Hands: EMG micro-gestures

- Evaluate consumer EMG wristbands; map twitch gestures to CONFIRM / CANCEL /
  SCROLL / NEXT_WINDOW.
- Strict opt-in; gestures can never trigger confirmation-required tools by
  themselves.

## Stage 4 — Voice without sound: silent speech

- Research silent-speech interfaces for private command entry.
- SILENT_SPEECH source for the prompt box; same safety model applies.

## Stage 5 — Beyond the overlay

- Cloud provider implementations (OpenAI, Anthropic) with cost tracking.
- Optional external-agent adapters (OpenClaw/Codex-style) behind the same
  tool registry and confirmation flow — never as the core.
- Native XREAL runtime exploration (true spatial multi-window, not just an
  ultrawide monitor).
- Multi-device continuity.

## Sequencing principles

- Nothing ships to a later stage while its safety story is unwritten.
- Every input modality enters as a stub panel first, a real device second.
- The Mac-display path must keep working at every stage — glasses enhance,
  never gate.
