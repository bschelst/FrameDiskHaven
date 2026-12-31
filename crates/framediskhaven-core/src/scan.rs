// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Walks folders with a few low priority threads. One thread owns the tree, the workers only read.

use std::collections::HashSet;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

use crossbeam_channel::{bounded, unbounded, Receiver, Sender};

use crate::error::CoreError;
use crate::model::{flag, Entry, Kind, NodeId, Tree, ROOT};

pub const MAX_THREADS: usize = 4;
pub const DEFAULT_LIMIT: usize = 2_000_000;
/// Above this many nodes a snapshot in between costs too much, only the last one is sent.
const INTERIM_MAX_NODES: usize = 400_000;
const PROGRESS_EVERY: Duration = Duration::from_millis(250);
/// How many entries a worker reads before it looks at the cancel flag again.
const CANCEL_STRIDE: usize = 256;
/// Kernel file systems, these have no real files. Only skipped as a child, never as the root.
const SKIP: [&[u8]; 3] = [b"proc", b"sys", b"dev"];

#[derive(Clone, Copy, Debug)]
pub struct Options {
    pub cross_mounts: bool,
    pub threads: usize,
    pub node_limit: usize,
}

impl Default for Options {
    fn default() -> Self {
        Self { cross_mounts: false, threads: 2, node_limit: DEFAULT_LIMIT }
    }
}

#[derive(Clone, Debug, Default)]
pub struct Progress {
    pub folders: u64,
    pub files: u64,
    pub bytes: u64,
    pub current: PathBuf,
}

pub enum Event {
    Progress(Progress),
    /// A usable tree while the scan still runs.
    Interim(Tree),
}

struct Job {
    id: NodeId,
    path: PathBuf,
}

pub(crate) struct RawEntry {
    pub(crate) entry: Entry,
    pub(crate) dev: u64,
    pub(crate) ino: u64,
    pub(crate) links: u64,
}

struct Listing {
    id: NodeId,
    path: PathBuf,
    entries: Vec<RawEntry>,
    unreadable: bool,
}

/// Returns None when cancelled. A folder that cannot be read never ends the scan.
pub fn scan(
    root: &Path,
    options: Options,
    cancel: &AtomicBool,
    mut on_event: impl FnMut(Event),
) -> Result<Option<Tree>, CoreError> {
    let meta = fs::symlink_metadata(root).map_err(|e| CoreError::io(root, e))?;
    if !meta.is_dir() {
        return Err(CoreError::NotAFolder(root.to_path_buf()));
    }
    let tree = Tree::new(root, &entry_of(Vec::new(), &meta).entry)?;
    let threads = options.threads.clamp(1, MAX_THREADS);
    let (job_tx, job_rx) = bounded::<Job>(threads * 4);
    let (list_tx, list_rx) = unbounded::<Listing>();

    // Nobody waits for these threads. One can hang on a network disk that is gone, and then cancel must still work.
    let stop = Arc::new(AtomicBool::new(false));
    for _ in 0..threads {
        let (jobs, lists, stop) = (job_rx.clone(), list_tx.clone(), stop.clone());
        let work = move || worker(&jobs, &lists, &stop);
        // when not one of them starts, the channel closes and the scan ends by itself
        let _ = std::thread::Builder::new().name("fdh-read".into()).spawn(work);
    }
    drop((job_rx, list_tx));
    let builder = Builder { tree, seen: HashSet::new(), root_dev: meta.dev(), options, progress: Progress::default() };
    let result = builder.run(root, job_tx, &list_rx, cancel, &mut on_event);
    stop.store(true, Ordering::Relaxed);
    result
}

/// A copy to show while the scan runs. Folders in `waiting` are not read yet, so they get a mark: after a
/// cancel this copy is what stays on the screen, and it may not look complete.
fn half_done(tree: &Tree, waiting: impl Iterator<Item = NodeId>) -> Tree {
    let mut copy = tree.clone();
    for id in waiting {
        if let Some(node) = copy.nodes.get_mut(id as usize) {
            node.flags |= flag::TRUNCATED;
        }
    }
    copy.roll_up();
    copy
}

/// Makes the calling thread yield to everything else. In VR a dropped frame is worse than a slow scan.
pub fn lower_priority() {
    // On Linux this counts for one thread only. If it is refused we just go on.
    let _ = rustix::process::nice(15);
}

fn worker(jobs: &Receiver<Job>, lists: &Sender<Listing>, cancel: &AtomicBool) {
    lower_priority();
    for job in jobs {
        if cancel.load(Ordering::Relaxed) {
            return;
        }
        let (entries, unreadable) = read_folder(&job.path, cancel);
        if lists.send(Listing { id: job.id, path: job.path, entries, unreadable }).is_err() {
            return;
        }
    }
}

fn read_folder(path: &Path, cancel: &AtomicBool) -> (Vec<RawEntry>, bool) {
    let Ok(reader) = fs::read_dir(path) else {
        return (Vec::new(), true);
    };
    let mut entries = Vec::new();
    let mut unreadable = false;
    for (n, item) in reader.enumerate() {
        if n % CANCEL_STRIDE == 0 && cancel.load(Ordering::Relaxed) {
            break;
        }
        let Ok(item) = item else {
            // an error here can repeat forever, so stop with this folder
            unreadable = true;
            break;
        };
        // metadata() of a DirEntry does not follow symlinks. Gone in the meantime is normal.
        match item.metadata() {
            Ok(meta) => entries.push(entry_of(item.file_name().as_bytes().to_vec(), &meta)),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(_) => unreadable = true,
        }
    }
    (entries, unreadable)
}

fn entry_of(name: Vec<u8>, meta: &fs::Metadata) -> RawEntry {
    let kind = if meta.is_dir() {
        Kind::Dir
    } else if meta.is_file() {
        Kind::File
    } else if meta.file_type().is_symlink() {
        Kind::Symlink
    } else {
        Kind::Other
    };
    let entry = Entry {
        name,
        kind,
        size: meta.blocks().saturating_mul(512),
        apparent: meta.len(),
        mtime: meta.mtime(),
        flags: 0,
        exec: meta.mode() & 0o111 != 0,
    };
    RawEntry { entry, dev: meta.dev(), ino: meta.ino(), links: meta.nlink() }
}

/// Files that did not fit in the tree any more.
#[derive(Default)]
struct Rest {
    size: u64,
    apparent: u64,
    files: u32,
}

struct Builder {
    tree: Tree,
    seen: HashSet<(u64, u64)>,
    root_dev: u64,
    options: Options,
    progress: Progress,
}

impl Builder {
    fn run(
        mut self,
        root: &Path,
        jobs: Sender<Job>,
        lists: &Receiver<Listing>,
        cancel: &AtomicBool,
        on_event: &mut impl FnMut(Event),
    ) -> Result<Option<Tree>, CoreError> {
        // last in, first out: goes deep first and that keeps this list short
        let mut todo = vec![Job { id: ROOT, path: root.to_path_buf() }];
        let mut busy: HashSet<NodeId> = HashSet::new();
        let mut last_progress = Instant::now();
        let mut interim_wait = Duration::from_secs(1);
        let mut last_interim = Instant::now();
        while !busy.is_empty() || !todo.is_empty() {
            if cancel.load(Ordering::Relaxed) {
                return Ok(None);
            }
            while let Some(job) = todo.pop() {
                let id = job.id;
                match jobs.try_send(job) {
                    Ok(()) => {
                        busy.insert(id);
                    }
                    Err(e) => {
                        todo.push(e.into_inner());
                        break;
                    }
                }
            }
            match lists.recv_timeout(Duration::from_millis(100)) {
                Ok(listing) => {
                    busy.remove(&listing.id);
                    self.accept(listing, &mut todo)?;
                }
                Err(e) if e.is_timeout() => {}
                Err(_) => return Ok(None),
            }
            if last_progress.elapsed() >= PROGRESS_EVERY {
                last_progress = Instant::now();
                on_event(Event::Progress(self.progress.clone()));
            }
            if last_interim.elapsed() >= interim_wait && self.tree.len() <= INTERIM_MAX_NODES {
                let waiting = busy.iter().copied().chain(todo.iter().map(|job| job.id));
                on_event(Event::Interim(half_done(&self.tree, waiting)));
                last_interim = Instant::now();
                interim_wait *= 4;
            }
        }
        on_event(Event::Progress(self.progress.clone()));
        if cancel.load(Ordering::Relaxed) {
            return Ok(None);
        }
        self.tree.roll_up();
        self.tree.nodes.shrink_to_fit();
        self.tree.names.shrink_to_fit();
        Ok(Some(self.tree))
    }

    fn accept(&mut self, listing: Listing, todo: &mut Vec<Job>) -> Result<(), CoreError> {
        let Listing { id, path, mut entries, unreadable } = listing;
        self.progress.folders += 1;
        let room = self.options.node_limit.saturating_sub(self.tree.len());
        let mut mark = if unreadable { flag::UNREADABLE } else { 0 };
        let mut rest = Rest::default();
        if entries.len() > room {
            // Folders first: here a folder has only its own few kB, what is in it we dont know yet.
            // Then the biggest files. Files that do not fit still count in the total.
            entries.sort_unstable_by_key(|e| std::cmp::Reverse((e.entry.kind == Kind::Dir, e.entry.size)));
            rest = self.count_rest(&entries.split_off(room));
            mark |= flag::TRUNCATED;
        }
        let mut enter = Vec::new();
        for (n, raw) in entries.iter_mut().enumerate() {
            if raw.entry.kind == Kind::Dir {
                if self.may_enter(raw, &path) {
                    enter.push(n);
                }
            } else {
                if raw.links > 1 && !self.seen.insert((raw.dev, raw.ino)) {
                    raw.entry.flags |= flag::HARD_LINK;
                    raw.entry.size = 0;
                    raw.entry.apparent = 0;
                }
                self.progress.files += 1;
            }
            self.progress.bytes = self.progress.bytes.saturating_add(raw.entry.size);
        }
        let list: Vec<Entry> = entries.into_iter().map(|r| r.entry).collect();
        let first = self.tree.add_children(id, &list)?;
        for n in enter {
            let folder = path.join(std::ffi::OsStr::from_bytes(&list[n].name));
            todo.push(Job { id: first + n as u32, path: folder });
        }
        if let Some(node) = self.tree.nodes.get_mut(id as usize) {
            node.flags |= mark;
            node.size = node.size.saturating_add(rest.size);
            node.apparent = node.apparent.saturating_add(rest.apparent);
            node.files = node.files.saturating_add(rest.files);
        }
        self.progress.current = path;
        Ok(())
    }

    fn count_rest(&mut self, dropped: &[RawEntry]) -> Rest {
        let mut rest = Rest::default();
        for raw in dropped.iter().filter(|r| r.entry.kind != Kind::Dir) {
            rest.files = rest.files.saturating_add(1);
            if raw.links > 1 && !self.seen.insert((raw.dev, raw.ino)) {
                continue;
            }
            rest.size = rest.size.saturating_add(raw.entry.size);
            rest.apparent = rest.apparent.saturating_add(raw.entry.apparent);
        }
        self.progress.files += u64::from(rest.files);
        self.progress.bytes = self.progress.bytes.saturating_add(rest.size);
        rest
    }

    fn may_enter(&self, raw: &mut RawEntry, parent: &Path) -> bool {
        if raw.dev != self.root_dev && !self.options.cross_mounts {
            raw.entry.flags |= flag::MOUNT;
            return false;
        }
        // SD cards and USB disks are below /run/media
        let kernel = (parent == Path::new("/") && SKIP.contains(&raw.entry.name.as_slice()))
            || (parent == Path::new("/run") && raw.entry.name != b"media");
        if kernel {
            raw.entry.flags |= flag::MOUNT;
        }
        !kernel
    }
}

/// One folder, not deeper. None when we cannot read it or were cancelled.
pub(crate) fn list_folder(path: &Path, cancel: &AtomicBool) -> Option<Vec<RawEntry>> {
    let (entries, unreadable) = read_folder(path, cancel);
    (!unreadable && !cancel.load(Ordering::Relaxed)).then_some(entries)
}

pub(crate) fn same_device(a: &Path, b: &Path) -> bool {
    let dev = |p: &Path| fs::symlink_metadata(p).map(|m| m.dev()).ok();
    dev(a).is_some() && dev(a) == dev(b)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::tests::sample;

    #[test]
    fn a_half_scan_does_not_look_complete() {
        let tree = sample();
        let folder = (1..tree.len() as NodeId).find(|id| tree.node(*id).unwrap().kind == Kind::Dir).unwrap();
        assert_eq!(half_done(&tree, std::iter::empty()).node(ROOT).unwrap().flags & flag::INCOMPLETE, 0);
        let half = half_done(&tree, [folder, NodeId::MAX].into_iter());
        assert_ne!(half.node(folder).unwrap().flags & flag::TRUNCATED, 0);
        assert_ne!(half.node(ROOT).unwrap().flags & flag::INCOMPLETE, 0);
    }
}
