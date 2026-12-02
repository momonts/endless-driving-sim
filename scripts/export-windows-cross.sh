#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
godot=${GODOT_BIN:-godot}
target=x86_64-pc-windows-gnu
export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=${CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER:-x86_64-w64-mingw32-gcc-posix}
stage="$root/dist/windows"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$stage"

version=$("$godot" --version)
[[ $version == 4.7.2.stable.* ]]
archive="$work/sdl.zip"
curl -fsSL https://github.com/libsdl-org/SDL/releases/download/release-3.4.22/SDL3-3.4.22-win32-x64.zip -o "$archive"
printf '%s  %s\n' 274a51d063f1e66dc4a529af80e52e5f9de382be3f045b84f0560d76b277f417 "$archive" | sha256sum -c -
unzip -p "$archive" SDL3.dll > "$root/game/native/SDL3.dll"
unzip -p "$archive" LICENSE.txt > "$stage/SDL3-LICENSE.txt"
"$root/scripts/build.sh" debug
"$godot" --headless --path "$root/game" --editor --import > "$work/import.log" 2>&1
if rg -n 'SCRIPT ERROR:|^ERROR:' "$work/import.log"; then
  exit 1
fi
(cd "$root/native" && cargo build --locked --target "$target" --release)
install -m 644 "$root/native/target/$target/release/endless_driving.dll" "$root/game/native/endless_driving.dll"
"$godot" --headless --path "$root/game" --export-release 'Windows x64' "$stage/EndlessDriving.exe" > "$work/export.log" 2>&1
if rg -n 'SCRIPT ERROR:|^ERROR:' "$work/export.log"; then
  exit 1
fi
engine=https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable
curl -fsSL "$engine/LICENSE.txt" -o "$stage/GODOT-LICENSE.txt"
curl -fsSL "$engine/COPYRIGHT.txt" -o "$stage/GODOT-COPYRIGHT.txt"
cp "$root/docs/asset-licenses.md" "$stage/ASSET-LICENSES.md"
cp "$root/docs/testing/wheel.md" "$stage/WHEEL-VALIDATION.md"
cp "$root/docs/windows-candidate.txt" "$stage/README.txt"
for file in EndlessDriving.exe EndlessDriving.pck endless_driving.dll SDL3.dll; do
  test -s "$stage/$file"
done
objdump -p "$stage/endless_driving.dll" > "$work/pe.txt"
rg 'gdext_rust_init' "$work/pe.txt"
(
  cd "$stage"
  sha256sum EndlessDriving.exe EndlessDriving.pck endless_driving.dll SDL3.dll > SHA256SUMS.txt
  python3 - "$root/dist/EndlessDriving-Windows-x64.zip" <<'PY'
import pathlib
import sys
import zipfile

with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
    for path in sorted(pathlib.Path(".").iterdir()):
        if path.is_file():
            archive.write(path, arcname=path.name)
PY
)
