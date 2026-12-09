extends Node3D

const VOICE_COUNT := 3
const RANGE_METRES := 20.0
const SAMPLE_INTERVAL := 0.09
const GRASS := preload("res://audio/night_field/field-step.wav")
const BOARDS := preload("res://audio/night_field/chapel-step.wav")
const SCRAPE := preload("res://audio/night_field/hand-scrape.wav")

class Voice extends AudioStreamPlayer3D:
	var zombie: CharacterBody3D
	var remaining := 0.0
	var heavy_foot := false

	func release() -> void:
		stop()
		zombie = null

var voices: Array[Voice] = []
var previous_positions: Dictionary[CharacterBody3D,Vector3] = {}
var elapsed := 0.0
var suspended := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	for i in VOICE_COUNT:
		var voice := Voice.new()
		voice.bus = "Effects"
		voice.unit_size = 3.5
		voice.max_distance = RANGE_METRES
		add_child(voice)
		voices.append(voice)

func update(dt: float,field: Node3D) -> void:
	if suspended: return
	elapsed += dt
	if elapsed<SAMPLE_INTERVAL: return
	var interval := elapsed
	elapsed = 0.
	var listener: Vector3 = field.game.camera.global_position
	var positions: Dictionary[CharacterBody3D,Vector3] = {}
	var nearest: Array[CharacterBody3D] = []
	var distances: Array[float] = []
	for enemy: CharacterBody3D in field.game.enemies:
		if enemy.dead or not enemy.active or not enemy.visible: continue
		# The visual position follows the interpolated model on multiplayer clients.
		var point: Vector3 = enemy.parts.global_position
		var distance := point.distance_squared_to(listener)
		if distance>RANGE_METRES*RANGE_METRES: continue
		positions[enemy] = point
		var previous: Vector3 = previous_positions.get(enemy,point)
		var delta := point-previous
		var speed_sq := (delta.x*delta.x+delta.z*delta.z)/(interval*interval)
		# Skip settling, blocked movement and spawn/network position corrections.
		if speed_sq<0.25*0.25 or speed_sq>12.*12.: continue
		var index := distances.bsearch(distance,false)
		if index>=VOICE_COUNT: continue
		distances.insert(index,distance)
		nearest.insert(index,enemy)
		if nearest.size()>VOICE_COUNT:
			distances.pop_back()
			nearest.pop_back()

	for voice in voices:
		if voice.zombie!=null and not nearest.has(voice.zombie): voice.release()
	for enemy in nearest:
		var point := positions[enemy]
		var delta := point-previous_positions[enemy]
		var speed := Vector2(delta.x,delta.z).length()/interval
		var voice := voice_for(enemy)
		voice.global_position = point+Vector3.UP*.12
		voice.remaining -= interval
		if voice.remaining<=0: play_contact(voice,speed,field)
	previous_positions = positions

func voice_for(enemy: CharacterBody3D) -> Voice:
	var free_voice: Voice
	for voice in voices:
		if voice.zombie==enemy: return voice
		if not is_instance_valid(voice.zombie): free_voice = voice
	free_voice.zombie = enemy
	free_voice.remaining = rng.randf_range(.04,.22)
	free_voice.heavy_foot = rng.randf()<.5
	return free_voice

func play_contact(voice: Voice,speed: float,field: Node3D) -> void:
	if voice.zombie.kind==1:
		voice.stream = SCRAPE
		voice.volume_db = -7.
		voice.pitch_scale = rng.randf_range(.89,1.04)
		voice.remaining = clampf(4.2/speed,SCRAPE.get_length()/voice.pitch_scale+.16,1.8)+rng.randf_range(0.,.18)
	else:
		voice.stream = BOARDS if field.encounters.inside(voice.global_position) else GRASS
		voice.volume_db = -9. if voice.heavy_foot else -12.
		voice.pitch_scale = rng.randf_range(.84,.94) if voice.heavy_foot else rng.randf_range(.97,1.07)
		voice.remaining = clampf(1.5/speed,.30,.85)*(1.08 if voice.heavy_foot else .92)
		voice.heavy_foot = not voice.heavy_foot
	voice.play()

func set_suspended(value: bool) -> void:
	suspended = value
	if value:
		for voice in voices: voice.release()
		previous_positions.clear()
		elapsed = 0.
