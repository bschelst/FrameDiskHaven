# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Settings
extends RefCounted
## Choices and bookmarks. The file can be edited by hand, so every value is checked on load.

const FILE := "user://settings.cfg"
const MAX_BOOKMARKS := 40
## The panels that you can make bigger and smaller.
const PANELS: Array[String] = ["wall", "card", "viewer"]
## So many lines high the world is drawn on a flat screen, never more than the screen has.
const SHARPNESS: Array[int] = [800, 1080, 1440, 2160]

var root_path := ""
var cross_mounts := false
var threads := 2
var battery_saver := false
var smooth_flight := true
var vignette := true
var sound := true
var moving_lights := true
var lightning := true
var weather := true
var gallery := true
var dark_hands := false
var vibration := true
var sharpness := 2160
var bookmarks: Array[PackedByteArray] = []
var panel_sizes := {}


func load_file() -> void:
	root_path = OS.get_environment("HOME")
	var file := ConfigFile.new()
	if file.load(FILE) != OK:
		# keep a broken file, else the next save throws the bookmarks away
		if FileAccess.file_exists(FILE):
			push_warning("settings are not readable, kept as %s.bad" % FILE)
			DirAccess.rename_absolute(FILE, FILE + ".bad")
		return
	var saved: Variant = file.get_value("scan", "root", root_path)
	if saved is String and (saved as String).is_absolute_path() and DirAccess.dir_exists_absolute(saved as String):
		root_path = saved
	cross_mounts = _flag(file, "scan", "cross_mounts", cross_mounts)
	var count: Variant = file.get_value("scan", "threads", threads)
	threads = clampi(count, 1, 4) if count is int else 2
	battery_saver = _flag(file, "view", "battery_saver", battery_saver)
	smooth_flight = _flag(file, "view", "smooth_flight", smooth_flight)
	vignette = _flag(file, "view", "vignette", vignette)
	sound = _flag(file, "view", "sound", sound)
	moving_lights = _flag(file, "view", "moving_lights", moving_lights)
	lightning = _flag(file, "view", "lightning", lightning)
	weather = _flag(file, "view", "weather", weather)
	gallery = _flag(file, "view", "gallery", gallery)
	dark_hands = _flag(file, "view", "dark_hands", dark_hands)
	vibration = _flag(file, "view", "vibration", vibration)
	var lines: Variant = file.get_value("view", "sharpness", sharpness)
	sharpness = lines if lines is int and SHARPNESS.has(lines) else 2160
	for name in PANELS:
		var grow: Variant = file.get_value("panels", name, 1.0)
		if (grow is float or grow is int) and is_finite(grow):
			panel_sizes[name] = clampf(grow, Panel3D.LEAST, Panel3D.MOST)
	var list: Variant = file.get_value("bookmarks", "paths", [])
	if list is Array:
		for item: Variant in (list as Array).slice(0, MAX_BOOKMARKS):
			if item is String and _is_hex(item as String) and (item as String).length() % 2 == 0:
				bookmarks.append((item as String).hex_decode())


func save_file() -> void:
	var file := ConfigFile.new()
	file.set_value("scan", "root", root_path)
	file.set_value("scan", "cross_mounts", cross_mounts)
	file.set_value("scan", "threads", threads)
	file.set_value("view", "battery_saver", battery_saver)
	file.set_value("view", "smooth_flight", smooth_flight)
	file.set_value("view", "vignette", vignette)
	file.set_value("view", "sound", sound)
	file.set_value("view", "moving_lights", moving_lights)
	file.set_value("view", "lightning", lightning)
	file.set_value("view", "weather", weather)
	file.set_value("view", "gallery", gallery)
	file.set_value("view", "dark_hands", dark_hands)
	file.set_value("view", "vibration", vibration)
	file.set_value("view", "sharpness", sharpness)
	for name: String in panel_sizes:
		file.set_value("panels", name, panel_sizes[name])
	file.set_value("bookmarks", "paths", bookmarks.map(func(b: PackedByteArray) -> String: return b.hex_encode()))
	var problem := file.save(FILE)
	if problem != OK:
		push_warning("settings not saved: %s" % error_string(problem))


## You can move this panel, and it keeps the size that you give it.
func let_move(panel: Panel3D, name: String) -> void:
	panel.movable = true
	panel.listen_to_sizer()
	panel.grow = panel_sizes.get(name, 1.0)
	panel.sharpen()
	panel.resized.connect(func() -> void:
		panel_sizes[name] = panel.grow
		save_file())


## For the log.
func as_text() -> String:
	var out := PackedStringArray()
	for name: String in ["root_path", "cross_mounts", "threads", "battery_saver", "smooth_flight", "vignette", "sound", "moving_lights", "lightning", "weather", "gallery", "dark_hands", "vibration", "sharpness"]:
		out.append("%s=%s" % [name, get(name)])
	return ", ".join(out)


## Raw path bytes. Gives true when it is a bookmark now.
func toggle_bookmark(path: PackedByteArray) -> bool:
	var at := bookmarks.find(path)
	if at >= 0:
		bookmarks.remove_at(at)
	elif not path.is_empty() and bookmarks.size() < MAX_BOOKMARKS:
		bookmarks.append(path)
	save_file()
	return bookmarks.has(path)


func _is_hex(text: String) -> bool:
	for letter in text:
		if not "0123456789abcdef".contains(letter):
			return false
	return true


func _flag(file: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = file.get_value(section, key, fallback)
	return value if value is bool else fallback
