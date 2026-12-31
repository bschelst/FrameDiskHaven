// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Fuzzy search on names.

use std::cmp::Reverse;
use std::sync::atomic::{AtomicBool, Ordering};

use nucleo_matcher::pattern::{AtomKind, CaseMatching, Normalization, Pattern};
use nucleo_matcher::{Config, Matcher, Utf32Str};

use crate::model::{NodeId, Tree, ROOT};

pub const MAX_HITS: usize = 500;
const MAX_QUERY: usize = 200;
const CANCEL_STRIDE: usize = 4096;

/// Best match first, on a tie the biggest first. None when cancelled.
pub fn search(tree: &Tree, scope: NodeId, query: &str, limit: usize, cancel: &AtomicBool) -> Option<Vec<NodeId>> {
    let query: String = query.trim().chars().take(MAX_QUERY).collect();
    if query.is_empty() {
        return Some(Vec::new());
    }
    let pattern = Pattern::new(&query, CaseMatching::Ignore, Normalization::Smart, AtomKind::Fuzzy);
    let mut matcher = Matcher::new(Config::DEFAULT);
    let mut buffer = Vec::new();
    let mut hits: Vec<(u32, u64, NodeId)> = Vec::new();
    let mut seen = 0usize;
    let mut stopped = false;
    let keep = limit.min(MAX_HITS);
    tree.walk(scope, |id, node| {
        seen += 1;
        if seen.is_multiple_of(CANCEL_STRIDE) && cancel.load(Ordering::Relaxed) {
            stopped = true;
            return false;
        }
        if id != ROOT {
            let name = String::from_utf8_lossy(tree.name(id));
            if let Some(score) = pattern.score(Utf32Str::new(&name, &mut buffer), &mut matcher) {
                hits.push((score, node.size, id));
                if hits.len() >= MAX_HITS * 8 {
                    best(&mut hits, keep);
                }
            }
        }
        true
    });
    if stopped {
        return None;
    }
    best(&mut hits, keep);
    Some(hits.into_iter().map(|h| h.2).collect())
}

fn best(hits: &mut Vec<(u32, u64, NodeId)>, keep: usize) {
    hits.sort_unstable_by_key(|(score, size, id)| (Reverse(*score), Reverse(*size), *id));
    hits.truncate(keep);
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::tests::sample;

    #[test]
    fn finds_and_limits() {
        let t = sample();
        let go = AtomicBool::new(false);
        let hits = search(&t, ROOT, "flm", 10, &go).unwrap();
        assert_eq!(t.name(hits[0]), b"film.mkv");
        assert!(search(&t, ROOT, "  ", 10, &go).unwrap().is_empty());
        // signs like ! have no special meaning
        assert!(search(&t, ROOT, "!film", 10, &go).unwrap().is_empty());
        assert!(search(&t, ROOT, "zzzz", 10, &go).unwrap().is_empty());
        assert_eq!(search(&t, ROOT, "o", 1, &go).unwrap().len(), 1);
    }
}
