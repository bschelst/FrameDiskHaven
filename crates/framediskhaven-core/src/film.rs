// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Small moving pictures of a video, without sound. The ffmpeg of the system decodes them in its own process,
//! so a strange file can not crash the app.

use std::io::{BufRead, BufReader, Read};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender, TryRecvError};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use crate::class::FileClass;
use crate::error::CoreError;
use crate::launch::{self, Decoder};
use crate::scan::lower_priority;

/// The longest side of a picture.
pub const SIDE: u32 = 480;
pub const PER_SECOND: u32 = 20;
/// A few ready is enough. When nobody takes them the decoder waits by itself.
const READY: usize = 3;
const LONGEST_LINE: u64 = 64;

#[derive(Debug, PartialEq, Eq)]
pub struct Frame {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

#[derive(Debug, PartialEq, Eq)]
pub enum Next {
    Frame(Frame),
    NotYet,
    /// It stopped. The text is empty when it just came to the end.
    Ended(String),
}

/// A video that plays. Dropping it stops the decoder.
pub struct Film {
    frames: Receiver<Result<Frame, String>>,
    decoder: Arc<Mutex<Option<Decoder>>>,
    stop: Arc<AtomicBool>,
}

impl Film {
    /// Comes back at once. Everything that can wait on the disk happens on an other thread.
    pub fn start(path: PathBuf) -> Self {
        let (out, frames) = sync_channel(READY);
        let decoder = Arc::new(Mutex::new(None));
        let stop = Arc::new(AtomicBool::new(false));
        let (mine, quit) = (decoder.clone(), stop.clone());
        // when the thread does not start the channel closes, and that looks like the end of the film
        let _ = std::thread::Builder::new().name("fdh-film".into()).spawn(move || {
            lower_priority();
            if let Err(problem) = play(&path, &mine, &quit, &out) {
                let _ = out.try_send(Err(problem));
            }
            drop(out);
            finish(&mine);
        });
        Self { frames, decoder, stop }
    }

    pub fn next(&self) -> Next {
        match self.frames.try_recv() {
            Ok(Ok(frame)) => Next::Frame(frame),
            Ok(Err(problem)) => Next::Ended(problem),
            Err(TryRecvError::Empty) => Next::NotYet,
            Err(TryRecvError::Disconnected) => Next::Ended(String::new()),
        }
    }
}

impl Drop for Film {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Release);
        if let Some(decoder) = self.decoder.lock().unwrap_or_else(PoisonError::into_inner).as_mut() {
            decoder.kill();
        }
    }
}

pub fn is_video(path: &Path) -> bool {
    path.file_name().is_some_and(|n| FileClass::of_name(std::os::unix::ffi::OsStrExt::as_bytes(n)) == FileClass::Video)
}

fn play(
    path: &Path,
    slot: &Mutex<Option<Decoder>>,
    stop: &AtomicBool,
    out: &SyncSender<Result<Frame, String>>,
) -> Result<(), String> {
    let mut first = true;
    loop {
        let (decoder, pictures) = launch::decode_video(path, SIDE, PER_SECOND).map_err(|e| e.to_string())?;
        *slot.lock().unwrap_or_else(PoisonError::into_inner) = Some(decoder);
        let mut pictures = BufReader::new(pictures);
        let mut count = 0;
        // asked after the slot is filled: then either we see the stop, or drop() sees the decoder
        loop {
            if stop.load(Ordering::Acquire) {
                return Ok(());
            }
            match read_frame(&mut pictures) {
                Ok(Some(frame)) => {
                    count += 1;
                    if out.send(Ok(frame)).is_err() {
                        return Ok(());
                    }
                }
                Ok(None) if count > 0 || !first => break,
                _ => return Err("This video cannot be shown".into()),
            }
        }
        // Again from the begin. ffmpeg can do that too, but with half a file it then goes round for ever without
        // one picture. And for a very short one it is not worth to start a process each time.
        if count < PER_SECOND {
            return Ok(());
        }
        first = false;
        finish(slot);
    }
}

/// Waits until the process is really gone, without keeping the lock all that time.
fn finish(slot: &Mutex<Option<Decoder>>) {
    loop {
        match slot.lock().unwrap_or_else(PoisonError::into_inner).as_mut() {
            None => return,
            Some(decoder) => {
                decoder.kill();
                if decoder.is_gone() {
                    return;
                }
            }
        }
        std::thread::sleep(Duration::from_millis(20));
    }
}

/// One PAM picture: lines of text with the size, then the pixels. None at the end of the stream.
fn read_frame(from: &mut impl BufRead) -> Result<Option<Frame>, CoreError> {
    const BAD: CoreError = CoreError::NoPreview("the decoder gave something strange");
    let (mut width, mut height, mut depth) = (0u32, 0u32, 0u32);
    for n in 0..10 {
        let mut line = String::new();
        from.by_ref().take(LONGEST_LINE).read_line(&mut line).map_err(|_| BAD)?;
        if n == 0 {
            match line.as_str() {
                "" => return Ok(None),
                "P7\n" => continue,
                _ => return Err(BAD),
            }
        }
        let (key, value) = line.trim_end().split_once(' ').unwrap_or((line.trim_end(), ""));
        match key {
            "WIDTH" => width = value.parse().map_err(|_| BAD)?,
            "HEIGHT" => height = value.parse().map_err(|_| BAD)?,
            "DEPTH" => depth = value.parse().map_err(|_| BAD)?,
            "ENDHDR" => {
                if !(1..=SIDE).contains(&width) || !(1..=SIDE).contains(&height) || depth != 4 {
                    return Err(BAD);
                }
                let mut rgba = vec![0; (width * height * 4) as usize];
                from.read_exact(&mut rgba).map_err(|_| BAD)?;
                return Ok(Some(Frame { width, height, rgba }));
            }
            "MAXVAL" | "TUPLTYPE" => {}
            _ => return Err(BAD),
        }
    }
    Err(BAD)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;
    use std::time::Instant;

    fn wait(film: &Film) -> Next {
        let end = Instant::now() + Duration::from_secs(10);
        while Instant::now() < end {
            match film.next() {
                Next::NotYet => std::thread::sleep(Duration::from_millis(5)),
                other => return other,
            }
        }
        Next::NotYet
    }

    #[test]
    fn reads_pictures_and_refuses_strange_ones() {
        let head = "P7\nWIDTH 2\nHEIGHT 1\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n";
        let mut good = [head.as_bytes(), &[1, 2, 3, 4, 5, 6, 7, 8]].concat();
        good.extend_from_within(..);
        let mut from = good.as_slice();
        for _ in 0..2 {
            let frame = read_frame(&mut from).unwrap().unwrap();
            assert_eq!((frame.width, frame.height, frame.rgba), (2, 1, vec![1, 2, 3, 4, 5, 6, 7, 8]));
        }
        assert!(read_frame(&mut from).unwrap().is_none());
        for bad in [
            "P6\n",
            "P7\nENDHDR\n",
            "P7\nWIDTH 999999\nHEIGHT 1\nDEPTH 4\nENDHDR\n",
            "P7\nWIDTH -1\nHEIGHT 1\nDEPTH 4\nENDHDR\n",
            "P7\nWIDTH 2\nHEIGHT 1\nDEPTH 3\nENDHDR\n123456",
            "P7\nWIDTH 2\nHEIGHT 1\nDEPTH 4\nENDHDR\n123",
            "P7\nWIDTH 2",
        ] {
            assert!(read_frame(&mut bad.as_bytes()).is_err(), "{bad}");
        }
        assert!(read_frame(&mut "P7\n".repeat(50).as_bytes()).is_err());
    }

    #[test]
    fn plays_a_real_video_and_stops() {
        let dir = tempfile::tempdir().unwrap();
        // a name that looks like an option and like a pattern
        let file = dir.path().join("-i %03d;x.mkv");
        let made = Command::new("ffmpeg")
            .args(["-loglevel", "error", "-f", "lavfi", "-i", "testsrc=size=640x320:rate=25:duration=1", "-y"])
            .arg(&file)
            .status();
        if !made.is_ok_and(|s| s.success()) {
            eprintln!("no ffmpeg here, so this is not tested");
            return;
        }
        let film = Film::start(file);
        // longer than the video itself, so it starts again
        for _ in 0..30 {
            let Next::Frame(frame) = wait(&film) else { panic!("expected a picture") };
            assert_eq!((frame.width, frame.height), (SIDE, SIDE / 2));
        }
        let decoder = film.decoder.clone();
        drop(film);
        let end = Instant::now() + Duration::from_secs(5);
        while !decoder.lock().unwrap().as_mut().unwrap().is_gone() {
            assert!(Instant::now() < end, "the decoder still runs");
            std::thread::sleep(Duration::from_millis(10));
        }
    }

    #[test]
    fn says_it_when_a_video_is_no_video() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("fake.mp4");
        let secret = dir.path().join("secret.txt");
        std::fs::write(&secret, "secret").unwrap();
        // a play list can point to other files, so those must be refused
        std::fs::write(&file, format!("#EXTM3U\n#EXTINF:1,\n{}\n", secret.display())).unwrap();
        for path in [file, dir.path().join("gone.mp4"), secret, "film.mkv".into()] {
            let Next::Ended(problem) = wait(&Film::start(path)) else { panic!("expected a problem") };
            assert!(!problem.is_empty());
        }
    }

    /// Gives false when there is no ffmpeg here.
    fn make_video(file: &Path, seconds: &str) -> bool {
        let made = Command::new("ffmpeg")
            .args(["-v", "error", "-f", "lavfi", "-i", "testsrc=size=320x180:rate=20", "-t", seconds])
            .args(["-pix_fmt", "yuv420p", "-movflags", "+faststart"])
            .arg(file)
            .status();
        made.is_ok_and(|status| status.success())
    }

    #[test]
    fn half_a_video_ends_with_a_message() {
        let dir = tempfile::tempdir().unwrap();
        let (whole, half) = (dir.path().join("whole.mp4"), dir.path().join("half.mp4"));
        if !make_video(&whole, "2") {
            eprintln!("no ffmpeg here, so this is not tested");
            return;
        }
        std::fs::write(&half, &std::fs::read(&whole).unwrap()[..2000]).unwrap();
        assert_eq!(wait(&Film::start(half)), Next::Ended("This video cannot be shown".into()));
    }

    #[test]
    fn plays_again_but_not_when_it_is_very_short() {
        let dir = tempfile::tempdir().unwrap();
        let (long, short) = (dir.path().join("long.mp4"), dir.path().join("short.mp4"));
        if !make_video(&long, "1.5") || !make_video(&short, "0.2") {
            eprintln!("no ffmpeg here, so this is not tested");
            return;
        }
        let film = Film::start(long);
        // more than two times round
        assert!((0..70).all(|_| matches!(wait(&film), Next::Frame(_))));
        let film = Film::start(short);
        let count = (0..30).take_while(|_| matches!(wait(&film), Next::Frame(_))).count();
        assert!((1..20).contains(&count), "{count} pictures");
    }
}
