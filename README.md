# LucidOS

**A macOS-first, AI-native spatial workstation for AR glasses.**

LucidOS turns XREAL-style display glasses into a private ultrawide multi-monitor
workstation controlled by natural language today — and by gaze/head targeting,
EMG gestures, and silent-speech input in the future.

## What it is (V1)

LucidOS V1 is **not** a native XREAL app. It is a **macOS desktop overlay and
control layer** that appears on the XREAL display because the glasses behave
like an external ultrawide monitor.

- Always-on-top macOS overlay/dashboard app
- Prompt box for natural-language commands
- 32:9 ultrawide layout engine with presets (2×16:9, 3-column, custom-by-prompt)
- Safe tool registry — the LLM proposes structured actions, never controls the
  computer directly
- Model provider abstraction: Ollama (local/LAN) plus OpenAI and Anthropic
  API placeholders
- Obsidian/local Markdown notes capture
- Usage/model status dashboard
- Dummy panels for future gaze, EMG, and silent-speech input

## Hardware targets

1. XREAL One Pro + XREAL Eye
2. XREAL 1S + XREAL Eye
3. Normal macOS display (for development before hardware arrives)

See [docs/XREAL_WORKSPACE_NOTES.md](docs/XREAL_WORKSPACE_NOTES.md) for display
capabilities and what still needs hardware verification.

## Repository layout

```text
lucid_os/
  AGENTS.md            # Instructions for AI coding agents working on this repo
  docs/                # Product, architecture, safety, and research docs
  backend/             # Python backend package (Linux-safe, testable anywhere)
    lucidos/           # agent_core, layout_engine, model_providers,
                       # desktop_control, notes, input_fusion
    tests/             # pytest suite
  macos_app/           # macOS SwiftUI overlay app (scaffold; built on a Mac)
  scripts/             # Dev utility scripts
  pyproject.toml       # Backend package definition
```

## Quick start (backend)

The backend is a plain Python package with no runtime dependencies.
Python 3.11+ required.

```bash
pip install -e ".[dev]"

# Show available layout presets and safe tools
lucidos layouts
lucidos tools

# Run tests
pytest
```

The macOS app in `macos_app/` requires a Mac with Xcode and cannot be built in
Linux CI — see [macos_app/README.md](macos_app/README.md).

## Documentation

| Doc | Purpose |
| --- | --- |
| [docs/PRODUCT_VISION.md](docs/PRODUCT_VISION.md) | Long-term vision and product principles |
| [docs/V1_SCOPE.md](docs/V1_SCOPE.md) | Exactly what V1 does and does not include |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System architecture and module boundaries |
| [docs/XREAL_WORKSPACE_NOTES.md](docs/XREAL_WORKSPACE_NOTES.md) | XREAL hardware research and open questions |
| [docs/MODEL_PROVIDER_PLAN.md](docs/MODEL_PROVIDER_PLAN.md) | LLM provider abstraction plan |
| [docs/SAFETY_MODEL.md](docs/SAFETY_MODEL.md) | Safety rules: confirmations, blocks, tool contract |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Stages beyond V1 |
| [docs/DEVLOG.md](docs/DEVLOG.md) | Running log of every development sprint |

## Safety in one paragraph

The LLM never touches the computer directly. It can only *propose* structured
actions drawn from a registry of declared tools. Every tool declares its input
schema, side effects, whether it is V1-safe, and whether it requires user
confirmation. Risky categories (shell commands, messaging, installs, system
settings, …) always require confirmation; dangerous categories (purchases,
credentials, destructive/mass file operations, autonomous browsing) are blocked
outright in V1. Details in [docs/SAFETY_MODEL.md](docs/SAFETY_MODEL.md).

## Status

Foundation sprint complete: docs, architecture, and a Linux-safe backend
skeleton with tests. The macOS overlay app is scaffolded on paper only and
requires local Mac/Xcode verification. See [docs/DEVLOG.md](docs/DEVLOG.md).
