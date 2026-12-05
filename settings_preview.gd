extends SubViewportContainer
## A small, unlit-by-flashlight view of the same terrain, trees and moon as gameplay.
const Field = preload("res://night_field.gd")
class Landscape extends Node3D:
	var ground := preload("res://night_terrain.gd").new()

var air := preload("res://night_field_air.gd").new()
var camera := Camera3D.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.size = Vector2i(476,275)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var scene := Landscape.new()
	viewport.add_child(scene)
	Field.build_lighting(scene,air)
	scene.add_child(scene.ground)
	scene.ground.build(Field.TRACK)
	var trees := preload("res://night_woods.gd").new()
	scene.add_child(trees)
	trees.build(scene)
	scene.add_child(camera)
	camera.attributes = CameraAttributesPractical.new()
	camera.position = Vector3(-13,0,137)
	camera.position.y = scene.ground.elevation(camera.position)+1.65
	camera.rotation.y = .72
	camera.fov = 78

func set_daylight(enabled: bool) -> void:
	air.set_daylight(enabled)
	(get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE

func set_brightness(percent: int) -> void:
	camera.attributes.exposure_multiplier = percent/100.0
	(get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
