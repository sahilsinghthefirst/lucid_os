# AGENTS.md — LucidOS

Instructions for AI coding agents (Claude, OpenAI/Codex, or others) working in
this repository. Read this file completely before doing anything else.

## Required reading at the start of every run

Before writing code or docs, read, in order:

1. `AGENTS.md` (this file)
2. `docs/V1_SCOPE.md` — the hard boundary of what to build
3. `docs/ARCHITECTURE.md` — module layout and the safety process boundary
4. `docs/SAFETY_MODEL.md` — non-negotiable safety rules
5. `docs/DEVLOG.md` — what the previous run did and what it recommended next
6. `docs/XREAL_WORKSPACE_NOTES.md` — only if the task touches display/layout
   or hardware assumptions
7. `docs/MODEL_PROVIDER_PLAN.md` — only if the task touches providers

Do not re-derive decisions those docs already make. If you must deviate,
record the deviation and reason in `docs/DEVLOG.md`.

## Model-stage policy

Which models to use for which kind of work, by stage:

**Claude stage (current):** uses Fable 5 and Opus 4.8.

- **Fable 5 max** — avoid unless absolutely necessary (rare, truly hard
  problems only).
- **Fable 5 high** — architecture and foundation work.
- **Fable 5 medium** — routine implementation.
- **Opus 4.8 xhigh/high** — code review and debugging.

**OpenAI stage (later):** GPT-5.5 xhigh/high/medium for review, hard
debugging, safety analysis, and polish.

Pick the cheapest tier that fits the task; escalate only when genuinely
blocked.

## Project

LucidOS is a macOS-first AI-native spatial workstation for AR glasses.

The goal is to turn XREAL-style display glasses into a private ultrawide multi-monitor workstation controlled by natural language now, and later by gaze/head targeting, EMG gestures, and silent-speech input.

Primary hardware targets:

* XREAL One Pro + XREAL Eye
* XREAL 1S + XREAL Eye
* Normal macOS display for development before hardware arrives

LucidOS V1 is not a native XREAL app. It is a macOS desktop overlay and control layer that appears on the XREAL display because the glasses act as an external monitor.

## V1 Scope

Build a macOS app that provides:

* Always-on-top transparent overlay
* Prompt box for natural-language commands
* 32:9 workspace layout presets
* 2 × 16:9 tiling mode
* 3-column tiling mode
* Custom layout-by-prompt
* Safe macOS desktop control tools
* LLM provider abstraction
* Ollama local/LAN support
* API provider support for OpenAI, Anthropic, and later others
* Obsidian/local Markdown notes capture
* Usage/model status dashboard
* Dummy panels for future gaze, EMG, and silent-speech input

Do not implement real EMG, real eye tracking, or silent-speech decoding in V1. Only create input abstractions and simulated events.

## Non-goals for V1

Do not build:

* Custom glasses hardware
* Native XREAL SDK app
* Full autonomous computer-use agent
* Raw XREAL sensor hacking
* Full room mesh / scene reconstruction
* Real EMG integration
* Real eye tracking
* Silent-speech decoding
* Linux/OpenClaw backend as the core dependency

OpenClaw/Codex-style agents may be added later as optional adapters, not as the core architecture.

## Architecture

Recommended top-level structure:

```text
lucid_os/
  macos_app/
  backend/
  docs/
  scripts/
  tests/
```

Recommended modules:

```text
macos_app/
  SwiftUI/AppKit overlay
  prompt box
  dashboard widgets
  settings UI

backend/
  agent_core/
    command_router
    action_planner
    safety_guard
    tool_registry

  desktop_control/
    macos_window_control
    app_control
    clipboard
    selection_capture

  layout_engine/
    presets
    custom_scaling
    32_9_tiling

  model_providers/
    base_provider
    ollama_provider
    openai_provider
    anthropic_provider

  notes/
    obsidian_markdown
    source_capture
    summarization

  input_fusion/
    keyboard_stub
    emg_stub
    gaze_stub
    silent_input_stub

  xreal/
    workspace_notes
    display_mode_notes
    hardware_compatibility
```

## Safety Requirements

Repo hygiene: never put secrets or API keys in files, docs, environment
examples, commits, logs, or comments. Keys are read from the
environment/keychain at runtime only. Never ask the user to paste secrets.

The LLM must not directly control the computer.

The LLM may only propose structured actions from the safe tool registry.

Every tool must declare:

* name
* description
* input schema
* whether it requires confirmation
* whether it is V1-safe
* expected side effects

Always require confirmation for:

* shell commands
* editing files outside the configured notes/workspace folders
* sending messages
* sending emails
* submitting forms
* installing software
* using external agents
* making network calls beyond configured providers
* changing system settings

Block entirely in V1:

* purchases
* password entry
* credential extraction
* destructive terminal commands
* mass file operations
* deletion outside a temp/test directory
* autonomous browsing without user confirmation

## LLM Provider Rules

LucidOS must support provider abstraction.

Required providers:

* Ollama local: `http://localhost:11434`
* Ollama LAN: configurable IP/port
* OpenAI API
* Anthropic API

Do not hardcode one model name. Model names should be config values.

The command router should prefer structured JSON outputs.

If a model returns invalid JSON:

* retry once with a stricter repair prompt
* if still invalid, show a safe error in the overlay
* do not execute ambiguous actions

## Layout Requirements

Support XREAL 32:9 workflows.

Required layout presets:

* two_column_16_9
* three_column
* coding
* research
* ai_workspace
* pdf_notes
* custom_prompt_layout

The 32:9 screen can be split as:

* 2 × 16:9
* 3 × approximately 10.67:9
* center-main with side panels

The layout engine should work on a normal macOS display first and later on XREAL ultrawide mode.

## Overlay Requirements

The overlay should have three modes:

1. Passive mode

   * tiny always-visible status bar
   * active model
   * active layout
   * input status

2. Command mode

   * prompt box
   * suggested actions
   * confirm/cancel

3. Expanded dashboard mode

   * model/provider status
   * estimated usage
   * current app/window
   * layout controls
   * dummy gaze panel
   * dummy EMG panel
   * dummy silent-input panel

The overlay should be readable on a 32:9 XREAL display and should avoid covering the main work area.

## Notes Capture

Start with Obsidian/local Markdown, not Notion.

Required note features:

* configurable notes folder
* append to existing note
* create new note
* include date/time
* include source app
* include URL/title if available
* include summarized text
* optionally include original excerpt

Example command:
“Add this section to my research notes and explain why it matters.”

## Testing

Add tests for:

* command routing
* JSON action validation
* safety guard
* tool registry
* layout preset calculation
* notes formatting
* Ollama provider URL handling
* input event stubs

Do not mark a task complete without running available tests or clearly explaining why tests could not be run.

## Documentation

Keep these docs updated:

```text
README.md
docs/PRODUCT_VISION.md
docs/V1_SCOPE.md
docs/ARCHITECTURE.md
docs/XREAL_WORKSPACE_NOTES.md
docs/MODEL_PROVIDER_PLAN.md
docs/SAFETY_MODEL.md
docs/ROADMAP.md
docs/DEVLOG.md
```

## Agent Handoff Rules

Handoff behavior is **required**, not optional. Every run must leave the repo
in a state the next agent (possibly a different vendor's model) can pick up
cold: committed and pushed work in small logical checkpoints, passing tests
(or an explicit note on why tests could not run), and an updated devlog.

At the end of every substantial coding run, update `docs/DEVLOG.md` with:

* date
* model/tool used
* files changed
* what was implemented
* tests run
* known issues
* next recommended task

Also output a short handoff summary:

```text
Current status:
Changed files:
How to run:
Tests:
Known issues:
Next task:
```

## Coding Style

Prefer simple, maintainable code over clever abstractions.

Use clear names.

Do not hide important behavior in huge prompts.

Keep system prompts, router prompts, and safety prompts in separate files.

Do not mix UI code, model-provider code, and desktop-control code in one file.

## Important Design Principle

LucidOS is not trying to make the LLM “use the computer freely.”

LucidOS is trying to make the computer controllable through safe, structured, user-approved tools.

The core loop is:

```text
user intent
→ command router
→ structured action plan
→ safety validation
→ user confirmation if needed
→ tool execution
→ overlay feedback
```
