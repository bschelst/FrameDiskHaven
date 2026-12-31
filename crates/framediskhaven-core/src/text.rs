// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Turns raw file names and numbers in something safe to show.

/// Names can hold any byte except `/` and NUL. Control and direction characters get replaced,
/// otherwise a name could break the layout or pretend to be another one.
pub fn display_name(raw: &[u8]) -> String {
    String::from_utf8_lossy(raw).chars().map(|c| if is_unsafe(c) { '\u{FFFD}' } else { c }).collect()
}

fn is_unsafe(c: char) -> bool {
    c.is_control()
        || matches!(c, '\u{00AD}' | '\u{061C}' | '\u{FFF9}'..='\u{FFFB}' | '\u{200B}'..='\u{200F}' | '\u{2028}'..='\u{202E}' | '\u{2060}'..='\u{2069}' | '\u{FEFF}')
}

/// Same as above, but keeps line breaks and tabs. For the text preview.
pub fn display_text(raw: &[u8]) -> String {
    String::from_utf8_lossy(raw)
        .chars()
        .filter(|c| *c != '\r')
        .map(|c| if is_unsafe(c) && c != '\n' && c != '\t' { '\u{FFFD}' } else { c })
        .collect()
}

pub fn human_size(bytes: u64) -> String {
    const UNITS: [&str; 6] = ["KiB", "MiB", "GiB", "TiB", "PiB", "EiB"];
    if bytes < 1024 {
        return format!("{bytes} B");
    }
    let mut value = bytes as f64 / 1024.0;
    let mut unit = 0;
    // 1023.95 would print as 1024.0, so step up a bit earlier
    while value >= 1023.95 && unit + 1 < UNITS.len() {
        value /= 1024.0;
        unit += 1;
    }
    format!("{value:.1} {}", UNITS[unit])
}

/// Date and time on the clock of the user.
pub fn date(unix: i64) -> String {
    match jiff::Timestamp::from_second(unix) {
        Ok(time) => time.to_zoned_datetime(jiff::tz::TimeZone::system()).strftime("%Y-%m-%d  %H:%M").to_string(),
        Err(_) => "unknown date".into(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hides_control_characters() {
        assert_eq!(display_name(b"a\nb\x1b[31m"), "a\u{FFFD}b\u{FFFD}[31m");
        assert_eq!(display_name("x\u{202E}gnp.exe".as_bytes()), "x\u{FFFD}gnp.exe");
        assert_eq!(display_name(b"\xff"), "\u{FFFD}");
        assert_eq!(display_text(b"a\r\n\tb\x07"), "a\n\tb\u{FFFD}");
    }

    #[test]
    fn dates() {
        assert!(date(1_700_000_000).starts_with("2023-11-1"));
        assert_eq!(date(i64::MAX), "unknown date");
    }

    #[test]
    fn sizes() {
        assert_eq!(human_size(0), "0 B");
        assert_eq!(human_size(1023), "1023 B");
        assert_eq!(human_size(1536), "1.5 KiB");
        assert_eq!(human_size(1024 * 1024 - 1), "1.0 MiB");
        assert_eq!(human_size(u64::MAX), "16.0 EiB");
    }
}
