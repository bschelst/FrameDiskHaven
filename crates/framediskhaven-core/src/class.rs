// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! File type classes. To add an extension, put it in the table below.

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum FileClass {
    Other = 0,
    Video = 1,
    Image = 2,
    Audio = 3,
    Archive = 4,
    Code = 5,
    Document = 6,
    DiskImage = 7,
    Program = 8,
}

impl FileClass {
    pub const COUNT: usize = 9;
    pub const ALL: [FileClass; Self::COUNT] = [
        Self::Other,
        Self::Video,
        Self::Image,
        Self::Audio,
        Self::Archive,
        Self::Code,
        Self::Document,
        Self::DiskImage,
        Self::Program,
    ];

    pub fn from_u8(value: u8) -> Option<Self> {
        Self::ALL.get(usize::from(value)).copied()
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Other => "Other",
            Self::Video => "Video",
            Self::Image => "Images",
            Self::Audio => "Audio",
            Self::Archive => "Archives",
            Self::Code => "Code",
            Self::Document => "Documents",
            Self::DiskImage => "Disk images",
            Self::Program => "Programs",
        }
    }

    /// Looks only at the extension, the file itself is never opened for this.
    pub fn of_name(name: &[u8]) -> Self {
        // libraries often have a version behind it, like libc.so.6
        if name.windows(4).any(|part| part == b".so.") {
            return Self::Program;
        }
        let Some(dot) = name.iter().rposition(|b| *b == b'.') else {
            return Self::Other;
        };
        let ext = &name[dot + 1..];
        if dot == 0 || ext.is_empty() || ext.len() > MAX_EXT {
            return Self::Other;
        }
        let mut lower = [0u8; MAX_EXT];
        for (to, from) in lower.iter_mut().zip(ext) {
            *to = from.to_ascii_lowercase();
        }
        let key = &lower[..ext.len()];
        TABLE.iter().find(|(_, list)| list.iter().any(|e| e.as_bytes() == key)).map_or(Self::Other, |(class, _)| *class)
    }
}

const MAX_EXT: usize = 10;

const TABLE: &[(FileClass, &[&str])] = &[
    (
        FileClass::Code,
        &[
            "rs", "py", "js", "ts", "tsx", "jsx", "c", "h", "cpp", "hpp", "cc", "go", "java", "kt", "cs", "rb", "php",
            "sh", "html", "css", "json", "toml", "yaml", "yml", "xml", "sql", "lua", "gd", "swift", "pyc",
        ],
    ),
    (
        FileClass::Image,
        &[
            "png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "tif", "tiff", "heic", "avif", "psd", "raw", "cr2",
            "nef", "dng", "ico", "xcf",
        ],
    ),
    (FileClass::Video, &["mp4", "mkv", "webm", "avi", "mov", "m4v", "wmv", "flv", "mpg", "mpeg", "m2ts", "vob"]),
    (FileClass::Audio, &["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma", "aiff", "mid"]),
    (
        FileClass::Archive,
        &[
            "zip", "tar", "gz", "tgz", "xz", "bz2", "zst", "7z", "rar", "deb", "rpm", "jar", "apk", "whl", "crate",
            "pak", "vpk", "pck", "lz4",
        ],
    ),
    (
        FileClass::Document,
        &[
            "pdf", "doc", "docx", "odt", "xls", "xlsx", "ods", "ppt", "pptx", "odp", "txt", "md", "rtf", "epub", "csv",
            "tex", "log",
        ],
    ),
    (
        FileClass::Program,
        &["so", "exe", "dll", "bin", "o", "a", "rlib", "rmeta", "msi", "appimage", "wasm", "ko", "class"],
    ),
    (FileClass::DiskImage, &["iso", "img", "qcow2", "vmdk", "vdi", "vhd", "vhdx", "squashfs", "dmg", "wim"]),
];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_and_unknown_extensions() {
        assert_eq!(FileClass::of_name(b"film.MKV"), FileClass::Video);
        assert_eq!(FileClass::of_name(b"a.tar.gz"), FileClass::Archive);
        assert_eq!(FileClass::of_name(b"disk.qcow2"), FileClass::DiskImage);
        assert_eq!(FileClass::of_name(b"libc.so.6"), FileClass::Program);
        for odd in [&b".png"[..], b"noext", b"dot.", b"", b"x.averylongextension", b"\xff\xfe.\xff"] {
            assert_eq!(FileClass::of_name(odd), FileClass::Other);
        }
    }

    #[test]
    fn numbers_round_trip() {
        for class in FileClass::ALL {
            assert_eq!(FileClass::from_u8(class as u8), Some(class));
            assert!(!class.label().is_empty());
        }
        assert_eq!(FileClass::from_u8(9), None);
    }
}
