// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Which little picture a file gets. The number is the place in godot/textures/icons.png, so the order here
//! and in scripts/make_icons.py must stay the same.

use crate::class::FileClass;

/// No picture, for files we do not know.
pub const NONE: u8 = 0;
/// Everything from here on is free.
pub const COUNT: u8 = 24;

const TABLE: &[(u8, &[&str])] = &[
    (7, &["pdf"]),
    (8, &["xls", "xlsx", "ods", "csv"]),
    (9, &["ppt", "pptx", "odp"]),
    (10, &["epub", "mobi", "azw3", "cbz", "cbr"]),
    (11, &["html", "htm", "css", "url"]),
    (12, &["json", "toml", "yaml", "yml", "xml", "ini", "cfg", "conf"]),
    (13, &["sql", "db", "sqlite", "sqlite3", "mdb"]),
    (14, &["sh", "bash", "zsh", "fish", "bat", "ps1"]),
    (16, &["exe", "msi", "appimage", "apk", "flatpak"]),
    (18, &["ttf", "otf", "woff", "woff2"]),
    (19, &["obj", "glb", "gltf", "stl", "blend", "fbx", "ply", "step", "3mf"]),
    (20, &["pem", "key", "crt", "cer", "pub", "gpg", "kdbx", "p12"]),
    (21, &["py", "pyc", "ipynb"]),
    (22, &["js", "ts", "jsx", "tsx", "mjs"]),
    (23, &["pak", "vpk", "pck", "rom", "nes", "sfc", "gba", "sav"]),
];

/// First the extension, and when that says nothing the class of the file.
pub fn of_name(name: &[u8], class: FileClass) -> u8 {
    let ext = name.iter().rposition(|b| *b == b'.').filter(|dot| *dot > 0).map(|dot| &name[dot + 1..]);
    let own = ext.and_then(|ext| {
        TABLE
            .iter()
            .find(|(_, list)| list.iter().any(|e| e.as_bytes().eq_ignore_ascii_case(ext)))
            .map(|(icon, _)| *icon)
    });
    own.unwrap_or(match class {
        FileClass::Other => NONE,
        FileClass::Image => 1,
        FileClass::Video => 2,
        FileClass::Audio => 3,
        FileClass::Archive => 4,
        FileClass::Code => 5,
        FileClass::Document => 6,
        FileClass::Program => 15,
        FileClass::DiskImage => 17,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn icon(name: &[u8]) -> u8 {
        of_name(name, FileClass::of_name(name))
    }

    #[test]
    fn known_files_get_their_own_picture() {
        assert_eq!(icon(b"bill.PDF"), 7);
        assert_eq!(icon(b"photo.jpg"), 1);
        assert_eq!(icon(b"a.tar.gz"), 4);
        assert_eq!(icon(b"libc.so.6"), 15);
        assert_eq!(icon(b"font.ttf"), 18);
        for odd in [&b"noext"[..], b".pdf", b"dot.", b"", b"\xff.\xfe"] {
            assert_eq!(icon(odd), NONE);
        }
    }

    #[test]
    fn every_number_is_in_the_picture() {
        assert!(TABLE.iter().all(|(icon, _)| (1..COUNT).contains(icon)));
        for class in FileClass::ALL {
            assert!(of_name(b"x", class) < COUNT);
        }
    }
}
