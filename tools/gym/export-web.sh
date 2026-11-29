#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT_BIN:-$HOME/.local/share/Ryko.GodotHub/godot-versions/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64}"
output="${1:-$root/build/gym}"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
project="$(mktemp -d)"
trap 'rm -rf "$project"' EXIT
rsync -a --exclude=.git --exclude=.godot --exclude=.scratch --exclude=.env --exclude='.env.*' --exclude=build --exclude=node_modules "$root/" "$project/"
python3 - "$project/project.godot" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
config = path.read_text()
config, count = re.subn(r'^run/main_scene=.*$', 'run/main_scene="res://tools/gym/movement_gym.tscn"', config, flags=re.MULTILINE)
if count != 1:
    raise SystemExit('Could not locate the project main scene setting')
path.write_text(config)
PY
"$godot" --headless --path "$project" --editor --import
"$godot" --headless --path "$project" --export-release Web "$output/index.html"
