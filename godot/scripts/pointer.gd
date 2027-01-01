# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Pointer
extends Node3D
## The line you point with. Looks for panels first, then for the city.

signal selected(hit: Dictionary)
signal hovered(hit: Dictionary)

const REACH := 40.0

var panels: Array[Panel3D] = []
var city: City
## Other things you can point at, they have the same pick() as the city.
var others: Array[Node3D] = []
var show_line := true
var active := true
## Where the line begins to be drawn. What you point at does not change by this.
var line_start := Vector3.ZERO:
	set(value):
		if not value.is_equal_approx(line_start):
			line_start = value
			_seen_from = Transform3D()

var _panel: Panel3D
var _held: Panel3D
var _pixel := Vector2.ZERO
var _hit: Dictionary = {}
var _line := MeshInstance3D.new()
var _dot := MeshInstance3D.new()
var _seen_from := Transform3D()
var _quiet := 0


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Palette.ACCENT
	material.render_priority = 20
	var tube := CylinderMesh.new()
	tube.top_radius = 0.0008
	tube.bottom_radius = 0.0025
	tube.height = 1.0
	tube.radial_segments = 5
	tube.rings = 0
	_line.mesh = tube
	_line.material_override = material
	add_child(_line)
	var ball := SphereMesh.new()
	ball.radius = 0.012
	ball.height = 0.024
	ball.radial_segments = 10
	ball.rings = 5
	_dot.mesh = ball
	_dot.material_override = material
	add_child(_dot)
	_line.visible = false
	_dot.visible = false


## Looks along the -Z of this node.
func update() -> void:
	if _held and not _held.is_held_by(self):
		_held = null
	if not active:
		_put_down()
		_leave_panel()
		_hit = {}
		_seen_from = Transform3D()
		_line.visible = false
		_dot.visible = false
		return
	# a hand that lies still does not need a new search each frame
	if global_transform.is_equal_approx(_seen_from) and _quiet < 12:
		_quiet += 1
		return
	_quiet = 0
	_seen_from = global_transform
	var origin := global_position
	var along := -global_basis.z.normalized()
	var best: Panel3D = null
	var found := {}
	for panel in panels:
		var hit := panel.hit(origin, along)
		# the one that you see on top, not the nearest
		if not hit.is_empty() and (best == null or panel.layer > best.layer):
			best = panel
			found = hit
	if best != _panel:
		_leave_panel()
		_panel = best
	if _panel:
		_pixel = found.pixel
		_panel.point_at(_pixel)
		_set_hit({})
	else:
		found = city.pick(origin, along)
		for other in others:
			var hit: Dictionary = other.pick(origin, along)
			if not hit.is_empty() and (found.is_empty() or hit.distance < found.distance):
				found = hit
		_set_hit(found)
	_draw_line(found)


func press() -> void:
	_seen_from = Transform3D()
	update()
	if _panel and _panel.is_bar(_pixel) and _panel.take(self):
		_held = _panel
	elif _panel:
		_panel.press(true)
	else:
		selected.emit(_hit)


func release() -> void:
	if _held:
		_put_down()
	elif _panel:
		_panel.press(false)


## Lets go without a click.
func cancel() -> void:
	_put_down()
	_leave_panel()
	_seen_from = Transform3D()


## Scrolls the panel, or makes it bigger and smaller while you hold it.
func wheel(up: bool) -> bool:
	if is_holding():
		_held.resize(1.1 if up else 1.0 / 1.1)
		return true
	if _panel == null:
		return false
	var button := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	_panel.press(true, button)
	_panel.press(false, button)
	return true


func on_panel() -> bool:
	return _panel != null


## The panel that you point at now, or null.
func panel_ahead() -> Panel3D:
	return _panel


func is_holding() -> bool:
	return _held != null


## The panel that hangs on the line now, or null.
func held() -> Panel3D:
	return _held


func _put_down() -> void:
	if _held:
		_held.put_down(self)
	_held = null


func _set_hit(hit: Dictionary) -> void:
	if hit.get("id", -1) != _hit.get("id", -1):
		hovered.emit(hit)
	_hit = hit


func _leave_panel() -> void:
	if _panel:
		_panel.leave()
	_panel = null


func _draw_line(hit: Dictionary) -> void:
	var length: float = minf(hit.get("distance", 1.2), REACH)
	_line.visible = show_line
	var end := Vector3(0.0, 0.0, -length)
	# closer than the finger: then just the straight way
	var start := line_start if end.z < line_start.z - 0.02 else Vector3.ZERO
	_line.position = (start + end) * 0.5
	_line.basis = Basis(Quaternion(Vector3.UP, (end - start).normalized())) * Basis.from_scale(Vector3(1.0, start.distance_to(end), 1.0))
	_dot.visible = show_line and not hit.is_empty()
	_dot.position = end
	_dot.scale = Vector3.ONE * clampf(length * 0.35, 0.4, 3.0)
