# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Journal
extends Logger
## Writes down what you do and what goes wrong, so you can look later why something happened.
## Never more than FILES files of LIMIT bytes. It stays on this computer.

const FOLDER := "user://logs"
const NAME := "framediskhaven"
const FILES := 5
const LIMIT := 5 * 1024 * 1024
const LONGEST := 2000
## So many messages and errors in so many milliseconds. Your own actions are always written.
const MOST_ERRORS := 50
const WINDOW := 10000

static var _now: Journal

var _folder := FOLDER
var _limit := LIMIT
var _file: FileAccess
var _lock := Mutex.new()
## Writing can give an error too, and that one comes here again.
var _busy := false
var _last := ""
var _again := 0
var _window_from := 0
var _errors := 0


## An action, from everywhere in the app.
static func note(text: String) -> void:
	if _now:
		_now.write("ACTION", text)


## As early as possible, so a problem while starting is in it too.
static func start() -> void:
	_now = Journal.new()
	_now.open()
	OS.add_logger(_now)
	_now.write("START", "FrameDiskHaven %s, %s, %s, %s" % [ProjectSettings.get_setting("application/config/version", "?"), OS.get_distribution_name(), Engine.get_architecture_name(), RenderingServer.get_video_adapter_name()])


static func watch(main: Node) -> void:
	_now.write("START", "%s, folder %s" % ["headset" if main.xr_rig else "normal screen", main._args.get("path", main.settings.root_path)])
	main.tree_exiting.connect(stop)
	_connect_all(main)


static func stop() -> void:
	if _now == null:
		return
	_now.write("STOP", "closed in the normal way")
	OS.remove_logger(_now)
	_now.close()
	_now = null


static func _connect_all(main: Node) -> void:
	var haven: Node = main.haven
	haven.tree_changed.connect(func(finished: bool, live: bool) -> void:
		if finished and not live:
			note("scan finished, %s" % haven.info(0).get("size_text", "")))
	haven.scan_stopped.connect(func(problem: String) -> void: note("scan stopped" + _why(problem)))
	haven.launch_failed.connect(func(path: PackedByteArray, problem: String) -> void: note("start failed: %s%s" % [name_of(path), _why(problem)]))
	haven.trashed.connect(func(path: PackedByteArray, problem: String) -> void: note("to the trash: %s%s" % [name_of(path), _why(problem)]))
	haven.returned.connect(func(path: PackedByteArray, problem: String) -> void: note("back from the trash: %s%s" % [name_of(path), _why(problem)]))
	main.city.entered.connect(func(id: int) -> void: note("in folder %s" % haven.info(id).get("path", "?")))
	main.dive.changed.connect(func(under: bool) -> void: note("under water" if under else "above water"))
	main.inside.changed.connect(func(now: bool) -> void: note("stepped inside" if now else "stepped out"))
	main.wall_view.settings_changed.connect(func() -> void: note("settings: " + main.settings.as_text()))
	for panel: String in ["wall", "info", "viewer"]:
		main.get(panel).resized.connect(func() -> void: note("size of %s: %.2f" % [panel, main.get(panel).grow]))
	Input.joy_connection_changed.connect(func(device: int, here: bool) -> void:
		note("controller %d %s" % [device, "connected: " + Input.get_joy_name(device) if here else "gone"]))
	var buttons := ["go_up", "go_back", "go_start", "cancel", "toggle_wall", "reset_view", "step_in", "dive", "pictures", "bookmark", "rescan", "cancel_scan", "save_here"]
	for from: Object in [main.xr_rig, main.desktop_rig, main.wrist_view, main.wall_view]:
		for button: String in buttons:
			if from and from.has_signal(button):
				from.connect(button, func() -> void: note("pressed: " + button.replace("_", " ")))


static func _why(problem: String) -> String:
	return "" if problem == "" else ", not done: " + problem


static func name_of(path: PackedByteArray) -> String:
	return path.get_string_from_utf8()


func open() -> void:
	DirAccess.make_dir_recursive_absolute(_folder)
	# from before this file was here, they had no limit
	for old in DirAccess.get_files_at(_folder):
		if old.begins_with("godot") and old.ends_with(".log"):
			DirAccess.remove_absolute(_folder.path_join(old))
	var path := _path(0)
	_file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if _file == null:
		return
	_file.seek_end()
	# there are names of your files in it
	FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)


func close() -> void:
	_lock.lock()
	_busy = true
	_tell_again()
	_file = null
	_busy = false
	_lock.unlock()


func write(kind: String, text: String) -> void:
	_lock.lock()
	if not _busy and _file:
		_busy = true
		var line := "%s %s" % [kind, _clean(text)]
		# an error in every frame may not push out all the rest
		if kind in ["INFO", "WARNING", "ERROR"] and _too_many():
			pass
		elif line == _last:
			_again += 1
		else:
			_tell_again()
			_last = line
			_put(line)
		_busy = false
	_lock.unlock()


func _too_many() -> bool:
	var now := Time.get_ticks_msec()
	if now - _window_from > WINDOW:
		if _errors > MOST_ERRORS:
			_tell_again()
			_put("MISSING %d messages left out, there were too many" % (_errors - MOST_ERRORS))
		_window_from = now
		_errors = 0
	_errors += 1
	return _errors > MOST_ERRORS


func _tell_again() -> void:
	if _again > 0:
		_put("AGAIN the line above, %d times more" % _again)
	_again = 0


func _put(line: String) -> void:
	if _file == null:
		return
	_file.store_line("%s %s" % [Time.get_datetime_string_from_system(false, true), line])
	_file.flush()
	if _file.get_position() >= _limit:
		_rotate()


func _rotate() -> void:
	_file = null
	if FileAccess.file_exists(_path(FILES - 1)):
		DirAccess.remove_absolute(_path(FILES - 1))
	for n in range(FILES - 2, -1, -1):
		if FileAccess.file_exists(_path(n)):
			DirAccess.rename_absolute(_path(n), _path(n + 1))
	open()


func _path(number: int) -> String:
	return _folder.path_join(NAME + (".%d.log" % number if number > 0 else ".log"))


## A file name can have a new line in it, that may not look like a line of ours.
func _clean(text: String) -> String:
	var out := ""
	for letter in text.left(LONGEST):
		var code := letter.unicode_at(0)
		out += " " if code < 32 or (code >= 127 and code < 160) or code in [0x061C, 0x200E, 0x200F] or (code >= 0x2028 and code <= 0x202E) or (code >= 0x2066 and code <= 0x2069) else letter
	return out.strip_edges()


func _log_message(message: String, error: bool) -> void:
	write("ERROR" if error else "INFO", message)


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, traces: Array[ScriptBacktrace]) -> void:
	var text := "%s (%s, %s:%d)" % [rationale if rationale != "" else code, function, file, line]
	for trace in traces:
		if not trace.is_empty():
			text += " | " + trace.format()
	write("WARNING" if type == ERROR_TYPE_WARNING else "ERROR", text)
