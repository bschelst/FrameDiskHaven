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

Fly through your disk in VR. Every folder is a floating disc, every file is a block on it. The higher the block, the bigger the file.

**VR on the Steam Frame is the main focus of this app.** It also works great on a Steam Deck or a Steam Machine, on a normal screen with a controller or mouse and keyboard, but that is not the primary focus.

**Controls:** [VR controllers](#with-the-steam-vr-controllers), [controller or Steam Deck](#with-a-controller), [mouse and keyboard](#with-mouse-and-keyboard)

> **Note:** the download is still version 0.1.1. Step inside, Dive, Pictures, the weather, the trash, Sharpness, the normal controller and resizing panels are newer. They come in the next release, or [build it](#build-it) yourself.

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

Around you is a sea at night with moving clouds, a pirate ship with seven pirates on board and a few fish. One of them steers, the others mop the deck, drink, walk around or look at you through a spyglass. Every now and then lightning strikes the ship, with thunder. If bright flashes bother you, turn off the setting "Lightning". The setting "Moving background" stops all of it: the movement, the pirates, the fish and the lightning.

![The pirate ship under the moon](docs/photos/ship.jpg)

The weather tells how full the disk is. With a lot of free space it is a calm night. From three quarters full the wind picks up, and a disk that is nearly full gives you a storm with high waves, rain and more lightning. The small panel on your hand, or in the corner of the screen, shows the numbers.

## Places to go

**Step inside** makes you so small that you stand in the street between the blocks of this folder. They are as big as buildings then, with lights behind the windows and the name of the file on the wall.

![Between the files at night](docs/photos/street.jpg)

**Dive** takes you under the sea. There lie the biggest files that nobody changed for more than a year, as wrecks with a lamp. Point at one for its card, and "To its folder" brings you there. You can also pull yourself down until the water is above your head, and swim up to come out.

The fishing net with the cold blue light is your trash. Each chest in it is a file or folder that you threw away, here or in your file manager, and the sign tells how much space it still takes. The net shows the nine biggest. Point at a chest to see where it was and when you deleted it, and choose "Put it back" to return it. Did nobody write down where it was, then use your file manager. Under water the button "Trash" on the small panel brings you there, or Y on a normal controller, or F on the keyboard. The app never empties the trash.

![The trash as a net full of chests](docs/photos/trash.jpg)

Kelp, sea grass and anemones move there with the current, between coral, cannons and barrels. Swim to a treasure chest and it opens.

![Old files as wrecks on the bottom of the sea](docs/photos/wrecks.jpg)

**Pictures** in a folder come out of their blocks and float around you. Choose one to see it big. A video plays above its own block when you choose it, without sound. For that the system needs `ffmpeg`.

## First steps

1. Start the app. It reads your home folder first, for a big disk this can take a while.
2. The disc in the middle is the folder you are in. The discs around it are the folders inside it, the disc above it is the parent.
3. Point at a disc and choose it to go in: right trigger on the VR controllers, A on a normal controller, or a click. To go back up: A on the VR controllers, B on a normal controller, or Backspace.
4. Open a block to see what the file is. Its card has the buttons View, Run and Open with app.
5. The big wall is open when you start. Close or open it with B on the VR controllers, X on a normal controller, or Tab. It has the lists of biggest folders and files, search, bookmarks and settings. Choose a row and you fly to that file.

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
| Steam Frame controllers, or other VR controllers | [With the Steam VR controllers](#with-the-steam-vr-controllers) |
| Steam Deck, Steam Controller or any other normal controller | [With a controller](#with-a-controller) |
| Mouse and keyboard | [With mouse and keyboard](#with-mouse-and-keyboard) |

### With the Steam VR controllers

![The two Steam Frame controllers, with an arrow from every button to what it does](docs/photos/vr-controllers.jpg)

| Button | Left hand | Right hand |
|---|---|---|
| **Stick** | Move | Turn in steps, go up and down, scroll the panel you point at, or change the size of the panel you hold |
| **Trigger** | Open the block you touch | Choose, enter a folder, press a button |
| **Grip** | In the air: pull the world. On a block: open it. On a card or the big wall: move it | The same |
| **Both grips** | Scale and turn the world. On a card or the big wall: make it bigger or smaller | The same |
| **A** | | Parent folder |
| **B** | | Big wall on or off |
| **Menu** | | Big wall on or off |
| **View** | Big wall on or off | |
| **D-pad up** | Big wall on or off | |
| **D-pad down** | Reset the view | |

With your hands:

- Push a finger on a block to open it, push the lid to close it
- Hold grip or trigger on what floats above an open block to take it, let go while you throw
- Point at the card with the details and hold the right grip to move it, or take it with any hand that touches it. The next card comes at the same place, unless you could not see it there. Reset the view to forget that place
- The big wall moves the same way. To change the size of a card or the wall, hold it with one hand, take the grip of the other hand too, and pull your hands apart or together. Or hold it and push the right stick up or down

The small panel on your left hand has buttons for start folder, parent folder, back, wall, bookmark, reset view, Step inside, Dive and Pictures. On a normal screen it is in the bottom right corner. On controllers without a D-pad, X resets the view.

Every big panel has a **-** and a **+** in its upper right corner to make it smaller or bigger. They work with every controller and with the mouse. The app remembers the size of the wall and the cards, also after a reset of the view.

### With a controller

![A Steam Controller, with an arrow from every button to what it does](docs/photos/controller.jpg)

This is for a normal screen. The photo shows the Steam Controller from 2026, and the buttons of a Steam Deck do the same. Another controller works too. In Steam, pick a layout of the type "Gamepad". You aim with the cross in the middle of the screen. If you used the mouse last, the first press on A only shows that cross. Did you just move the mouse, then a press on the right stick or trackpad clicks there.

| Button | What it does |
|---|---|
| **Left stick** | Move. Press it once to go faster, until you let go of the stick |
| **Right stick** | Turn and aim. Press it to choose, the same as A |
| **Right trackpad** | Aim with your thumb, press it to choose, the same as A. Only on a Steam Deck or Steam Controller, with the standard layout of Steam |
| **R2** / **L2** | Zoom in / zoom out. On a panel: scroll. While you drag a panel: make it bigger or smaller |
| **R1** / **L1** | Go up / go down |
| **A** | Choose. Hold it on the upper edge of a card or the big wall to drag it |
| **B** | Close the card or the picture, step out, or come up. With nothing open: parent folder |
| **X** | Big wall on or off |
| **Y** | Step inside or out, under water: to the trash |
| **D-pad** | Up: dive or come up. Down: start folder. Left: back. Right: pictures on or off. On a panel, up and down do the same as R2 and L2 |
| **View** | Reset the view |
| **Menu** | Show this list in the app. Press View there to quit |

### With mouse and keyboard

| Key | What it does |
|---|---|
| **Click** | Choose. Drag a card or the big wall at its upper edge to move it |
| **Right mouse button** | Hold it to look around |
| **Wheel** | Zoom. On a panel: scroll. While you drag a panel: make it bigger or smaller |
| **W A S D** or arrows | Move. **Shift** goes faster |
| **Q** / **E** | Go down / go up |
| **Backspace** / **B** | Parent folder / back |
| **Home** | Start folder |
| **Tab** | Big wall on or off |
| **F** / **V** | Step inside or out (under water: to the trash) / dive or come up |
| **R** | Reset the view |
| **F11** | Full screen on or off |
| **Escape** | Close the card or the picture, step out, or come up. With nothing of that open: quit. In search: clear the text |

### Settings

Settings on the big wall has switches for vibration of the controllers, skin of the hands, darker edges while moving, sound, the moving background, the lightning, the weather and the pictures around you.

Under "Scan this place" you choose another disk or folder. "Enter other disks" also counts disks inside that place. There is also a battery saver, and "Fly into folders" turns the flying on or off.

On a screen there is also Sharpness. It starts at 4K. A value above what your screen has changes nothing. On a Steam Deck with a 4K television we measured 90 frames per second. Take a lower one to save power, or when the picture is not smooth.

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

### On a PC or Steam Deck

Download the `x86_64` AppImage, make it executable and start it. On a Steam Deck, do this in desktop mode and add the file to Steam as a non-Steam game. Add `-- --desktop` to skip VR, or `-- --path=/some/folder` to scan another folder.

## Good to know

- "Run" starts the file with all your rights. The app asks first, but it cannot tell you if a program is safe.
- "Open with app" needs an app on the headset that can show the file. A new Steam Frame has none for pictures, PDF or video. View shows pictures and text without one, for the others you can install an app from Flathub in desktop mode.
- "Open with app" uses `xdg-open`. Pictures, sound, video, plain text and PDF open at once. For every other type the app asks first.
- Files with more than one name (hard links) can be counted a bit wrong after a live update. A new scan makes it exact again.
- The app does not need root. Do not run it as root.
- The list of file names from the last scan is saved in `~/.cache/framediskhaven`, only readable for you. Delete that folder if you do not want it.

### Log files

The app writes down what you do and what goes wrong: folders and cards you open, files you start or move to the trash, settings, errors. The newest file is `~/.local/share/framediskhaven/logs/framediskhaven.log`. There are never more than 5 files of 5 MB, the oldest one goes away first.

The log stays on your computer, only your own user can read it. There are names of your files in it, so look at it first before you send it to somebody.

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

The pirates are made with MakeHuman, with clothes by punkduck, Elvaerwyn, Mindfront, culturalibre, Rehman Polanski and others. Some of the clothes are CC BY, so they are not under the MIT license. Their movements come from the motion capture database of Carnegie Mellon University (mocap.cs.cmu.edu, created with funding from NSF EIA-0196217). The whole list is in `godot/crew/LICENSE.txt`.

The fish is the Barramundi from the glTF Sample Assets of the Khronos Group, made by Microsoft and CC0 too (`godot/fish`).

The photos with the buttons are from Wikimedia Commons, we cut them and added the arrows and the text. They are not under the MIT license:

- [Steam Frame controllers](https://commons.wikimedia.org/wiki/File:Steam_Frame_controllers.jpg) by Davepape, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Our version `docs/photos/vr-controllers.jpg` has that same license
- [Steam Controller with Puck](https://commons.wikimedia.org/wiki/File:Steam_Controller_with_Puck.jpg) by Zenphia1, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Our version `docs/photos/controller.jpg` has that same license

The treasure chest, cannon, barrel, goblet, shell and stones are from Poly Haven, made by Rico Cilliers, James Ray Cock, Yann Kervran, Tina, Kuutti Siitonen and Kless Gyzen. The corals and the starfish are scans from Smithsonian Open Access. All of it is CC0, and the list is in `godot/reef/LICENSE.txt`.
