// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
use std::path::PathBuf;

#[derive(Debug, thiserror::Error)]
pub enum CoreError {
    #[error("cannot read {path}: {source}")]
    Io {
        path: PathBuf,
        #[source]
        source: std::io::Error,
    },
    #[error("{0} is not a folder")]
    NotAFolder(PathBuf),
    #[error("the tree is full")]
    TreeFull,
    #[error("the index file is not usable: {0}")]
    BadIndex(&'static str),
    #[error("no preview: {0}")]
    NoPreview(&'static str),
    #[error("not started: {0}")]
    NoLaunch(&'static str),
    #[error("not moved: {0}")]
    NoTrash(&'static str),
    #[error("cannot watch folders: {0}")]
    Watch(String),
}

impl CoreError {
    pub(crate) fn io(path: &std::path::Path, source: std::io::Error) -> Self {
        Self::Io { path: path.to_path_buf(), source }
    }
}
