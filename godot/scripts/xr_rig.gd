class_name XrRig
extends XROrigin3D
## Head and hands. Moving means that the world moves, your play space stays where it is.

signal go_up
signal toggle_wall
signal reset_view

const MIN_SCALE := 0.12
const MAX_SCALE := 14.0
const SPEED := 2.2
const GRAB := 1.3

var world: Node3D
var pointer := Pointer.new()
var camera := XRCamera3D.new()
var left := XRController3D.new()
var right := XRController3D.new()
var use_vignette := true

var _vignette := MeshInstance3D.new()
var _vignette_material := ShaderMaterial.new()
var _dark := 0.0
var _grab: Dictionary[StringName, bool] = { &"left": false, &"right": false }
var _last_left := Vector3.ZERO
var _last_right := Vector3.ZERO
var _turned := false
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
		hand.add_child(_make_hand())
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


## A simple wand: a grip with a ring. Fits any controller.
func _make_hand() -> Node3D:
	var hand := Node3D.new()
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color("1b2b2d")
	var bright := dark.duplicate() as StandardMaterial3D
	bright.albedo_color = Palette.BRAND
	var grip := CylinderMesh.new()
	grip.top_radius = 0.011
	grip.bottom_radius = 0.016
	grip.height = 0.10
	grip.radial_segments = 8
	var body := MeshInstance3D.new()
	body.mesh = grip
	body.material_override = dark
	body.position = Vector3(0.0, -0.02, 0.05)
	body.rotation.x = deg_to_rad(-60.0)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.017
	torus.outer_radius = 0.020
	torus.rings = 20
	torus.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = bright
	ring.rotation.x = PI * 0.5
	hand.add_child(body)
	hand.add_child(ring)
	return hand


## After the Steam menu or when the headset was off. Else the world jumps to where your hand is now.
func let_go() -> void:
	_grab[&"left"] = false
	_grab[&"right"] = false
	_last_left = left.global_position
	_last_right = right.global_position
	pointer.cancel()


func update(delta: float, entering: bool) -> void:
	pointer.active = right.get_is_active()
	var moving := _update_grab()
	if not (_grab[&"left"] or _grab[&"right"]):
		moving = _update_sticks(delta) or moving
	pointer.update()
	_update_vignette(moving or entering, delta)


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


func buzz(strength: float) -> void:
	right.trigger_haptic_pulse(&"haptic", 0.0, strength, 0.02, 0.0)


func _on_button(button: String, hand: XRController3D) -> void:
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
	if button == "grip_click":
		_grab[&"left" if hand == left else &"right"] = false
	elif button == "trigger_click" and hand == right:
		pointer.release()
