# LucidOS — Safety Model

## Core rule

**The LLM never directly controls the computer.**

The model may only *propose* structured actions naming tools from the safe
tool registry. Proposals pass through the safety guard, then (if flagged)
explicit user confirmation, and only then does the executor act. The executor
lives in the macOS app process; the model-facing backend cannot perform side
effects even if compromised by a bad completion.

```text
model output (JSON) → parse → tool exists in registry? → safety guard
  → blocked?            → reject, tell the user why
  → needs confirmation? → overlay confirm/cancel card
  → allowed             → execute → report result
```

Executor (backend): confirmation-required actions are parked server-side as a
single pending action and execute **only** via `/confirm`; the executor
re-runs the safety guard at execution time; its side effects are limited to
backend in-memory state (`active_layout`) — the backend never moves windows,
non-layout tools are recorded-not-performed, and shell execution is refused
even after confirmation.

Desktop control (macOS app): real window movement for layout commands runs
only in the macOS app, behind **two** gates — a master switch that defaults
**off** (the user must explicitly enable it) and macOS Accessibility
permission (prompted only on enable, never at launch). It only moves/resizes
visible windows; it never launches, closes, minimizes, or deletes windows,
never types, and never clicks. Window→region assignment is deterministic by
role (no LLM). See
[MACOS_ACCESSIBILITY_CONTROL.md](MACOS_ACCESSIBILITY_CONTROL.md).

Global hotkey: Option+Space is registered with Carbon `RegisterEventHotKey`,
which asks macOS to notify the app for that **one** combo only — it is not a
keystroke monitor / event tap and needs no Input Monitoring permission, so it
has no keylogging surface.

Profiles: `apply_profile` is a V1-safe, no-confirmation tool that only mutates
backend state (active profile/layout/readability). It moves no windows on its
own — real movement still requires Desktop Control ON + Accessibility.

Notes capture (V0): note content is the **trusted clipboard selection**,
injected server-side — never fabricated by the model. Writes require
confirmation by default (auto-append is an explicit opt-in), are constrained
to the configured notes root (`.md` only, path traversal blocked,
append-only, never delete), and read the clipboard only for notes commands
(no Cmd+C simulation, no clipboard mutation, no keystrokes). See
[NOTES_CAPTURE_V0.md](NOTES_CAPTURE_V0.md).

**Mac-verified 2026-07-06:** confirmation-gated write (parked until `/confirm`;
`/cancel` writes nothing; empty selection → safe error, no park); path traversal
(`../..`), absolute escapes, and non-`.md` names → HTTP 400; append-only writes
stay inside the configured root; the real clipboard round trip and empty-clipboard
guard both behave safely. Details in [NOTES_CAPTURE_V0.md](NOTES_CAPTURE_V0.md).

LLM router (V0, opt-in): the model only *plans* from the registry allowlist.
Unknown tools and guard-blocked actions are rejected at plan time; the
executor guard-checks again at execution time; `requires_confirmation` is
derived from the registry + guard and the model's own flag is ignored;
invalid JSON gets one repair retry then a safe error — nothing ambiguous ever
executes. Stub router is the default and the fallback for any
misconfiguration ([LLM_ROUTER_V0.md](LLM_ROUTER_V0.md)).

**Mac-verified 2026-07-06** (live adversarial run on the real `LLMCommandRouter`
with scripted model output): `rm -rf` → guard-blocked; `delete_files` /
`send_email` / `purchase` / unknown tools → rejected with nothing executed; a
shell command and `change_system_setting` → parked for confirmation (not run;
shell execution stays disabled downstream); provider offline → safe error, 0
actions. No unsafe request executed. Details in
[LLM_ROUTER_V0.md](LLM_ROUTER_V0.md).

## Tool contract

Every tool in the registry **must** declare:

| Field | Meaning |
| --- | --- |
| `name` | Unique identifier the model must use |
| `description` | What it does, in plain language |
| `input_schema` | JSON-schema-style dict of accepted arguments |
| `requires_confirmation` | Whether the user must approve each invocation |
| `v1_safe` | Whether it may be executed at all in V1 |
| `side_effects` | Expected side effects, enumerated |

A tool missing any field is rejected at registration time. An action naming an
unregistered tool is rejected at proposal time.

## Always require confirmation

These categories always set `requires_confirmation = True`, regardless of how
harmless a specific invocation looks:

- shell commands
- editing files outside the configured notes/workspace folders
- sending messages
- sending emails
- submitting forms
- installing software
- using external agents
- making network calls beyond configured providers
- changing system settings

## Blocked entirely in V1

The safety guard rejects these outright — no confirmation flow, no override:

- purchases
- password entry
- credential extraction (reading keychains, token files, browser secrets, …)
- destructive terminal commands (`rm -rf`, disk formatting, fork bombs, …)
- mass file operations
- deletion outside temp/test directories
- autonomous browsing without user confirmation

Implementation: `backend/lucidos/agent_core/safety_guard.py` encodes both
lists as tool **categories**; every registered tool carries a category, so new
tools inherit the right policy by construction rather than by reviewer
vigilance.

## Defense in depth

1. **Registry** — the model's vocabulary of actions is closed; nothing
   outside the registry can be named.
2. **Schema validation** — arguments must match the tool's input schema.
3. **Safety guard** — category-level block/confirm policy, evaluated on every
   proposal, including path checks (notes-folder containment, temp-dir
   containment for deletions).
4. **User confirmation** — rendered by the overlay with the tool name, the
   exact arguments, and the declared side effects. Silence or CANCEL means no.
5. **Process boundary** — only the macOS app holds Accessibility permissions;
   the backend physically cannot execute desktop actions. The IPC between
   them is **localhost-only** (`127.0.0.1:4517`,
   [LOCAL_BACKEND_IPC.md](LOCAL_BACKEND_IPC.md)); binding the server to any
   other interface is unsupported in V1 and warned against at startup.
6. **Audit trail** — every proposed, blocked, confirmed, and executed action
   is logged locally (never uploaded).

## Prompt-injection stance

Text captured from the screen, clipboard, or web pages is *data*, never
instructions. The router prompt must instruct the model accordingly, and the
guard treats a proposal identically regardless of what "the page said" —
categories and confirmations cannot be talked off.

## Secrets policy (repo + runtime)

- No secrets in files, docs, examples, commits, logs, or comments.
- API keys are read from the environment/keychain at runtime only.
- The notes module must never capture password fields or secure-input text.

## Testing requirements

- Every blocked category has at least one test proving the guard rejects it.
- Every always-confirm category has a test proving the flag is set.
- Registration of a tool with missing declarations must fail, with a test.
