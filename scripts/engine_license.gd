# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
# Writes the license of the engine and of everything inside it. The package must have that with it.
extends SceneTree


func _init() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	for part: Dictionary in Engine.get_copyright_info():
		file.store_line("\n== %s" % part.name)
		for piece: Dictionary in part.parts:
			for owner: String in piece.copyright:
				file.store_line("Copyright %s" % owner)
			file.store_line("License: %s" % piece.license)
	var texts := Engine.get_license_info()
	for title: String in texts:
		file.store_line("\n== License text: %s\n\n%s" % [title, texts[title]])
	quit()
