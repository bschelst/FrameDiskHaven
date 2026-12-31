#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Makes a small folder and lets the app test itself on it, without a screen.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/tree"/{videos,docs,pics,empty} "$work/cache" "$work/data"
head -c 3000000 /dev/zero > "$work/tree/videos/film.mkv"
head -c 200000 /dev/zero > "$work/tree/docs/old.iso"
touch -d '3 years ago' "$work/tree/docs/old.iso"
echo "hello from the test" > "$work/tree/docs/notes.txt"
printf '#!/bin/sh\necho yes > ran\n' > "$work/tree/docs/start.sh"
chmod 755 "$work/tree/docs/start.sh"
echo "top" > "$work/tree/top.md"
printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==' | base64 -d > "$work/tree/pics/dot.png"
XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" timeout 90 \
  .tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path godot --xr-mode off \
  -- --desktop "--path=$work/tree" "--selftest=$work/tree" 2>&1 | tee "$work/log"
if grep -q 'SCRIPT ERROR' "$work/log"; then echo "there were script errors"; exit 1; fi
grep -q 'SELFTEST passed' "$work/log"
