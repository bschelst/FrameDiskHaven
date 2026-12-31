#!/usr/bin/env bash
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Makes one file of each packed app in dist/. Run scripts/build.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
for arch in x86_64 arm64; do
  from="dist/FrameDiskHaven-$version-linux-$arch"
  [ -x "$from/FrameDiskHaven" ] || { echo "$from is not there, run scripts/build.sh" >&2; exit 1; }
  dir="$work/$arch"
  mkdir -p "$dir/usr/lib"
  cp -r "$from" "$dir/usr/lib/framediskhaven"
  cp assets/icon-256.png "$dir/framediskhaven.png"
  ln -s framediskhaven.png "$dir/.DirIcon"
  cat > "$dir/framediskhaven.desktop" <<'END'
[Desktop Entry]
Type=Application
Name=FrameDiskHaven
Comment=Fly through your disk in VR
Exec=FrameDiskHaven
Icon=framediskhaven
Categories=Utility;
Terminal=false
END
  cat > "$dir/AppRun" <<'END'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/usr/lib/framediskhaven/FrameDiskHaven" "$@"
END
  chmod 755 "$dir/AppRun"
  machine=x86_64
  [ "$arch" = arm64 ] && machine=aarch64
  out="FrameDiskHaven-$version-$machine.AppImage"
  # extract-and-run, because a build server has no fuse
  ARCH="$machine" .tools/bin/appimagetool --appimage-extract-and-run --no-appstream \
    --runtime-file ".tools/bin/runtime-$machine" "$dir" "dist/$out" > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
  (cd dist && sha256sum "$out" > "$out.sha256")
done
ls -lh dist/*.AppImage
