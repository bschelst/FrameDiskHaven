// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! What is in the trash now, also when another program put it there. Only reads.

use std::cmp::Reverse;
use std::ffi::OsString;
use std::fs::{self, Metadata};
use std::os::unix::ffi::OsStringExt;
use std::os::unix::fs::MetadataExt;
use std::path::{Component, Path, PathBuf};

use crate::trash::{dirs_on_disk, in_trash, mark_at, mount_root, Bin, Mark, Trash, Trashed};

/// A trash with more than this is only read for a part.
const MOST_ITEMS: usize = 20_000;
const MOST_INSIDE: usize = 200_000;
/// A path has at most 4096 bytes, and each can take three in a note.
const NOTE_MOST: u64 = 16_384;

/// One file or folder in the trash.
#[derive(Clone, Debug)]
pub struct Kept {
    /// What is needed to put it back. None when nobody knows where it was.
    pub trashed: Option<Trashed>,
    /// Where it is now, in the trash.
    pub file: PathBuf,
    pub is_dir: bool,
    pub size: u64,
    /// False when not everything in it could be counted.
    pub complete: bool,
    /// Empty when the note does not tell it.
    pub deleted: String,
}

impl Kept {
    /// The name that it had before.
    pub fn name(&self) -> OsString {
        let path = self.trashed.as_ref().map_or(&self.file, |t| &t.path);
        path.file_name().unwrap_or_default().to_os_string()
    }
}

#[derive(Clone, Debug, Default)]
pub struct Contents {
    /// The biggest first, not more than asked.
    pub items: Vec<Kept>,
    pub count: usize,
    pub size: u64,
    pub complete: bool,
}

/// The trash in your home, and the one on the disk of `near` when that is another disk.
pub fn list(trash: &Trash, near: Option<&Path>, limit: usize) -> Contents {
    let mut all = Contents { complete: true, ..Contents::default() };
    let mut room = MOST_INSIDE;
    for bin in bins(trash, near) {
        let Ok(entries) = fs::read_dir(bin.dir.join("files")) else { continue };
        for entry in entries.flatten() {
            if all.items.len() >= MOST_ITEMS {
                all.complete = false;
                break;
            }
            if let Some(kept) = read_one(&bin, &entry.file_name(), &mut room) {
                all.size = all.size.saturating_add(kept.size);
                all.complete &= kept.complete;
                all.items.push(kept);
            }
        }
    }
    all.count = all.items.len();
    all.items.sort_by(|a, b| (Reverse(a.size), &a.file).cmp(&(Reverse(b.size), &b.file)));
    all.items.truncate(limit);
    all
}

fn bins(trash: &Trash, near: Option<&Path>) -> Vec<Bin> {
    let home = fs::canonicalize(trash.home()).ok().filter(|dir| is_ours(dir));
    let home_disk = home.as_deref().and_then(mount_root);
    let mut found: Vec<Bin> = home.into_iter().map(|dir| Bin { dir, top: None }).collect();
    if let Some(top) = near.and_then(mount_root).filter(|top| home_disk.as_ref() != Some(top)) {
        found.extend(dirs_on_disk(&top).into_iter().map(|dir| Bin { dir, top: Some(top.clone()) }));
    }
    // a link in the trash itself could bring us anywhere
    found.retain(|bin| [bin.dir.clone(), bin.dir.join("files"), bin.dir.join("info")].iter().all(|dir| is_ours(dir)));
    found
}

fn is_ours(dir: &Path) -> bool {
    fs::symlink_metadata(dir).is_ok_and(|m| m.is_dir() && m.uid() == rustix::process::getuid().as_raw())
}

fn read_one(bin: &Bin, name: &std::ffi::OsStr, room: &mut usize) -> Option<Kept> {
    let file = bin.dir.join("files").join(name);
    let found = fs::symlink_metadata(&file).ok()?;
    let mut note_name = name.to_os_string();
    note_name.push(".trashinfo");
    let info = bin.dir.join("info").join(note_name);
    let (from, deleted) = read_note(&info, bin.top.as_deref());
    let (size, complete) = size_of(&file, &found, room);
    let mark: Option<Mark> = mark_at(&file).ok();
    let trashed = from.zip(mark).map(|(from, mark)| Trashed::new(from, file.clone(), info, mark));
    Some(Kept { trashed, file, is_dir: found.is_dir(), size, complete, deleted })
}

/// Where it was and when it was deleted. Anybody can write a note on a usb stick, so nothing in it is trusted.
fn read_note(info: &Path, top: Option<&Path>) -> (Option<PathBuf>, String) {
    let small = fs::symlink_metadata(info).is_ok_and(|m| m.is_file() && m.len() <= NOTE_MOST);
    let Some(raw) = small.then(|| fs::read(info).ok()).flatten() else { return (None, String::new()) };
    let mut lines = raw.split(|b| *b == b'\n').map(<[u8]>::trim_ascii_end);
    if lines.next() != Some(b"[Trash Info]") {
        return (None, String::new());
    }
    let (mut from, mut deleted) = (None, String::new());
    for line in lines.take_while(|line| !line.starts_with(b"[")) {
        if let (None, Some(value)) = (&from, line.strip_prefix(b"Path=")) {
            from = decode(value).and_then(|raw| old_place(PathBuf::from(OsString::from_vec(raw)), top));
        } else if let (true, Some(value)) = (deleted.is_empty(), line.strip_prefix(b"DeletionDate=")) {
            deleted = std::str::from_utf8(value)
                .ok()
                .and_then(|text| text.parse::<jiff::civil::DateTime>().ok())
                .map_or_else(String::new, |when| when.strftime("%Y-%m-%d %H:%M").to_string());
        }
    }
    (from, deleted)
}

/// A note may only point to a place on its own disk.
fn old_place(written: PathBuf, top: Option<&Path>) -> Option<PathBuf> {
    let clean = !written.components().any(|c| c == Component::ParentDir) && written.file_name().is_some();
    let place = match top {
        Some(top) => Some(top.join(written)).filter(|place| place.starts_with(top)),
        None => Some(written).filter(|place| place.is_absolute()),
    };
    place.filter(|place| clean && !in_trash(place))
}

fn decode(raw: &[u8]) -> Option<Vec<u8>> {
    let mut out = Vec::with_capacity(raw.len());
    let mut rest = raw.iter().copied();
    while let Some(byte) = rest.next() {
        let byte = if byte == b'%' {
            let mut half = || rest.next().and_then(|b| char::from(b).to_digit(16)).and_then(|n| u8::try_from(n).ok());
            half()? * 16 + half()?
        } else {
            byte
        };
        if byte == 0 {
            return None;
        }
        out.push(byte);
    }
    Some(out)
}

/// What it takes on the disk, and if that is everything. Never leaves the disk and never follows a link.
fn size_of(path: &Path, found: &Metadata, room: &mut usize) -> (u64, bool) {
    let mut size = found.blocks() * 512;
    let mut complete = true;
    let mut todo = if found.is_dir() { vec![path.to_path_buf()] } else { Vec::new() };
    while let Some(dir) = todo.pop() {
        let Ok(entries) = fs::read_dir(&dir) else {
            complete = false;
            continue;
        };
        for entry in entries {
            if *room == 0 {
                return (size, false);
            }
            *room -= 1;
            // this does not follow links
            let Some((entry, inside)) = entry.ok().and_then(|e| e.metadata().ok().map(|m| (e, m))) else {
                complete = false;
                continue;
            };
            if inside.dev() != found.dev() {
                continue;
            }
            size = size.saturating_add(inside.blocks() * 512);
            if inside.is_dir() {
                todo.push(entry.path());
            }
        }
    }
    (size, complete)
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Place {
        dir: tempfile::TempDir,
        trash: Trash,
    }

    fn place() -> Place {
        let dir = tempfile::tempdir().unwrap();
        for name in ["work", "Trash/files", "Trash/info"] {
            fs::create_dir_all(dir.path().join(name)).unwrap();
        }
        let trash = Trash::new(dir.path().join("Trash"));
        Place { dir, trash }
    }

    impl Place {
        fn note(&self, name: &str, text: &str) {
            fs::write(self.dir.path().join(format!("Trash/info/{name}.trashinfo")), text).unwrap();
        }

        fn keep(&self, name: &str, bytes: usize) {
            fs::write(self.dir.path().join("Trash/files").join(name), vec![1u8; bytes]).unwrap();
            let work = self.dir.path().join("work").join(name);
            let from = work.to_str().unwrap().replace(' ', "%20");
            self.note(name, &format!("[Trash Info]\nPath={from}\nDeletionDate=2026-12-24T18:30:05\n"));
        }
    }

    #[test]
    fn the_biggest_comes_first_and_goes_back() {
        let p = place();
        p.keep("small.txt", 10);
        p.keep("my film.mkv", 300_000);
        let all = list(&p.trash, None, 1);
        assert_eq!((all.count, all.items.len(), all.complete), (2, 1, true));
        assert!(all.size >= 300_000);
        let film = &all.items[0];
        assert_eq!((film.name().to_str(), film.deleted.as_str()), (Some("my film.mkv"), "2026-12-24 18:30"));
        p.trash.put_back(film.trashed.as_ref().unwrap()).unwrap();
        assert!(p.dir.path().join("work/my film.mkv").exists());
        assert_eq!(list(&p.trash, None, 9).count, 1);
    }

    #[test]
    fn a_folder_counts_what_is_in_it_and_goes_back() {
        let p = place();
        let inside = p.dir.path().join("Trash/files/old/deep");
        fs::create_dir_all(&inside).unwrap();
        fs::write(inside.join("a"), vec![1u8; 100_000]).unwrap();
        std::os::unix::fs::symlink("/", inside.join("link")).unwrap();
        let from = p.dir.path().join("work/old");
        p.note("old", &format!("[Trash Info]\nPath={}\n", from.display()));
        let all = list(&p.trash, None, 9);
        assert!(all.items[0].is_dir && all.complete && (100_000..1_000_000).contains(&all.size));
        p.trash.put_back(all.items[0].trashed.as_ref().unwrap()).unwrap();
        assert!(from.join("deep/a").exists());
    }

    #[test]
    fn nothing_goes_over_another_file_or_in_a_folder_that_is_gone() {
        let p = place();
        p.keep("a.txt", 10);
        let all = list(&p.trash, None, 9);
        let gone = all.items[0].trashed.as_ref().unwrap();
        fs::write(p.dir.path().join("work/a.txt"), "new").unwrap();
        assert!(p.trash.put_back(gone).is_err());
        fs::remove_dir_all(p.dir.path().join("work")).unwrap();
        assert!(p.trash.put_back(gone).is_err());
        assert!(p.dir.path().join("Trash/files/a.txt").exists());
    }

    #[test]
    fn strange_notes_give_no_place() {
        let p = place();
        let bad = [
            "",
            "Path=/a",
            "[Trash Info]\nPath=a/b",
            "[Trash Info]\nPath=/a/../b",
            "[Trash Info]\nPath=/a%0",
            "[Trash Info]\nPath=/a%00b",
        ];
        for (n, text) in bad.iter().enumerate() {
            p.keep(&n.to_string(), 5);
            p.note(&n.to_string(), text);
        }
        p.keep("link", 5);
        let link = p.dir.path().join("Trash/info/link.trashinfo");
        fs::remove_file(&link).unwrap();
        std::os::unix::fs::symlink("/etc/passwd", &link).unwrap();
        let all = list(&p.trash, None, 99);
        assert_eq!(all.count, bad.len() + 1);
        assert!(all.items.iter().all(|i| i.trashed.is_none()));
    }

    #[test]
    fn a_link_in_the_trash_is_not_followed() {
        for name in ["files", "info"] {
            let p = place();
            p.keep("a.txt", 5);
            let (real, moved) = (p.dir.path().join("Trash").join(name), p.dir.path().join("moved"));
            fs::rename(&real, &moved).unwrap();
            std::os::unix::fs::symlink(&moved, &real).unwrap();
            assert_eq!(list(&p.trash, None, 9).count, 0, "{name}");
        }
    }

    #[test]
    fn a_note_of_another_disk_stays_on_that_disk() {
        let top = Path::new("/media/stick");
        let place = |text: &str| old_place(PathBuf::from(text), Some(top));
        assert_eq!(place("docs/a.txt"), Some(PathBuf::from("/media/stick/docs/a.txt")));
        assert_eq!(place("/media/stick/a.txt"), Some(PathBuf::from("/media/stick/a.txt")));
        assert!(place("/home/me/.profile").is_none() && place("../../home/me/x").is_none() && place("").is_none());
    }

    #[test]
    fn no_trash_is_empty() {
        let dir = tempfile::tempdir().unwrap();
        let all = list(&Trash::new(dir.path().join("Trash")), Some(dir.path()), 9);
        assert!(all.count == 0 && all.complete);
        assert!(!dir.path().join("Trash").exists(), "looking changes nothing");
    }
}
