// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! How full the disk is. The weather in the harbour comes from this.

use std::path::Path;

use crate::error::CoreError;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Space {
    pub total: u64,
    /// What you can still use yourself, a part is often kept for the system.
    pub free: u64,
}

/// Can wait long on a network disk that is gone, so never ask this on the thread that draws.
pub fn space(path: &Path) -> Result<Space, CoreError> {
    let found = rustix::fs::statvfs(path).map_err(|e| CoreError::io(path, e.into()))?;
    let unit = if found.f_frsize > 0 { found.f_frsize } else { found.f_bsize };
    let total = found.f_blocks.saturating_mul(unit);
    Ok(Space { total, free: found.f_bavail.saturating_mul(unit).min(total) })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn knows_how_full_a_disk_is() {
        let dir = tempfile::tempdir().unwrap();
        let found = space(dir.path()).unwrap();
        assert!(found.total > 0 && found.free <= found.total);
        assert!(space(&dir.path().join("gone")).is_err());
    }

    #[test]
    fn a_disk_without_size_is_no_problem() {
        let found = space(Path::new("/proc")).unwrap();
        assert!(found.free <= found.total);
    }
}
