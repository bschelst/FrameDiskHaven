# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name StreetSigns
extends Node3D
## Names on the walls of the blocks around you, for when you walk between them. Only the nearest ones have a sign.

const MOST := 18
const SECONDS := 0.3
## In metres of your room.
const EYE_HEIGHT := 2.1
const PIXEL := 0.0034
const FURTHEST := 45.0

var city: City

var _signs: Array[Label3D] = []
var _places := PackedVector3Array()
var _ids := PackedInt64Array()
var _folder := -1
var _since := 0.0
var _seen_from := Vector3.INF


func _ready() -> void:
	visible = false


## Other files, or you just came in: look at everything again.
func renew() -> void:
	_folder = -1
	_seen_from = Vector3.INF
	_since = SECONDS


func _process(delta: float) -> void:
	_since += delta
	if not visible or _since < SECONDS or city.focus < 0:
		return
	_since = 0.0
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	var at := city.global_transform.affine_inverse() * eye.global_position
	var size := maxf(city.global_basis.get_scale().x, 0.001)
	if at.distance_to(_seen_from) * size < 0.15:
		return
	_seen_from = at
	_read_places()
	_put_signs(at, size)


func _read_places() -> void:
	if _folder == city.focus:
		return
	_folder = city.focus
	_ids = city.haven.tower_ids(_folder)
	_places.clear()
	for n in _ids.size():
		_places.append(city.haven.tower_place(_folder, n))


func _put_signs(at: Vector3, size: float) -> void:
	var near: Array[Vector2] = []
	for n in _places.size():
		var away := Vector2(_places[n].x - at.x, _places[n].z - at.z).length()
		if away * size < FURTHEST:
			near.append(Vector2(away, n))
	near.sort()
	var count := mini(near.size(), MOST)
	while _signs.size() < count:
		_signs.append(_make_sign())
	for k in _signs.size():
		_signs[k].visible = k < count
		if k < count:
			_hang(_signs[k], int(near[k].y), at, size)


## On the wall that looks at you the most, at the height of your eyes, or on top when there is no room under the picture.
func _hang(label: Label3D, n: int, at: Vector3, size: float) -> void:
	var place := _places[n]
	var half: float = city.haven.tower_width(_folder, n) * 0.5
	var away := at - place
	var out := Vector3(signf(away.x), 0.0, 0.0) if absf(away.x) > absf(away.z) else Vector3(0.0, 0.0, signf(away.z))
	if out == Vector3.ZERO:
		out = Vector3.BACK
	var info: Dictionary = city.haven.info(_ids[n])
	label.text = "%s\n%s" % [City.short_name(info.get("name", ""), 24), info.get("size_text", "")]
	label.modulate = Palette.ACCENT if city.is_selected(_ids[n]) else Palette.TEXT
	# a narrow wall gets smaller letters, so the name never sticks out
	label.pixel_size = minf(PIXEL / size, half * 2.0 * 0.92 / 620.0)
	var high := EYE_HEIGHT / size
	# the picture on the wall takes the top part, as high as the block is wide
	if place.y - half * 2.0 < high + 0.35 / size:
		high = place.y + 0.30 / size
	label.position = Vector3(place.x, 0.015 + high, place.z) + out * (half + 0.03 / size)
	label.basis = Basis.looking_at(-out, Vector3.UP)


func _make_sign() -> Label3D:
	var label := Label3D.new()
	label.font = preload("res://fonts/SairaSemiCondensed-Bold.ttf")
	label.font_size = 56
	label.outline_size = 16
	label.outline_modulate = Palette.VOID
	label.line_spacing = -8.0
	label.double_sided = false
	label.render_priority = 3
	label.outline_render_priority = 2
	add_child(label)
	return label
