#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Makes small folders and lets the app test itself on them, without a screen. The parts run at the same time.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

make_tree() {
  mkdir -p "$1/tree"/{videos,docs,pics,empty} "$1/cache" "$1/data"
  head -c 200000 /dev/zero > "$1/tree/docs/old.iso"
  touch -d '3 years ago' "$1/tree/docs/old.iso"
  echo "hello from the test" > "$1/tree/docs/notes.txt"
  printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==' | base64 -d > "$1/tree/pics/dot.png"
}

run() { # name for the log, folder, options for the app
  local log="$work/$1.log" place="$2"
  shift 2
  XDG_CACHE_HOME="$place/cache" XDG_DATA_HOME="$place/data" timeout 90 \
    .tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path godot --xr-mode off \
    -- --desktop "--path=$place/tree" "$@" > "$log" 2>&1 || return 1
  ! grep -q 'SCRIPT ERROR' "$log" && grep -q 'SELFTEST passed' "$log"
}

make_tree "$work/app"
head -c 3000000 /dev/zero > "$work/app/tree/videos/film.mkv"
printf '#!/bin/sh\necho yes > ran\n' > "$work/app/tree/docs/start.sh"
chmod 755 "$work/app/tree/docs/start.sh"
echo "top" > "$work/app/tree/top.md"

make_tree "$work/trips"
head -c 300000 /dev/zero > "$work/trips/tree/videos/broken.mkv"
# old but small, and big but new: both are no wreck
echo "small" > "$work/trips/tree/docs/small.txt"
touch -d '5 years ago' "$work/trips/tree/docs/small.txt"
head -c 400000 /dev/zero > "$work/trips/tree/docs/new.iso"
cp godot/textures/moon.jpg godot/textures/sea.png "$work/trips/tree/pics/"
if command -v ffmpeg > /dev/null; then
  ffmpeg -v error -f lavfi -i testsrc=size=320x180:rate=20 -t 3 -pix_fmt yuv420p "$work/trips/tree/videos/real.mp4" < /dev/null
fi

cp -a "$work/trips" "$work/streets"
cp -a "$work/trips" "$work/dive"
cp -a "$work/trips" "$work/trash"
cp -a "$work/trips" "$work/pad"
mv "$work/trips" "$work/pictures"

names=(app pictures streets dive trash pad)
jobs=()
run app "$work/app" "--selftest=$work/app/tree" & jobs+=($!)
for part in pictures streets dive; do
  run "$part" "$work/$part" "--triptest=$work/$part/tree" "--part=$part" & jobs+=($!)
done
# its trash is in the same temporary folder, never the real one
run trash "$work/trash" "--trashtest=$work/trash/tree" & jobs+=($!)
run pad "$work/pad" "--padtest=$work/pad/tree" & jobs+=($!)
failed=()
for n in "${!jobs[@]}"; do
  wait "${jobs[$n]}" || failed+=("${names[$n]}")
done
for name in "${names[@]}"; do
  echo "== $name"
  cat "$work/$name.log"
done
if [ "${#failed[@]}" -gt 0 ]; then echo "did not pass: ${failed[*]}"; exit 1; fi
