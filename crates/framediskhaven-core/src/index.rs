// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Saves the last scan, so the next start is fast. The file is not trusted when we read it back.
//! This is the only place in this crate that writes, and only below the cache folder of the app.

use std::fs::{self, File, OpenOptions};
use std::io::{BufWriter, Read, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};

use crate::class::FileClass;
use crate::error::CoreError;
use crate::model::{flag, Kind, Node, Tree, NO_PARENT};

const MAGIC: &[u8; 8] = b"FDHIDX02";
const HEADER: usize = 8 + 8 + 8 + 4;
const RECORD: usize = 49;
const MAX_FILE: u64 = 2 * 1024 * 1024 * 1024;

/// `$XDG_CACHE_HOME/framediskhaven`, or None when there is no home to put it.
pub fn cache_dir() -> Option<PathBuf> {
    let absolute = |name: &str| std::env::var_os(name).map(PathBuf::from).filter(|p| p.is_absolute());
    let base = absolute("XDG_CACHE_HOME").or_else(|| absolute("HOME").map(|h| h.join(".cache")))?;
    Some(base.join("framediskhaven"))
}

/// One file per scanned root.
pub fn index_path(dir: &Path, root: &Path) -> PathBuf {
    use std::os::unix::ffi::OsStrExt;
    let raw = root.as_os_str().as_bytes();
    dir.join(format!("{:08x}-{}.fdhidx", crc32fast::hash(raw), raw.len()))
}

pub fn save(tree: &Tree, file: &Path) -> Result<(), CoreError> {
    let fail = |e| CoreError::io(file, e);
    let dir = file.parent().ok_or(CoreError::BadIndex("no folder"))?;
    fs::DirBuilder::new().recursive(true).mode(0o700).create(dir).map_err(fail)?;
    let temp = file.with_extension(format!("tmp{}", std::process::id()));
    let _ = fs::remove_file(&temp);
    // file names are private, so nobody else may read this
    let out = OpenOptions::new().write(true).create_new(true).mode(0o600).open(&temp).map_err(fail)?;
    let done = write_all(tree, out).and_then(|()| fs::rename(&temp, file));
    if done.is_err() {
        let _ = fs::remove_file(&temp);
    }
    done.map_err(fail)
}

fn write_all(tree: &Tree, out: File) -> std::io::Result<()> {
    let tree = tree.compact();
    let mut sum = crc32fast::Hasher::new();
    let records = || tree.nodes.iter().map(encode);
    records().for_each(|r| sum.update(&r));
    sum.update(&tree.names);
    let mut out = BufWriter::with_capacity(256 * 1024, out);
    out.write_all(MAGIC)?;
    out.write_all(&(tree.nodes.len() as u64).to_le_bytes())?;
    out.write_all(&(tree.names.len() as u64).to_le_bytes())?;
    out.write_all(&sum.finalize().to_le_bytes())?;
    for record in records() {
        out.write_all(&record)?;
    }
    out.write_all(&tree.names)?;
    out.flush()
}

fn encode(n: &Node) -> [u8; RECORD] {
    let mut r = [0u8; RECORD];
    r[0..8].copy_from_slice(&n.size.to_le_bytes());
    r[8..16].copy_from_slice(&n.apparent.to_le_bytes());
    r[16..24].copy_from_slice(&n.mtime.to_le_bytes());
    r[24..28].copy_from_slice(&n.parent.to_le_bytes());
    r[28..32].copy_from_slice(&n.first_child.to_le_bytes());
    r[32..36].copy_from_slice(&n.child_count.to_le_bytes());
    r[36..40].copy_from_slice(&n.files.to_le_bytes());
    r[40..44].copy_from_slice(&n.name_off.to_le_bytes());
    r[44..46].copy_from_slice(&n.name_len.to_le_bytes());
    r[46] = n.kind as u8;
    r[47] = n.class as u8;
    r[48] = n.flags;
    r
}

fn le<const N: usize>(bytes: &[u8], at: usize) -> [u8; N] {
    let mut out = [0u8; N];
    if let Some(part) = bytes.get(at..at + N) {
        out.copy_from_slice(part);
    }
    out
}

fn decode(r: &[u8; RECORD]) -> Result<Node, CoreError> {
    let flags = r[48];
    if flags & !flag::ALL != 0 {
        return Err(CoreError::BadIndex("unknown flag"));
    }
    Ok(Node {
        size: u64::from_le_bytes(le(r, 0)),
        apparent: u64::from_le_bytes(le(r, 8)),
        mtime: i64::from_le_bytes(le(r, 16)),
        parent: u32::from_le_bytes(le(r, 24)),
        first_child: u32::from_le_bytes(le(r, 28)),
        child_count: u32::from_le_bytes(le(r, 32)),
        files: u32::from_le_bytes(le(r, 36)),
        name_off: u32::from_le_bytes(le(r, 40)),
        name_len: u16::from_le_bytes(le(r, 44)),
        kind: Kind::from_u8(r[46]).ok_or(CoreError::BadIndex("unknown kind"))?,
        class: FileClass::from_u8(r[47]).ok_or(CoreError::BadIndex("unknown class"))?,
        flags,
    })
}

pub fn load(file: &Path, root: &Path) -> Result<Tree, CoreError> {
    let fail = |e| CoreError::io(file, e);
    let input = OpenOptions::new()
        .read(true)
        .custom_flags((rustix::fs::OFlags::NOFOLLOW | rustix::fs::OFlags::NONBLOCK).bits() as i32)
        .open(file)
        .map_err(fail)?;
    let meta = input.metadata().map_err(fail)?;
    if !meta.is_file() || meta.len() > MAX_FILE {
        return Err(CoreError::BadIndex("wrong size or type"));
    }
    let mut bytes = Vec::with_capacity(meta.len() as usize);
    input.take(MAX_FILE).read_to_end(&mut bytes).map_err(fail)?;
    let tree = parse(&bytes)?;
    if tree.root_path() != root {
        return Err(CoreError::BadIndex("made for another folder"));
    }
    Ok(tree)
}

/// Checks everything the rest of the code counts on. Bad input gives an error, never a panic.
pub fn parse(bytes: &[u8]) -> Result<Tree, CoreError> {
    if bytes.len() < HEADER || &bytes[..8] != MAGIC {
        return Err(CoreError::BadIndex("other version"));
    }
    let count = u64::from_le_bytes(le(bytes, 8));
    let name_bytes = u64::from_le_bytes(le(bytes, 16));
    let expected = count
        .checked_mul(RECORD as u64)
        .and_then(|n| n.checked_add(name_bytes))
        .and_then(|n| n.checked_add(HEADER as u64));
    if expected != Some(bytes.len() as u64) || count == 0 || count >= u64::from(u32::MAX) {
        return Err(CoreError::BadIndex("wrong length"));
    }
    let body = &bytes[HEADER..];
    if crc32fast::hash(body) != u32::from_le_bytes(le(bytes, 24)) {
        return Err(CoreError::BadIndex("wrong checksum"));
    }
    let (records, names) = body.split_at(count as usize * RECORD);
    let nodes = records.as_chunks::<RECORD>().0.iter().map(decode).collect::<Result<Vec<_>, _>>()?;
    let tree = Tree { nodes, names: names.to_vec() };
    check_links(&tree)?;
    Ok(tree)
}

fn check_links(tree: &Tree) -> Result<(), CoreError> {
    // compact() writes breadth first, so the child ranges must follow each other without a gap
    let mut next = 1u64;
    for (id, node) in tree.nodes.iter().enumerate() {
        let name_end = u64::from(node.name_off) + u64::from(node.name_len);
        if name_end > tree.names.len() as u64 {
            return Err(CoreError::BadIndex("name outside the file"));
        }
        let name = tree.name(id as u32);
        if id == 0 {
            if node.parent != NO_PARENT || node.kind != Kind::Dir || name.first() != Some(&b'/') {
                return Err(CoreError::BadIndex("bad root"));
            }
        } else if name.is_empty() || name == b"." || name == b".." || name.contains(&b'/') || name.contains(&0) {
            return Err(CoreError::BadIndex("bad name"));
        }
        // a parent always comes before its children, else walking the tree can go round for ever
        if next <= id as u64 || u64::from(node.first_child) != next || (node.kind != Kind::Dir && node.child_count > 0)
        {
            return Err(CoreError::BadIndex("bad children"));
        }
        let end = next + u64::from(node.child_count);
        if end > tree.nodes.len() as u64 {
            return Err(CoreError::BadIndex("children outside the file"));
        }
        if tree.nodes[next as usize..end as usize].iter().any(|c| c.parent as usize != id) {
            return Err(CoreError::BadIndex("wrong parent"));
        }
        next = end;
    }
    if next != tree.nodes.len() as u64 {
        return Err(CoreError::BadIndex("loose nodes"));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::tests::sample;
    use std::os::unix::fs::PermissionsExt;

    fn bytes() -> (tempfile::TempDir, PathBuf, Vec<u8>) {
        let dir = tempfile::tempdir().unwrap();
        let file = index_path(dir.path(), Path::new("/r"));
        save(&sample(), &file).unwrap();
        let raw = fs::read(&file).unwrap();
        (dir, file, raw)
    }

    fn reseal(raw: &mut [u8]) {
        let sum = crc32fast::hash(&raw[HEADER..]);
        raw[24..28].copy_from_slice(&sum.to_le_bytes());
    }

    #[test]
    fn round_trip_and_private() {
        let (_dir, file, _) = bytes();
        assert_eq!(load(&file, Path::new("/r")).unwrap(), sample().compact());
        assert!(load(&file, Path::new("/x")).is_err());
        assert_eq!(fs::metadata(&file).unwrap().permissions().mode() & 0o777, 0o600);
    }

    #[test]
    fn broken_files_give_errors() {
        let (_dir, _, raw) = bytes();
        for cut in 0..raw.len() {
            assert!(parse(&raw[..cut]).is_err());
        }
        // each single byte wrong, once with a bad and once with a good checksum. Must never panic.
        for at in 0..raw.len() {
            for value in [0u8, 1, 0x7f, 0xff] {
                let mut bad = raw.clone();
                bad[at] = value;
                let _ = parse(&bad);
                reseal(&mut bad);
                if let Ok(tree) = parse(&bad) {
                    tree.walk(0, |id, _| tree.path(id).is_some());
                    let _ = tree.compact();
                }
            }
        }
    }
}
