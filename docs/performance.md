<!-- Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven -->
# Performance log

Measured on the laptop (Quadro M5000M, 8 threads):

- Scan of 799,000 files and folders on the project disk: 9.9 s with 2 low priority threads.
- Index of that scan: saved in 0.11 s, loaded in 0.13 s.
- City of `/usr` (670,000 files and folders) on a 1440 x 900 window: 0.9 ms GPU, 0.24 ms CPU for the drawing, 32 to 35 draw calls. That was before the sea, the ship and the hands.

Measured on a Steam Frame, in VR, with the sea, the ship and the fish: 72 frames per second for about a minute after the start. Only the home folder, with nobody walking around in it.

## What saves battery

- With the headset off, the app draws no 3D and only checks for changes once per second. A scan that is busy goes on until it is done.
- With the Steam menu in front, the app asks for the lowest refresh rate the headset has.
- "Battery saver" in the settings asks for a low refresh rate all the time.
- Live updates wait 3 seconds between two rounds, and up to 15 seconds when a folder keeps changing.
- The sky and the sea fill most of the screen. Both are drawn as one mesh, without real lights or shadows.
- The big wall only does its work when it is open.

## To check on the headset

- Frame time in a full folder at each refresh rate, also while you look down at the sea.
- If foveation (less detail at the edge of your view) is really on and how much it helps.
- Battery use over 30 minutes, with and without "Battery saver".
- If the app gets the signals for "headset off" and "Steam menu open".

If it is too slow there, start with a lower render scale in "Battery saver". That is not built yet.
