# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name NameRoom
extends Node3D
## Holds the names above the folders and files, and hides one that would run through an other name.

const SECONDS := 0.15
## Radians between two names. A name that is there already may stay a bit longer, else it blinks.
const SPACE := 0.012

## The name of what you point at, that one always goes first.
var tag: Label3D
## The names in use, the important ones first.
var used: Array[Label3D] = []
## Names of files. They all go away when you point at something.
var files: Array[Label3D] = []

var _since := SECONDS


func empty() -> void:
	used.clear()
	files.clear()
	_since = SECONDS


func _process(delta: float) -> void:
	_since += delta
	if _since >= SECONDS and is_visible_in_tree():
		tidy()


func tidy() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_since = 0.0
	var eye := camera.global_position
	var taken: Array[Rect2] = []
	var pointing := tag != null and tag.visible
	if pointing:
		taken.append(seen(tag, eye))
	for label in used:
		if pointing and label in files:
			label.visible = false
			continue
		var place := seen(label, eye)
		label.visible = is_free(place, taken, label.visible)
		# a faded name takes no place
		if label.visible and label.modulate.a > 0.0:
			taken.append(place)


static func is_free(place: Rect2, taken: Array[Rect2], was_there: bool) -> bool:
	var room := place.grow(0.0 if was_there else SPACE)
	for other in taken:
		# they are all around you, so one can be left and the other right of the seam
		var turn := roundf((room.get_center().x - other.get_center().x) / TAU) * TAU
		if room.intersects(Rect2(other.position + Vector2(turn, 0.0), other.size)):
			return false
	return true


## Where a name is around you, in radians: to the side and up.
static func seen(label: Label3D, eye: Vector3) -> Rect2:
	var size := label.global_basis.get_scale()
	var box := label.get_aabb()
	var way := label.global_position + Vector3.UP * box.get_center().y * size.y - eye
	var flat := maxf(Vector2(way.x, way.z).length(), 0.1)
	var half := Vector2(atan(box.size.x * size.x * 0.5 / flat), atan(box.size.y * size.y * 0.5 / flat))
	return Rect2(Vector2(atan2(way.x, -way.z), atan2(way.y, flat)) - half, half * 2.0)
