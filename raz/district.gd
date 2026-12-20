extends Node3D
# Field's movement, equipment and settings adapters.
var actor: CharacterBody3D
var ground = self
var hares = self
var sound = self
var meadow = self
var air = self
var residents := []
var checkpoint := {}
var suspended := false
var daylight := false

func elevation(_point:Vector3) -> float: return 0.
func can_use_breaker() -> bool: return false
func can_use_breaker_at(_point:Vector3) -> bool: return false
func set_suspended(value:bool) -> void:
	suspended = value
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
func set_daylight(value:bool) -> void:
	daylight = value
	for light in find_children("*","DirectionalLight3D",true,false):
		if not light.has_meta("base"): light.set_meta("base",light.light_energy)
		light.light_energy = float(light.get_meta("base"))*(1.6 if value else 1.)
func ignite_near(point:Vector3) -> void:
	for item in get_tree().get_nodes_in_group("raz_combustible"):
		if item.global_position.distance_squared_to(point)<1: item.ignite()
