// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Moves one file to the trash of the system, and back. The only place that changes something on your disk.
//! Works like the trash specification of freedesktop.org, so the file is also in the trash of your file manager.
//! Nothing is ever deleted or copied here: when there is no good trash, the file stays where it is.

use std::ffi::{OsStr, OsString};
use std::fs::{self, DirBuilder, OpenOptions};
use std::io::{ErrorKind, Write};
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt};
use std::path::{Component, Path, PathBuf};
use std::time::SystemTime;

use rustix::fs::{Access, AtFlags, RenameFlags, StatxAttributes, StatxFlags, CWD};
use rustix::io::Errno;

use crate::error::CoreError;

const PRIVATE_DIR: u32 = 0o700;
const PRIVATE_FILE: u32 = 0o600;
const STICKY: u32 = 0o1000;
/// A name can have 255 bytes, and there has to be room for a number and for ".trashinfo".
const NAME_MOST: usize = 230;
const TRIES: u32 = 10_000;

/// Which file it is, whatever its name is. Made when the user gets the question.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Mark {
    device: u64,
    inode: u64,
    // the number of a deleted file is soon used again, its birthday not
    born: Option<SystemTime>,
}

impl Mark {
    fn of(found: &fs::Metadata) -> Self {
        Self { device: found.dev(), inode: found.ino(), born: found.created().ok() }
    }
}

/// One file that may go, and what the user has to know about it.
#[derive(Clone, Debug)]
pub struct Ticket {
    path: PathBuf,
    mark: Mark,
    /// A program, or in a hidden folder. Other programs can need such a file.
    pub careful: bool,
}

/// Where it was and where it is now.
#[derive(Clone, Debug)]
pub struct Trashed {
    /// The name that you asked about, like the app knows it.
    pub path: PathBuf,
    /// The same place without links on the way.
    from: PathBuf,
    file: PathBuf,
    info: PathBuf,
    mark: Mark,
}

impl Trashed {
    /// For what was in the trash already.
    pub(crate) fn new(from: PathBuf, file: PathBuf, info: PathBuf, mark: Mark) -> Self {
        Self { path: from.clone(), from, file, info, mark }
    }
}

#[derive(Clone, Debug)]
pub struct Trash {
    home: PathBuf,
}

/// One trash folder, and the disk it belongs to when it is not the one in your home.
pub(crate) struct Bin {
    pub(crate) dir: PathBuf,
    pub(crate) top: Option<PathBuf>,
}

impl Trash {
    pub fn new(home: PathBuf) -> Self {
        Self { home }
    }

    /// The trash in your home folder.
    pub fn of_user() -> Option<Self> {
        let set = |name: &str| std::env::var_os(name).map(PathBuf::from).filter(|p| p.is_absolute());
        let data = set("XDG_DATA_HOME").or_else(|| set("HOME").map(|home| home.join(".local/share")))?;
        Some(Self::new(data.join("Trash")))
    }

    pub(crate) fn home(&self) -> &Path {
        &self.home
    }

    /// Is this in a trash?
    pub fn holds(&self, path: &Path) -> bool {
        // the home folder can be a link, then the same trash has two names
        let real = || fs::canonicalize(&self.home).is_ok_and(|home| path.starts_with(home));
        in_trash(path) || path.starts_with(&self.home) || real()
    }

    /// May this file go? Changes nothing.
    pub fn look(&self, path: &Path) -> Result<Ticket, CoreError> {
        let mark = mark_of(path)?;
        if self.holds(path) {
            return Err(CoreError::NoTrash("this file is in the trash already"));
        }
        let parent = path.parent().ok_or(CoreError::NoTrash(ONLY_FILES))?;
        if rustix::fs::access(parent, Access::WRITE_OK | Access::EXEC_OK).is_err() {
            return Err(CoreError::NoTrash("you may not change this folder"));
        }
        let hidden = path.components().any(|c| c.as_os_str().as_bytes().starts_with(b"."));
        Ok(Ticket { path: path.to_path_buf(), mark, careful: hidden || crate::launch::can_run(path) })
    }

    /// Uses up the ticket, so each file needs its own question.
    pub fn take(&self, ticket: Ticket) -> Result<Trashed, CoreError> {
        let Ticket { path, mark, .. } = ticket;
        if mark_of(&path)? != mark {
            return Err(CoreError::NoTrash(OTHER_FILE));
        }
        let (Some(parent), Some(name)) = (path.parent(), path.file_name()) else {
            return Err(CoreError::NoTrash(ONLY_FILES));
        };
        // the real place, because a link on the way can point to another disk
        let parent = fs::canonicalize(parent).map_err(|e| CoreError::io(parent, e))?;
        let from = parent.join(name);
        let bin = self.bin_for(&parent)?;
        let (files, notes) = (bin.dir.join("files"), bin.dir.join("info"));
        make_dir(&files)?;
        make_dir(&notes)?;
        let (kept, info) = write_info(&notes, &files, name, &info_text(&from, bin.top.as_deref()))?;
        let file = files.join(kept);
        if let Err(problem) = move_new(&from, &file) {
            let _ = fs::remove_file(&info);
            return Err(move_problem(problem));
        }
        let trashed = Trashed { path, from, file, info, mark };
        // a program can save over it in the last moment, then it is not the file that you saw
        if mark_of(&trashed.file).ok().as_ref() != Some(&trashed.mark) {
            move_new(&trashed.file, &trashed.from).map_err(move_problem)?;
            let _ = fs::remove_file(&trashed.info);
            return Err(CoreError::NoTrash(OTHER_FILE));
        }
        Ok(trashed)
    }

    /// Back to where it was. Never over another file.
    pub fn put_back(&self, trashed: &Trashed) -> Result<(), CoreError> {
        match mark_at(&trashed.file) {
            Ok(mark) if mark == trashed.mark => {}
            _ => return Err(CoreError::NoTrash("it is not in the trash any more")),
        }
        move_new(&trashed.file, &trashed.from).map_err(|problem| match problem {
            Errno::EXIST => CoreError::NoTrash("there is a new file with the same name, so it stays in the trash"),
            Errno::NOENT => CoreError::NoTrash("its folder is gone, so it stays in the trash"),
            other => move_problem(other),
        })?;
        if let Err(e) = fs::remove_file(&trashed.info) {
            eprintln!("the note of {} stays in the trash: {e}", trashed.from.display());
        }
        Ok(())
    }

    /// A file only moves within its own disk. Else it would be a copy, and that can go wrong half way.
    fn bin_for(&self, parent: &Path) -> Result<Bin, CoreError> {
        let none = || CoreError::NoTrash("this disk has no trash that you may use");
        let top = mount_root(parent).ok_or_else(none)?;
        if make_dir(&self.home).is_ok() {
            if let Ok(home) = fs::canonicalize(&self.home) {
                if mount_root(&home).as_ref() == Some(&top) {
                    return Ok(Bin { dir: home, top: None });
                }
            }
        }
        let dir = dir_on_disk(&top).ok_or_else(none)?;
        Ok(Bin { dir, top: Some(top) })
    }
}

/// The trash on a disk that is not the one of your home folder.
fn dir_on_disk(top: &Path) -> Option<PathBuf> {
    dirs_on_disk(top).into_iter().find(|dir| make_dir(dir).is_ok())
}

/// Where it can be, the best place first. Makes nothing.
pub(crate) fn dirs_on_disk(top: &Path) -> Vec<PathBuf> {
    let user = rustix::process::getuid().as_raw().to_string();
    let shared = top.join(".Trash");
    // the rules say: only a real folder, where users cannot touch the files of each other
    let usable = fs::symlink_metadata(&shared).is_ok_and(|m| m.is_dir() && m.mode() & STICKY != 0);
    let places = [usable.then(|| shared.join(&user)), Some(top.join(format!(".Trash-{user}")))];
    places.into_iter().flatten().collect()
}

const OTHER_FILE: &str = "there is another file with this name now";
const ONLY_FILES: &str = "only normal files can go to the trash";

fn mark_of(path: &Path) -> Result<Mark, CoreError> {
    let clean = path.is_absolute() && !path.components().any(|c| c == Component::ParentDir);
    if !clean || path.file_name().is_none() {
        return Err(CoreError::NoTrash(ONLY_FILES));
    }
    let found = fs::symlink_metadata(path).map_err(|e| match e.kind() {
        ErrorKind::NotFound => CoreError::NoTrash("this file is not there any more"),
        _ => CoreError::io(path, e),
    })?;
    if !found.is_file() {
        return Err(CoreError::NoTrash(ONLY_FILES));
    }
    Ok(Mark::of(&found))
}

/// The same for what is in the trash already, there it can be a folder too.
pub(crate) fn mark_at(path: &Path) -> Result<Mark, CoreError> {
    fs::symlink_metadata(path).map(|found| Mark::of(&found)).map_err(|e| CoreError::io(path, e))
}

pub(crate) fn in_trash(path: &Path) -> bool {
    path.components().any(|c| {
        let name = c.as_os_str().as_bytes();
        name == b".Trash" || name.starts_with(b".Trash-")
    })
}

/// The folder where this disk begins. None when the system cannot tell it.
pub(crate) fn mount_root(path: &Path) -> Option<PathBuf> {
    for dir in path.ancestors() {
        let found = rustix::fs::statx(CWD, dir, AtFlags::SYMLINK_NOFOLLOW, StatxFlags::BASIC_STATS).ok()?;
        if !found.stx_attributes_mask.contains(StatxAttributes::MOUNT_ROOT) {
            return None;
        }
        if found.stx_attributes.contains(StatxAttributes::MOUNT_ROOT) {
            return Some(dir.to_path_buf());
        }
    }
    None
}

/// A real folder that is ours. Somebody else could put a link there to catch the files.
fn make_dir(dir: &Path) -> Result<(), CoreError> {
    DirBuilder::new().recursive(true).mode(PRIVATE_DIR).create(dir).map_err(|e| CoreError::io(dir, e))?;
    let found = fs::symlink_metadata(dir).map_err(|e| CoreError::io(dir, e))?;
    if !found.is_dir() || found.uid() != rustix::process::getuid().as_raw() {
        return Err(CoreError::NoTrash("the trash folder is not yours"));
    }
    Ok(())
}

/// The note comes first and never replaces one, so it also keeps the name free for the file.
fn write_info(notes: &Path, files: &Path, name: &OsStr, text: &str) -> Result<(OsString, PathBuf), CoreError> {
    for n in 1..=TRIES {
        let kept = kept_name(name, n);
        if fs::symlink_metadata(files.join(&kept)).is_ok() {
            continue;
        }
        let mut file_name = kept.clone();
        file_name.push(".trashinfo");
        let info = notes.join(file_name);
        match OpenOptions::new().write(true).create_new(true).mode(PRIVATE_FILE).open(&info) {
            Ok(mut file) => {
                if let Err(e) = file.write_all(text.as_bytes()).and_then(|()| file.sync_all()) {
                    let _ = fs::remove_file(&info);
                    return Err(CoreError::io(&info, e));
                }
                return Ok((kept, info));
            }
            Err(e) if e.kind() == ErrorKind::AlreadyExists => {}
            Err(e) => return Err(CoreError::io(&info, e)),
        }
    }
    Err(CoreError::NoTrash("the trash has too many files with this name"))
}

/// The same name when it is free, else with a number in front of the ending.
fn kept_name(name: &OsStr, n: u32) -> OsString {
    let raw = name.as_bytes();
    let dot = raw.iter().rposition(|b| *b == b'.').filter(|at| *at > 0 && raw.len() - at <= 16);
    let (stem, ending) = raw.split_at(dot.unwrap_or(raw.len()));
    let number = if n > 1 { format!(".{n}") } else { String::new() };
    let room = NAME_MOST - ending.len() - number.len();
    let mut end = stem.len().min(room);
    // never half a letter, a file manager could not show that name
    while end < stem.len() && end > 0 && stem[end] & 0xC0 == 0x80 {
        end -= 1;
    }
    OsString::from_vec([&stem[..end], number.as_bytes(), ending].concat())
}

fn info_text(from: &Path, top: Option<&Path>) -> String {
    // on another disk it counts from where that disk begins, it can have another place tomorrow
    let place = top.and_then(|top| from.strip_prefix(top).ok()).unwrap_or(from);
    let when = jiff::Timestamp::now().to_zoned_datetime(jiff::tz::TimeZone::system()).strftime("%Y-%m-%dT%H:%M:%S");
    format!("[Trash Info]\nPath={}\nDeletionDate={when}\n", encode(place.as_os_str().as_bytes()))
}

fn encode(raw: &[u8]) -> String {
    raw.iter().fold(String::with_capacity(raw.len()), |mut out, byte| {
        if byte.is_ascii_alphanumeric() || b"/-_.~".contains(byte) {
            out.push(char::from(*byte));
        } else {
            out.push_str(&format!("%{byte:02X}"));
        }
        out
    })
}

/// Moves without ever replacing something.
fn move_new(from: &Path, to: &Path) -> Result<(), Errno> {
    match rustix::fs::renameat_with(CWD, from, CWD, to, RenameFlags::NOREPLACE) {
        // some disks, like network ones, do not know this way of moving
        Err(Errno::INVAL | Errno::NOSYS | Errno::OPNOTSUPP) => match fs::symlink_metadata(to) {
            Ok(_) => Err(Errno::EXIST),
            Err(e) if e.kind() == ErrorKind::NotFound => rustix::fs::rename(from, to),
            Err(e) => Err(Errno::from_io_error(&e).unwrap_or(Errno::IO)),
        },
        other => other,
    }
}

fn move_problem(problem: Errno) -> CoreError {
    CoreError::NoTrash(match problem {
        Errno::ACCESS | Errno::PERM => "you may not move this file",
        Errno::ROFS => "this disk cannot be changed",
        Errno::XDEV => "this disk has no trash that you may use",
        Errno::NOENT => "this file is not there any more",
        _ => "the system could not move it",
    })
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
        fs::create_dir(dir.path().join("work")).unwrap();
        let trash = Trash::new(dir.path().join("data/Trash"));
        Place { dir, trash }
    }

    impl Place {
        fn file(&self, name: &str, text: &str) -> PathBuf {
            let path = self.dir.path().join("work").join(name);
            fs::write(&path, text).unwrap();
            path
        }

        fn kept(&self) -> Vec<String> {
            let mut names: Vec<String> = fs::read_dir(self.dir.path().join("data/Trash/files"))
                .map(|all| all.map(|e| e.unwrap().file_name().into_string().unwrap()).collect())
                .unwrap_or_default();
            names.sort();
            names
        }

        fn notes(&self) -> usize {
            fs::read_dir(self.dir.path().join("data/Trash/info")).map_or(0, Iterator::count)
        }
    }

    #[test]
    fn a_file_goes_to_the_trash_and_comes_back() {
        let p = place();
        let path = p.file("my film 100%.mkv", "film");
        let ticket = p.trash.look(&path).unwrap();
        assert!(path.exists() && !p.dir.path().join("data").exists(), "looking changes nothing");
        let gone = p.trash.take(ticket).unwrap();
        assert!(!path.exists());
        assert_eq!(p.kept(), ["my film 100%.mkv"]);
        let note = fs::read_to_string(&gone.info).unwrap();
        assert!(note.starts_with("[Trash Info]\nPath=/"));
        assert!(note.contains("/work/my%20film%20100%25.mkv\nDeletionDate=20"));
        assert_eq!(fs::metadata(&gone.info).unwrap().mode() & 0o777, PRIVATE_FILE);
        p.trash.put_back(&gone).unwrap();
        assert_eq!(fs::read_to_string(&path).unwrap(), "film");
        assert_eq!((p.kept().len(), p.notes()), (0, 0));
        assert!(p.trash.put_back(&gone).is_err(), "only once");
    }

    #[test]
    fn the_same_name_twice_keeps_both() {
        let p = place();
        for text in ["one", "two"] {
            let path = p.file("a.txt", text);
            p.trash.take(p.trash.look(&path).unwrap()).unwrap();
        }
        assert_eq!(p.kept(), ["a.2.txt", "a.txt"]);
        let first = fs::read_to_string(p.dir.path().join("data/Trash/files/a.txt")).unwrap();
        assert_eq!(first, "one");
    }

    #[test]
    fn only_normal_files_can_go() {
        let p = place();
        let path = p.file("a", "x");
        let link = path.with_file_name("link");
        std::os::unix::fs::symlink(&path, &link).unwrap();
        let folder = path.parent().unwrap();
        let around = folder.join("../work/a");
        for bad in [folder, link.as_path(), around.as_path(), Path::new("/"), Path::new("a"), Path::new("")] {
            assert!(p.trash.look(bad).is_err(), "{}", bad.display());
        }
        assert!(p.trash.look(&folder.join("gone")).is_err());
        assert!(path.exists());
    }

    #[test]
    fn another_file_with_the_same_name_stays() {
        let p = place();
        let path = p.file("a", "the one you saw");
        let ticket = p.trash.look(&path).unwrap();
        let other = p.file("b", "new");
        fs::rename(other, &path).unwrap();
        assert!(p.trash.take(ticket).is_err());
        assert_eq!(fs::read_to_string(&path).unwrap(), "new");
        assert_eq!((p.kept().len(), p.notes()), (0, 0));
    }

    #[test]
    fn putting_back_never_replaces_a_file() {
        let p = place();
        let path = p.file("a", "old");
        let gone = p.trash.take(p.trash.look(&path).unwrap()).unwrap();
        fs::write(&path, "new").unwrap();
        assert!(p.trash.put_back(&gone).is_err());
        assert_eq!(fs::read_to_string(&path).unwrap(), "new");
        assert_eq!(p.kept(), ["a"]);
        fs::remove_dir_all(path.parent().unwrap()).unwrap();
        assert!(p.trash.put_back(&gone).is_err());
        assert_eq!(p.kept(), ["a"]);
    }

    #[test]
    fn a_link_as_trash_is_not_used() {
        let p = place();
        let path = p.file("a", "x");
        let trap = p.dir.path().join("trap");
        fs::create_dir(&trap).unwrap();
        fs::create_dir_all(p.trash.home.parent().unwrap()).unwrap();
        fs::create_dir(&p.trash.home).unwrap();
        std::os::unix::fs::symlink(&trap, p.trash.home.join("files")).unwrap();
        assert!(p.trash.take(p.trash.look(&path).unwrap()).is_err());
        assert!(path.exists());
        assert_eq!(fs::read_dir(&trap).unwrap().count(), 0);
    }

    #[test]
    fn a_file_in_the_trash_stays_there() {
        let p = place();
        let path = p.file("a", "x");
        let gone = p.trash.take(p.trash.look(&path).unwrap()).unwrap();
        assert!(p.trash.look(&gone.file).is_err());
        assert!(in_trash(Path::new("/media/disk/.Trash-1000/files/a")));
        assert!(!in_trash(Path::new("/home/me/.Trashy/a")));
    }

    #[test]
    fn warns_for_hidden_things_and_programs() {
        let p = place();
        assert!(p.trash.look(&p.file(".settings", "x")).unwrap().careful);
        let program = p.file("run.sh", "#!/bin/sh");
        fs::set_permissions(&program, std::os::unix::fs::PermissionsExt::from_mode(0o755)).unwrap();
        assert!(p.trash.look(&program).unwrap().careful);
    }

    #[test]
    fn long_and_strange_names_fit() {
        let long = OsString::from("x".repeat(250) + ".txt");
        for n in [1, 2, TRIES] {
            let kept = kept_name(&long, n);
            assert!(kept.len() + ".trashinfo".len() <= 255);
            assert!(kept.as_bytes().ends_with(b".txt"));
        }
        for extra in ["", "a", "ab"] {
            let kept = kept_name(OsStr::new(&format!("{extra}{}.txt", "€".repeat(80))), 2);
            assert!(kept.to_str().is_some_and(|k| k.ends_with("€.2.txt")));
        }
        assert_eq!(kept_name(OsStr::new(".bashrc"), 2), ".bashrc.2");
        assert_eq!(kept_name(OsStr::new("a.b.txt"), 1), "a.b.txt");
        assert_eq!(encode(b"a b\n\xff/c"), "a%20b%0A%FF/c");
    }

    #[test]
    fn a_link_on_the_way_keeps_the_name_you_know() {
        let p = place();
        let real = p.file("a", "x");
        let link = p.dir.path().join("short");
        std::os::unix::fs::symlink(real.parent().unwrap(), &link).unwrap();
        let asked = link.join("a");
        let gone = p.trash.take(p.trash.look(&asked).unwrap()).unwrap();
        assert_eq!(gone.path, asked);
        assert!(!real.exists());
        assert!(!fs::read_to_string(&gone.info).unwrap().contains("/short/"));
        p.trash.put_back(&gone).unwrap();
        assert!(real.exists());
    }

    #[test]
    fn another_disk_has_its_own_trash() {
        let user = rustix::process::getuid().as_raw().to_string();
        let own = |top: &Path| top.join(format!(".Trash-{user}"));
        let disk = tempfile::tempdir().unwrap();
        let top = disk.path();
        assert_eq!(dir_on_disk(top), Some(own(top)));
        let shared = top.join(".Trash");
        fs::create_dir(&shared).unwrap();
        assert_eq!(dir_on_disk(top), Some(own(top)), "without the sticky bit it is not safe");
        fs::set_permissions(&shared, std::os::unix::fs::PermissionsExt::from_mode(0o1777)).unwrap();
        assert_eq!(dir_on_disk(top), Some(shared.join(&user)));

        let other = tempfile::tempdir().unwrap();
        std::os::unix::fs::symlink(&shared, other.path().join(".Trash")).unwrap();
        std::os::unix::fs::symlink(top, own(other.path())).unwrap();
        assert_eq!(dir_on_disk(other.path()), None, "links are never used");
    }

    #[test]
    fn on_another_disk_the_note_counts_from_its_begin() {
        let note = info_text(Path::new("/media/disk/films/a"), Some(Path::new("/media/disk")));
        assert!(note.contains("\nPath=films/a\n"));
    }
}
