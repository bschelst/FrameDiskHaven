// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Thin bridge between Godot and the two Rust crates.

// The entry point below needs it. The other files here deny it again.
#![allow(unsafe_code)]

use godot::prelude::*;

mod convert;
mod haven;
mod jobs;

struct Extension;

// SAFETY: the binding asks for `unsafe` here because Godot trusts this entry point.
// We use no raw pointers or own symbols ourselves.
#[gdextension]
unsafe impl ExtensionLibrary for Extension {}
