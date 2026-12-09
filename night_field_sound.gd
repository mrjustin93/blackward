extends Node3D

var air := AudioStreamPlayer.new()
var music := AudioStreamPlayer.new()
var rush := AudioStreamPlayer3D.new()
var bell := AudioStreamPlayer3D.new()
var signal_received := AudioStreamPlayer3D.new()
var contactor := AudioStreamPlayer3D.new()
var mains := AudioStreamPlayer3D.new()
const ZombieSteps := preload("res://field_zombie_steps.gd")
var steps: ZombieSteps
var field: Node3D
var chain := AudioStreamPlayer3D.new()
var after_rush := 0.0
var bell_delay := -1.0

func build(owner_field: Node3D,chapel: Vector3, breaker: Vector3) -> void:
	field = owner_field
	if not field.game.get("dedicated"):
		steps = ZombieSteps.new()
		add_child(steps)
	for player in [air,rush,bell,signal_received,contactor,mains,chain]: player.bus = "Effects"
	music.bus = "Music"
	music.stream = preload("res://audio/night_field/shadow-temple.ogg")
	music.volume_db = -18
	add_child(music)
	music.play()
	air.stream = preload("res://audio/night_field/meadow.wav")
	air.volume_db = -15
	add_child(air)
	air.play()
	for source in [bell,contactor,rush,mains,signal_received,chain]:
		add_child(source)
		source.max_distance = 70
	bell.stream = preload("res://audio/night_field/belfry.wav")
	chain.stream = preload("res://audio/night_field/gate-chain.wav")
	chain.unit_size = 3
	chain.volume_db = -10
	bell.position = chapel+Vector3(0,8.1,4.05)
	bell.volume_db = -7
	bell.unit_size = 11
	contactor.stream = preload("res://audio/door.wav")
	contactor.position = breaker
	contactor.pitch_scale = 1.28
	contactor.volume_db = -6
	mains.stream = preload("res://audio/hum.wav")
	mains.position = breaker
	mains.unit_size = 2.5
	mains.max_distance = 15
	mains.volume_db = -21
	rush.stream = preload("res://audio/night_field/reed-rush.wav")
	rush.unit_size = 4.5
	rush.volume_db = -6
	signal_received.stream = preload("res://audio/night_field/relay-answer.wav")
	signal_received.volume_db = -12
	signal_received.pitch_scale = .84

func update(dt: float, indoors: bool) -> void:
	if steps: steps.update(dt,field)
	if bell_delay>=0:
		bell_delay -= dt
		if bell_delay<0: bell.play()
	music.volume_db = move_toward(music.volume_db,-28.0 if bell_delay>=0 or bell.playing else -18.0,dt*11)
	after_rush = maxf(0.0,after_rush-dt)
	var air_target := -38.0 if after_rush>0 else (-30.0 if indoors else -15.0)
	air.volume_db = move_toward(air.volume_db,air_target,dt*12)

func switch_on() -> void:
	contactor.play()
	mains.play()
	bell_delay = 1.2

func gate_rattle(at: Vector3) -> void:
	chain.position = at
	chain.play()

func disturb(p: Vector3) -> void:
	rush.position = p
	rush.play()
	after_rush = 7.0

func relay_response(relay: Vector3) -> void:
	signal_received.position = relay+Vector3.UP*1.4
	signal_received.play()

func extract(_relay: Vector3) -> void:
	air.volume_db = -23

func set_suspended(value: bool) -> void:
	if steps: steps.set_suspended(value)
	for player in [music,air,bell,mains,contactor,rush,signal_received,chain]:
		player.stream_paused = value

func _exit_tree() -> void:
	for player in [music,air,bell,mains,contactor,rush,signal_received,chain]:
		player.stop()
