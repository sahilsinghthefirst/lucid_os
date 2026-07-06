# LucidOS — Notes Capture V0

The first productivity feature: capture the text you've copied and append a
clean Markdown entry to a local note (Obsidian-friendly). Local-first,
explicit, and confirmation-gated.

## Flow

```text
copy some text  →  type "add this to notes"
  → overlay detects a notes command, reads the CLIPBOARD (only then), and
    sends /command {text, selection, source_app}
      empty clipboard → clear message, no network call
  → backend router → a notes-write action; the server injects the trusted
    selection as the note CONTENT (never the model), builds a no-write
    preview, and PARKS a pending write (confirmation required)
  → overlay shows the confirm card: tool, note filename, relative path,
    summary preview
  → Confirm → /confirm → NotesService.append writes the entry
     Cancel  → /cancel  → nothing written
  → result shows the relative note path + chars written
```

Clipboard is the only source in V0. Simulated selected-text copy (Cmd+C with
clipboard save/restore) is **deferred** — V0 never synthesizes keystrokes,
never mutates the clipboard, never types or clicks.

## Configuration

| Variable | Meaning | Default |
| --- | --- | --- |
| `LUCIDOS_NOTES_ROOT` | folder notes are written into | a labelled temp dev folder (`<tmp>/lucidos-dev-notes`) |
| `LUCIDOS_DEFAULT_NOTE` | default note filename | `LucidOS.md` |
| `LUCIDOS_NOTES_AUTO_APPEND` | write without confirmation (opt-in) | off |
| `LUCIDOS_NOTES_VAULT` | optional vault label | — |

If `LUCIDOS_NOTES_ROOT` is unset, notes go to a **clearly-labelled temporary
dev folder** and the dashboard warns (`configured: false`) so nothing lands
in a surprising place. `default_note` and `auto_append` are also settable at
runtime via `POST /notes/config`; `notes_root` is **not** settable via the
API (an endpoint that could redirect writes anywhere would be a footgun).

```bash
mkdir -p /tmp/lucidos-notes
LUCIDOS_NOTES_ROOT=/tmp/lucidos-notes LUCIDOS_DEFAULT_NOTE=Research.md \
  lucidos serve --host 127.0.0.1 --port 4517
```

## Path safety

All writes stay inside `notes_root` (`NotesService.safe_path`):

- only `.md` targets (extensionless names get `.md`; other extensions
  rejected)
- path traversal (`..`) and absolute escapes rejected
- parent dirs created only inside the root
- **append-only**: files are created if missing and appended to; never
  overwritten wholesale, **never deleted**

## Note format

Each capture appends a section:

```markdown
## 2026-07-06 09:00 — add this to notes

- **Source app:** Safari
- **Source:** [Title](https://example.com)
- **Command:** "add this to notes"

**Summary** (deterministic fallback summary)

<first sentence or two of the selection>

**Key points**

- <leading line / sentence>
- …

<details>
<summary>Original excerpt</summary>

> <the copied text>

</details>

**Tags:** #lucidos <!-- add tags -->
```

## Summarization

V0 uses a **deterministic fallback summarizer** (no LLM): it trims the text,
takes the first couple of sentences as the summary, and turns the leading
lines/sentences into key-point bullets. It is labelled "deterministic
fallback summary" so nobody mistakes it for model output. Tests never require
a live model. When an LLM provider is configured, a later version can swap in
model summarization behind the same interface.

## Tools

Registered, V1-safe, `NOTES_WORKSPACE` category, **all require confirmation**
by default: `capture_clipboard_to_note`, `append_markdown_note`,
`create_markdown_note`, `summarize_text_to_note` (plus the legacy
`capture_note`, now confirmation-gated). Each declares its input schema and
`side_effects = "writes Markdown inside the configured notes folder only"`.

## Endpoints

| Route | Purpose |
| --- | --- |
| `GET /notes/config` | current notes config (root, default, configured, auto_append) |
| `POST /notes/config` | set `default_note` and/or `auto_append` (validated) |
| `POST /notes/preview` | render a note entry from `{selection, note?, source_*}` **without writing** |
| `POST /command` (`selection`) | notes phrase + selection → parked write + preview |
| `POST /confirm` / `POST /cancel` | write / discard the parked note |

`/status` includes a `notes` block: `notes_root`, `default_note`,
`configured`, `notes_enabled`, `auto_append`, `is_default_root`,
`last_note_result`.

## Router phrases

Stub router recognizes (checked before profiles/layouts): "add this to
notes", "add this to (my) research notes", "add clipboard to notes",
"summarize this into notes", "make a concise note", "save this excerpt",
"create a note from this (selection)", "add this to lucidos notes". The LLM
router may also emit notes actions from flexible phrasing; its prompt forbids
inventing paths, putting content in arguments, or claiming a note was saved.

## Safety summary

- Note content is the **trusted clipboard selection**, injected server-side —
  never fabricated by the model.
- Writes are confirmation-gated by default (auto-append is explicit opt-in).
- Writes are constrained to `notes_root`, `.md` only, append-only, never
  delete.
- Clipboard is read only for notes commands, and only the current text — no
  Cmd+C simulation, no clipboard mutation, no keystrokes.
- The notes module never captures password fields or secure-input text
  (docs/SAFETY_MODEL.md) — it only reads whatever text is already on the
  clipboard when the user asks.

## Known limitations (V0)

- Clipboard-only capture; selected-text (simulated copy) deferred.
- Source title/URL are placeholders unless the caller provides them (no web
  scraping / no browser extension in V0).
- Deterministic summary only; LLM summarization is future work.
- One note write parked at a time (shares the single pending-action slot).

## Local Mac verification (2026-07-06, macOS 26.5 arm64)

Verified end-to-end on a real Mac — the whole flow is machine-checkable here
because the clipboard (`pbcopy`) and the note file are both real. **No code fix
was needed** (branch built clean; 200 pytest + 65 swift tests pass).

- **Backend (`LUCIDOS_NOTES_ROOT=/tmp/lucidos-notes LUCIDOS_DEFAULT_NOTE=Research.md`):**
  `GET /notes/config` and `/status.notes` report `configured: true`,
  `is_default_root: false`. `POST /command "add this to notes"` + a selection →
  `requires_confirmation: true`, `executed: false`, a `capture_clipboard_to_note`
  pending action, and a no-write preview (note, relative_path, deterministic
  summary, key points) — **no file yet**. `POST /confirm` → writes
  `/tmp/lucidos-notes/Research.md` with the documented Markdown (heading,
  timestamp, source app/placeholder, command, deterministic summary, key points,
  collapsed original excerpt, tags). `/status.notes.last_note_result` populated.
- **Cancel:** park then `POST /cancel` → nothing appended (entry count
  unchanged). **Append:** a second confirm appends a second entry (`created:
  false`).
- **Empty selection:** `POST /command` with `selection:""` → safe error, no
  pending, no write.
- **Path safety:** `default_note` / preview `note` of `../../etc/evil.md`,
  `../escape.md`, and non-`.md` `evil.txt` → **HTTP 400**, nothing escaped the
  root.
- **Full clipboard round trip (real `ClipboardService` + real system
  clipboard + real HTTPBackendClient + real OverlayState):** `pbcopy` a marker →
  "add this to notes" parks a confirm card carrying the note preview →
  `confirmPending` → "Appended to Research.md" and the marker is present in the
  file. **Empty clipboard** (`pbcopy </dev/null`) → no park, message "Clipboard
  is empty or not text — copy something first", file unchanged.
- **Unconfigured root:** without `LUCIDOS_NOTES_ROOT`, notes go to
  `<tmp>/lucidos-dev-notes`, `is_default_root: true`, `configured: false` — the
  dashboard warns and doesn't imply a real vault.
- **No regressions:** profile ("research/coding mode"), layout ("two column"),
  readability ("make this readable"), and dark-mode confirm all still route
  correctly with the notes-first router order; a notes phrase with no selection
  returns a safe error.

**Still manual (agent can't see the GUI):** the on-screen confirm-card preview
rendering and the dashboard notes panel were not eyeballed; the data they show
is decoded and verified above.
