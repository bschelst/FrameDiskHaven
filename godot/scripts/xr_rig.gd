# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name XrRig
extends XROrigin3D
## Head and hands. Moving means that the world moves, your play space stays where it is.

signal go_up
signal toggle_wall
signal reset_view
## A hand is on this block now, or on none.
signal touched(hit: Dictionary)
signal opened(hit: Dictionary)
signal closed_by_hand

const MIN_SCALE := 0.12
const MAX_SCALE := 14.0
const SPEED := 2.2
const GRAB := 1.3
## How close the hand must be to feel a block, and to take it. A closing hand never does that precise.
## All in metres of your room.
const TOUCH := 0.018
const TAKE := 0.045
## So far you move your hand to open a lid completely. Just taking it opens it half.
const PULL := 0.08
const HALF_SECONDS := 0.25
const PULL_MORE := 0.03

var world: Node3D
var pointer := Pointer.new()
var camera := XRCamera3D.new()
var left := XRController3D.new()
var right := XRController3D.new()
var use_vignette := true
var vibration := true

var _hands: Dictionary[XRController3D, HandModel] = {}
var _grips: Dictionary[XRController3D, XRController3D] = {}
var _vignette := MeshInstance3D.new()
var _vignette_material := ShaderMaterial.new()
var _dark := 0.0
var _grab: Dictionary[StringName, bool] = { &"left": false, &"right": false }
var _last_left := Vector3.ZERO
var _last_right := Vector3.ZERO
var _turned := false
var _touch: Dictionary[XRController3D, Dictionary] = {}
## The lid that a hand holds: hand, hit, height where it began, how far open then, time.
var _lid := {}
var _clicks := 0
var _since_wheel := 0.0


func _ready() -> void:
	add_child(camera)
	camera.near = 0.03
	camera.far = 200.0
	left.tracker = &"left_hand"
	right.tracker = &"right_hand"
	for hand: XRController3D in [left, right]:
		hand.pose = &"aim"
		hand.show_when_tracked = true
		add_child(hand)
		_add_hand(hand)
		hand.button_pressed.connect(_on_button.bind(hand))
		hand.button_released.connect(_on_release.bind(hand))
	right.add_child(pointer)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	_vignette.mesh = quad
	_vignette_material.shader = preload("res://shaders/vignette.gdshader")
	_vignette_material.render_priority = 120
	_vignette.material_override = _vignette_material
	_vignette.visible = false
	camera.add_child(_vignette)


## The controller node follows where you aim. A second one tells where the hand really is.
func _add_hand(hand: XRController3D) -> void:
	var grip := XRController3D.new()
	grip.tracker = hand.tracker
	grip.pose = &"grip"
	add_child(grip)
	_grips[hand] = grip
	var model := HandModel.new()
	hand.add_child(model)
	model.setup(hand == left)
	_hands[hand] = model


func set_dark_hands(dark: bool) -> void:
	for model: HandModel in _hands.values():
		model.set_dark(dark)


func _update_hands(delta: float) -> void:
	for hand in _hands:
		if not hand.get_is_active():
			continue
		var model := _hands[hand]
		var grip := _grips[hand]
		model.place(hand.transform, grip.transform, grip.get_has_tracking_data())
		var thumb_down := hand.is_button_pressed(&"primary_touch") or hand.is_button_pressed(&"ax_touch") or hand.is_button_pressed(&"by_touch")
		model.feel(hand.get_float(&"trigger"), hand.get_float(&"grip"), hand.is_button_pressed(&"trigger_touch"), thumb_down)
		model.update(delta)
		if hand == right:
			pointer.line_start = model.fingertip


## After the Steam menu or when the headset was off. Else the world jumps to where your hand is now.
func let_go() -> void:
	_grab[&"left"] = false
	_grab[&"right"] = false
	_leave_lid(true)
	_last_left = left.global_position
	_last_right = right.global_position
	pointer.cancel()


func update(delta: float, entering: bool) -> void:
	_update_hands(delta)
	_update_touch(delta, entering)
	pointer.active = right.get_is_active() and not _is_busy(right)
	var moving := _update_grab()
	if not (_grab[&"left"] or _grab[&"right"]):
		moving = _update_sticks(delta) or moving
	pointer.update()
	_update_vignette(moving or entering, delta)


func _is_busy(hand: XRController3D) -> bool:
	return _lid.get("hand") == hand or not _touch.get(hand, {}).is_empty()


func _tip_of(hand: XRController3D) -> Vector3:
	return hand.global_transform * _hands[hand].fingertip


## The fingertip first, that is the most precise. Then the middle of the fingers, then the palm.
func _feel_block(hand: XRController3D, reach: float) -> Dictionary:
	var model := _hands[hand]
	for spot: Vector3 in [model.fingertip, model.fingertip.lerp(model.palm, 0.5), model.palm]:
		var hit := pointer.city.touch(hand.global_transform * spot, reach)
		if not hit.is_empty():
			return hit
	return {}


func _update_touch(delta: float, entering: bool) -> void:
	if not _lid.is_empty():
		_pull_lid(delta)
	for hand in _hands:
		var hit := {}
		if _lid.get("hand") == hand:
			continue
		if hand.get_is_active() and not entering and not _grab[&"left" if hand == left else &"right"]:
			hit = _feel_block(hand, TOUCH)
		var before: int = _touch.get(hand, {}).get("id", -1)
		_touch[hand] = hit
		if hit.get("id", -1) != before:
			touched.emit(hit)
			if not hit.is_empty():
				buzz(0.25, hand)


## Gives false when there is nothing to open here, then the button does its normal work.
func _take_lid(hand: XRController3D, button: String) -> bool:
	if not _lid.is_empty():
		return _lid.hand == hand
	# this hand holds the world, or is busy with a button on a panel
	if _grab[&"left" if hand == left else &"right"] or (hand == right and pointer.on_panel()):
		return false
	var hit: Dictionary = _touch.get(hand, {})
	if hit.is_empty() and hand.get_is_active():
		hit = _feel_block(hand, TAKE)
	if hit.is_empty():
		return false
	var amount: float = pointer.city.take_lid(hit)
	if amount < 0.0:
		return false
	_lid = { "hand": hand, "button": button, "hit": hit, "from": _tip_of(hand).y, "amount": amount, "start": amount, "time": 0.0, "way": 0.0 }
	_clicks = roundi(amount * 10.0)
	buzz(0.4, hand)
	return true


func _pull_lid(delta: float) -> void:
	var hand: XRController3D = _lid.hand
	if not hand.get_is_active():
		_leave_lid(true)
		return
	_lid.time += delta
	_lid.way = _tip_of(hand).y - _lid.from
	# taking it is enough to make it open, the hand does the rest
	var begin := maxf(_lid.start, 0.5 * minf(_lid.time / HALF_SECONDS, 1.0))
	_lid.amount = clampf(begin + _lid.way / PULL, 0.0, 1.0)
	pointer.city.pull_lid(_lid.hit.id, _lid.amount)
	# you feel the hinge
	var click := roundi(_lid.amount * 10.0)
	if click != _clicks:
		_clicks = click
		buzz(0.18, hand)


## Other folder or new numbers: what the hands knew means nothing now.
func forget() -> void:
	_lid = {}
	_touch.clear()


## Cancelled is when you did not let go yourself. Then it goes back like it was.
func _leave_lid(cancelled: bool = false) -> void:
	if _lid.is_empty():
		return
	var held := _lid
	_lid = {}
	var was_open: bool = held.start > 0.5
	if cancelled:
		pointer.city.leave_lid(held.hit.id, was_open)
		return
	# an open one closes when you take it again, unless you pulled it up
	var open: bool = not was_open or held.way > PULL_MORE
	if not pointer.city.leave_lid(held.hit.id, open):
		return
	if open:
		opened.emit(held.hit)
	elif was_open:
		closed_by_hand.emit()


func _update_grab() -> bool:
	var l := left.global_position
	var r := right.global_position
	var moved := false
	# a hand that we lose can come back somewhere else, that would throw the world away
	_grab[&"left"] = _grab[&"left"] and left.get_is_active()
	_grab[&"right"] = _grab[&"right"] and right.get_is_active()
	if _grab[&"left"] and _grab[&"right"]:
		_stretch(l, r)
		moved = true
	elif _grab[&"left"]:
		world.global_position += (l - _last_left) * GRAB
		moved = true
	elif _grab[&"right"]:
		world.global_position += (r - _last_right) * GRAB
		moved = true
	_last_left = l
	_last_right = r
	return moved


## Both hands: pull apart to grow, turn like a steering wheel, move together to carry.
func _stretch(l: Vector3, r: Vector3) -> void:
	var before := _last_right - _last_left
	var after := r - l
	if before.length() < 0.02 or after.length() < 0.02:
		return
	var grow := after.length() / before.length()
	var size := world.scale.x
	grow = clampf(size * grow, MIN_SCALE, MAX_SCALE) / size
	var turn := Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
	if Vector2(before.x, before.z).length() < 0.05 or Vector2(after.x, after.z).length() < 0.05:
		turn = 0.0
	var old_middle := (_last_left + _last_right) * 0.5
	var new_middle := (l + r) * 0.5
	var spin := Basis(Vector3.UP, -turn)
	world.global_position = new_middle + spin * (world.global_position - old_middle) * grow
	world.basis = (spin * world.basis).orthonormalized().scaled(Vector3.ONE * size * grow)


func _update_sticks(delta: float) -> bool:
	var walk := _dead_zone(left.get_vector2(&"primary"))
	var look := _dead_zone(right.get_vector2(&"primary"))
	if pointer.on_panel():
		if absf(look.y) > 0.4:
			_since_wheel += delta
			if _since_wheel > 0.12:
				_since_wheel = 0.0
				pointer.wheel(look.y > 0.0)
			look.x = 0.0
		# up and down is for the panel now, not for the world
		look.y = 0.0
	if absf(look.x) > 0.6 and not _turned:
		_turned = true
		_turn_world(signf(look.x) * deg_to_rad(30.0))
	elif absf(look.x) < 0.3:
		_turned = false
	var flat := camera.global_basis
	var forward := Vector3(-flat.z.x, 0.0, -flat.z.z).normalized()
	var side := Vector3(flat.x.x, 0.0, flat.x.z).normalized()
	var lift := look.y if absf(look.y) > absf(look.x) else 0.0
	var step := (forward * walk.y + side * walk.x + Vector3.UP * lift) * SPEED * delta
	world.global_position -= step
	return step.length_squared() > 0.0


func _dead_zone(stick: Vector2) -> Vector2:
	return stick if stick.length() > 0.15 else Vector2.ZERO


## Turning in steps is much calmer for the stomach than turning slowly.
func _turn_world(angle: float) -> void:
	var middle := camera.global_position
	var spin := Basis(Vector3.UP, angle)
	world.global_position = middle + spin * (world.global_position - middle)
	world.basis = spin * world.basis


func _update_vignette(moving: bool, delta: float) -> void:
	var goal := 1.0 if moving and use_vignette else 0.0
	if is_equal_approx(goal, _dark):
		return
	_dark = move_toward(_dark, goal, delta * 5.0)
	_vignette.visible = _dark > 0.01
	_vignette_material.set_shader_parameter("amount", _dark)


func buzz(strength: float, hand: XRController3D = right) -> void:
	if vibration:
		hand.trigger_haptic_pulse(&"haptic", 0.0, strength, 0.02, 0.0)


func _on_button(button: String, hand: XRController3D) -> void:
	if button in ["grip_click", "trigger_click"] and _take_lid(hand, button):
		return
	match button:
		"grip_click":
			_grab[&"left" if hand == left else &"right"] = true
		"trigger_click":
			if hand == right:
				pointer.press()
		"ax_button":
			if hand == right:
				go_up.emit()
			else:
				reset_view.emit()
		"by_button", "menu_button":
			toggle_wall.emit()


func _on_release(button: String, hand: XRController3D) -> void:
	if button in ["grip_click", "trigger_click"] and _lid.get("hand") == hand:
		if button == _lid.button:
			_leave_lid()
		return
	if button == "grip_click":
		_grab[&"left" if hand == left else &"right"] = false
	elif button == "trigger_click" and hand == right:
		pointer.release()
