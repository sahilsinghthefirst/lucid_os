"""`lucidos` CLI: inspect the layout presets and the safe tool registry.

This exists so humans (and CI) can see the exact action contract without a
Mac or a model. It performs no desktop actions.
"""

from __future__ import annotations

import argparse

from lucidos import __version__
from lucidos.agent_core import build_default_registry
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


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="lucidos",
        description="LucidOS backend inspector (no desktop actions).",
    )
    parser.add_argument("--version", action="version", version=__version__)
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("layouts", help="print available layout presets")
    sub.add_parser("tools", help="print the safe tool registry")

    args = parser.parse_args(argv)

    try:
        if args.command == "layouts":
            _print_layouts()
        elif args.command == "tools":
            _print_tools()
        else:
            _print_layouts()
            print()
            _print_tools()
    except BrokenPipeError:  # e.g. `lucidos tools | head`
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
