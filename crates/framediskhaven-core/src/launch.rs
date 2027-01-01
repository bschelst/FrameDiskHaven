// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Starts other programs. The only place that does. Files themselves only start after the user confirmed it.
//! No shell comes near a file name here.

use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdout, Command, ExitStatus, Stdio};
use std::time::{Duration, Instant};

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

/// After this time it is no failed start any more, just a program that ended.
const START_TIME: Duration = Duration::from_secs(20);

/// Starts the file itself, in its own folder. `failed` is called later, from another thread, when it went wrong.
pub fn run(path: &Path, failed: impl FnOnce(String) + Send + 'static) -> Result<(), CoreError> {
    if !can_run(path) {
        return Err(CoreError::NoLaunch("this file is not a program"));
    }
    let mut command = Command::new(path);
    if let Some(folder) = path.parent() {
        command.current_dir(folder);
    }
    start(command, path, move |status| failed(run_problem(status)))
}

/// Gives the file to the app that the system has for this type. `confirmed` says that the user got the
/// question. Checked here again, because the file can be different since the card was opened.
pub fn open(path: &Path, confirmed: bool, failed: impl FnOnce(String) + Send + 'static) -> Result<(), CoreError> {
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
    let path = path.to_path_buf();
    // asking which app it will be takes a moment, so not on the thread that draws
    std::thread::Builder::new()
        .name("fdh-open".into())
        .spawn(move || {
            if let Some(app) = terminal_app(&path) {
                return failed(format!("Only {app} can open this, and that needs a terminal. Use View here"));
            }
            let mut command = Command::new("xdg-open");
            command.arg(&path);
            let (tell, told) = std::sync::mpsc::channel();
            match start(command, &path, move |status| drop(tell.send(open_problem(status)))) {
                Err(_) => failed("Your system has no xdg-open, so it cannot open files".into()),
                Ok(()) => {
                    if let Ok(problem) = told.recv() {
                        failed(problem);
                    }
                }
            }
        })
        .map(drop)
        .map_err(|e| CoreError::io(Path::new("xdg-open"), e))
}

/// The name of the app for this file, when it only works in a terminal. That would start without any window.
fn terminal_app(path: &Path) -> Option<String> {
    let kind = ask_mime("filetype", path.as_os_str())?;
    let starter = ask_mime("default", kind.as_ref())?;
    // it comes from a settings file, so it may not walk to other folders
    if starter.contains('/') {
        return None;
    }
    let text = app_folders().iter().find_map(|dir| std::fs::read_to_string(dir.join(&starter)).ok())?;
    needs_terminal(&text).then(|| starter.trim_end_matches(".desktop").to_owned())
}

fn ask_mime(what: &str, about: &std::ffi::OsStr) -> Option<String> {
    let answer = Command::new("xdg-mime").args(["query", what]).arg(about).stdin(Stdio::null()).output().ok()?;
    let line = String::from_utf8(answer.stdout).ok()?.lines().next()?.trim().to_owned();
    (!line.is_empty()).then_some(line)
}

fn app_folders() -> Vec<PathBuf> {
    let set = |name: &str| std::env::var_os(name).filter(|v| !v.is_empty());
    let own = set("XDG_DATA_HOME")
        .map(PathBuf::from)
        .or_else(|| set("HOME").map(|home| Path::new(&home).join(".local/share")));
    let shared = set("XDG_DATA_DIRS").unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    own.into_iter().chain(std::env::split_paths(&shared)).map(|dir| dir.join("applications")).collect()
}

/// Only the first group counts, the later ones are extra actions.
fn needs_terminal(starter: &str) -> bool {
    starter
        .lines()
        .map(str::trim)
        .skip_while(|line| *line != "[Desktop Entry]")
        .skip(1)
        .take_while(|line| !line.starts_with('['))
        .filter_map(|line| line.split_once('='))
        .any(|(key, value)| key.trim() == "Terminal" && value.trim() == "true")
}

fn run_problem(status: ExitStatus) -> String {
    status.code().map_or_else(|| "The program crashed".into(), |code| format!("The program stopped with error {code}"))
}

/// The numbers are from the manual of xdg-open.
fn open_problem(status: ExitStatus) -> String {
    match status.code() {
        Some(2) => "Your system cannot find this file any more".into(),
        Some(3) => "Your system has no app for this kind of file".into(),
        Some(code) => format!("Your system could not open it (error {code})"),
        None => "Your system could not open it".into(),
    }
}

/// The ffmpeg that is busy with one video.
pub struct Decoder(Child);

impl Decoder {
    /// Does not wait for the end.
    pub fn kill(&mut self) {
        let _ = self.0.kill();
    }

    pub fn is_gone(&mut self) -> bool {
        !matches!(self.0.try_wait(), Ok(None))
    }
}

/// Real video files only. A play list could tell ffmpeg to read other files or even a website.
const VIDEO_KINDS: &str = "mov,matroska,webm,avi,mpeg,mpegts,mpegvideo,ogg,flv,asf,m4v,h264,hevc";

/// Small pictures of a video, one after the other until the end. Only reads the file.
pub(crate) fn decode_video(path: &Path, side: u32, per_second: u32) -> Result<(Decoder, ChildStdout), CoreError> {
    if !path.is_absolute() || !crate::film::is_video(path) {
        return Err(CoreError::NoPreview("not a video"));
    }
    if !std::fs::symlink_metadata(path).is_ok_and(|m| m.is_file()) {
        return Err(CoreError::NoPreview("not a normal file"));
    }
    // file: in front, else a name with a colon in it is read as a protocol
    let mut source = std::ffi::OsString::from("file:");
    source.push(path);
    let mut child = Command::new("ffmpeg")
        .args(["-nostdin", "-loglevel", "quiet", "-threads", "2"])
        // room for 8K. A strange file may not take all the memory
        .args(["-max_alloc", "268435456", "-max_pixels", "36000000"])
        .args(["-protocol_whitelist", "file", "-format_whitelist", VIDEO_KINDS, "-i"])
        .arg(source)
        .args(["-map", "0:v:0", "-an", "-sn", "-dn", "-threads", "1", "-filter_threads", "1", "-vf"])
        .arg(format!("fps={per_second},scale={side}:{side}:force_original_aspect_ratio=decrease"))
        .args(["-pix_fmt", "rgba", "-c:v", "pam", "-f", "image2pipe", "pipe:1"])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|_| CoreError::NoPreview("a moving picture needs ffmpeg, and your system does not have it"))?;
    match child.stdout.take() {
        Some(pictures) => Ok((Decoder(child), pictures)),
        None => {
            let _ = child.kill();
            let _ = child.wait();
            Err(CoreError::NoPreview("ffmpeg gives no pictures"))
        }
    }
}

fn start(mut command: Command, path: &Path, failed: impl FnOnce(ExitStatus) + Send + 'static) -> Result<(), CoreError> {
    let mut child = command
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| CoreError::io(path, e))?;
    // somebody has to wait for it, else it stays behind as a zombie
    let begin = Instant::now();
    let _ = std::thread::Builder::new().name("fdh-child".into()).spawn(move || {
        if let Ok(status) = child.wait() {
            if !status.success() && begin.elapsed() < START_TIME {
                failed(status);
            }
        }
    });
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
        assert!(run(&file, |_| ()).is_err());
        fs::set_permissions(&file, fs::Permissions::from_mode(0o700)).unwrap();
        // just written, so the kernel can say "text file busy" when another test forks now
        let started = (0..20).any(|_| {
            std::thread::sleep(std::time::Duration::from_millis(20));
            run(&file, |_| ()).is_ok()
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
        assert!(
            run(&link, |_| ()).is_err() && run(dir.path(), |_| ()).is_err() && run(Path::new("sh"), |_| ()).is_err()
        );
    }

    #[test]
    fn tells_when_a_program_fails() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("bad.sh");
        fs::write(&file, "#!/bin/sh\nexit 3\n").unwrap();
        fs::set_permissions(&file, fs::Permissions::from_mode(0o700)).unwrap();
        let (tell, told) = std::sync::mpsc::channel();
        let started = (0..20).any(|_| {
            std::thread::sleep(Duration::from_millis(20));
            let tell = tell.clone();
            run(&file, move |problem| tell.send(problem).unwrap()).is_ok()
        });
        assert!(started);
        assert_eq!(told.recv_timeout(Duration::from_secs(5)).unwrap(), "The program stopped with error 3");
    }

    #[test]
    fn knows_terminal_apps() {
        assert!(needs_terminal("# x\n[Desktop Entry]\nName=Vim\nTerminal=true\n"));
        assert!(needs_terminal("[Desktop Entry]\nTerminal = true"));
        assert!(!needs_terminal("[Desktop Entry]\nTerminal=false\n[Desktop Action x]\nTerminal=true\n"));
        assert!(!needs_terminal("Terminal=true") && !needs_terminal(""));
    }

    #[test]
    fn refuses_to_open_odd_things() {
        let dir = tempfile::tempdir().unwrap();
        let starter = dir.path().join("x.Desktop");
        fs::write(&starter, "[Desktop Entry]\nExec=false\n").unwrap();
        assert!(open(&starter, true, |_| ()).is_err());
        let script = dir.path().join("x.sh");
        fs::write(&script, "").unwrap();
        assert!(open(&script, false, |_| ()).is_err());
        let hidden = dir.path().join("notes.txt");
        fs::write(&hidden, "# hi\n[Desktop Entry]\nExec=false\n").unwrap();
        assert!(open_can_start(&hidden) && open(&hidden, false, |_| ()).is_err());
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
        assert!(open(Path::new("relative.txt"), true, |_| ()).is_err());
        assert!(open(&dir.path().join("none"), true, |_| ()).is_err());
    }
}
