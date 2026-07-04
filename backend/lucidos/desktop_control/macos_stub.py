"""Stubbed macOS desktop executor.

SAFETY NOTE: these functions are deliberate no-ops. The real implementations
live in the macOS app (Swift, Accessibility API / NSWorkspace) and only run
after the safety guard allows the action and any required user confirmation
has been given. Do not implement real automation here — the backend process
must remain physically unable to touch the desktop.

TODO(mac stage): replace each stub's docstring plan with the Swift-side
implementation and delete the corresponding stub once the IPC executor
bridge exists.
"""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class StubResult:
    """What a real executor would report back to the overlay."""

    ok: bool
    detail: str


class MacDesktopStub:
    """Records intended actions instead of performing them.

    Useful for tests and for dry-running the command-router loop end-to-end
    on Linux.
    """

    def __init__(self) -> None:
        self.calls: list[tuple[str, dict]] = []

    def _record(self, action: str, **kwargs: object) -> StubResult:
        self.calls.append((action, dict(kwargs)))
        return StubResult(ok=True, detail=f"[stub] {action} recorded, not executed")

    def set_window_frame(
        self, app: str, x: int, y: int, width: int, height: int
    ) -> StubResult:
        # Real impl: AXUIElement window position/size via Accessibility API.
        return self._record(
            "set_window_frame", app=app, x=x, y=y, width=width, height=height
        )

    def focus_window(self, app: str, window_title: str | None = None) -> StubResult:
        # Real impl: NSRunningApplication.activate + AXRaise.
        return self._record("focus_window", app=app, window_title=window_title)

    def open_app(self, app: str) -> StubResult:
        # Real impl: NSWorkspace.openApplication(at:).
        return self._record("open_app", app=app)

    def list_windows(self) -> StubResult:
        # Real impl: CGWindowListCopyWindowInfo (read-only).
        return self._record("list_windows")
