<!-- Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven -->
# FrameDiskHaven

[![Download](https://img.shields.io/github/v/release/bschelst/FrameDiskHaven?label=download&color=ffb02e)](https://github.com/bschelst/FrameDiskHaven/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/bschelst/FrameDiskHaven/total?color=ffb02e)](https://github.com/bschelst/FrameDiskHaven/releases)
[![Build](https://github.com/bschelst/FrameDiskHaven/actions/workflows/release.yml/badge.svg)](https://github.com/bschelst/FrameDiskHaven/actions/workflows/release.yml)
[![Written in Rust and GDScript](https://img.shields.io/badge/language-Rust%20%2B%20GDScript-555?logo=rust)](https://github.com/bschelst/FrameDiskHaven/tree/main/crates)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-555?logo=godotengine&logoColor=white)](https://github.com/bschelst/FrameDiskHaven/tree/main/godot)
[![OpenXR](https://img.shields.io/badge/VR-OpenXR-555)](https://www.khronos.org/openxr/)
[![Steam Frame and Linux](https://img.shields.io/badge/runs%20on-Steam%20Frame%20%7C%20Linux-555?logo=steam)](https://github.com/bschelst/FrameDiskHaven#install-on-the-steam-frame)
[![MIT license](https://img.shields.io/github/license/bschelst/FrameDiskHaven?color=555)](https://github.com/bschelst/FrameDiskHaven/blob/main/LICENSE)

Fly through your disk in VR. Every folder is a floating disc, every file is a tower on it. The higher the tower, the bigger the file. Made for the Steam Frame, and it also works on a normal screen with mouse and keyboard or a controller, so on a Steam Deck too.

**Controls:** [headset](#in-the-headset), [controller or Steam Deck](#with-a-controller), [mouse and keyboard](#with-mouse-and-keyboard)

This is a small app I created just to remind me of the 3D file system browser in Jurassic Park, now on this great Steam Frame device :) The one in the film was a real program, FSN (File System Navigator) from Silicon Graphics.

![Folders as discs with files as towers, above a sea at night](docs/photos/overview.jpg)

Looking around never changes a file. Only you can move one to the trash, one at a time, and the app always asks first. It makes no network connections.

## What it shows

- Biggest folders, biggest files, big files that nobody touched for a year, what changed this week, and space per file type. For the folder you are in, or for the whole scan.
- A picture inside the block for the types it knows: photo, film, music, PDF, code, archive, key, database and more.
- All details of a file when you open its block: type, location, size, owner, rights, dates, and where it was downloaded from if your browser saved that.
- The content of a file. Text and pictures as they are, other files as bytes.
- Search on names, also when you leave letters out, and bookmarks.

Linux does not store who made a file. It stores who owns it, so that is what you see.

![The card with all details of a photo](docs/photos/file-card.jpg)

Around you is a sea at night with moving clouds, a pirate ship and a few fish. Every now and then lightning strikes the ship, with thunder. If bright flashes bother you, turn off the setting "Lightning". The setting "Moving background" stops all of it: the movement, the fish and the lightning.

![The pirate ship under the moon](docs/photos/ship.jpg)

The weather tells how full the disk is. With a lot of free space it is a calm night. From three quarters full the wind picks up, and a disk that is nearly full gives you a storm with high waves, rain and more lightning. The small panel on your hand shows the numbers.

## Places to go

**Step inside** makes you so small that you stand in the street between the blocks of this folder. They are as big as buildings then, with lights behind the windows and the name of the file on the wall.

![Between the files at night](docs/photos/street.jpg)

**Dive** takes you under the sea. There lie the biggest files that nobody changed for more than a year, as wrecks with a lamp. Point at one for its card, and "To its folder" brings you there. You can also pull yourself down until the water is above your head, and swim up to come out.

Kelp, sea grass and anemones move there with the current, between coral, cannons and barrels. Swim to a treasure chest and it opens.

![Old files as wrecks on the bottom of the sea](docs/photos/wrecks.jpg)

**Pictures** in a folder come out of their blocks and float around you. Choose one to see it big. A video plays above its own block when you choose it, without sound. For that the system needs `ffmpeg`.

## First steps

1. Start the app. It reads your home folder first, for a big disk this can take a while.
2. The disc in the middle is the folder you are in. The discs around it are the folders inside it, the disc above it is the parent.
3. Point at a disc and choose it to go in: right trigger in the headset, A on a controller, or a click. To go back up: A in the headset, B on a controller, or Backspace.
4. Open a block to see what the file is. Its card has the buttons View, Run and Open with app.
5. Open the big wall: B in the headset, X on a controller, or Tab. It has the lists of biggest folders and files, search, bookmarks and settings. Choose a row and you fly to that file.

![The big wall with the biggest files](docs/photos/big-wall.jpg)

### Open a block with your hand

![A hand opens a block and the photo comes out](docs/photos/open-by-hand.jpg)

- Put your hand on a block. It lights up and you feel a short buzz.
- Push your finger on it. The lid opens and the card with the details comes up.
- Or take it with the grip or the trigger, then the lid goes with your hand. Let go to get the card.
- Push the open lid down or to you with your fingers to close it, no button needed. Taking the block again works too.
- Is the block too small to touch? Take the world with both grips and pull it bigger first.

You can also point at a block from far away and pull the right trigger.

### Clean up by hand

1. Open a block and take what floats above it, with the grip or the trigger.
2. Throw it in the sea. It floats there and the card asks if this file may go to the trash.
3. Yes: it sinks and the file is in the trash. No: it flies back into its block.

It is always one file, and every file needs its own yes. Folders cannot go. Changed your mind while it is in your hand? Put it back slowly above the block, or drop it at your feet.

After a yes the card stays open with "Put it back". Later you find the file in the trash of your file manager, like Dolphin. The app never empties the trash, so the space on your disk only comes free when you do that yourself. A disk without a trash that you may use gives a message, and the file stays where it is.

With a mouse, or for a block that is too far away, the card has the button "Move to trash". It asks the same question.

## Controls

| You have | Go to |
|---|---|
| Steam Frame or another headset | [In the headset](#in-the-headset) |
| Steam Deck, Steam Controller or any other controller | [With a controller](#with-a-controller) |
| Mouse and keyboard | [With mouse and keyboard](#with-mouse-and-keyboard) |

### In the headset

![The two Steam Frame controllers, with an arrow from every button to what it does](docs/photos/headset-controllers.jpg)

| Button | Left hand | Right hand |
|---|---|---|
| **Stick** | Move | Turn in steps, go up and down, scroll the panel you point at |
| **Trigger** | Open the block you touch | Choose, enter a folder, press a button |
| **Grip** in the air | Pull the world | Pull the world |
| **Both grips** | Scale and turn the world | Scale and turn the world |
| **A** | | Parent folder |
| **Menu** / **View** | View: big wall on or off | Menu: big wall on or off |
| **B** | | Big wall on or off |
| **D-pad** | Up: big wall on or off. Down: reset the view | |

With your hands:

- Push a finger on a block to open it, push the lid to close it
- Hold grip or trigger on what floats above an open block to take it, let go while you throw
- Point at the card with the details and hold the right grip to move it, or take it with any hand that touches it. It stays there until you reset the view

The small panel on your left hand has buttons for the parent folder, the wall, Step inside, Dive and Pictures. On controllers without a D-pad, X resets the view.

### With a controller

![A Steam Controller, with an arrow from every button to what it does](docs/photos/controller.jpg)

This is for a normal screen. The photo shows the Steam Controller from 2026, and the buttons of a Steam Deck do the same. Another controller works too. In Steam, pick a layout of the type "Gamepad". You aim with the cross in the middle of the screen. Did you use the mouse last, then the first A only shows that cross.

| Button | What it does |
|---|---|
| **Left stick** | Move. Press it once to go faster, until you let go of the stick |
| **Right stick** | Turn and aim. Press it to reset the view |
| **R2** / **L2** | Zoom in / zoom out. On a panel: scroll |
| **R1** / **L1** | Go up / go down |
| **A** | Choose. Hold it on the upper edge of a card to drag that card |
| **B** | Close the card or the picture, step out, or come up. With nothing open: parent folder |
| **X** | Big wall on or off |
| **Y** | Step inside or out |
| **D-pad** | Up: dive or come up. Down: start folder. Left: back. Right: pictures on or off. On a panel, up and down scroll |
| **View** | Bookmark this folder, or take the bookmark away |
| **Menu** | Show this list in the app. Press View there to quit |

### With mouse and keyboard

| Key | What it does |
|---|---|
| **Click** | Choose. Drag a card at its upper edge to move it |
| **Right mouse button** | Hold it to look around |
| **Wheel** | Zoom. On a panel: scroll |
| **W A S D** or arrows | Move. **Shift** goes faster |
| **Q** / **E** | Go down / go up |
| **Backspace** / **B** | Parent folder / back |
| **Home** | Start folder |
| **Tab** | Big wall on or off |
| **F** / **V** | Step inside or out / dive or come up |
| **R** | Reset the view |
| **Escape** | Quit |

### Settings

Settings on the big wall has switches for vibration of the controllers, skin of the hands, darker edges while moving, sound, the moving background, the lightning, the weather and the pictures around you.

## Install on the Steam Frame

Version 0.1.0 ran in VR at 72 frames per second on a Steam Frame with SteamOS 0.5.12. With a low battery we saw 36.

Download `FrameDiskHaven-0.1.1-aarch64.AppImage` from the [releases page](https://github.com/bschelst/FrameDiskHaven/releases).

1. Put the file in your home folder on the headset, for example with `scp`, or download it in the browser of desktop mode.
2. Open a terminal on the headset, or log in with SSH, and run:

```sh
chmod +x ~/FrameDiskHaven-0.1.1-aarch64.AppImage
steamos-add-to-steam ~/FrameDiskHaven-0.1.1-aarch64.AppImage
```

3. Open the properties of the shortcut in Steam and turn on the VR option. The icon and the covers for the library are in the folder [`assets`](assets) of this repository, not in the package. You can pick them as custom artwork: `library-capsule.png` (cover), `library-header.png` (wide cover), `library-hero.png` (background), `logo.png` and `icon-256.png`.

### With the SteamOS Devkit Client

1. On the headset, turn on Developer Mode in Settings > System.
2. On your PC, start the SteamOS Devkit Client and pair it with the headset.
3. Unpack `FrameDiskHaven-0.1.1-linux-arm64.tar.gz`.
4. Choose Title Upload with that folder as Local Folder, `FrameDiskHaven` as Start Command, and `Steam Linux Runtime 3.0 ARM64 (Sniper)` as Runtime.

If the app does not start and the log says something about `GLIBC_2.34`, the runtime is too old for the Godot engine. Pick a newer Steam Linux Runtime for ARM64 in the list, or none.

### On a PC

Download the `x86_64` AppImage, make it executable and start it. Add `-- --desktop` to skip VR, or `-- --path=/some/folder` to scan another folder.

## Good to know

- "Run" starts the file with all your rights. The app asks first, but it cannot tell you if a program is safe.
- "Open with app" needs an app on the headset that can show the file. A new Steam Frame has none for pictures, PDF or video. View shows pictures and text without one, for the others you can install an app from Flathub in desktop mode.
- "Open with app" uses `xdg-open`. Pictures, sound, video, plain text and PDF open at once. For every other type the app asks first.
- Files with more than one name (hard links) can be counted a bit wrong after a live update. A new scan makes it exact again.
- The app does not need root. Do not run it as root.
- The list of file names from the last scan is saved in `~/.cache/framediskhaven`, only readable for you. Delete that folder if you do not want it.

## Build it

You need Rust from [rustup](https://rustup.rs), a C compiler, Python 3 with `venv`, `curl` and `unzip`. The first script gets the other tools, like Godot 4.8, and puts them in the folder `.tools`. That is a download of 1.4 GB.

```sh
scripts/get_tools.sh
scripts/build.sh          # both versions, result in dist/
scripts/appimage.sh       # the same as AppImage
scripts/selftest.sh       # the app tests itself without a screen, with ffmpeg also the video
cargo test -j 2           # tests of the Rust part
```

`scripts/make_art.py` draws the pictures in `assets` and the icon of the app again. It needs `fonttools` for Python and `rsvg-convert`.

`scripts/make_sea.py`, `scripts/make_icons.py`, `scripts/make_thunder.py`, `scripts/make_rain.py` and `scripts/make_deep.py` do the same for the waves, the pictures in the blocks, and the sound of the thunder, the rain and the water. `scripts/make_reef.py` draws the leaves, the coins and the light on the bottom of the sea.

`framediskhaven-cli FOLDER` prints the same rankings in a terminal.

## License

MIT, see `LICENSE`. The fonts, the Godot engine and the OpenXR vendors plugin have their own licenses. The font and plugin texts are next to those files, and a packed app has them all in `licenses/`.

The moon is made with the CGI Moon Kit of NASA's Scientific Visualization Studio (`godot/textures`).

The hands come from Godot XR Tools, made by Miodrag Sejic with MakeHuman and given away under CC0 (`godot/hands`).

The ship is Dutch Ship Large 02 from Poly Haven, made by James Ray Cock, Rico Cilliers and Nicolò Zubbini, also CC0 (`godot/ship`).

The fish is the Barramundi from the glTF Sample Assets of the Khronos Group, made by Microsoft and CC0 too (`godot/fish`).

The photos with the buttons are from Wikimedia Commons, we cut them and added the arrows and the text. They are not under the MIT license:

- [Steam Frame controllers](https://commons.wikimedia.org/wiki/File:Steam_Frame_controllers.jpg) by Davepape, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Our version `docs/photos/headset-controllers.jpg` has that same license
- [Steam Controller with Puck](https://commons.wikimedia.org/wiki/File:Steam_Controller_with_Puck.jpg) by Zenphia1, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Our version `docs/photos/controller.jpg` has that same license

The treasure chest, cannon, barrel, goblet, shell and stones are from Poly Haven, made by Rico Cilliers, James Ray Cock, Yann Kervran, Tina, Kuutti Siitonen and Kless Gyzen. The corals and the starfish are scans from Smithsonian Open Access. All of it is CC0, and the list is in `godot/reef/LICENSE.txt`.
