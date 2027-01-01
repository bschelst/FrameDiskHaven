# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name WreckNames
extends RefCounted
## Keeps the name of every wreck right above it, and never two names through each other.

## So much bigger per metre, then a name far away reads as well as one close by.
const PER_METRE := 0.125
const CLOSEST := 3.0
const FURTHEST := 26.0
const GAP := 0.25
## Close to a big ship its name hangs lower, over the hull, else you have to look up for it.
const STEEPEST := 0.30


static func hang(wreck: Deep.Wreck) -> void:
	wreck.label.position = _above(wreck)
	wreck.label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# plants and masts may not cut through it
	wreck.label.no_depth_test = true
	wreck.label.render_priority = 2
	wreck.label.outline_render_priority = 1


static func _above(wreck: Deep.Wreck) -> Vector3:
	var hull := wreck.node.transform * wreck.box
	return Vector3(hull.get_center().x, hull.end.y + GAP, hull.get_center().z)


## first is what you point at or what you chose, that name is always there.
static func arrange(wrecks: Array[Deep.Wreck], sign: Label3D, eye: Vector3, first: Callable) -> void:
	var order := wrecks.duplicate()
	order.sort_custom(func(a: Deep.Wreck, b: Deep.Wreck) -> bool:
		if first.call(a) != first.call(b):
			return first.call(a)
		return eye.distance_squared_to(a.label.global_position) < eye.distance_squared_to(b.label.global_position))
	var taken: Array[Rect2] = [NameRoom.seen(sign, eye)]
	for wreck: Deep.Wreck in order:
		_lower(wreck, eye)
		var away := clampf(eye.distance_to(wreck.label.global_position), CLOSEST, FURTHEST)
		wreck.label.scale = Vector3.ONE * away * PER_METRE
		var place := NameRoom.seen(wreck.label, eye)
		var free: bool = first.call(wreck) or (NameRoom.is_free(place, taken, wreck.label.visible) and not _is_behind(wreck, wrecks, eye))
		wreck.label.visible = free
		if free:
			taken.append(place)


static func _lower(wreck: Deep.Wreck, eye: Vector3) -> void:
	var hull := wreck.node.global_transform * wreck.box
	wreck.label.position = _above(wreck)
	var at := wreck.label.global_position
	var highest := eye.y + Vector2(at.x - eye.x, at.z - eye.z).length() * tan(STEEPEST)
	wreck.label.global_position.y = clampf(highest, minf(hull.get_center().y, at.y), at.y)


## Behind an other ship it would look like the name of that one.
static func _is_behind(wreck: Deep.Wreck, wrecks: Array[Deep.Wreck], eye: Vector3) -> bool:
	return wrecks.any(func(other: Deep.Wreck) -> bool:
		if other == wreck:
			return false
		var back := other.node.global_transform.affine_inverse()
		return other.box.intersects_segment(back * eye, back * wreck.label.global_position) != null)

