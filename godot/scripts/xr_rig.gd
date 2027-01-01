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
## So far you push an open lid to close it, further for a big one. Half way is enough, then it falls shut.
const PUSH := 0.06
const PUSH_MOST := 0.25
const LID_SPARE := 0.025
## So far your fingertip goes into a closed block to open it, and how long that takes at least.
const PRESS := 0.015
const PRESS_SECONDS := 0.06
## Slower than this is a hand that rests, not one that pushes.
const PRESS_LONGEST := 0.4
## A block that you just closed does not open again from the same movement.
const REST_MS := 600
const CARD_NEAR := 0.06

var world: Node3D
var pointer := Pointer.new()
## Can take what floats out of a block, and throw it.
var overboard: Overboard
## The file of the card that is open now.
var file_of_card := Callable()
var camera := XRCamera3D.new()
var left := XRController3D.new()
var right := XRController3D.new()
var use_vignette := true
var vibration := true
## In a big place you go faster, and the world may get bigger.
var most_scale := MAX_SCALE
var faster := 1.0
## Under water there is nothing to make bigger.
var may_stretch := true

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
var _push: Dictionary[XRController3D, Dictionary] = {}
# the open block that a hand has been away from. Without this the hand that opened it closes it again
var _was_away := {}
var _press := {}
var _shut_at := -REST_MS
var _carry: Dictionary[XRController3D, Panel3D] = {}
var _carry_by_line := {}
## The second hand on a panel that you hold: hand, and how far apart the hands were.
var _widen := {}
var _throw := {}
var _clicks := 0
var _since_wheel := 0.0


func _ready() -> void:
	add_child(camera)
	camera.near = 0.03
	camera.far = 900.0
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


func throw_with(way_out: Overboard, card_file: Callable) -> void:
	overboard = way_out
	file_of_card = card_file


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
	_drop_thing()
	_leave_lid(true)
	_stop_push()
	_was_away.clear()
	_press.clear()
	_widen = {}
	_put_card(left)
	_put_card(right)
	_last_left = left.global_position
	_last_right = right.global_position
	pointer.cancel()


func update(delta: float, entering: bool) -> void:
	_update_hands(delta)
	_update_touch(delta, entering)
	pointer.active = right.get_is_active() and (pointer.is_holding() or not _is_busy(right))
	var moving := _update_grab()
	if not (_grab[&"left"] or _grab[&"right"]):
		moving = _update_sticks(delta) or moving
	pointer.update()
	_update_vignette(moving or entering, delta)


func _is_busy(hand: XRController3D) -> bool:
	return _lid.get("hand") == hand or _throw.get("hand") == hand or _push.has(hand) or not _touch.get(hand, {}).is_empty()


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


func _feel_lid(hand: XRController3D) -> Dictionary:
	var model := _hands[hand]
	for spot: Vector3 in [model.fingertip, model.fingertip.lerp(model.palm, 0.5), model.palm]:
		var hit := pointer.city.touch_lid(hand.global_transform * spot, LID_SPARE)
		if not hit.is_empty():
			return hit
	return {}


## Pushing an open lid down or to you with your fingers closes the block, no button needed.
func _update_push(busy: bool) -> void:
	if pointer.city == null:
		return
	if busy or not _lid.is_empty():
		_stop_push()
		return
	_start_push()
	if not _push.is_empty():
		_follow_push()


func _start_push() -> void:
	var id := pointer.city.open_id()
	if id < 0:
		if _push.is_empty():
			_was_away.clear()
		return
	for hand in _hands:
		if _push.has(hand) or _carry.has(hand):
			continue
		if not hand.get_is_active():
			_was_away.erase(hand)
			continue
		var hit := _feel_lid(hand)
		if hit.is_empty():
			_was_away[hand] = id
		elif _was_away.get(hand, -1) == id and _touch.get(hand, {}).get("id", id) == id:
			_was_away.erase(hand)
			_push[hand] = { "hit": hit, "from": _tip_of(hand), "far": clampf(hit.wide * 0.7, PUSH, PUSH_MOST) }
			buzz(0.25, hand)


func _follow_push() -> void:
	var amount := 1.0
	var id := -1
	var last: XRController3D
	for hand: XRController3D in _push.keys():
		var one: Dictionary = _push[hand]
		if not pointer.city.is_selected(one.hit.id):
			# the card is closed already, that closes the block too
			_push = {}
			return
		var moved := _tip_of(hand) - (one.from as Vector3)
		var done := maxf(-moved.y, moved.dot(one.hit.way)) / (one.far as float)
		id = one.hit.id
		if not hand.get_is_active() or (done < 0.5 and moved.length() > one.far) or (done < 0.15 and moved.length() > PUSH):
			# went away, or moves along the lid and does not push it
			_push.erase(hand)
			continue
		if 1.0 - done < amount:
			amount = 1.0 - done
			last = hand
	if _push.is_empty():
		pointer.city.leave_lid(id, true)
	elif amount > 0.5:
		pointer.city.hold_lid(id, amount)
	else:
		_push = {}
		if pointer.city.leave_lid(id, false):
			_shut_at = Time.get_ticks_msec()
			_press.clear()
			buzz(0.4, last)
			closed_by_hand.emit()


## Not far enough: the lid goes up again.
func _stop_push() -> void:
	if _push.is_empty():
		return
	var id: int = _push.values()[0].hit.id
	_push = {}
	pointer.city.leave_lid(id, pointer.city.is_selected(id))


func _update_touch(delta: float, entering: bool) -> void:
	for hand: XRController3D in _carry.keys():
		# closed while you hold it, then there is nothing in this hand any more
		if not hand.get_is_active() or not _carry[hand].is_held_by(pointer if _carry_by_line.get(hand, false) else hand):
			_put_card(hand)
	_update_widen()
	if not _throw.is_empty() and not (_throw.hand.get_is_active() and overboard.is_held()):
		_drop_thing()
	_update_push(entering or _grab[&"left"] or _grab[&"right"] or not _throw.is_empty())
	if not _lid.is_empty():
		_pull_lid(delta)
	for hand in _hands:
		var hit := {}
		if _lid.get("hand") == hand or _throw.get("hand") == hand:
			continue
		if hand.get_is_active() and not entering and not _grab[&"left" if hand == left else &"right"]:
			hit = _feel_block(hand, TOUCH)
		var before: int = _touch.get(hand, {}).get("id", -1)
		_touch[hand] = hit
		_feel_press(hand, hit, before, delta)
		if hit.get("id", -1) != before:
			touched.emit(hit)
			if not hit.is_empty():
				buzz(0.25, hand)


## Pushing a finger on a closed block opens it, no button needed.
func _feel_press(hand: XRController3D, hit: Dictionary, before: int, delta: float) -> void:
	var id: int = hit.get("id", -1)
	if id < 0 or id != before:
		_press.erase(hand)
		# only a new touch counts, not the end of the movement that closed it
		if id >= 0 and Time.get_ticks_msec() - _shut_at >= REST_MS:
			var inward := pointer.city.anchor_of(id) - _tip_of(hand)
			inward.y = 0.0
			_press[hand] = { "from": _tip_of(hand), "time": 0.0, "inward": inward.normalized() }
		return
	if not _lid.is_empty() or _carry.has(hand) or _push.has(hand) or pointer.city.is_selected(id):
		# this touch was for something else, so it never opens a block any more
		_press.erase(hand)
	if not _press.has(hand):
		return
	var one: Dictionary = _press[hand]
	one.time += delta
	var moved := _tip_of(hand) - (one.from as Vector3)
	if one.time > PRESS_LONGEST:
		one.time = 0.0
		one.from = _tip_of(hand)
		return
	if one.time < PRESS_SECONDS or maxf(-moved.y, moved.dot(one.inward)) < PRESS:
		return
	# the fingertip has to be really in it, near is not enough
	if pointer.city.touch(_tip_of(hand), 0.0).get("id", -1) != id:
		return
	_press.erase(hand)
	if pointer.city.take_lid(hit) < 0.0:
		return
	pointer.city.leave_lid(id, true)
	_was_away.clear()
	buzz(0.4, hand)
	opened.emit(hit)


## Grip on a card moves it: with the line of the right hand, or with a hand that is on the card.
func _take_card(hand: XRController3D) -> bool:
	if _take_side(hand):
		return true
	# the other hand has the world already, so this is for the world too
	if _grab.values().has(true):
		return false
	var ahead := pointer.panel_ahead() if hand == right else null
	_carry_by_line[hand] = ahead != null and ahead.take(pointer)
	if _carry_by_line[hand]:
		_carry[hand] = ahead
	else:
		for panel in pointer.panels:
			if hand.get_is_active() and panel.is_near(_tip_of(hand), CARD_NEAR) and panel.take(hand):
				_carry[hand] = panel
				break
	if not _carry.has(hand):
		return false
	buzz(0.3, hand)
	return true


func _held_panel() -> Panel3D:
	for panel: Panel3D in _carry.values():
		return panel
	return pointer.held()


## One hand holds a panel: then grip of the other hand pulls it bigger.
func _take_side(hand: XRController3D) -> bool:
	if not hand.get_is_active() or _held_panel() == null or _carry.has(hand) or (hand == right and pointer.is_holding()):
		return false
	_widen = { "hand": hand, "apart": left.global_position.distance_to(right.global_position) }
	buzz(0.3, hand)
	return true


func _update_widen() -> void:
	if _widen.is_empty():
		return
	var panel := _held_panel()
	if panel == null or not (left.get_is_active() and right.get_is_active()):
		_widen = {}
		return
	var apart := left.global_position.distance_to(right.global_position)
	if apart > 0.05 and _widen.apart > 0.05:
		panel.resize(apart / _widen.apart)
	_widen.apart = apart


func _put_card(hand: XRController3D) -> void:
	if _widen.get("hand") == hand:
		_widen = {}
	if _carry.has(hand):
		_carry[hand].put_down(pointer if _carry_by_line.get(hand, false) else hand)
		_carry.erase(hand)


## What floats above an open block: hold the button, and let go while you throw.
func _take_thing(hand: XRController3D, button: String) -> bool:
	if not _throw.is_empty():
		return _throw.hand == hand
	if overboard == null or not _lid.is_empty() or _carry.has(hand) or _grab[&"left" if hand == left else &"right"]:
		return false
	if not hand.get_is_active() or (hand == right and button == "trigger_click" and pointer.on_panel()):
		return false
	var model := _hands[hand]
	for spot: Vector3 in [model.fingertip, model.fingertip.lerp(model.palm, 0.5), model.palm]:
		var point := hand.global_transform * spot
		if overboard.can_take(point) and overboard.take(hand, point, file_of_card.call()):
			_throw = { "hand": hand, "button": button }
			_stop_push()
			_press.erase(hand)
			_touch[hand] = {}
			buzz(0.4, hand)
			return true
	return false


## Not thrown by you: the headset went off, or we lost the hand.
func _drop_thing() -> void:
	if not _throw.is_empty():
		_throw = {}
		overboard.drop()


## Gives false when there is nothing to open here, then the button does its normal work.
func _take_lid(hand: XRController3D, button: String) -> bool:
	if not _lid.is_empty():
		return _lid.hand == hand
	# this hand holds the world, or is busy with a button on a panel
	if _grab[&"left" if hand == left else &"right"]:
		return false
	var hit: Dictionary = _touch.get(hand, {})
	if _push.has(hand):
		hit = _push[hand].hit
	if hit.is_empty() and hand.get_is_active():
		hit = _feel_lid(hand)
	if hit.is_empty() and hand.get_is_active():
		hit = _feel_block(hand, TAKE)
	# the card hangs close to the open block, so a hand on that block wins from the card behind it
	var on_open: bool = not hit.is_empty() and hit.id == pointer.city.open_id()
	if hand == right and pointer.on_panel() and not on_open:
		return false
	if hit.is_empty():
		return false
	_push = {}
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


## Other folder or new numbers: what the hands knew means nothing now. What you hold stays in your hand.
func forget() -> void:
	_lid = {}
	_push = {}
	_was_away.clear()
	_press.clear()
	_touch.clear()


## Cancelled is when you did not let go yourself. Then it goes back like it was.
func _leave_lid(cancelled: bool = false) -> void:
	if _lid.is_empty():
		return
	var held := _lid
	_lid = {}
	var was_open: bool = held.start > 0.5
	if cancelled:
		pointer.city.leave_lid(held.hit.id, was_open and pointer.city.is_selected(held.hit.id))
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
		world.global_position += (l - _last_left) * GRAB * faster
		moved = true
	elif _grab[&"right"]:
		world.global_position += (r - _last_right) * GRAB * faster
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
	grow = clampf(size * grow, MIN_SCALE, maxf(most_scale, size)) / size if may_stretch else 1.0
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
	var held := _held_panel()
	if held:
		if absf(look.y) > maxf(absf(look.x), 0.4):
			held.resize(pow(Panel3D.PER_SECOND, look.y * delta))
			look.x = 0.0
		look.y = 0.0
	elif pointer.on_panel():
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
	var step := (forward * walk.y + side * walk.x + Vector3.UP * lift) * SPEED * faster * delta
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
	if button in ["grip_click", "trigger_click"] and (_take_thing(hand, button) or _take_lid(hand, button)):
		return
	match button:
		"grip_click":
			if _take_card(hand):
				return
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
	if button == "grip_click":
		_put_card(hand)
	if button in ["grip_click", "trigger_click"] and _throw.get("hand") == hand:
		if button == _throw.button:
			_throw = {}
			overboard.release()
		return
	if button in ["grip_click", "trigger_click"] and _lid.get("hand") == hand:
		if button == _lid.button:
			_leave_lid()
		return
	if button == "grip_click":
		_grab[&"left" if hand == left else &"right"] = false
	elif button == "trigger_click" and hand == right:
		pointer.release()
