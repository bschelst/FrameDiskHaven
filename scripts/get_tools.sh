#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Gets everything the build needs and puts it in .tools. Each download is checked.
# usage: scripts/get_tools.sh
set -euo pipefail
cd "$(dirname "$0")/.."
version=4.8
from="https://github.com/godotengine/godot/releases/download/$version-stable"
dl=.tools/dl
mkdir -p "$dl" .tools/godot .tools/bin

fetch() {
  local url="$1" sum="$2" to="$3"
  if [ ! -f "$to" ] || ! echo "$sum  $to" | sha256sum --check --status; then
    curl --fail --location --silent --show-error --retry 3 --proto '=https' --output "$to" "$url"
    echo "$sum  $to" | sha256sum --check
  fi
}

editor="Godot_v$version-stable_linux.x86_64"
if [ ! -x ".tools/godot/$editor" ]; then
  fetch "$from/$editor.zip" df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893 "$dl/godot.zip"
  unzip -qo "$dl/godot.zip" -d .tools/godot
fi
# with this file godot keeps its own things next to it, not in your home folder
touch .tools/godot/._sc_
templates=".tools/godot/editor_data/export_templates/$version.stable"
if [ ! -s "$templates/linux_release.arm64" ]; then
  fetch "$from/Godot_v$version-stable_export_templates.tpz" b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78 "$dl/templates.zip"
  mkdir -p "$templates"
  unzip -qoj "$dl/templates.zip" 'templates/version.txt' 'templates/linux_*' -d "$templates"
  rm "$dl/templates.zip"
fi

image=https://github.com/AppImage
fetch "$image/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage" ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 .tools/bin/appimagetool
chmod +x .tools/bin/appimagetool
fetch "$image/type2-runtime/releases/download/20251108/runtime-x86_64" 2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d .tools/bin/runtime-x86_64
fetch "$image/type2-runtime/releases/download/20251108/runtime-aarch64" 00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444 .tools/bin/runtime-aarch64

[ -x .tools/venv/bin/python ] || python3 -m venv .tools/venv
.tools/venv/bin/pip install --quiet --disable-pip-version-check ziglang==0.17.1
[ -x .tools/bin/cargo-zigbuild ] || cargo install cargo-zigbuild --locked --version 0.25.1 --root .tools --jobs 2
rustup target add aarch64-unknown-linux-gnu x86_64-unknown-linux-gnu
