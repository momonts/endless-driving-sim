#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
godot=${GODOT_BIN:-godot}
log=$(mktemp)
trap 'rm -f "$log"' EXIT

check_godot() {
  timeout -k 5 90 "$godot" --headless --path "$root/game" "$@" 2>&1 | tee "$log"
  if rg -q '(SCRIPT ERROR:|^ERROR:|^USER ERROR:)' "$log"; then
    return 1
  fi
}

"$root/scripts/build.sh" debug
(cd "$root/native" && cargo test --locked)
check_godot --editor --import
for test_script in "$root"/game/tests/*.gd; do
  check_godot --fixed-fps 120 --script "res://tests/${test_script##*/}"
done
