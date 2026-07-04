"""Desktop control: backend-side stubs only.

Real desktop execution belongs exclusively to the macOS app process (the
safety boundary is a process boundary — docs/ARCHITECTURE.md). Nothing in
this package may ever perform a real side effect.
"""

from lucidos.desktop_control.macos_stub import MacDesktopStub

__all__ = ["MacDesktopStub"]
