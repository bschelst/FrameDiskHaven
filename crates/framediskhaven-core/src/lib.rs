// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Reads a file system and answers questions about it. Looking never changes a file.
//! Only `trash` moves one, when the user confirmed it.
//! Only `launch` starts other programs, when the user asks for it or to decode a video that is selected.

pub mod class;
pub mod details;
pub mod error;
pub mod film;
pub mod icon;
pub mod index;
pub mod launch;
pub mod model;
pub mod patch;
pub mod preview;
pub mod rank;
pub mod scan;
pub mod search;
pub mod space;
pub mod text;
pub mod trash;
pub mod trash_list;
pub mod watch;

pub use class::FileClass;
pub use error::CoreError;
pub use model::{Kind, Node, NodeId, Tree};
