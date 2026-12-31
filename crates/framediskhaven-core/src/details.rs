// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Everything the system can tell about one file, for the card you get when you select it.

use std::fs::{self, Metadata};
use std::io::Read;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::time::SystemTime;

use crate::error::CoreError;
use crate::preview::open_plain;
use crate::text::{date, display_name, human_size};

const HEAD: u64 = 8192;
const MAX_XATTR: usize = 4096;
const MAX_ACCOUNTS: u64 = 4 * 1024 * 1024;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Detail {
    pub label: &'static str,
    pub value: String,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Details {
    pub rows: Vec<Detail>,
    /// A normal file that we may start.
    pub can_run: bool,
    /// A normal file that we may read.
    pub can_view: bool,
    /// Opening it can start a program, so ask first.
    pub open_asks: bool,
}

pub fn details(path: &Path) -> Result<Details, CoreError> {
    let meta = fs::symlink_metadata(path).map_err(|e| CoreError::io(path, e))?;
    let mut rows = Vec::with_capacity(16);
    let mut add = |label, value: String| {
        if !value.is_empty() {
            rows.push(Detail { label, value });
        }
    };
    let head = if meta.is_file() { read_head(path) } else { None };
    add("Type", kind_text(&meta, head.as_deref()));
    if meta.is_symlink() {
        add("Points to", fs::read_link(path).map(|t| display_name(t.as_os_str().as_bytes())).unwrap_or_default());
    }
    add("Location", path.parent().map(|p| display_name(p.as_os_str().as_bytes())).unwrap_or_default());
    if !meta.is_dir() {
        add("Length", format!("{}  ({} bytes)", human_size(meta.len()), grouped(meta.len())));
        add("On disk", human_size(meta.blocks().saturating_mul(512)));
    }
    if let Some((w, h)) = head.as_ref().and_then(|_| crate::preview::image_size(path)) {
        add("Picture", format!("{w} x {h} pixels"));
    }
    add("Owner", account("/etc/passwd", meta.uid()));
    add("Group", account("/etc/group", meta.gid()));
    add("Rights", rights(meta.mode()));
    add("Created", meta.created().ok().map(unix).map(date).unwrap_or_default());
    add("Changed", date(meta.mtime()));
    add("Opened", date(meta.atime()));
    add("Downloaded from", xattr(path, "user.xdg.origin.url"));
    add("Comment", xattr(path, "user.xdg.comment"));
    if meta.nlink() > 1 && !meta.is_dir() {
        add("Names", format!("{} names for the same file", meta.nlink()));
    }
    add("Inode", format!("{} on device {}", meta.ino(), meta.dev()));
    Ok(Details {
        open_asks: crate::launch::open_can_start(path),
        can_run: crate::launch::can_run(path),
        can_view: head.is_some(),
        rows,
    })
}

fn unix(time: SystemTime) -> i64 {
    match time.duration_since(SystemTime::UNIX_EPOCH) {
        Ok(d) => i64::try_from(d.as_secs()).unwrap_or(i64::MAX),
        Err(_) => 0,
    }
}

pub(crate) fn read_head(path: &Path) -> Option<Vec<u8>> {
    let (file, _) = open_plain(path).ok()?;
    let mut head = Vec::new();
    file.take(HEAD).read_to_end(&mut head).ok()?;
    Some(head)
}

/// Looks at the first bytes, because an extension can lie.
fn kind_text(meta: &Metadata, head: Option<&[u8]>) -> String {
    use std::os::unix::fs::FileTypeExt;
    let kind = meta.file_type();
    if kind.is_dir() {
        return "Folder".into();
    }
    if kind.is_symlink() {
        return "Link to another file".into();
    }
    if kind.is_fifo() {
        return "Pipe between programs".into();
    }
    if kind.is_socket() {
        return "Socket of a program".into();
    }
    if !kind.is_file() {
        return "Device".into();
    }
    let Some(head) = head else { return "File, not readable for us".into() };
    if head.is_empty() {
        return "Empty file".into();
    }
    if let Some(rest) = head.strip_prefix(b"#!") {
        let line = rest.split(|b| *b == b'\n').next().unwrap_or_default();
        return format!("Script for {}", display_name(line.trim_ascii()).chars().take(60).collect::<String>());
    }
    if head.starts_with(b"\x7fELF") {
        return elf_text(head);
    }
    match infer::get(head) {
        Some(found) => found.mime_type().to_string(),
        None if crate::preview::looks_like_text(head) => "Plain text".into(),
        None => "Unknown binary data".into(),
    }
}

fn elf_text(head: &[u8]) -> String {
    let word = |at: usize| match (head.get(at), head.get(at + 1)) {
        (Some(a), Some(b)) => u16::from_le_bytes([*a, *b]),
        _ => 0,
    };
    let kind = match word(16) {
        1 => "object file",
        2 | 3 => "program or library",
        4 => "crash dump",
        _ => "binary",
    };
    let machine = match word(18) {
        3 => "x86, 32 bit",
        0x28 => "ARM, 32 bit",
        0x3e => "x86, 64 bit",
        0xb7 => "ARM, 64 bit",
        0xf3 => "RISC-V",
        _ => "other processor",
    };
    format!("Linux {kind} ({machine})")
}

/// Looks up a name in passwd or group. Shows only the number when it is not in there.
fn account(file: &str, id: u32) -> String {
    let mut text = Vec::new();
    if let Ok(f) = fs::File::open(file) {
        let _ = f.take(MAX_ACCOUNTS).read_to_end(&mut text);
    }
    find_account(&text, id).map_or_else(|| format!("number {id}"), |name| format!("{name}  ({id})"))
}

fn find_account(text: &[u8], id: u32) -> Option<String> {
    text.split(|b| *b == b'\n').find_map(|line| {
        let mut parts = line.split(|b| *b == b':');
        let name = parts.next()?;
        let number = std::str::from_utf8(parts.nth(1)?).ok()?.parse::<u32>().ok()?;
        (number == id && !name.is_empty()).then(|| display_name(name))
    })
}

fn rights(mode: u32) -> String {
    let mut text = String::with_capacity(9);
    for shift in [6, 3, 0] {
        for (bit, letter) in [(4, 'r'), (2, 'w'), (1, 'x')] {
            text.push(if mode >> shift & bit != 0 { letter } else { '-' });
        }
    }
    format!("{text}  ({:o})", mode & 0o7777)
}

fn xattr(path: &Path, name: &str) -> String {
    let mut buffer = vec![0u8; MAX_XATTR];
    match rustix::fs::lgetxattr(path, name, &mut buffer[..]) {
        Ok(length) => display_name(buffer.get(..length).unwrap_or_default()).chars().take(300).collect(),
        Err(_) => String::new(),
    }
}

fn grouped(number: u64) -> String {
    let digits = number.to_string();
    let mut out = String::with_capacity(digits.len() + digits.len() / 3);
    for (n, digit) in digits.chars().enumerate() {
        if n > 0 && (digits.len() - n).is_multiple_of(3) {
            out.push(' ');
        }
        out.push(digit);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn value(d: &Details, label: &str) -> String {
        d.rows.iter().find(|r| r.label == label).map(|r| r.value.clone()).unwrap_or_default()
    }

    #[test]
    fn tells_about_a_script() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("go.sh");
        fs::write(&file, "#!/bin/sh\necho hi\n").unwrap();
        fs::set_permissions(&file, fs::Permissions::from_mode(0o750)).unwrap();
        let d = details(&file).unwrap();
        assert_eq!(value(&d, "Type"), "Script for /bin/sh");
        assert_eq!(value(&d, "Rights"), "rwxr-x---  (750)");
        assert_eq!(value(&d, "Location"), dir.path().to_string_lossy());
        assert!(value(&d, "Length").contains("18 bytes"));
        assert!(!value(&d, "Owner").is_empty() && !value(&d, "Changed").is_empty());
        assert!(d.can_run && d.can_view && d.open_asks);
    }

    #[test]
    fn odd_things() {
        let dir = tempfile::tempdir().unwrap();
        let link = dir.path().join("l");
        std::os::unix::fs::symlink("/bin/sh", &link).unwrap();
        let d = details(&link).unwrap();
        assert_eq!(value(&d, "Points to"), "/bin/sh");
        assert!(!d.can_run && !d.can_view);
        let d = details(dir.path()).unwrap();
        assert_eq!(value(&d, "Type"), "Folder");
        assert!(!d.can_run && value(&d, "Length").is_empty());
        assert!(details(&dir.path().join("none")).is_err());
        fs::write(dir.path().join("fake.txt"), b"\x89PNG\r\n\x1a\n0000").unwrap();
        assert_eq!(value(&details(&dir.path().join("fake.txt")).unwrap(), "Type"), "image/png");
    }

    #[test]
    fn accounts_and_numbers() {
        assert_eq!(find_account(b"root:x:0:0\nann:x:1000:1000\nbad\n::5", 1000).unwrap(), "ann");
        assert_eq!(find_account(b"root:x:0:0", 7), None);
        assert_eq!((grouped(1), grouped(1234567)), ("1".into(), "1 234 567".into()));
        assert!(elf_text(b"\x7fELF").contains("other processor"));
    }
}
