# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Places
extends RefCounted
## The folders you can start a scan from, with a name that people know.

const MAX := 9
const MAX_TITLE := 26
const BASES: Array[String] = ["/run/media/", "/media/", "/mnt/"]


## Home, the whole system, and every SD card, USB disk or network disk.
static func find(chosen: String) -> PackedStringArray:
	var places := PackedStringArray([OS.get_environment("HOME"), "/"])
	for path in from_mounts(read_mounts()):
		if not places.has(path):
			places.append(path)
	places = places.slice(0, MAX)
	if not places.has(chosen):
		places.append(chosen)
	return places


static func read_mounts() -> PackedStringArray:
	var lines := PackedStringArray()
	var file := FileAccess.open("/proc/self/mounts", FileAccess.READ)
	while file and not file.eof_reached():
		lines.append(file.get_line())
	return lines


## The kernel says exactly what a disk is, guessing it from folder names goes wrong.
static func from_mounts(lines: PackedStringArray) -> PackedStringArray:
	var found := PackedStringArray()
	for line in lines:
		var parts := line.split(" ")
		if parts.size() < 3:
			continue
		var path := parts[1].replace("\\040", " ").replace("\\011", "\t").replace("\\012", "\n").replace("\\134", "\\")
		if BASES.any(func(base: String) -> bool: return path.begins_with(base)) and not found.has(path):
			found.append(path)
	return found


static func title(path: String) -> String:
	if path == OS.get_environment("HOME"):
		return "Home"
	if path == "/":
		return "Whole system"
	for base in BASES:
		if path.begins_with(base):
			return _clean(path.get_file())
	return _clean(path)


## Whoever formats a stick picks its name, so no line breaks or signs that turn the text around.
static func _clean(text: String) -> String:
	var out := visible_text(text)
	return out if out.length() <= MAX_TITLE else out.left(MAX_TITLE - 1) + "…"


static func visible_text(text: String) -> String:
	var out := ""
	for letter in text:
		var code := letter.unicode_at(0)
		var hidden := code < 0x20 or (code >= 0x7F and code < 0xA0) or (code >= 0x200B and code <= 0x200F) \
			or (code >= 0x2028 and code <= 0x202E) or (code >= 0x2060 and code <= 0x206F) or code == 0xFEFF or code == 0x061C
		out += "?" if hidden else letter
	return out
