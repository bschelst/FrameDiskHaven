# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Pad
extends Node
## A normal controller, for the flat screen: the one of a Steam Deck or any other. You aim with the middle of the
## screen. Only DesktopRig makes this, the controllers of a headset never come here.

## A stick that lies still is never really zero.
const DEAD := 0.18
## Pushed this far it is you, and not a stick that is a bit worn.
const SURE := 0.4
const TRIGGER_DEAD := 0.08
const LOOK_SPEED := 2.6
## On a panel the buttons are small, so there you aim slower.
const LOOK_SLOW := 0.5
## So many times bigger in one second.
const ZOOM := 2.6
const SCROLL_SECONDS := 0.1
## So far the mouse has to go before it takes over. Shaking on a table goes nowhere.
const MOUSE_LEAST := 6.0

var rig: DesktopRig
var help := PadHelp.new()
## The controller was the last thing you touched, not the mouse.
var in_use := false

## What every connected controller says now: device, then axis, then value.
var _axes: Dictionary[int, Dictionary] = {}
var _down: Dictionary[int, Dictionary] = {}
var _mouse_way := Vector2.ZERO
var _fast := false
var _since_scroll := SCROLL_SECONDS


func _ready() -> void:
	Input.ignore_joypad_on_unfocused_application = true
	Input.joy_connection_changed.connect(_on_connection)
	add_child(help)


func _notification(what: int) -> void:
	# what you let go while another window is in front, we never hear
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		let_go()


func let_go() -> void:
	if _is_down(JOY_BUTTON_A):
		rig.pointer.cancel()
	_axes.clear()
	_down.clear()
	_fast = false


func _on_connection(device: int, connected: bool) -> void:
	if connected:
		return
	if _down.get(device, {}).has(JOY_BUTTON_A):
		rig.pointer.cancel()
	_axes.erase(device)
	_down.erase(device)
	if Input.get_connected_joypads().is_empty():
		_use(false)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		var move := event as InputEventJoypadMotion
		_axes.get_or_add(move.device, {})[move.axis] = move.axis_value
		if absf(move.axis_value) > SURE:
			_use(true, move.device)
	elif event is InputEventJoypadButton:
		_on_button(event as InputEventJoypadButton)
	elif event is InputEventMouseMotion and in_use:
		_on_mouse((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton:
		if _is_down(JOY_BUTTON_A):
			# else this click lets go of what A holds
			get_viewport().set_input_as_handled()
		else:
			_use(false)


## A thumb on a trackpad must not take over while the other one is busy with a stick or holds a card.
func _on_mouse(way: Vector2) -> void:
	if _is_down(JOY_BUTTON_A) or _is_pushed():
		_mouse_way = Vector2.ZERO
		return
	_mouse_way += way
	if _mouse_way.length() > MOUSE_LEAST:
		_use(false)


func _use(now: bool, device: int = -1) -> void:
	if in_use == now:
		return
	in_use = now
	_mouse_way = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if now else Input.MOUSE_MODE_VISIBLE
	help.show_for(now, Input.get_joy_name(device) if device >= 0 else "")


func update(delta: float) -> void:
	if not in_use or help.open:
		return
	var turn := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if turn != Vector2.ZERO:
		var speed := LOOK_SPEED * (LOOK_SLOW if rig.pointer.on_panel() else 1.0) * delta
		# soft in the middle, so you can aim precise
		rig.turn(turn * turn.length() * speed)
	var walk := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if walk == Vector2.ZERO:
		_fast = false
	var lift := float(_is_down(JOY_BUTTON_RIGHT_SHOULDER)) - float(_is_down(JOY_BUTTON_LEFT_SHOULDER))
	rig.fly(walk.x, -walk.y, lift, _fast, delta)
	_zoom_or_scroll(delta)


func _zoom_or_scroll(delta: float) -> void:
	var amount := _trigger(JOY_AXIS_TRIGGER_RIGHT) - _trigger(JOY_AXIS_TRIGGER_LEFT)
	if not rig.pointer.on_panel():
		_since_scroll = SCROLL_SECONDS
		if amount != 0.0:
			rig.zoom(pow(ZOOM, amount * delta))
		return
	amount += float(_is_down(JOY_BUTTON_DPAD_UP)) - float(_is_down(JOY_BUTTON_DPAD_DOWN))
	if amount == 0.0:
		_since_scroll = SCROLL_SECONDS
		return
	_since_scroll += delta * minf(absf(amount), 1.0)
	if _since_scroll >= SCROLL_SECONDS:
		_since_scroll = 0.0
		rig.pointer.wheel(amount > 0.0)


func _on_button(event: InputEventJoypadButton) -> void:
	var which := event.button_index
	var held: Dictionary = _down.get_or_add(event.device, {})
	if not event.pressed:
		var was_down := held.erase(which)
		if which == JOY_BUTTON_A and was_down:
			rig.pointer.release()
		return
	if held.has(which):
		return
	# nobody saw yet where the cross is, so the first A only shows it
	var blind := not in_use and which == JOY_BUTTON_A
	_use(true, event.device)
	if blind:
		return
	if help.open:
		_on_help(which)
		return
	held[which] = true
	match which:
		JOY_BUTTON_A:
			rig.aim()
			rig.pointer.press()
		JOY_BUTTON_B:
			rig.cancel.emit()
		JOY_BUTTON_X:
			rig.toggle_wall.emit()
		JOY_BUTTON_Y:
			rig.step_in.emit()
		JOY_BUTTON_BACK:
			rig.bookmark.emit()
		JOY_BUTTON_START:
			help.set_open(true)
		JOY_BUTTON_LEFT_STICK:
			_fast = not _fast
		JOY_BUTTON_RIGHT_STICK:
			rig.look(DesktopRig.PITCH, 0.0)
			rig.reset_view.emit()
		JOY_BUTTON_DPAD_LEFT:
			rig.go_back.emit()
		JOY_BUTTON_DPAD_RIGHT:
			rig.pictures.emit()
		JOY_BUTTON_DPAD_UP when not rig.pointer.on_panel():
			rig.dive.emit()
		JOY_BUTTON_DPAD_DOWN when not rig.pointer.on_panel():
			rig.go_start.emit()


## With the list of buttons open nothing else may happen behind it.
func _on_help(which: JoyButton) -> void:
	if which == JOY_BUTTON_BACK:
		get_tree().quit()
	elif which in [JOY_BUTTON_START, JOY_BUTTON_A, JOY_BUTTON_B]:
		help.set_open(false)


func _is_down(which: JoyButton) -> bool:
	return _down.values().any(func(held: Dictionary) -> bool: return held.has(which))


func _is_pushed() -> bool:
	return _axes.values().any(func(one: Dictionary) -> bool:
		return one.values().any(func(value: float) -> bool: return absf(value) > SURE))


## With more than one controller the one that is pushed the furthest wins.
func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var best := Vector2.ZERO
	for one: Dictionary in _axes.values():
		var now := Vector2(one.get(x, 0.0), one.get(y, 0.0))
		if now.length() > best.length():
			best = now
	if best.length() < DEAD:
		return Vector2.ZERO
	return best.normalized() * minf((best.length() - DEAD) / (1.0 - DEAD), 1.0)


func _trigger(which: JoyAxis) -> float:
	var best := 0.0
	for one: Dictionary in _axes.values():
		best = maxf(best, one.get(which, 0.0))
	return maxf(best - TRIGGER_DEAD, 0.0) / (1.0 - TRIGGER_DEAD)
