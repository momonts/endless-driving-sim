#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
profile=${1:-debug}
case "$profile" in
  debug) cargo_args=(); suffix=_debug ;;
  release) cargo_args=(--release); suffix= ;;
  *) printf 'Usage: %s [debug|release]\n' "$0" >&2; exit 2 ;;
esac
if [[ $(uname -sm) != 'Linux x86_64' ]]; then
  printf 'Use scripts/build.ps1 on Windows x64.\n' >&2
  exit 2
fi

cd "$root/native"
cargo build --locked "${cargo_args[@]}" --target-dir "$root/native/target"
install -m 755 "$root/native/target/$profile/libendless_driving.so" \
  "$root/game/native/libendless_driving$suffix.so"

# Load the extension during engine startup on a fresh checkout.
# Discovering it late in the first 4.7.2 headless editor scan can abort on exit.
extension_list="$root/game/.godot/extension_list.cfg"
if [[ ! -e "$extension_list" ]]; then
  mkdir -p "$(dirname "$extension_list")"
  printf '%s\n' 'res://native/driving.gdextension' > "$extension_list"
fi
