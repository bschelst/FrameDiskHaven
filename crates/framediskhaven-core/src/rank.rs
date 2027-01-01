// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! What eats the disk. Everything here only reads the tree.

use std::cmp::Reverse;
use std::collections::BinaryHeap;

use crate::class::FileClass;
use crate::model::{flag, Kind, Node, NodeId, Tree};

pub const DAY: i64 = 86_400;
/// Some programs, like flatpak, give their files a date of 1970 or 1980. That is no date, so it is not old either.
const FIRST_REAL_DATE: i64 = 3_653 * DAY;
pub const MAX_ROWS: usize = 200;

/// Keeps the n highest, without sorting the whole disk.
struct Top<K: Ord> {
    heap: BinaryHeap<Reverse<(K, Reverse<NodeId>)>>,
    limit: usize,
}

impl<K: Ord> Top<K> {
    fn new(limit: usize) -> Self {
        let limit = limit.min(MAX_ROWS);
        Self { heap: BinaryHeap::with_capacity(limit + 1), limit }
    }

    fn offer(&mut self, key: K, id: NodeId) {
        self.heap.push(Reverse((key, Reverse(id))));
        if self.heap.len() > self.limit {
            self.heap.pop();
        }
    }

    fn into_ids(self) -> Vec<NodeId> {
        self.heap.into_sorted_vec().into_iter().map(|Reverse((_, Reverse(id)))| id).collect()
    }
}

fn top_files<K: Ord>(tree: &Tree, scope: NodeId, limit: usize, key: impl Fn(&Node) -> Option<K>) -> Vec<NodeId> {
    let mut top = Top::new(limit);
    tree.walk(scope, |id, node| {
        if node.kind == Kind::File && node.flags & flag::HARD_LINK == 0 {
            if let Some(k) = key(node) {
                top.offer(k, id);
            }
        }
        true
    });
    top.into_ids()
}

pub fn biggest_files(tree: &Tree, scope: NodeId, limit: usize) -> Vec<NodeId> {
    top_files(tree, scope, limit, |n| (n.size > 0).then_some(n.size))
}

/// Big files that nobody changed for a year.
pub fn old_big_files(tree: &Tree, scope: NodeId, limit: usize, now: i64) -> Vec<NodeId> {
    top_files(tree, scope, limit, |n| {
        (n.size > 0 && (FIRST_REAL_DATE..now - 365 * DAY).contains(&n.mtime)).then_some(n.size)
    })
}

/// Newest first. A date in the future (wrong clock) does not count.
pub fn changed_this_week(tree: &Tree, scope: NodeId, limit: usize, now: i64) -> Vec<NodeId> {
    top_files(tree, scope, limit, |n| (now - 7 * DAY..=now + DAY).contains(&n.mtime).then_some(n.mtime))
}

/// With `focused`, a folder is left out when one subfolder holds over 90% of it. Without that the
/// list is mostly the way down to one big folder.
pub fn biggest_folders(tree: &Tree, scope: NodeId, limit: usize, focused: bool) -> Vec<NodeId> {
    let mut top = Top::new(limit);
    tree.walk(scope, |id, node| {
        if node.kind == Kind::Dir && id != scope && node.size > 0 && !(focused && is_shell(tree, id, node)) {
            top.offer(node.size, id);
        }
        true
    });
    top.into_ids()
}

fn is_shell(tree: &Tree, id: NodeId, node: &Node) -> bool {
    tree.children(id)
        .filter_map(|c| tree.node(c))
        .any(|c| c.kind == Kind::Dir && u128::from(c.size) * 10 > u128::from(node.size) * 9)
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ClassTotal {
    pub size: u64,
    pub files: u64,
}

pub fn by_class(tree: &Tree, scope: NodeId) -> [ClassTotal; FileClass::COUNT] {
    let mut totals = [ClassTotal::default(); FileClass::COUNT];
    tree.walk(scope, |_, node| {
        if node.kind != Kind::Dir {
            let slot = &mut totals[node.class as usize];
            slot.size = slot.size.saturating_add(node.size);
            slot.files += 1;
        }
        true
    });
    totals
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::tests::sample;
    use crate::model::ROOT;

    fn names(t: &Tree, ids: &[NodeId]) -> Vec<String> {
        ids.iter().map(|i| crate::text::display_name(t.name(*i))).collect()
    }

    #[test]
    fn files() {
        let t = sample();
        assert_eq!(names(&t, &biggest_files(&t, ROOT, 2)), ["film.mkv", "old.iso"]);
        assert_eq!(names(&t, &changed_this_week(&t, ROOT, 2, 7 * DAY + 60)), ["a.txt", "note.md"]);
        let docs = t.find(std::path::Path::new("/r/docs")).unwrap();
        assert_eq!(names(&t, &biggest_files(&t, docs, 9)), ["old.iso", "a.txt"]);
        assert!(biggest_files(&t, ROOT, 0).is_empty() && biggest_files(&t, 999, 5).is_empty());
    }

    #[test]
    fn old_is_a_year_and_has_a_real_date() {
        use crate::model::tests::entry;
        let now = 20_000 * DAY;
        let mut t = Tree::new(std::path::Path::new("/r"), &entry("", Kind::Dir, 0, 0)).unwrap();
        let dates =
            [("new", now), ("old", now - 366 * DAY), ("older", 5_000 * DAY), ("1970", 0), ("1980", 3_652 * DAY)];
        t.add_children(ROOT, &dates.map(|(name, date)| entry(name, Kind::File, 100, date))).unwrap();
        t.roll_up();
        assert_eq!(names(&t, &old_big_files(&t, ROOT, 5, now)), ["old", "older"]);
    }

    #[test]
    fn folders_and_classes() {
        let t = sample();
        assert_eq!(names(&t, &biggest_folders(&t, ROOT, 5, false)), ["big", "docs"]);
        let sum: u64 = by_class(&t, ROOT).iter().map(|c| c.size).sum();
        assert_eq!(sum, 9515);
        assert_eq!(by_class(&t, ROOT)[FileClass::Video as usize], ClassTotal { size: 9000, files: 1 });
    }

    #[test]
    fn focused_hides_the_way_down() {
        use crate::model::tests::entry;
        let mut t = Tree::new(std::path::Path::new("/r"), &entry("", Kind::Dir, 0, 0)).unwrap();
        let a = t.add_children(ROOT, &[entry("a", Kind::Dir, 0, 0)]).unwrap();
        let b = t.add_children(a, &[entry("b", Kind::Dir, 0, 0)]).unwrap();
        t.add_children(b, &[entry("x", Kind::File, 100, 0)]).unwrap();
        t.roll_up();
        assert_eq!(names(&t, &biggest_folders(&t, ROOT, 5, false)), ["a", "b"]);
        assert_eq!(names(&t, &biggest_folders(&t, ROOT, 5, true)), ["b"]);
    }
}
