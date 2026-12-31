// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Reads a file system and answers questions about it. Never changes the files it looks at.
//! Only `launch` starts other programs, and only when the user asks for it.

pub mod class;
pub mod details;
pub mod error;
pub mod icon;
pub mod index;
pub mod launch;
pub mod model;
pub mod patch;
pub mod preview;
pub mod rank;
pub mod scan;
pub mod search;
pub mod text;
pub mod watch;

pub use class::FileClass;
pub use error::CoreError;
pub use model::{Kind, Node, NodeId, Tree};
