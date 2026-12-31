# Performance log

Measured on the laptop (Quadro M5000M, 8 threads), not on the headset.

- Scan of 799,000 files and folders on the project disk: 9.9 s with 2 low priority threads.
- Index of that scan: saved in 0.11 s, loaded in 0.13 s.
- City of `/usr` (670,000 files and folders) on a 1440 x 900 window: 0.9 ms GPU, 0.24 ms CPU for the drawing, 32 to 35 draw calls.

## What saves battery

- With the headset off, the app draws no 3D and only checks for changes once per second. A scan that is busy goes on until it is done.
- With the Steam menu in front, the app asks for the lowest refresh rate the headset has.
- "Battery saver" in the settings asks for a low refresh rate all the time.
- Live updates wait 3 seconds between two rounds, and up to 15 seconds when a folder keeps changing.
- The stars are one mesh and the sky is a very short shader, because the sky fills most of the screen.
- The big wall only does its work when it is open.

## To check on the headset

- Frame time in a full folder at each refresh rate.
- If foveation (less detail at the edge of your view) is really on and how much it helps.
- Battery use over 30 minutes, with and without "Battery saver".
- If the app gets the signals for "headset off" and "Steam menu open".

If it is too slow there, start with a lower render scale in "Battery saver". That is not built yet.
