// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Puts a fresh listing of one folder in an existing tree, for live updates.

use std::collections::{BTreeSet, HashMap, HashSet};
use std::ffi::OsStr;
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use crate::error::CoreError;
use crate::model::{flag, Entry, Kind, Node, NodeId, Tree, ROOT};
use crate::scan::{scan, Options, RawEntry};

/// Reads `folder` again. Returns None when nothing is different or the folder is not in the tree.
/// Subfolders that we know already keep their old contents, new ones are scanned. So are the ones in
/// `renewed`: these have the same name as before, but can be another folder now.
pub fn refresh(
    tree: &Tree,
    folder: &Path,
    renewed: &BTreeSet<PathBuf>,
    options: Options,
    cancel: &AtomicBool,
) -> Result<Option<Tree>, CoreError> {
    let Some(id) = tree.find(folder) else { return Ok(None) };
    if tree.node(id).is_none_or(|n| n.kind != Kind::Dir || n.flags & (flag::MOUNT | flag::TRUNCATED) != 0) {
        return Ok(None);
    }
    let Some(raw) = crate::scan::list_folder(folder, cancel) else { return Ok(None) };
    let mut old: HashMap<&[u8], NodeId> = tree.children(id).map(|c| (tree.name(c), c)).collect();
    let mut listing = count_links_once(tree, &old, raw);
    let mut room = options.node_limit.saturating_add(old.len()).saturating_sub(tree.len());
    let too_many = listing.len() > room;
    let mut rest = Sums::default();
    if too_many {
        // the folders we know hold the most, then new folders, then the biggest files
        listing.sort_unstable_by_key(|e| {
            std::cmp::Reverse((known_dir(tree, &old, e).is_some(), e.kind == Kind::Dir, e.size))
        });
        // what does not fit still counts in the total
        rest = listing
            .split_off(room)
            .iter()
            .filter(|e| e.kind != Kind::Dir)
            .fold(rest, |sum, e| sum.plus(e.size, e.apparent, 1));
    }
    room -= listing.len();
    let path_of = |name: &[u8]| folder.join(OsStr::from_bytes(name));
    let again = listing.iter().any(|e| e.kind == Kind::Dir && renewed.contains(&path_of(&e.name)));
    if !again && !differs(tree, &old, &listing) {
        return Ok(None);
    }
    old.retain(|name, _| !renewed.contains(&path_of(name)));
    let (mut fresh, mut mounts) = (Vec::new(), Vec::new());
    for entry in listing.iter().filter(|e| e.kind == Kind::Dir && known_dir(tree, &old, e).is_none()) {
        let path = path_of(&entry.name);
        // a folder can be gone again before we get here, or be a mount
        if !options.cross_mounts && !crate::scan::same_device(folder, &path) {
            mounts.push(entry.name.clone());
            continue;
        }
        match scan(&path, Options { node_limit: room, ..options }, cancel, |_| {}) {
            Ok(Some(sub)) => {
                room = room.saturating_sub(sub.len());
                fresh.push((entry.name.clone(), sub));
            }
            Ok(None) => return Ok(None),
            Err(_) => {}
        }
    }
    for entry in listing.iter_mut().filter(|e| mounts.contains(&e.name)) {
        entry.flags |= flag::MOUNT;
    }
    let mut next = tree.clone();
    let before: Vec<Node> = tree.children(id).filter_map(|c| tree.node(c).copied()).collect();
    next.replace_children(id, &old, &before, &listing, &fresh, rest)?;
    if let Some(node) = next.nodes.get_mut(id as usize).filter(|_| too_many) {
        node.flags |= flag::TRUNCATED;
    }
    // the old listing stays behind as loose nodes, without this the memory grows with each change
    Ok(Some(next.compact()))
}

/// A file with more names counts for one name. We only see this folder here, so a name that was
/// a second one stays that, unless the counted name next to it is gone. The next scan is exact again.
fn count_links_once(tree: &Tree, old: &HashMap<&[u8], NodeId>, raw: Vec<RawEntry>) -> Vec<Entry> {
    let names: HashSet<&[u8]> = raw.iter().map(|r| r.entry.name.as_slice()).collect();
    let gone: HashSet<u64> = old
        .iter()
        .filter(|(name, _)| !names.contains(*name))
        .filter_map(|(_, id)| tree.node(*id))
        .filter(|n| n.kind != Kind::Dir && n.flags & flag::HARD_LINK == 0)
        .map(|n| n.apparent)
        .collect();
    let was_second = |r: &RawEntry| {
        let node = old.get(r.entry.name.as_slice()).and_then(|id| tree.node(*id));
        node.map(|n| n.flags & flag::HARD_LINK != 0)
    };
    let is_linked = |r: &RawEntry| r.links > 1 && r.entry.kind != Kind::Dir;
    // the name that counted before goes first
    let mut taken: HashMap<(u64, u64), Vec<u8>> = raw
        .iter()
        .filter(|r| is_linked(r) && was_second(r) == Some(false))
        .map(|r| ((r.dev, r.ino), r.entry.name.clone()))
        .collect();
    let second_before: HashSet<(u64, u64)> =
        raw.iter().filter(|r| is_linked(r) && was_second(r) == Some(true)).map(|r| (r.dev, r.ino)).collect();
    let mut list = Vec::with_capacity(raw.len());
    for r in &raw {
        let mut entry = r.entry.clone();
        if is_linked(r) {
            let key = (r.dev, r.ino);
            let elsewhere =
                second_before.contains(&key) && !taken.contains_key(&key) && !gone.contains(&entry.apparent);
            let counts = !elsewhere && *taken.entry(key).or_insert_with(|| entry.name.clone()) == entry.name;
            if !counts {
                entry.flags |= flag::HARD_LINK;
                entry.size = 0;
                entry.apparent = 0;
            }
        }
        list.push(entry);
    }
    list
}

fn known_dir(tree: &Tree, old: &HashMap<&[u8], NodeId>, entry: &Entry) -> Option<NodeId> {
    old.get(entry.name.as_slice()).copied().filter(|c| tree.node(*c).is_some_and(|n| n.kind == Kind::Dir))
}

fn differs(tree: &Tree, old: &HashMap<&[u8], NodeId>, listing: &[Entry]) -> bool {
    old.len() != listing.len()
        || listing.iter().any(|e| {
            old.get(e.name.as_slice()).and_then(|c| tree.node(*c)).is_none_or(|n| {
                n.kind != e.kind
                    || (n.kind != Kind::Dir
                        && (n.size, n.apparent, n.mtime, n.flags) != (e.size, e.apparent, e.mtime, e.flags))
            })
        })
}

#[derive(Clone, Copy, Default)]
struct Sums {
    size: u64,
    apparent: u64,
    files: u32,
}

impl Sums {
    fn plus(self, size: u64, apparent: u64, files: u32) -> Self {
        Self {
            size: self.size.saturating_add(size),
            apparent: self.apparent.saturating_add(apparent),
            files: self.files.saturating_add(files),
        }
    }
}

impl Tree {
    fn replace_children(
        &mut self,
        id: NodeId,
        old: &HashMap<&[u8], NodeId>,
        before: &[Node],
        listing: &[Entry],
        fresh: &[(Vec<u8>, Tree)],
        rest: Sums,
    ) -> Result<(), CoreError> {
        let first = self.add_children(id, listing)?;
        for (n, entry) in listing.iter().enumerate() {
            let new_id = first + n as u32;
            let known = old.get(entry.name.as_slice()).and_then(|c| self.node(*c).copied());
            match known {
                Some(node) if node.kind == Kind::Dir && entry.kind == Kind::Dir => {
                    self.move_node(new_id, node);
                }
                _ => {
                    if let Some((_, sub)) = fresh.iter().find(|(name, _)| *name == entry.name) {
                        self.graft(new_id, sub)?;
                    }
                }
            }
        }
        let after: Vec<Node> = self.children(id).filter_map(|c| self.node(c).copied()).collect();
        self.carry_up(id, before, &after, rest);
        Ok(())
    }

    /// The old place stays behind as a loose node. compact() cleans that up.
    fn move_node(&mut self, to: NodeId, node: Node) {
        if let Some(slot) = self.nodes.get_mut(to as usize) {
            *slot = Node { name_off: slot.name_off, name_len: slot.name_len, parent: slot.parent, ..node };
        }
        for child in self.children(to) {
            if let Some(c) = self.nodes.get_mut(child as usize) {
                c.parent = to;
            }
        }
    }

    fn graft(&mut self, at: NodeId, sub: &Tree) -> Result<(), CoreError> {
        let base = u32::try_from(self.nodes.len()).map_err(|_| CoreError::TreeFull)?;
        let names = u32::try_from(self.names.len()).map_err(|_| CoreError::TreeFull)?;
        if self.nodes.len() + sub.nodes.len() >= u32::MAX as usize
            || self.names.len() + sub.names.len() >= u32::MAX as usize
        {
            return Err(CoreError::TreeFull);
        }
        // the root of `sub` takes the place of the node that is there already
        let shift = |old: NodeId| if old == ROOT { at } else { old - 1 + base };
        self.names.extend_from_slice(&sub.names);
        self.nodes.extend(sub.nodes.iter().skip(1).map(|n| Node {
            parent: shift(n.parent),
            first_child: n.first_child.saturating_sub(1).saturating_add(base),
            name_off: n.name_off + names,
            ..*n
        }));
        if let (Some(slot), Some(root)) = (self.nodes.get_mut(at as usize), sub.nodes.first()) {
            *slot = Node {
                name_off: slot.name_off,
                name_len: slot.name_len,
                parent: slot.parent,
                first_child: root.first_child.saturating_sub(1).saturating_add(base),
                ..*root
            };
        }
        Ok(())
    }

    fn carry_up(&mut self, id: NodeId, before: &[Node], after: &[Node], rest: Sums) {
        let sum = |start: Sums, list: &[Node]| list.iter().fold(start, |s, n| s.plus(n.size, n.apparent, n.files));
        let (old, new) = (sum(Sums::default(), before), sum(rest, after));
        let newest = after.iter().map(|n| n.mtime).max().unwrap_or(i64::MIN);
        if let Some(n) = self.nodes.get_mut(id as usize) {
            // we could read it just now
            n.flags &= !flag::UNREADABLE;
        }
        for up in self.ancestry(id).into_iter().rev() {
            let open = flag::UNREADABLE | flag::TRUNCATED | flag::INCOMPLETE;
            let part = self.children(up).filter_map(|c| self.node(c)).any(|c| c.flags & open != 0);
            if let Some(n) = self.nodes.get_mut(up as usize) {
                n.size = n.size.saturating_sub(old.size).saturating_add(new.size);
                n.apparent = n.apparent.saturating_sub(old.apparent).saturating_add(new.apparent);
                n.files = n.files.saturating_sub(old.files).saturating_add(new.files);
                n.mtime = n.mtime.max(newest);
                n.flags = if part { n.flags | flag::INCOMPLETE } else { n.flags & !flag::INCOMPLETE };
            }
        }
    }
}
