# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Surroundings
extends RefCounted
## The dark around you and the floor you stand on.


static func night() -> WorldEnvironment:
	var environment := Environment.new()
	# the sky is a mesh in harbour.gd: a real Sky draws its reflections again each time something moves
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.VOID
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var node := WorldEnvironment.new()
	node.environment = environment
	return node


static func deck() -> MeshInstance3D:
	var plate := PlaneMesh.new()
	plate.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/deck.gdshader")
	material.set_shader_parameter("brand", Palette.BRAND)
	var node := MeshInstance3D.new()
	node.mesh = plate
	node.material_override = material
	node.scale = Vector3(0.85, 1.0, 0.85)
	return node
