#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
godot --headless --path "$ROOT_DIR/game" --import >/dev/null 2>&1 || true
godot --headless --path "$ROOT_DIR/game" res://tests/TestRunner.tscn
