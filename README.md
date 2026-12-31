# FrameDiskHaven

Fly through your disk in VR. Every folder is a floating disc, every file is a tower on it. The higher the tower, the bigger the file. Made for the Steam Frame, and it also works on a normal screen with mouse and keyboard.

It never changes, moves or deletes your files, and it makes no network connections.
It's only a small app/project to remind me of the Jurassic Parc 3d file system browser, on this great Steam Frame device :)


## What it shows

- Biggest folders, biggest files, big files that nobody touched for a year, what changed this week, and space per file type. For the folder you are in, or for the whole scan.
- All details of a file when you click it: type, location, size, owner, rights, dates, and where it was downloaded from if your browser saved that.
- The content of a file. Text and pictures as they are, other files as bytes.
- Search on names, also when you leave letters out, and bookmarks.

Linux does not store who made a file. It stores who owns it, so that is what you see.

## Controls

In the headset:

- Right trigger: choose, enter a folder, press a button
- One grip: pull the world. Both grips: scale and turn it
- Left stick: move. Right stick: turn in steps, up and down, or scroll a panel you point at
- A: parent folder. B, menu or view: big wall on or off. Down on the left D-pad: reset the view
- On controllers without a D-pad, X resets the view
- The small panel sits on your left hand

On a screen:

- Click to choose, hold the right mouse button to look around, wheel to scale or scroll
- W A S D and Q E to move, Shift to go faster
- Backspace: parent folder. B: back. Tab: big wall on or off. R: reset the view. Escape: quit

## Install on the Steam Frame

The app starts on a Steam Frame with SteamOS 0.5.12 and runs at 72 frames per second there. That was a test of a few seconds, nobody has tried the controls in the headset yet.

There is no download yet, so build the package first, see below.

1. On the headset, turn on Developer Mode in Settings > System.
2. On your PC, start the SteamOS Devkit Client and pair it with the headset.
3. Unpack `FrameDiskHaven-0.1.0-linux-arm64.tar.gz`.
4. Choose Title Upload with that folder as Local Folder, `FrameDiskHaven` as Start Command, and `Steam Linux Runtime 3.0 ARM64 (Sniper)` as Runtime.

If the app does not start and the log says something about `GLIBC_2.34`, the runtime is too old for the Godot engine. Pick a newer Steam Linux Runtime for ARM64 in the list, or none.

Over SSH it works too. Unpack the file in your home folder on the headset and run:

```sh
steamos-add-to-steam ~/FrameDiskHaven-0.1.0-linux-arm64/FrameDiskHaven
```

Then open the properties of the shortcut in Steam and turn on the VR option. The icon and the covers for the library are in the folder [`assets`](assets) of this repository, not in the package. You can pick them as custom artwork: `library-capsule.png` (cover), `library-header.png` (wide cover), `library-hero.png` (background), `logo.png` and `icon-256.png`.

For a PC, unpack the `x86_64` file and start `./FrameDiskHaven`. Add `-- --desktop` to skip VR, or `-- --path=/some/folder` to scan another folder.

## Good to know

- "Run" starts the file with all your rights. The app asks first, but it cannot tell you if a program is safe.
- "Open with app" uses `xdg-open`. Pictures, sound, video, plain text and PDF open at once. For every other type the app asks first.
- Files with more than one name (hard links) can be counted a bit wrong after a live update. A new scan makes it exact again.
- The app does not need root. Do not run it as root.
- The list of file names from the last scan is saved in `~/.cache/framediskhaven`, only readable for you. Delete that folder if you do not want it.

## Build it

You need Rust and Python 3. The other tools go in the folder `.tools`:

```sh
rustup target add aarch64-unknown-linux-gnu x86_64-unknown-linux-gnu
python3 -m venv .tools/venv && .tools/venv/bin/pip install ziglang
cargo install cargo-zigbuild --root .tools
```

Put Godot 4.8 at `.tools/godot/Godot_v4.8-stable_linux.x86_64` and install its export templates. Then:

```sh
scripts/build.sh          # both versions, result in dist/
scripts/selftest.sh       # the app tests itself without a screen
cargo test -j 2           # tests of the Rust part
```

`scripts/make_art.py` draws the pictures in `assets` and the icon of the app again. It needs `fonttools` for Python and `rsvg-convert`.

`framediskhaven-cli FOLDER` prints the same rankings in a terminal.

## License

MIT, see `LICENSE`. The fonts, the Godot engine and the OpenXR vendors plugin have their own licenses. The font and plugin texts are next to those files, and a packed app has them all in `licenses/`.
