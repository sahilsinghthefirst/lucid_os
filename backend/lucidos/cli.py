"""`lucidos` CLI: inspect the layout presets / safe tool registry, and run
the localhost IPC server for the macOS overlay.

It performs no desktop actions; `serve` only proposes actions over HTTP
(docs/LOCAL_BACKEND_IPC.md).
"""

from __future__ import annotations

import argparse

from lucidos import __version__
from lucidos.agent_core import build_default_registry
from lucidos.ipc import DEFAULT_HOST, DEFAULT_PORT, ROUTES, create_server
from lucidos.layout_engine import list_presets


def _print_layouts() -> None:
    print("Layout presets:")
    for preset in list_presets():
        print(f"\n  {preset.name}  (designed for {preset.designed_for_aspect})")
        print(f"    {preset.description}")
        for slot in preset.slots:
            r = slot.rect
            print(
                f"    - {slot.name}: x={r.x:.2f} y={r.y:.2f} "
                f"w={r.width:.2f} h={r.height:.2f}"
            )


def _print_tools() -> None:
    registry = build_default_registry()
    print("Registered tools:")
    for tool in registry.list_tools():
        confirm = "confirmation required" if tool.requires_confirmation else "no confirmation"
        safe = "V1-safe" if tool.v1_safe else "NOT V1-safe"
        print(f"\n  {tool.name}  [{tool.category.value}] ({safe}, {confirm})")
        print(f"    {tool.description}")
        print(f"    side effects: {'; '.join(tool.side_effects)}")


def _serve(host: str, port: int, verbose: bool) -> int:
    if host not in ("127.0.0.1", "localhost", "::1"):
        print(
            "WARNING: binding to a non-localhost address exposes the LucidOS\n"
            "command API to the network. This is UNSAFE and NOT the V1\n"
            "default. Only continue on a network you fully trust.\n"
        )
    server = create_server(host, port, verbose=verbose)
    bound_host, bound_port = server.server_address[0], server.server_address[1]
    print(f"lucidos-backend serving on http://{bound_host}:{bound_port}")
    status = server.router_status
    print(
        f"Router: {status.mode}"
        + (f" · {status.provider} · {status.model}" if status.provider else "")
        + f" ({status.detail})"
    )
    print("Routes:")
    for route in ROUTES:
        print(f"  {route}")
    # Flush so the startup banner (bind address + router status + routes) is
    # visible immediately even when stdout is redirected to a log/pipe;
    # serve_forever() otherwise blocks before Python flushes the buffer.
    print("Ctrl+C to stop.", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping.")
    finally:
        server.server_close()
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="lucidos",
        description="LucidOS backend inspector (no desktop actions).",
    )
    parser.add_argument("--version", action="version", version=__version__)
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("layouts", help="print available layout presets")
    sub.add_parser("tools", help="print the safe tool registry")
    serve = sub.add_parser(
        "serve", help="run the localhost IPC server for the macOS overlay"
    )
    serve.add_argument(
        "--host",
        default=DEFAULT_HOST,
        help=f"bind address (default {DEFAULT_HOST}; anything else is "
        "UNSAFE and not the V1 default)",
    )
    serve.add_argument(
        "--port", type=int, default=DEFAULT_PORT,
        help=f"bind port (default {DEFAULT_PORT})",
    )
    serve.add_argument(
        "--verbose", action="store_true", help="log each request"
    )

    args = parser.parse_args(argv)

    try:
        if args.command == "layouts":
            _print_layouts()
        elif args.command == "tools":
            _print_tools()
        elif args.command == "serve":
            return _serve(args.host, args.port, args.verbose)
        else:
            _print_layouts()
            print()
            _print_tools()
    except BrokenPipeError:  # e.g. `lucidos tools | head`
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
