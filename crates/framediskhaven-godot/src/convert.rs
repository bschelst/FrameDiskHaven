// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! From our own types to what the scripts use, and back.

use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};

use framediskhaven_core::text::{display_name, human_size};
use framediskhaven_core::trash_list::Kept;
use framediskhaven_core::NodeId;
use godot::prelude::*;

pub(crate) fn kept_info(kept: &Kept) -> VarDictionary {
    let from = kept.trashed.as_ref().map(|t| t.path.clone()).unwrap_or_default();
    vdict! {
        "file" => &to_raw(&kept.file),
        "path" => &to_raw(&from),
        "name" => &GString::from(&display_name(kept.name().as_bytes())),
        "folder" => &GString::from(&display_name(from.parent().unwrap_or(Path::new("")).as_os_str().as_bytes())),
        "deleted" => &GString::from(&kept.deleted),
        "is_dir" => kept.is_dir,
        "size" => signed(kept.size),
        "size_text" => &GString::from(&human_size(kept.size)),
        "complete" => kept.complete,
    }
}

pub(crate) fn to_id(id: i64) -> NodeId {
    NodeId::try_from(id).unwrap_or(NodeId::MAX)
}

pub(crate) fn to_path(raw: &PackedByteArray) -> PathBuf {
    PathBuf::from(std::ffi::OsStr::from_bytes(raw.as_slice()))
}

pub(crate) fn to_raw(path: &Path) -> PackedByteArray {
    PackedByteArray::from(path.as_os_str().as_bytes())
}

pub(crate) fn signed(value: u64) -> i64 {
    i64::try_from(value).unwrap_or(i64::MAX)
}
