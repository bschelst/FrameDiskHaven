#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Builds the native library and packs the app.
# usage: scripts/build.sh [x86_64|arm64|all] [--no-pack]
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
what="${1:-all}"
pack="${2:-}"
case "$what:$pack" in
  x86_64: | arm64: | all: | x86_64:--no-pack | arm64:--no-pack | all:--no-pack) ;;
  *) echo "usage: scripts/build.sh [x86_64|arm64|all] [--no-pack]" >&2; exit 2 ;;
esac
godot="$root/.tools/godot/Godot_v4.8-stable_linux.x86_64"
# the runtime on the Frame is Sniper (Debian 11), so nothing newer than this
glibc=2.31
export PATH="$root/.tools/bin:$root/.tools/venv/bin:$PATH"
export CARGO_BUILD_JOBS=2

build() {
  local arch="$1" target="$2"
  cargo zigbuild --release --target "$target.$glibc" -p framediskhaven-godot -p framediskhaven-cli
  install -D "target/$target/release/libframediskhaven_godot.so" "godot/bin/$arch/libframediskhaven_godot.so"
}

pack() {
  local arch="$1" target="$2" version name out
  version="$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)"
  name="FrameDiskHaven-$version-linux-$arch"
  out="dist/$name"
  rm -rf "$out"
  mkdir -p "$out"
  "$godot" --headless --path godot --export-release "Linux $arch" "$root/$out/FrameDiskHaven" > "dist/$arch.log" 2>&1 || true
  # godot gives no useful exit code when something is missing, so look at the files
  if [ ! -s "$out/FrameDiskHaven" ] || [ ! -s "$out/libframediskhaven_godot.so" ] || ! compgen -G "$out/libgodotopenxrvendors*.so" > /dev/null || grep -q 'SCRIPT ERROR\|ERROR: Failed' "dist/$arch.log"; then
    cat "dist/$arch.log" >&2
    exit 1
  fi
  install "target/$target/release/framediskhaven-cli" "$out/"
  cp README.md LICENSE "$out/"
  mkdir -p "$out/licenses"
  cp godot/fonts/OFL.txt "$out/licenses/font-Saira-OFL.txt"
  cp godot/fonts/OFL-IBMPlexMono.txt "$out/licenses/"
  cp godot/hands/LICENSE.txt "$out/licenses/hands-CC0.txt"
  cp godot/ship/LICENSE.txt "$out/licenses/ship-CC0.txt"
  cp godot/fish/LICENSE.txt "$out/licenses/fish-CC0.txt"
  cp godot/reef/LICENSE.txt "$out/licenses/reef-CC0.txt"
  cp godot/crew/LICENSE.txt "$out/licenses/crew.txt"
  cp godot/addons/godotopenxrvendors/licenses/* "$out/licenses/"
  python3 scripts/rust_licenses.py "$out/licenses/Rust.txt"
  "$godot" --headless --script "$root/scripts/engine_license.gd" -- "$root/$out/licenses/Godot.txt" > /dev/null 2>&1
  [ -s "$out/licenses/Godot.txt" ] || { echo "the engine license is missing" >&2; exit 1; }
  tar -C dist -czf "dist/$name.tar.gz" "$name"
  (cd dist && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256")
}

for arch in x86_64 arm64; do
  [ "$what" = all ] || [ "$what" = "$arch" ] || continue
  target=x86_64-unknown-linux-gnu
  [ "$arch" = arm64 ] && target=aarch64-unknown-linux-gnu
  build "$arch" "$target"
done
[ "$pack" = --no-pack ] && exit 0
"$godot" --headless --path godot --import > /dev/null 2>&1 || true
for arch in x86_64 arm64; do
  [ "$what" = all ] || [ "$what" = "$arch" ] || continue
  target=x86_64-unknown-linux-gnu
  [ "$arch" = arm64 ] && target=aarch64-unknown-linux-gnu
  pack "$arch" "$target"
done
ls -lh dist/*.tar.gz
