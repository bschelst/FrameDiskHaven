// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! The tree: one flat list of nodes plus one list of name bytes.

use std::ffi::OsStr;
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};

use crate::class::FileClass;
use crate::error::CoreError;

pub type NodeId = u32;

pub const ROOT: NodeId = 0;
pub const NO_PARENT: NodeId = u32::MAX;

pub mod flag {
    /// We were not allowed to read this folder, so the total is not complete.
    pub const UNREADABLE: u8 = 1;
    /// Another file system starts here and we did not enter it.
    pub const MOUNT: u8 = 2;
    /// The node limit was reached before this folder was read completely.
    pub const TRUNCATED: u8 = 4;
    /// A second name for a file that is counted already.
    pub const HARD_LINK: u8 = 8;
    /// Something below this folder is not readable or not complete.
    pub const INCOMPLETE: u8 = 16;
    pub const ALL: u8 = 31;
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Kind {
    File = 0,
    Dir = 1,
    Symlink = 2,
    Other = 3,
}

impl Kind {
    pub fn from_u8(value: u8) -> Option<Self> {
        [Self::File, Self::Dir, Self::Symlink, Self::Other].get(usize::from(value)).copied()
    }
}

/// For a folder, `size`, `apparent`, `files` and `mtime` include everything below it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Node {
    pub size: u64,
    pub apparent: u64,
    pub mtime: i64,
    pub parent: NodeId,
    pub first_child: NodeId,
    pub child_count: u32,
    pub files: u32,
    pub(crate) name_off: u32,
    pub(crate) name_len: u16,
    pub kind: Kind,
    pub class: FileClass,
    pub flags: u8,
}

/// What a scan knows about one entry before it is in the tree.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    pub name: Vec<u8>,
    pub kind: Kind,
    pub size: u64,
    pub apparent: u64,
    pub mtime: i64,
    pub flags: u8,
    /// Has the right to run. Tells what a file without extension is.
    pub exec: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Tree {
    pub(crate) nodes: Vec<Node>,
    pub(crate) names: Vec<u8>,
}

fn class_of(entry: &Entry) -> FileClass {
    if entry.kind == Kind::Dir {
        return FileClass::Other;
    }
    // on an SD card everything can have this right, so an extension goes first
    if entry.kind == Kind::File && entry.exec && !entry.name.contains(&b'.') {
        return FileClass::Program;
    }
    FileClass::of_name(&entry.name)
}

impl Tree {
    pub fn new(root: &Path, entry: &Entry) -> Result<Self, CoreError> {
        let mut tree = Self { nodes: Vec::new(), names: Vec::new() };
        let named = Entry { name: root.as_os_str().as_bytes().to_vec(), ..entry.clone() };
        tree.push(NO_PARENT, &named)?;
        Ok(tree)
    }

    fn push(&mut self, parent: NodeId, entry: &Entry) -> Result<NodeId, CoreError> {
        let id = u32::try_from(self.nodes.len()).map_err(|_| CoreError::TreeFull)?;
        let name_off = u32::try_from(self.names.len()).map_err(|_| CoreError::TreeFull)?;
        let name_len = u16::try_from(entry.name.len()).map_err(|_| CoreError::TreeFull)?;
        if id == NO_PARENT {
            return Err(CoreError::TreeFull);
        }
        self.names.extend_from_slice(&entry.name);
        let is_file = entry.kind != Kind::Dir;
        self.nodes.push(Node {
            size: entry.size,
            apparent: entry.apparent,
            mtime: entry.mtime,
            parent,
            first_child: 0,
            child_count: 0,
            files: u32::from(is_file),
            name_off,
            name_len,
            kind: entry.kind,
            class: class_of(entry),
            flags: entry.flags,
        });
        Ok(id)
    }

    /// Puts all children of a folder in one go, so they sit next to each other.
    pub(crate) fn add_children(&mut self, parent: NodeId, entries: &[Entry]) -> Result<NodeId, CoreError> {
        let first = u32::try_from(self.nodes.len()).map_err(|_| CoreError::TreeFull)?;
        for entry in entries {
            self.push(parent, entry)?;
        }
        if let Some(node) = self.nodes.get_mut(parent as usize) {
            node.first_child = first;
            node.child_count = u32::try_from(entries.len()).map_err(|_| CoreError::TreeFull)?;
        }
        Ok(first)
    }

    /// Adds everything up to the root. Only valid while each child has a higher id than its parent,
    /// so directly after a scan, and only once.
    pub(crate) fn roll_up(&mut self) {
        for id in (1..self.nodes.len()).rev() {
            let child = self.nodes[id];
            if let Some(parent) = self.nodes.get_mut(child.parent as usize) {
                parent.size = parent.size.saturating_add(child.size);
                parent.apparent = parent.apparent.saturating_add(child.apparent);
                parent.files = parent.files.saturating_add(child.files);
                parent.mtime = parent.mtime.max(child.mtime);
                if child.flags & (flag::UNREADABLE | flag::TRUNCATED | flag::INCOMPLETE) != 0 {
                    parent.flags |= flag::INCOMPLETE;
                }
            }
        }
    }

    pub fn len(&self) -> usize {
        self.nodes.len()
    }

    pub fn is_empty(&self) -> bool {
        self.nodes.is_empty()
    }

    pub fn node(&self, id: NodeId) -> Option<&Node> {
        self.nodes.get(id as usize)
    }

    pub fn children(&self, id: NodeId) -> std::ops::Range<NodeId> {
        self.node(id).map_or(0..0, |n| n.first_child..n.first_child.saturating_add(n.child_count))
    }

    pub fn name(&self, id: NodeId) -> &[u8] {
        self.node(id)
            .and_then(|n| {
                let from = n.name_off as usize;
                self.names.get(from..from + usize::from(n.name_len))
            })
            .unwrap_or_default()
    }

    pub fn root_path(&self) -> PathBuf {
        PathBuf::from(OsStr::from_bytes(self.name(ROOT)))
    }

    /// From the root down to `id`, both included. Empty for an id we do not know.
    pub fn ancestry(&self, id: NodeId) -> Vec<NodeId> {
        let mut line = Vec::new();
        let mut at = id;
        while let Some(node) = self.node(at) {
            line.push(at);
            if node.parent == NO_PARENT || line.len() > self.nodes.len() {
                break;
            }
            at = node.parent;
        }
        line.reverse();
        line
    }

    pub fn path(&self, id: NodeId) -> Option<PathBuf> {
        self.node(id)?;
        let mut path = PathBuf::new();
        for step in self.ancestry(id) {
            path.push(OsStr::from_bytes(self.name(step)));
        }
        Some(path)
    }

    pub fn find(&self, path: &Path) -> Option<NodeId> {
        let rest = path.strip_prefix(self.root_path()).ok()?;
        rest.iter().try_fold(ROOT, |at, part| self.children(at).find(|c| self.name(*c) == part.as_bytes()))
    }

    /// Visits `start` and everything below. Stop early by returning false.
    pub fn walk(&self, start: NodeId, mut visit: impl FnMut(NodeId, &Node) -> bool) {
        let mut stack = vec![start];
        while let Some(id) = stack.pop() {
            let Some(node) = self.node(id) else { continue };
            if !visit(id, node) {
                return;
            }
            stack.extend(self.children(id));
        }
    }

    /// Copy with only the reachable nodes, parents always before children.
    pub fn compact(&self) -> Self {
        let mut out = Self { nodes: Vec::with_capacity(self.nodes.len()), names: Vec::with_capacity(self.names.len()) };
        let mut source: Vec<NodeId> = Vec::with_capacity(self.nodes.len());
        if let Some(root) = self.node(ROOT) {
            out.copy_node(self, ROOT, *root, NO_PARENT);
            source.push(ROOT);
        }
        let mut at = 0;
        while at < source.len() {
            let range = self.children(source[at]);
            out.nodes[at].first_child = out.nodes.len() as u32;
            for child in range {
                if let Some(node) = self.node(child) {
                    out.copy_node(self, child, *node, at as u32);
                    source.push(child);
                }
            }
            at += 1;
        }
        out
    }

    fn copy_node(&mut self, from: &Self, id: NodeId, node: Node, parent: NodeId) {
        let name_off = self.names.len() as u32;
        self.names.extend_from_slice(from.name(id));
        self.nodes.push(Node { parent, name_off, ..node });
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    pub fn entry(name: &str, kind: Kind, size: u64, mtime: i64) -> Entry {
        Entry { name: name.as_bytes().to_vec(), kind, size, apparent: size, mtime, flags: 0, exec: false }
    }

    /// /r with docs(a.txt 10, old.iso 500), big(film.mkv 9000), note.md 5
    pub fn sample() -> Tree {
        let mut t = Tree::new(Path::new("/r"), &entry("", Kind::Dir, 1, 0)).unwrap();
        let first = t
            .add_children(
                0,
                &[entry("docs", Kind::Dir, 1, 5), entry("big", Kind::Dir, 1, 6), entry("note.md", Kind::File, 5, 100)],
            )
            .unwrap();
        t.add_children(first, &[entry("a.txt", Kind::File, 10, 900), entry("old.iso", Kind::File, 500, 10)]).unwrap();
        t.add_children(first + 1, &[entry("film.mkv", Kind::File, 9000, 50)]).unwrap();
        t.roll_up();
        t
    }

    #[test]
    fn node_stays_small() {
        assert!(std::mem::size_of::<Node>() <= 56);
    }

    #[test]
    fn totals_and_paths() {
        let t = sample();
        let root = t.node(ROOT).unwrap();
        assert_eq!((root.size, root.files, root.mtime), (9518, 4, 900));
        let film = t.find(Path::new("/r/big/film.mkv")).unwrap();
        assert_eq!(t.path(film).unwrap(), Path::new("/r/big/film.mkv"));
        assert_eq!(t.node(film).unwrap().class, FileClass::Video);
        assert_eq!(t.find(Path::new("/r/nope")), None);
        assert_eq!(t.find(Path::new("/other")), None);
    }

    #[test]
    fn unknown_ids_are_harmless() {
        let t = sample();
        assert!(t.node(999).is_none() && t.path(999).is_none());
        assert!(t.children(999).is_empty() && t.name(999).is_empty() && t.ancestry(999).is_empty());
    }

    #[test]
    fn compact_keeps_the_tree() {
        let t = sample();
        let c = t.compact();
        assert_eq!(c.len(), t.len());
        let mut paths = Vec::new();
        c.walk(ROOT, |id, _| {
            paths.push(c.path(id).unwrap());
            true
        });
        assert_eq!(paths.len(), 7);
        assert!(paths.iter().all(|p| t.find(p).is_some()));
        assert_eq!(c.node(ROOT).unwrap().size, 9518);
    }
}
