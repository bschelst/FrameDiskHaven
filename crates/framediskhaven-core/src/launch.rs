//! Starts other programs. The only place that does, and only after the user confirmed it.
//! No shell comes near a file name here.

use std::path::Path;
use std::process::{Command, Stdio};

use rustix::fs::Access;

use crate::error::CoreError;

/// A normal file (not a link) with the right to execute it.
pub fn can_run(path: &Path) -> bool {
    path.is_absolute()
        && std::fs::symlink_metadata(path).is_ok_and(|m| m.is_file())
        && rustix::fs::access(path, Access::EXEC_OK).is_ok()
}

/// Only looked at or played by the app that opens them. For everything else we ask first, because a list of
/// types that can start something is never complete.
const PASSIVE: &[&str] = &[
    "png", "jpg", "jpeg", "gif", "webp", "bmp", "tif", "tiff", "avif", "heic", "mp3", "flac", "ogg", "oga", "opus",
    "wav", "m4a", "aac", "mp4", "m4v", "mkv", "webm", "mov", "avi", "mpg", "mpeg", "ogv", "txt", "md", "log", "csv",
    "pdf",
];
/// ELF, Windows program, script, old Office or MSI.
const PROGRAM_STARTS: &[&[u8]] = &[b"\x7fELF", b"MZ", b"#!", b"\xd0\xcf\x11\xe0"];
const STARTER_TEXT: &[u8] = b"[Desktop Entry]";

/// Name and content must both be harmless, the system can look at each of them.
pub fn open_can_start(path: &Path) -> bool {
    if path.is_dir() {
        return false;
    }
    let passive = path.extension().is_some_and(|e| PASSIVE.iter().any(|p| e.eq_ignore_ascii_case(p)));
    !passive || can_run(path) || crate::details::read_head(path).is_none_or(|head| looks_active(&head))
}

fn looks_active(head: &[u8]) -> bool {
    PROGRAM_STARTS.iter().any(|start| head.starts_with(start))
        || head.windows(STARTER_TEXT.len()).any(|w| w == STARTER_TEXT)
}

/// Starts the file itself, in its own folder.
pub fn run(path: &Path) -> Result<(), CoreError> {
    if !can_run(path) {
        return Err(CoreError::NoLaunch("this file is not a program"));
    }
    let mut command = Command::new(path);
    if let Some(folder) = path.parent() {
        command.current_dir(folder);
    }
    start(command, path)
}

/// Gives the file to the app that the system has for this type. `confirmed` says that the user got the
/// question. Checked here again, because the file can be different since the card was opened.
pub fn open(path: &Path, confirmed: bool) -> Result<(), CoreError> {
    // absolute, so a name that starts with a dash can never be read as an option
    if !path.is_absolute() || !std::fs::symlink_metadata(path).is_ok_and(|m| m.is_file() || m.is_dir()) {
        return Err(CoreError::NoLaunch("only normal files and folders can be opened"));
    }
    // these can hold a command, and some desktops just start them
    if path.extension().is_some_and(|e| e.eq_ignore_ascii_case("desktop")) {
        return Err(CoreError::NoLaunch("a starter file is not opened from here"));
    }
    if !confirmed && open_can_start(path) {
        return Err(CoreError::NoLaunch("this file can start a program, press Open again"));
    }
    let mut command = Command::new("xdg-open");
    command.arg(path);
    start(command, path)
}

fn start(mut command: Command, path: &Path) -> Result<(), CoreError> {
    let mut child = command
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| CoreError::io(path, e))?;
    // somebody has to wait for it, else it stays behind as a zombie
    let _ = std::thread::Builder::new().name("fdh-child".into()).spawn(move || child.wait());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn runs_only_programs() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("-odd; name $(x).sh");
        fs::write(&file, "#!/bin/sh\necho yes > made\n").unwrap();
        assert!(run(&file).is_err());
        fs::set_permissions(&file, fs::Permissions::from_mode(0o700)).unwrap();
        // just written, so the kernel can say "text file busy" when another test forks now
        let started = (0..20).any(|_| {
            std::thread::sleep(std::time::Duration::from_millis(20));
            run(&file).is_ok()
        });
        assert!(started);
        let made = dir.path().join("made");
        for _ in 0..100 {
            if made.exists() {
                break;
            }
            std::thread::sleep(std::time::Duration::from_millis(20));
        }
        assert!(made.exists());
        let link = dir.path().join("link");
        std::os::unix::fs::symlink(&file, &link).unwrap();
        assert!(run(&link).is_err() && run(dir.path()).is_err() && run(Path::new("sh")).is_err());
    }

    #[test]
    fn refuses_to_open_odd_things() {
        let dir = tempfile::tempdir().unwrap();
        let starter = dir.path().join("x.Desktop");
        fs::write(&starter, "[Desktop Entry]\nExec=false\n").unwrap();
        assert!(open(&starter, true).is_err());
        let script = dir.path().join("x.sh");
        fs::write(&script, "").unwrap();
        assert!(open(&script, false).is_err());
        let hidden = dir.path().join("notes.txt");
        fs::write(&hidden, "# hi\n[Desktop Entry]\nExec=false\n").unwrap();
        assert!(open_can_start(&hidden) && open(&hidden, false).is_err());
        for (name, content, asks) in [
            ("photo.PNG", "\u{fffd}PNG", false),
            ("notes.md", "hi", false),
            ("setup.EXE", "", true),
            ("game.apk", "PK", true),
            ("setup", "MZ", true),
            ("unknown.xyz", "hi", true),
            ("fake.txt", "MZ", true),
            ("fake.log", "#!/bin/sh", true),
        ] {
            let file = dir.path().join(name);
            fs::write(&file, content).unwrap();
            assert_eq!(open_can_start(&file), asks, "{name}");
        }
        assert!(!open_can_start(dir.path()) && open_can_start(&dir.path().join("gone.txt")));
        assert!(open(Path::new("relative.txt"), true).is_err());
        assert!(open(&dir.path().join("none"), true).is_err());
    }
}
