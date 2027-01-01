// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Scans real folders in a temp dir and compares with `du`.

#![allow(clippy::unwrap_used)]

use std::collections::BTreeSet;
use std::ffi::OsStr;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{symlink, PermissionsExt};
use std::path::Path;
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

use framediskhaven_core::model::{flag, ROOT};
use framediskhaven_core::scan::{scan, Event, Options};
use framediskhaven_core::{patch, rank, Kind, Tree};

fn run(root: &Path, options: Options) -> Tree {
    scan(root, options, &AtomicBool::new(false), |_| {}).unwrap().unwrap()
}

fn du(root: &Path) -> u64 {
    let out = Command::new("du").args(["-s", "--block-size=1", "--one-file-system"]).arg(root).output().unwrap();
    String::from_utf8_lossy(&out.stdout).split_whitespace().next().unwrap().parse().unwrap()
}

fn messy(root: &Path) {
    fs::create_dir_all(root.join("empty")).unwrap();
    fs::create_dir_all(root.join("a/b/c")).unwrap();
    fs::write(root.join("a/one.bin"), vec![1u8; 70_000]).unwrap();
    fs::hard_link(root.join("a/one.bin"), root.join("a/b/again.bin")).unwrap();
    symlink("..", root.join("a/b/loop")).unwrap();
    symlink("/nowhere", root.join("dangling")).unwrap();
    let sparse = fs::File::create(root.join("sparse.img")).unwrap();
    sparse.set_len(1 << 30).unwrap();
    fs::write(root.join(OsStr::from_bytes(b"bad\xff\xfename")), "x").unwrap();
    fs::write(root.join("line\nbreak"), "y").unwrap();
    assert!(Command::new("mkfifo").arg(root.join("pipe")).status().unwrap().success());
}

#[test]
fn totals_match_du() {
    let dir = tempfile::tempdir().unwrap();
    messy(dir.path());
    for threads in [0, 1, 4, 99] {
        let t = run(dir.path(), Options { threads, ..Options::default() });
        assert_eq!(t.node(ROOT).unwrap().size, du(dir.path()));
        assert_eq!(t.len(), 13);
    }
    let t = run(dir.path(), Options::default());
    let loops = t.find(&dir.path().join("a/b/loop")).unwrap();
    assert_eq!(t.node(loops).unwrap().kind, Kind::Symlink);
    let links = ["a/one.bin", "a/b/again.bin"].map(|p| t.node(t.find(&dir.path().join(p)).unwrap()).unwrap().flags);
    assert_eq!(links.iter().filter(|f| **f & flag::HARD_LINK != 0).count(), 1);
    let odd = t.find(&dir.path().join(OsStr::from_bytes(b"bad\xff\xfename"))).unwrap();
    assert!(fs::symlink_metadata(t.path(odd).unwrap()).is_ok());
}

#[test]
fn unreadable_folder_is_marked() {
    let dir = tempfile::tempdir().unwrap();
    let shut = dir.path().join("x/shut");
    fs::create_dir_all(&shut).unwrap();
    fs::set_permissions(&shut, fs::Permissions::from_mode(0o0)).unwrap();
    let t = run(dir.path(), Options::default());
    let is_root = fs::read_dir(&shut).is_ok();
    fs::set_permissions(&shut, fs::Permissions::from_mode(0o700)).unwrap();
    if !is_root {
        assert_ne!(t.node(t.find(&shut).unwrap()).unwrap().flags & flag::UNREADABLE, 0);
        assert_ne!(t.node(ROOT).unwrap().flags & flag::INCOMPLETE, 0);
    }
}

#[test]
fn many_files_deep_folders_and_limit() {
    let dir = tempfile::tempdir().unwrap();
    let many = dir.path().join("many");
    fs::create_dir(&many).unwrap();
    for n in 0..10_000 {
        fs::File::create(many.join(n.to_string())).unwrap();
    }
    let deep = (0..200).fold(dir.path().to_path_buf(), |p, _| p.join("d"));
    fs::create_dir_all(&deep).unwrap();
    let t = run(dir.path(), Options::default());
    assert_eq!(t.len(), 1 + 1 + 10_000 + 200);
    assert_eq!(t.ancestry(t.find(&deep).unwrap()).len(), 201);
    let small = run(dir.path(), Options { node_limit: 500, ..Options::default() });
    assert!(small.len() <= 500);
    assert_ne!(small.node(ROOT).unwrap().flags & flag::INCOMPLETE, 0);
}

#[test]
fn the_limit_keeps_big_folders_and_the_total() {
    let dir = tempfile::tempdir().unwrap();
    fs::create_dir(dir.path().join("huge")).unwrap();
    fs::write(dir.path().join("huge/film"), vec![1u8; 900_000]).unwrap();
    for n in 0..30 {
        fs::write(dir.path().join(format!("f{n}")), vec![1u8; 20_000]).unwrap();
    }
    fs::hard_link(dir.path().join("f0"), dir.path().join("f0-again")).unwrap();
    let t = run(dir.path(), Options { node_limit: 10, threads: 1, ..Options::default() });
    assert!(t.len() <= 10 && t.find(&dir.path().join("huge")).is_some());
    assert_eq!(t.node(ROOT).unwrap().size, du(dir.path()));
    assert_eq!(t.node(ROOT).unwrap().files, 32);
    assert_ne!(t.node(ROOT).unwrap().flags & flag::TRUNCATED, 0);
}

#[test]
fn bad_roots_and_cancel() {
    let dir = tempfile::tempdir().unwrap();
    let go = AtomicBool::new(false);
    fs::write(dir.path().join("f"), "x").unwrap();
    assert!(scan(&dir.path().join("f"), Options::default(), &go, |_| {}).is_err());
    assert!(scan(Path::new("/does/not/exist"), Options::default(), &go, |_| {}).is_err());
    let stop = AtomicBool::new(false);
    let mut asked = None;
    let done = scan(Path::new("/usr"), Options::default(), &stop, |e| {
        if matches!(e, Event::Progress(_)) && asked.is_none() {
            stop.store(true, Ordering::Relaxed);
            asked = Some(Instant::now());
        }
    });
    assert!(done.unwrap().is_none());
    assert!(asked.unwrap().elapsed().as_millis() < 1000);
}

#[test]
fn refresh_equals_a_new_scan() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    fs::create_dir_all(root.join("keep/deep")).unwrap();
    fs::create_dir_all(root.join("gone")).unwrap();
    fs::write(root.join("keep/deep/x.txt"), vec![1u8; 20_000]).unwrap();
    fs::write(root.join("gone/y"), vec![1u8; 9_000]).unwrap();
    fs::write(root.join("change.bin"), "small").unwrap();
    let go = AtomicBool::new(false);
    let none = BTreeSet::new();
    let mut t = run(root, Options::default());
    assert!(patch::refresh(&t, root, &none, Options::default(), &go).unwrap().is_none());

    fs::remove_dir_all(root.join("gone")).unwrap();
    fs::write(root.join("change.bin"), vec![2u8; 50_000]).unwrap();
    fs::create_dir_all(root.join("new/sub/leaf")).unwrap();
    fs::write(root.join("new/sub/film.mkv"), vec![3u8; 80_000]).unwrap();
    t = patch::refresh(&t, root, &none, Options::default(), &go).unwrap().unwrap();
    // two times, so a moved folder gets moved again
    fs::write(root.join("extra"), "e").unwrap();
    t = patch::refresh(&t, root, &none, Options::default(), &go).unwrap().unwrap();

    let fresh = run(root, Options::default());
    let list = |t: &Tree| {
        let mut all = Vec::new();
        t.walk(ROOT, |id, n| {
            all.push((t.path(id).unwrap(), n.size, n.files, n.kind));
            true
        });
        all.sort_by(|a, b| a.0.cmp(&b.0));
        all
    };
    assert_eq!(list(&t), list(&fresh));
    assert_eq!(list(&t.compact()), list(&fresh));
    assert_eq!(rank::biggest_files(&t, ROOT, 1), [t.find(&root.join("new/sub/film.mkv")).unwrap()]);
    assert!(patch::refresh(&t, Path::new("/tmp/not/in/tree"), &none, Options::default(), &go).unwrap().is_none());
}

#[test]
fn refresh_keeps_to_the_limit() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    fs::create_dir(root.join("known")).unwrap();
    fs::write(root.join("known/x"), vec![1u8; 9_000]).unwrap();
    let few = Options { node_limit: 10, ..Options::default() };
    let t = run(root, few);
    for n in 0..40 {
        fs::write(root.join(format!("f{n}")), vec![1u8; 5_000]).unwrap();
    }
    fs::write(root.join("big"), vec![1u8; 90_000]).unwrap();
    let t = patch::refresh(&t, root, &BTreeSet::new(), few, &AtomicBool::new(false)).unwrap().unwrap();
    assert!(t.len() <= 10, "{}", t.len());
    assert!(t.find(&root.join("big")).is_some() && t.find(&root.join("known/x")).is_some());
    assert_eq!(t.node(ROOT).unwrap().files, 42);
    let (size, real) = (t.node(ROOT).unwrap().size, du(root));
    // the folder itself can have grown a block
    assert!(size <= real && real - size <= 4096, "{size} {real}");
    assert!(t.node(ROOT).unwrap().flags & flag::TRUNCATED != 0);
}

#[test]
fn refresh_with_links_and_replaced_folders() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    let go = AtomicBool::new(false);
    fs::create_dir(root.join("build")).unwrap();
    fs::write(root.join("build/a"), vec![1u8; 40_000]).unwrap();
    fs::write(root.join("big"), vec![1u8; 90_000]).unwrap();
    let mut t = run(root, Options::default());
    let mut step = |renewed: &[&str]| {
        let renewed: BTreeSet<_> = renewed.iter().map(|n| root.join(n)).collect();
        t = patch::refresh(&t, root, &renewed, Options::default(), &go).unwrap().unwrap();
        assert_eq!(t.node(ROOT).unwrap().size - t.node(ROOT).unwrap().size % 4096, du(root) - du(root) % 4096);
        t.len()
    };
    fs::hard_link(root.join("big"), root.join("big2")).unwrap();
    assert_eq!(step(&[]), 5);
    fs::remove_file(root.join("big")).unwrap();
    assert_eq!(step(&[]), 4);
    fs::remove_dir_all(root.join("build")).unwrap();
    fs::create_dir(root.join("build")).unwrap();
    // same name, other folder. And no loose nodes that stay behind.
    assert_eq!(step(&["build"]), 3);
}

#[test]
fn only_index_and_trash_write_and_only_launch_starts() {
    let crates = Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap().to_path_buf();
    let sources = ["core", "layout", "cli", "godot"].map(|c| crates.join(format!("framediskhaven-{c}/src")));
    let banned = [
        "fs::write",
        "remove_",
        "rename(",
        "renameat",
        "DirBuilder",
        "create_dir",
        "File::create",
        "set_permissions",
        "set_len",
        "OpenOptions::new().write",
        ".append(true)",
        "Command::",
        "TcpStream",
        "UdpSocket",
        "UnixStream",
        "fs::copy",
        "File::options",
    ];
    for file in sources.iter().flat_map(|s| fs::read_dir(s).unwrap()).map(|f| f.unwrap().path()) {
        let text = fs::read_to_string(&file).unwrap();
        let code = text.split("#[cfg(test)]").next().unwrap();
        for word in banned {
            let allowed = match word {
                "Command::" => file.ends_with("launch.rs"),
                "TcpStream" | "UdpSocket" | "UnixStream" => false,
                "remove_" | "rename(" | "renameat" | "DirBuilder" | "OpenOptions::new().write" => {
                    file.ends_with("index.rs") || file.ends_with("trash.rs")
                }
                _ => file.ends_with("index.rs"),
            };
            if allowed {
                continue;
            }
            assert!(!code.contains(word), "{} uses {word}", file.display());
        }
    }
}

/// The trash moves files. The only thing it may remove is the note that it made itself.
#[test]
fn the_trash_never_deletes_a_file() {
    let text = fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("src/trash.rs")).unwrap();
    let code = text.split("#[cfg(test)]").next().unwrap();
    let removed: Vec<&str> = code.split("remove_").skip(1).map(|rest| rest.split(')').next().unwrap()).collect();
    assert!(!removed.is_empty());
    for what in removed {
        assert!(["file(&info", "file(&trashed.info"].contains(&what), "removes {what}");
    }
}
