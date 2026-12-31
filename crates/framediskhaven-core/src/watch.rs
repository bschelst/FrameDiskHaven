// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Tells which of the open folders changed. Costs nothing while nothing happens.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use crossbeam_channel::{unbounded, Receiver};
use notify::event::ModifyKind;
use notify::{Event, EventKind, RecommendedWatcher, RecursiveMode, Watcher};

use crate::error::CoreError;

pub const MAX_WATCHES: usize = 64;
const QUIET: Duration = Duration::from_millis(500);
/// A file that is written all the time may not hold back the update forever.
const LONGEST: Duration = Duration::from_secs(5);

/// What changed since the last time.
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Changes {
    pub folders: BTreeSet<PathBuf>,
    /// Things that came, went or got another name. A folder in here can be a new one.
    pub renewed: BTreeSet<PathBuf>,
}

enum Note {
    Changed(PathBuf),
    Renewed(PathBuf),
    /// The system could not keep up, so anything can be different.
    Lost,
}

pub struct FolderWatcher {
    watcher: RecommendedWatcher,
    events: Receiver<Note>,
    watched: BTreeSet<PathBuf>,
    pending: Changes,
    first: Option<Instant>,
    last: Instant,
}

impl FolderWatcher {
    pub fn new() -> Result<Self, CoreError> {
        let (tx, events) = unbounded();
        let watcher = notify::recommended_watcher(move |event: notify::Result<Event>| {
            let Ok(event) = event else { return };
            if matches!(event.kind, EventKind::Access(_)) {
                return;
            }
            if event.need_rescan() {
                let _ = tx.send(Note::Lost);
            }
            let renewed = matches!(
                event.kind,
                EventKind::Create(_) | EventKind::Remove(_) | EventKind::Modify(ModifyKind::Name(_))
            );
            for path in event.paths {
                let _ = tx.send(if renewed { Note::Renewed(path) } else { Note::Changed(path) });
            }
        })
        .map_err(|e| CoreError::Watch(e.to_string()))?;
        Ok(Self {
            watcher,
            events,
            watched: BTreeSet::new(),
            pending: Changes::default(),
            first: None,
            last: Instant::now(),
        })
    }

    /// Replaces the list of watched folders. Folders we cannot watch are left out.
    pub fn set(&mut self, folders: impl IntoIterator<Item = PathBuf>) {
        let wanted: BTreeSet<PathBuf> = folders.into_iter().take(MAX_WATCHES).collect();
        for gone in self.watched.difference(&wanted) {
            let _ = self.watcher.unwatch(gone);
        }
        let mut now = BTreeSet::new();
        for folder in wanted {
            if self.watched.contains(&folder) || self.watcher.watch(&folder, RecursiveMode::NonRecursive).is_ok() {
                now.insert(folder);
            }
        }
        self.watched = now;
        self.pending.folders.retain(|p| self.watched.contains(p));
    }

    /// Call this now and then. Gives the changes once it has been quiet for a moment. With `hold` it
    /// only remembers them.
    pub fn poll(&mut self, hold: bool) -> Option<Changes> {
        while let Ok(note) = self.events.try_recv() {
            match note {
                Note::Changed(path) => self.mark(&path),
                Note::Renewed(path) => {
                    self.mark(&path);
                    if self.watched.contains(&path) {
                        // can be another folder with the same name now, so the old watch is worth nothing
                        let _ = self.watcher.unwatch(&path);
                        if self.watcher.watch(&path, RecursiveMode::NonRecursive).is_err() {
                            self.watched.remove(&path);
                        }
                    }
                    self.pending.renewed.insert(path);
                }
                Note::Lost => {
                    for folder in self.watched.clone() {
                        self.mark(&folder);
                    }
                }
            }
        }
        let ready = self.first.is_some_and(|f| self.last.elapsed() >= QUIET || f.elapsed() >= LONGEST);
        if hold || !ready {
            return None;
        }
        self.first = None;
        Some(std::mem::take(&mut self.pending))
    }

    /// Both the folder itself and the one around it: a folder that is deleted has to go from its parent.
    fn mark(&mut self, path: &Path) {
        for folder in [Some(path), path.parent()].into_iter().flatten() {
            if self.watched.contains(folder) {
                self.pending.folders.insert(folder.to_path_buf());
                self.last = Instant::now();
                self.first.get_or_insert(self.last);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wait(w: &mut FolderWatcher) -> Changes {
        let until = Instant::now() + Duration::from_secs(8);
        while Instant::now() < until {
            std::thread::sleep(Duration::from_millis(50));
            if let Some(found) = w.poll(false) {
                return found;
            }
        }
        Changes::default()
    }

    #[test]
    fn reports_a_change_once() {
        let dir = tempfile::tempdir().unwrap();
        let mut w = FolderWatcher::new().unwrap();
        w.set([dir.path().to_path_buf(), PathBuf::from("/does/not/exist")]);
        assert_eq!(w.watched.len(), 1);
        std::fs::write(dir.path().join("new"), "x").unwrap();
        std::thread::sleep(Duration::from_millis(700));
        assert!(w.poll(true).is_none());
        assert!(wait(&mut w).folders.contains(dir.path()));
        assert!(w.poll(false).is_none());
        w.set([]);
        assert!(w.watched.is_empty());
    }

    #[test]
    fn a_deleted_folder_is_told_to_its_parent() {
        let dir = tempfile::tempdir().unwrap();
        let sub = dir.path().join("sub");
        std::fs::create_dir(&sub).unwrap();
        let mut w = FolderWatcher::new().unwrap();
        w.set([dir.path().to_path_buf(), sub.clone()]);
        std::fs::remove_dir(&sub).unwrap();
        let found = wait(&mut w);
        assert!(found.folders.contains(dir.path()) && found.renewed.contains(&sub));
        // made again: must be watched again
        std::fs::create_dir(&sub).unwrap();
        w.set([dir.path().to_path_buf(), sub.clone()]);
        wait(&mut w);
        std::fs::write(sub.join("x"), "x").unwrap();
        assert!(wait(&mut w).folders.contains(&sub));
    }
}
