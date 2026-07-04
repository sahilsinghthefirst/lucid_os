# LucidOS — V1 Scope

V1 is a **macOS desktop overlay and control layer**, not a native XREAL app.
The glasses participate purely as an external ultrawide monitor.

## In scope

### macOS overlay app (`macos_app/`)
- Always-on-top overlay/dashboard (SwiftUI/AppKit).
- Three overlay modes:
  1. **Passive** — tiny status bar: active model, active layout, input status.
  2. **Command** — prompt box, suggested actions, confirm/cancel.
  3. **Expanded dashboard** — provider/usage status, current app/window,
     layout controls, dummy gaze/EMG/silent-speech panels.
- Prompt box for natural-language commands.
- Usage/model status dashboard.
- Readable on a 32:9 display; must not cover the main work area.

### Layout engine (`backend/lucidos/layout_engine/`)
- 32:9 ultrawide workspace model (also works on any normal display).
- Required presets: `two_column_16_9`, `three_column`, `coding`, `research`,
  `ai_workspace`, `pdf_notes`, `custom_prompt_layout`.
- 2 × 16:9 tiling mode and 3-column tiling mode.
- Custom layout-by-prompt: model returns a structured layout, engine validates
  and applies it.

### Safe tool registry + safety guard (`backend/lucidos/agent_core/`)
- Every desktop action is a declared tool (name, description, input schema,
  confirmation flag, V1-safe flag, expected side effects).
- Safety guard validates every proposed action before execution.
- See [SAFETY_MODEL.md](SAFETY_MODEL.md) for the confirm/block lists.

### Model providers (`backend/lucidos/model_providers/`)
- Provider abstraction with structured-JSON-first prompting.
- **Ollama**: localhost and configurable LAN host/port — working path for V1.
- **OpenAI** and **Anthropic**: placeholder providers (interface + config,
  no live calls required in V1).
- Model names are configuration values, never hardcoded.

### Notes capture (`backend/lucidos/notes/`)
- Obsidian/local Markdown target (plan + data model in V1).
- Configurable notes folder; append or create; date/time, source app,
  URL/title, summary, optional original excerpt.

### Input fusion (`backend/lucidos/input_fusion/`)
- Normalized input events: `OPEN_COMMAND`, `CONFIRM`, `CANCEL`, `SELECT`,
  `BACK`, `SCROLL_UP`, `SCROLL_DOWN`, `NEXT_WINDOW`, `PREVIOUS_WINDOW`.
- Keyboard is the only real source in V1; gaze, EMG, and silent-speech exist
  as stub sources feeding the same event types.

## Out of scope (V1 non-goals)

- No custom glasses hardware.
- No native XREAL SDK app.
- No raw XREAL sensor hacking.
- No real EMG integration (stubs only).
- No real eye tracking (stubs only).
- No silent-speech decoding (stubs only).
- No full autonomous computer-use agent.
- No OpenClaw/Codex dependency as the core (optional adapters later, maybe).
- No dangerous automations of any kind (see [SAFETY_MODEL.md](SAFETY_MODEL.md)).
- No full room mesh / scene reconstruction.

## Definition of done for V1

1. Overlay runs on a normal Mac display and on an XREAL One-series glasses
   display in ultrawide mode.
2. A typed natural-language command can switch layout presets and perform at
   least the V1-safe tools end-to-end, with confirmation prompts where
   required.
3. Ollama (local and LAN) works as the default provider; OpenAI/Anthropic can
   be selected in config even if placeholder.
4. Notes capture writes correct Markdown into a configured folder.
5. All backend tests pass; safety guard tests cover every blocked category.

## Foundation-sprint boundary (this repo state)

The current sprint deliberately stops at: documentation, architecture, and a
Linux-safe backend skeleton (registry, guard, presets, event stubs, provider
interfaces, CLI). The macOS app is a scaffold/README only — building and
running it **requires local Mac/Xcode verification**.
