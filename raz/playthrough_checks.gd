extends SceneTree
# Drive the launcher, live wave timers, weapons, purchases and exit. No damage or teleport shortcuts.
var g
var walking := false
var shots := 0
var firing := false
func trigger(down:bool):
	if firing==down: return
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = down
	Input.parse_input_event(button)
	Input.flush_buffered_events()
	firing = down
func _initialize(): call_deferred("test")
func key(code:int,down:=true):
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
func tap(code:int):
	key(code)
	key(code,false)
func walk(enabled:bool):
	if enabled!=walking:
		walking = enabled
		key(KEY_W,enabled)
func face(delta:Vector3):
	g.player.rotation.y = atan2(-delta.x,-delta.z)
	g.pitch = atan2(delta.y,Vector2(delta.x,delta.z).length())
	g.camera.rotation.x = g.pitch
func test():
	change_scene_to_file("res://main.tscn")
	await scene_changed
	current_scene.menu_ui.choose_map(2)
	current_scene.menu_ui.activate("play")
	await scene_changed
	g = current_scene
	g.encounter_rng.seed = 901
	var last := ""
	var points := [Vector3(-65,0,72),Vector3(-68,0,101),g.EXIT]
	var endless := "--endless-test" in OS.get_cmdline_user_args()
	var last_trade := 0
	var last_stock := 180
	for frame in 36000:
		await physics_frame
		if g.stage!=last or frame%1800==0:
			print(frame," ",g.stage," wave ",g.wave," kills ",g.kills," stock ",g.ammo," at ",g.player.position)
			last = g.stage
		if g.state!="run": break
		if g.ammo[1]<last_stock: shots += last_stock-g.ammo[1]
		last_stock = g.ammo[1]
		if g.stage!="fight": trigger(false)
		if g.stage=="trade" and last_trade!=g.wave:
			tap(KEY_X)
			if g.credits>=4: tap(KEY_Z)
			if g.credits>=2: tap(KEY_C)
			if g.credits>=2: tap(KEY_C)
			last_trade = g.wave
		if endless and g.wave==7 and g.stage=="trade": break
		if endless and g.stage=="extract":
			tap(KEY_N)
			continue
		if g.stage=="extract":
			var delta:Vector3 = points.front()-g.player.position
			delta.y = 0
			face(delta)
			if delta.length()<2:
				points.pop_front()
				if points.is_empty():
					walk(false)
					tap(KEY_X)
					await physics_frame
					break
			walk(true)
			continue
		if g.stage!="fight": continue
		var target
		var distance := INF
		for unit in g.actors:
			if unit.kind=="ghost": continue
			var d:float = unit.position.distance_to(g.player.position)
			if d<distance:
				distance = d
				target = unit
		if not target:
			trigger(false)
			continue
		face(target.position+Vector3.UP*(target.torso.shape.height-.26)-g.camera.global_position)
		if distance>61:
			trigger(false)
			continue
		if g.ammo[1]>0 and g.weapon!=1: tap(KEY_2)
		trigger(true)
	trigger(false)
	walk(false)
	print("END ",g.state," ",g.stage," at ",g.player.position," shots ",shots," kills ",g.kills," hp ",g.health)
	for unit in g.actors: print(unit.kind," ",unit.position," ",unit.hp)
	var ok:bool = g.state=="win" and g.wave==6 and shots>0
	if endless: ok = g.wave==7 and g.stage=="trade" and shots>0
	for voice in g.find_children("*","AudioStreamPlayer3D",true,false):
		voice.stop()
		voice.stream = null
	g.queue_free()
	# Fixed-fps simulation can outrun the audio server's real-time mix thread.
	for i in 16:
		await process_frame
		OS.delay_msec(10)
	quit(0 if ok else 1)
