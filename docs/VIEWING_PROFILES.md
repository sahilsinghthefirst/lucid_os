# LucidOS — Viewing & Readability Profiles

Profiles are the product layer above raw layouts: instead of "put windows in
three columns", you say **"research mode"** and LucidOS picks the layout,
readability density, and (when Desktop Control is on) arranges your windows by
role.

## What a profile is

A `ViewingProfile` bundles:

- **layout preset** — which region geometry to use
- **readability density** — compact / balanced / readable / focus
- **active region emphasis** — which region is primary
- **overlay preference** — passive / command / minimal (advisory in V1)
- **desktop-control preference** — prefer_on / prefer_off / unchanged (advisory)
- **model/provider preference** and **notes target** — placeholders for later
- **use case** — one line describing when to use it

Profiles are hardcoded in V1 (`backend/lucidos/profiles/`), mirrored
client-side in `ProfileCatalog` for Mock mode. User-created profiles are
deferred but not blocked — the registry is a plain container a future store
can extend.

## Built-in profiles

| Profile | Layout preset | Density | For |
| --- | --- | --- | --- |
| Research | `research` | balanced | Browser/PDF large, notes + AI side panels |
| Coding | `coding` | balanced | Editor primary, terminal, browser/docs/AI |
| Reading | `reading` | readable | One large readable document, minimal sides |
| Focus | `focus` | focus | One dominant app, minimal overlay |
| AI Workspace | `ai_workspace` | balanced | Work app + AI panel + notes/actions |
| Debugging | `debugging` | compact | Editor + terminal/logs + browser/docs |
| Compact Travel | `compact_travel` | readable | Fewer regions, bigger readable areas |

New layout presets added for these: `reading`, `focus`, `debugging`,
`compact_travel` (in both the backend layout engine and the Swift
`LayoutRegionMapper`).

## Readability

Readability settings fight the "giant virtual screen, tiny text" problem:

| Density | Columns | Emphasis | Overlay |
| --- | --- | --- | --- |
| compact | 3 | 1.0× | compact |
| balanced | 3 | 1.15× | balanced |
| readable | 2 | 1.3× | balanced |
| focus | 1 | 1.6× | minimal |

**Scope in V1:** density only shapes *LucidOS's own regions* (fewer, wider
columns for readable/focus profiles). It does **not** change app font/zoom —
controlling VS Code/browser/PDF text size is deliberately future work; the
settings (`active_region_scale`, `minimum_region_width_ratio`,
`preferred_column_count`) exist to feed that later.

## Applying a profile

Three ways, all landing in the same backend `apply_profile` execution:

1. **Command phrase** — "research mode", "coding mode", "reading mode",
   "focus mode", "ai workspace", "debugging mode", "compact travel",
   "make this readable", "switch to research/coding profile". Checked
   *before* raw layout keywords so "research mode" applies the profile, not
   just the `research` layout.
2. **Dashboard picker** — the Viewing Profiles panel.
3. **API** — `POST /profile {"id": "research"}`.

Applying updates `active_profile`, `readability_density`, and `active_layout`
(backend state only — the backend never moves windows). If Desktop Control is
ON in the overlay, the Swift `WindowLayoutExecutor` then arranges real windows
into the profile's layout; if OFF, only state updates and the overlay says so.

## Deterministic window assignment (no LLM)

When Desktop Control moves windows, LucidOS assigns them to regions by
**role**, not raw order (`WindowRoleClassifier` + `WindowAssignment`):

- Roles: browser, code, terminal, notes, pdfReading, ai, other — by app name
  first, window title second (e.g. a browser window titled `*.pdf` →
  pdfReading; titled `ChatGPT` → ai).
- Each preset declares preferred roles per region (`ProfileLayoutPlan`), e.g.
  - **coding**: terminal | **editor (primary)** | browser/docs
  - **research**: notes | **browser/PDF (primary)** | ai
  - **debugging**: editor | terminal/logs | browser/docs
  - **ai_workspace**: notes | work app | ai
  - **reading**: the single region gets the PDF/browser
  - **focus**: the single region gets the **frontmost app's window** (the app
    you're actually working in — the non-activating overlay leaves your app
    frontmost while you type), falling back to the first window if the
    frontmost app has no eligible window
- Two-pass, positional, deterministic: pass 1 claims the best-matching window
  for each region's preferred roles; pass 2 fills any empty region with
  leftover windows in discovery order. Fewer windows than regions → partial
  layout; extra windows are left untouched. Nothing is ever closed or
  minimized.

## API summary

- `GET /profiles` → `{profiles: [{id, name, layout_preset, readability_density, use_case}]}`
- `GET /profiles/{id}` → `{profile: {…full…}}` (404 if unknown)
- `POST /profile {"id": "research"}` → `{ok, message, executed, active_profile, active_layout, readability_density, result}`
- `/status` and `/command` responses now include `active_profile` and
  `readability_density` (and `active_layout` on `/command`).

Full wire details in [LOCAL_BACKEND_IPC.md](LOCAL_BACKEND_IPC.md).

## Safety

Profiles change nothing about the safety model: `apply_profile` is a V1-safe,
no-confirmation tool that only mutates backend state; real window movement
still requires Desktop Control ON **and** Accessibility permission
(docs/SAFETY_MODEL.md, docs/MACOS_ACCESSIBILITY_CONTROL.md). No LLM, no
shell, no typing/clicking, no app launching.

## Local Mac verification (2026-07-05, macOS 26.5 arm64)

- **Backend:** `pytest backend/tests` → **135 passed**. Live curl:
  `GET /profiles` (7 profiles), `GET /profiles/research`, `POST /profile
  {"id":"research"}`, and `POST /command` for "coding mode" and "make this
  readable" all return the documented `active_profile` / `active_layout` /
  `readability_density`; unknown profile → 404.
- **Swift:** clean build; **51 `swift test` pass** (incl. new
  frontmost-emphasis tests). The real `OverlayState` + `HTTPBackendClient`,
  driven against the live server, decoded every profile DTO (`ReadabilityDensity`
  included): "coding mode" → coding/coding/balanced, "make this readable" →
  reading/readable, `applyProfile("focus")` → focus/focus/focus. The overlay
  fetches `GET /profiles` at launch.
- **Focus emphasis fix:** `focus` now foregrounds the frontmost app's window
  (`WindowLayoutExecutor.windowsEmphasizingFrontmost`), not the leftmost.
- **Desktop Control OFF:** profile commands update state and report "layout
  state updated; desktop control off" — no windows move.
- **Still manual (agent can't grant Accessibility / see the screen):** whether
  each profile *actually* arranges real windows well (role→region correctness),
  and the on-screen focus-frontmost result.
