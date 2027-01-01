// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Small previews. Decoding strange images is the riskiest thing this app does, so it has hard limits.

use std::fs::{File, OpenOptions};
use std::io::{Cursor, Read, Seek, SeekFrom};
use std::os::unix::fs::OpenOptionsExt;
use std::path::Path;

use image::{ImageReader, Limits};

use crate::class::FileClass;
use crate::error::CoreError;
use crate::text::display_text;

const MAX_IMAGE_FILE: u64 = 20 * 1024 * 1024;
const MAX_SIDE: u32 = 8192;
const MAX_ALLOC: u64 = 256 * 1024 * 1024;
const TEXT_BYTES: u64 = 4096;
pub const THUMB: u32 = 384;

const PAGE_TEXT: u64 = 16 * 1024;
const PAGE_HEX: u64 = 1024;
const HEX_WIDTH: usize = 16;
pub const FULL: u32 = 1600;

#[derive(Debug, PartialEq, Eq)]
pub enum Preview {
    Image { width: u32, height: u32, rgba: Vec<u8> },
    Text(String),
}

/// One screen of a file in the viewer. `next` is where the following page starts.
#[derive(Debug, PartialEq, Eq)]
pub struct Page {
    pub content: Preview,
    pub hex: bool,
    pub start: u64,
    pub next: Option<u64>,
    pub total: u64,
}

/// Small version for on the card.
pub fn preview(path: &Path) -> Result<Preview, CoreError> {
    if is_image(path) {
        return image_preview(read_part(path, 0, MAX_IMAGE_FILE, true)?.0, THUMB);
    }
    let (bytes, _) = read_part(path, 0, TEXT_BYTES, false)?;
    if !looks_like_text(&bytes) {
        return Err(CoreError::NoPreview("not a text or image"));
    }
    Ok(Preview::Text(display_text(&bytes)))
}

/// Pictures in one go, text per page, and all the rest as bytes.
pub fn view(path: &Path, start: u64) -> Result<Page, CoreError> {
    if is_image(path) {
        // too big or damaged: then you still get the bytes
        let read = read_part(path, 0, MAX_IMAGE_FILE, true);
        if let Ok((content, total)) = read.and_then(|(bytes, total)| Ok((image_preview(bytes, FULL)?, total))) {
            return Ok(Page { content, hex: false, start: 0, next: None, total });
        }
    }
    // the start of the file decides, else a page in the middle could look different
    let (head, _) = read_part(path, 0, TEXT_BYTES, false)?;
    let hex = !looks_like_text(&head);
    let (mut bytes, total) = read_part(path, start, if hex { PAGE_HEX } else { PAGE_TEXT }, false)?;
    if !hex && start.saturating_add(bytes.len() as u64) < total {
        // cut at the end of a line, or at least not inside a letter
        let cut = bytes.iter().rposition(|b| *b == b'\n').map(|n| n + 1);
        let letter = || bytes.iter().rposition(|b| b & 0xC0 != 0x80).filter(|n| *n > 0);
        if let Some(end) = cut.or_else(letter) {
            bytes.truncate(end);
        }
    }
    let end = start.saturating_add(bytes.len() as u64);
    let text = if hex { hex_text(&bytes, start) } else { display_text(&bytes) };
    let next = (end < total && !bytes.is_empty()).then_some(end);
    Ok(Page { content: Preview::Text(text), hex, start, next, total })
}

fn is_image(path: &Path) -> bool {
    is_picture(path.file_name().map(std::os::unix::ffi::OsStrExt::as_bytes).unwrap_or_default())
}

/// Does this name look like a picture that we can try to show?
pub fn is_picture(name: &[u8]) -> bool {
    FileClass::of_name(name) == FileClass::Image && !name.to_ascii_lowercase().ends_with(b".svg")
}

pub(crate) fn looks_like_text(bytes: &[u8]) -> bool {
    if bytes.contains(&0) {
        return false;
    }
    match std::str::from_utf8(bytes) {
        Ok(_) => true,
        // a letter cut in two at the end is fine
        Err(e) if e.error_len().is_none() => true,
        Err(_) => {
            let odd = bytes.iter().filter(|b| **b < 9 || (14..32).contains(*b) || **b > 126).count();
            odd * 10 < bytes.len()
        }
    }
}

fn hex_text(bytes: &[u8], start: u64) -> String {
    use std::fmt::Write;
    let mut out = String::with_capacity(bytes.len() * 5);
    for (n, line) in bytes.chunks(HEX_WIDTH).enumerate() {
        let _ = write!(out, "{:08x}  ", start + (n * HEX_WIDTH) as u64);
        for at in 0..HEX_WIDTH {
            let _ = match line.get(at) {
                Some(b) => write!(out, "{b:02x} "),
                None => write!(out, "   "),
            };
        }
        out.push(' ');
        out.extend(line.iter().map(|b| if (32..127).contains(b) { char::from(*b) } else { '.' }));
        out.push('\n');
    }
    out
}

/// Never follows a symlink and never waits on a pipe.
pub(crate) fn open_plain(path: &Path) -> Result<(File, u64), CoreError> {
    let flags = rustix::fs::OFlags::NOFOLLOW | rustix::fs::OFlags::NONBLOCK;
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(flags.bits() as i32)
        .open(path)
        .map_err(|e| CoreError::io(path, e))?;
    let meta = file.metadata().map_err(|e| CoreError::io(path, e))?;
    if !meta.is_file() {
        return Err(CoreError::NoPreview("not a normal file"));
    }
    Ok((file, meta.len()))
}

fn read_part(path: &Path, start: u64, limit: u64, whole: bool) -> Result<(Vec<u8>, u64), CoreError> {
    let (mut file, total) = open_plain(path)?;
    if whole && total > limit {
        return Err(CoreError::NoPreview("the image is too big"));
    }
    if start > 0 {
        file.seek(SeekFrom::Start(start.min(total))).map_err(|e| CoreError::io(path, e))?;
    }
    let mut bytes = Vec::with_capacity(total.min(limit) as usize);
    file.take(limit).read_to_end(&mut bytes).map_err(|e| CoreError::io(path, e))?;
    Ok((bytes, total))
}

/// Reads only the header of a picture.
pub(crate) fn image_size(path: &Path) -> Option<(u32, u32)> {
    if !is_image(path) {
        return None;
    }
    let (file, length) = open_plain(path).ok()?;
    // the jpeg reader takes the whole file in memory, also for only the size
    if length > MAX_IMAGE_FILE {
        return None;
    }
    let reader = std::io::BufReader::new(file);
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        ImageReader::new(reader).with_guessed_format().ok()?.into_dimensions().ok()
    }))
    .ok()
    .flatten()
}

fn image_preview(bytes: Vec<u8>, side: u32) -> Result<Preview, CoreError> {
    // a bug in a decoder may not take the whole app down
    std::panic::catch_unwind(move || decode(bytes, side)).unwrap_or(Err(CoreError::NoPreview("the image is damaged")))
}

fn decode(bytes: Vec<u8>, side: u32) -> Result<Preview, CoreError> {
    let mut reader = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|_| CoreError::NoPreview("unknown image type"))?;
    let mut limits = Limits::default();
    limits.max_image_width = Some(MAX_SIDE);
    limits.max_image_height = Some(MAX_SIDE);
    limits.max_alloc = Some(MAX_ALLOC);
    reader.limits(limits);
    let image = reader.decode().map_err(|_| CoreError::NoPreview("cannot decode this image"))?;
    let small = if image.width().max(image.height()) > side { image.thumbnail(side, side) } else { image };
    let rgba = small.into_rgba8();
    Ok(Preview::Image { width: rgba.width(), height: rgba.height(), rgba: rgba.into_raw() })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_and_images() {
        let dir = tempfile::tempdir().unwrap();
        let at = |n: &str| dir.path().join(n);
        std::fs::write(at("a.txt"), "x".repeat(10_000)).unwrap();
        assert_eq!(preview(&at("a.txt")).unwrap(), Preview::Text("x".repeat(4096)));
        image::RgbaImage::from_pixel(1000, 500, image::Rgba([1, 2, 3, 255])).save(at("p.png")).unwrap();
        match preview(&at("p.png")).unwrap() {
            Preview::Image { width, height, rgba } => {
                assert_eq!((width, height), (384, 192));
                assert_eq!(rgba.len(), 384 * 192 * 4);
            }
            Preview::Text(_) => panic!("expected an image"),
        }
    }

    #[test]
    fn a_giant_picture_is_not_read() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("p.png");
        image::RgbaImage::new(4, 2).save(&file).unwrap();
        assert_eq!(image_size(&file), Some((4, 2)));
        OpenOptions::new().write(true).open(&file).unwrap().set_len(MAX_IMAGE_FILE + 1).unwrap();
        assert_eq!(image_size(&file), None);
    }

    #[test]
    fn refuses_odd_files() {
        let dir = tempfile::tempdir().unwrap();
        let at = |n: &str| dir.path().join(n);
        std::fs::write(at("bad.png"), b"\x89PNG\r\n\x1a\nnonsense").unwrap();
        std::fs::write(at("bin.txt"), b"a\0b").unwrap();
        std::fs::write(at("movie.mkv"), b"\0x").unwrap();
        std::os::unix::fs::symlink("/etc/passwd", at("link.txt")).unwrap();
        std::process::Command::new("mkfifo").arg(at("pipe.txt")).status().unwrap();
        for name in ["bad.png", "bin.txt", "movie.mkv", "link.txt", "pipe.txt", "gone.txt"] {
            assert!(preview(&at(name)).is_err(), "{name}");
        }
    }

    #[test]
    fn pages_put_together_are_the_file() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("long");
        let text: String = (0..9000).map(|n| format!("line {n} \u{e9}\n")).collect();
        std::fs::write(&file, &text).unwrap();
        let (mut all, mut at) = (String::new(), Some(0));
        while let Some(start) = at {
            let page = view(&file, start).unwrap();
            let Preview::Text(part) = page.content else { panic!("expected text") };
            assert!(!page.hex);
            all.push_str(&part);
            at = page.next;
        }
        assert_eq!(all, text);
        // one endless line of letters of two bytes may not hang or break
        std::fs::write(&file, "\u{e9}".repeat(20_000)).unwrap();
        let first = view(&file, 0).unwrap();
        assert!(first.next.is_some_and(|n| n > 0 && n % 2 == 0));
        assert_eq!(view(&file, u64::MAX).unwrap().next, None);
    }

    #[test]
    fn other_files_show_bytes() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("data.bin");
        std::fs::write(&file, [0u8, 65, 255].repeat(1000)).unwrap();
        let page = view(&file, 0).unwrap();
        assert!(page.hex && page.next == Some(1024) && page.total == 3000);
        let Preview::Text(text) = page.content else { panic!("expected text") };
        assert!(text.starts_with("00000000  00 41 ff 00") && text.lines().count() == 64);
    }
}
