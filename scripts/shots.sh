#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Runs the app on a virtual screen, saves pictures and prints frame times.
# usage: scripts/shots.sh OUTPUT_FOLDER [FOLDER_TO_SCAN]
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(realpath -m "${1:?give an output folder}")"
mkdir -p "$out/config" "$out/cache"
# own config and cache, so the real settings stay as they are
XDG_CACHE_HOME="$out/cache" XDG_DATA_HOME="$out/config" \
  timeout 100 xvfb-run -a -s "-screen 0 1440x900x24" \
  .tools/godot/Godot_v4.8-stable_linux.x86_64 --path godot --xr-mode off --audio-driver Dummy \
  -- --desktop "--path=${2:-/usr}" "--shot=$out"
