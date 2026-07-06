import json
import threading
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

import pytest

from lucidos.agent_core import build_default_registry
from lucidos.agent_core.command_router import StubCommandRouter
from lucidos.agent_core.safety_guard import SafetyGuard
from lucidos.ipc import create_server
from lucidos.notes import NotesConfig, NotesPathError, NoteRequest, NotesService
from lucidos.notes.summarizer import summarize

AT = datetime(2026, 7, 6, 9, 0)


def _service(root: Path, **kw) -> NotesService:
    return NotesService(NotesConfig(notes_root=root, **kw))


# ---------------------------------------------------------------------------
# Path safety
# ---------------------------------------------------------------------------


def test_default_note_path_inside_root(tmp_path):
    svc = _service(tmp_path, default_note="Research.md")
    target = svc.safe_path(None)
    assert target.name == "Research.md"
    assert tmp_path.resolve() in target.resolve().parents


def test_appends_md_extension(tmp_path):
    assert _service(tmp_path).safe_path("log").name == "log.md"


@pytest.mark.parametrize("bad", ["../escape", "../../etc/passwd", "/etc/passwd"])
def test_path_traversal_blocked(tmp_path, bad):
    with pytest.raises(NotesPathError):
        _service(tmp_path).safe_path(bad)


def test_non_md_extension_rejected(tmp_path):
    with pytest.raises(NotesPathError, match="only .md"):
        _service(tmp_path).safe_path("note.txt")


def test_subdir_inside_root_allowed(tmp_path):
    target = _service(tmp_path).safe_path("sub/deep")
    assert target.name == "deep.md"
    assert tmp_path.resolve() in target.resolve().parents


def test_absolute_md_path_outside_root_rejected(tmp_path):
    outside = tmp_path.parent / "evil.md"
    with pytest.raises(NotesPathError):
        _service(tmp_path).safe_path(str(outside))


# ---------------------------------------------------------------------------
# Preview (never writes) + formatter
# ---------------------------------------------------------------------------


def test_preview_does_not_write(tmp_path):
    svc = _service(tmp_path, default_note="N.md")
    preview = svc.preview(
        NoteRequest(content="Hello world. Second sentence.", command="add this to notes"),
        now=AT,
    )
    assert not (tmp_path / "N.md").exists()  # no write
    assert preview.note == "N.md"
    assert preview.relative_path == "N.md"
    assert "2026-07-06 09:00" in preview.markdown
    assert "deterministic fallback summary" in preview.markdown
    assert "Original excerpt" in preview.markdown
    assert preview.summary


def test_preview_empty_content_raises(tmp_path):
    with pytest.raises(ValueError):
        _service(tmp_path).preview(NoteRequest(content="   "))


def test_formatter_contains_required_sections(tmp_path):
    md = _service(tmp_path).preview(
        NoteRequest(
            content="First point.\nSecond point.",
            command="save this excerpt",
            source_app="Safari",
            source_title="Docs",
            source_url="https://example.com",
        ),
        now=AT,
    ).markdown
    assert "## 2026-07-06 09:00 — save this excerpt" in md
    assert "**Source app:** Safari" in md
    assert "[Docs](https://example.com)" in md
    assert "**Summary**" in md
    assert "**Key points**" in md
    assert "First point." in md
    assert "**Tags:**" in md


def test_summarizer_is_deterministic_and_labelled():
    s = summarize("Alpha beta. Gamma delta. Epsilon.")
    assert s.method == "deterministic fallback summary"
    assert s.text.startswith("Alpha beta.")
    assert s.key_points  # at least one


# ---------------------------------------------------------------------------
# Append (writes)
# ---------------------------------------------------------------------------


def test_append_creates_file_inside_root(tmp_path):
    svc = _service(tmp_path, default_note="Research.md")
    result = svc.append(NoteRequest(content="one", command="add this to notes"), now=AT)
    target = tmp_path / "Research.md"
    assert target.exists()
    assert result["created"] is True
    assert result["relative_path"] == "Research.md"
    assert result["chars_written"] > 0
    assert "one" in target.read_text(encoding="utf-8")


def test_append_twice_appends(tmp_path):
    svc = _service(tmp_path, default_note="N.md")
    svc.append(NoteRequest(content="one"), now=AT)
    r2 = svc.append(NoteRequest(content="two"), now=AT)
    assert r2["created"] is False
    text = (tmp_path / "N.md").read_text(encoding="utf-8")
    assert "one" in text and "two" in text
    assert text.count("## 2026-07-06") == 2


def test_append_empty_content_raises(tmp_path):
    with pytest.raises(ValueError):
        _service(tmp_path).append(NoteRequest(content=""))


# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------


def test_config_from_env_uses_default_when_unset():
    config = NotesConfig.from_env({})
    assert config.is_default_root is True
    assert config.default_note == "LucidOS.md"
    assert config.to_dict()["configured"] is False


def test_config_from_env_reads_vars(tmp_path):
    config = NotesConfig.from_env(
        {
            "LUCIDOS_NOTES_ROOT": str(tmp_path),
            "LUCIDOS_DEFAULT_NOTE": "My.md",
            "LUCIDOS_NOTES_AUTO_APPEND": "true",
        }
    )
    assert config.notes_root == tmp_path
    assert config.default_note == "My.md"
    assert config.auto_append is True
    assert config.to_dict()["configured"] is True


# ---------------------------------------------------------------------------
# Router recognizes notes phrases
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    "text,tool",
    [
        ("add this to notes", "capture_clipboard_to_note"),
        ("add clipboard to notes", "capture_clipboard_to_note"),
        ("summarize this into notes", "summarize_text_to_note"),
        ("save this excerpt", "append_markdown_note"),
        ("create a note from this", "create_markdown_note"),
        ("add this to research notes", "append_markdown_note"),
    ],
)
def test_stub_router_recognizes_notes_phrases(text, tool):
    registry = build_default_registry()
    router = StubCommandRouter(registry, SafetyGuard(registry))
    response = router.route(text)
    assert response.actions
    assert response.actions[0].tool == tool
    assert response.requires_confirmation is True


def test_research_notes_beats_research_profile():
    registry = build_default_registry()
    router = StubCommandRouter(registry, SafetyGuard(registry))
    # "research notes" must capture, not apply the research profile.
    assert router.route("add this to research notes").actions[0].tool == (
        "append_markdown_note"
    )
    # But "research mode" still applies the profile.
    assert router.route("research mode").actions[0].tool == "apply_profile"


# ---------------------------------------------------------------------------
# LLM router allowlist includes notes tools, safety still applies
# ---------------------------------------------------------------------------


def test_notes_tools_are_v1_safe_and_require_confirmation():
    registry = build_default_registry()
    for name in (
        "capture_clipboard_to_note",
        "append_markdown_note",
        "create_markdown_note",
        "summarize_text_to_note",
    ):
        spec = registry.get(name)
        assert spec is not None
        assert spec.v1_safe is True
        assert spec.requires_confirmation is True


# ---------------------------------------------------------------------------
# Endpoints: /command + /confirm + /cancel + /notes/*
# ---------------------------------------------------------------------------


@pytest.fixture()
def server(tmp_path):
    env = {
        "LUCIDOS_NOTES_ROOT": str(tmp_path),
        "LUCIDOS_DEFAULT_NOTE": "Research.md",
    }
    srv = create_server(port=0, env=env)
    thread = threading.Thread(target=srv.serve_forever, daemon=True)
    thread.start()
    yield srv, tmp_path, f"http://127.0.0.1:{srv.server_address[1]}"
    srv.shutdown()
    srv.server_close()


def _post(url, payload):
    request = urllib.request.Request(
        url, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def _get(url):
    with urllib.request.urlopen(url, timeout=5) as response:
        return response.status, json.loads(response.read())


def test_status_includes_notes_fields(server):
    _, _, url = server
    _, body = _get(url + "/status")
    notes = body["notes"]
    assert notes["default_note"] == "Research.md"
    assert notes["configured"] is True
    assert notes["notes_enabled"] is True
    assert notes["last_note_result"] is None


def test_notes_config_endpoint(server):
    _, _, url = server
    _, body = _get(url + "/notes/config")
    assert body["notes"]["default_note"] == "Research.md"


def test_command_empty_selection_returns_safe_error_no_write(server):
    _, root, url = server
    _, body = _post(url + "/command", {"text": "add this to notes"})
    assert body["ok"] is False
    assert "copy some text" in body["message"].lower()
    assert body["pending_action"] is None
    assert not any(root.iterdir())  # nothing written


def test_command_notes_parks_pending_with_preview(server):
    _, root, url = server
    _, body = _post(
        url + "/command",
        {"text": "add this to notes", "selection": "A useful fact. Details.",
         "source_app": "Safari"},
    )
    assert body["requires_confirmation"] is True
    assert body["pending_action"]["tool"] == "capture_clipboard_to_note"
    assert body["preview"]["note"] == "Research.md"
    assert body["preview"]["summary"]
    assert not (root / "Research.md").exists()  # preview/park does not write


def test_confirm_writes_note_and_clears_pending(server):
    _, root, url = server
    _, cmd = _post(
        url + "/command",
        {"text": "add this to notes", "selection": "Capture me please."},
    )
    pending_id = cmd["pending_action"]["id"]
    status, confirm = _post(url + "/confirm", {"id": pending_id})
    assert status == 200 and confirm["ok"] is True
    assert confirm["executed"] is True
    target = root / "Research.md"
    assert target.exists()
    assert "Capture me please." in target.read_text(encoding="utf-8")
    # Pending cleared.
    status2, _ = _post(url + "/confirm", {"id": pending_id})
    assert status2 == 404
    _, st = _get(url + "/status")
    assert st["notes"]["last_note_result"]["relative_path"] == "Research.md"


def test_cancel_does_not_write(server):
    _, root, url = server
    _, cmd = _post(
        url + "/command",
        {"text": "save this excerpt", "selection": "do not write me"},
    )
    _post(url + "/cancel", {"id": cmd["pending_action"]["id"]})
    assert not (root / "Research.md").exists()


def test_preview_endpoint_does_not_write(server):
    _, root, url = server
    status, body = _post(
        url + "/notes/preview",
        {"selection": "Preview only.", "note": "Research.md"},
    )
    assert status == 200
    assert body["preview"]["note"] == "Research.md"
    assert not (root / "Research.md").exists()


def test_preview_endpoint_empty_selection_400(server):
    _, _, url = server
    status, body = _post(url + "/notes/preview", {"selection": "  "})
    assert status == 400
    assert body["ok"] is False


def test_preview_endpoint_traversal_blocked(server):
    _, _, url = server
    status, body = _post(
        url + "/notes/preview", {"selection": "x", "note": "../escape"}
    )
    assert status == 400
    assert "escape" in body["error"] or "note path" in body["error"]


def test_auto_append_writes_directly(tmp_path):
    env = {
        "LUCIDOS_NOTES_ROOT": str(tmp_path),
        "LUCIDOS_DEFAULT_NOTE": "Auto.md",
        "LUCIDOS_NOTES_AUTO_APPEND": "true",
    }
    srv = create_server(port=0, env=env)
    thread = threading.Thread(target=srv.serve_forever, daemon=True)
    thread.start()
    try:
        url = f"http://127.0.0.1:{srv.server_address[1]}"
        _, body = _post(
            url + "/command",
            {"text": "add this to notes", "selection": "auto appended"},
        )
        assert body["executed"] is True
        assert body["pending_action"] is None
        assert (tmp_path / "Auto.md").exists()
    finally:
        srv.shutdown()
        srv.server_close()
