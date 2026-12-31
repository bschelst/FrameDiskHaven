<!-- Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven -->
# Decisions

The choices that are not obvious from the code, and why.

- **View, open and run are in.** First I wanted it strictly read-only, but only looking at a name is not so useful. Starting programs lives in one file (`launch.rs`), never uses a shell, and "Run" always asks first. A test looks through our Rust code for the usual calls that start programs, write files or open a connection, and fails when one shows up in another file. The Godot scripts only write the settings file, that part has no test.
- **No Godot XR Tools.** We needed hands, a pointer, world grab, snap turn and a vignette. That is about 400 lines of our own, against 20 MB of addon. It also takes one unknown away on Godot 4.8.
- **Grabbing the world in place of teleport.** There is no floor to teleport to. You pull the world towards you, or click a disc to go there.
- **One Godot class.** I started with six in mind. They all share one tree and one queue, so they became `FrameDiskHaven`, with signals for everything that takes time.
- **Our own index format.** Fixed records, a checksum, and a check of every link on load. A test changes every byte of a file and it may never crash.
- **The vendors plugin only has the Linux files.** The Android parts are 40 MB that we do not use.
- **Live updates only for folders on screen.** Linux limits the number of watched folders.
