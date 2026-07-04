#!/usr/bin/env bash
# Quick Linux-safe sanity check: install dev deps, run tests, show the CLI.
set -euo pipefail
cd "$(dirname "$0")/.."

python3 -m pip install -e ".[dev]" --quiet
python3 -m pytest backend/tests -q
python3 -m lucidos.cli tools >/dev/null && echo "CLI OK"
