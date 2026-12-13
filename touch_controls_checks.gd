extends SceneTree
## Synthetic fingers exercise the browser touch path without loading a level.
const TouchControls := preload("res://touch_controls.gd")

class FakeLevel extends Node3D:
	var available := false
	var used := 0
	func can_use_breaker() -> bool: return available
	func use_breaker() -> void:
		used += 1
		available = false

class FakeGame extends Node3D:
	var state := "run"
	var player := Node3D.new()
	var level := FakeLevel.new()
	var pitch := 0.
	var touch_sensitivity := 1.
	var field_mode := false
	var ammo := [40,180,80]
	var weapon := 0
	func _ready() -> void:
		add_child(player)
		add_child(level)
	func pause_run() -> void: state = "pause" if state == "run" else "run"

var game: FakeGame
var controls: Control
var failures := 0
var draws := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, reason: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: "+reason)

func touch(id: int, point: Vector2, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = canceled
	check(controls.handle_input(event),"Gameplay touch must be consumed")

func drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	check(controls.handle_input(event),"Gameplay drag must be consumed")

func center(action: String) -> Vector2:
	var rect: Rect2 = controls.buttons[action]
	return rect.get_center()*controls.layout_scale+controls.layout_origin

func tap(action: String, id := 9) -> void:
	touch(id,center(action),true)
	touch(id,center(action),false)

func record_draw() -> void:
	draws += 1

func capture(path: String) -> void:
	if path.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path)==OK,"Screenshot saved")

func run() -> void:
	root.size = Vector2i(844,390)
	game = FakeGame.new()
	root.add_child(game)
	controls = TouchControls.new()
	root.add_child(controls)
	controls.setup(game)
	controls.enabled = true
	controls.draw.connect(record_draw)
	await process_frame
	await process_frame
	var capture_path := OS.get_environment("BLACKWARD_TOUCH_CAPTURE")
	await capture(capture_path)
	check(controls.buttons.keys()==["pause","weapon"],"Only pause and switch are always visible")
	check(not controls.firing and not controls.aiming,"Touch overlay must not manually fire or zoom")

	# One thumb moves while another freely aims; neither steals the other's role.
	var origin := Vector2(84,285)
	touch(0,origin,true)
	drag(0,origin+Vector2(0,-48))
	check(controls.movement.y < -.85,"Left thumb moves forward")
	touch(1,Vector2(580,220),true)
	drag(1,Vector2(612,204))
	check(controls.movement.y < -.85,"Movement persists while aiming")
	check(game.player.rotation.y < 0 and game.pitch > 0,"Right thumb adjusts yaw and pitch")
	var yaw := game.player.rotation.y
	touch(2,Vector2(520,180),true)
	drag(2,Vector2(560,180))
	check(is_equal_approx(game.player.rotation.y,yaw),"An extra finger cannot steal look input")
	touch(2,Vector2(560,180),false)
	drag(1,center("weapon"))
	touch(1,center("weapon"),false)
	check(game.weapon==0,"Dragging a look finger across SWITCH must not switch weapons")
	check(controls.movement.y < -.85,"Releasing look must not release movement")
	touch(0,origin,false)
	check(controls.movement==Vector2.ZERO,"Releasing movement stops walking")

	# Crossing buttons, repeated touches, and canceling cannot trigger stray actions.
	touch(3,origin,true)
	drag(3,center("weapon"))
	touch(3,center("weapon"),false)
	check(game.weapon==0 and controls.movement==Vector2.ZERO,"Moving across SWITCH preserves ownership")
	touch(3,center("weapon"),true)
	touch(4,center("weapon"),true)
	touch(4,center("weapon"),false)
	check(game.weapon==0,"A duplicate finger must not activate an occupied button")
	touch(3,center("weapon"),false,true)
	check(game.weapon==0,"Canceled switch must not activate")
	tap("weapon")
	check(game.weapon==1,"Tap cycles weapon")
	tap("weapon")
	tap("weapon")
	check(game.weapon==0,"Weapon switching wraps across the available loadout")
	touch(5,center("weapon"),true)
	touch(5,Vector2(410,210),false)
	check(game.weapon==0,"Dragging away cancels a switch")
	touch(7,Vector2(400,180),false)
	check(controls.contacts.is_empty(),"Unknown finger releases are harmless")

	# USE exists only at the Field breaker and disappears after operating it.
	game.field_mode = true
	game.level.available = true
	controls._process(0.)
	check(controls.buttons.has("use"),"Nearby breaker shows USE")
	if controls.buttons.has("use"):
		touch(6,center("use"),true)
		game.level.available = false
		touch(6,center("use"),false)
		check(game.level.used==0 and not controls.buttons.has("use"),"Leaving reach cancels contextual use")
		game.level.available = true
		controls._process(0.)
		tap("use")
		check(game.level.used==1 and not controls.buttons.has("use"),"USE restores power and then disappears")

	# Finger cancel/focus loss release movement and prevent stale drag input.
	touch(0,origin,true)
	drag(0,origin+Vector2(30,-35))
	touch(0,origin,false,true)
	check(controls.movement==Vector2.ZERO and controls.contacts.is_empty(),"Canceled movement releases ownership")
	touch(0,origin,true)
	drag(0,origin+Vector2(0,-50))
	touch(1,Vector2(500,180),true)
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(controls.contacts.is_empty() and controls.movement==Vector2.ZERO,"Focus loss releases every finger")
	yaw = game.player.rotation.y
	drag(1,Vector2(540,180))
	check(is_equal_approx(game.player.rotation.y,yaw),"Stale drags after focus loss do nothing")

	# Layouts retain >=44px targets with no overlap, including safe-area insets.
	game.level.available = true
	for dimensions in [Vector2i(844,390),Vector2i(667,375),Vector2i(568,320)]:
		root.size = dimensions
		await process_frame
		await process_frame
		controls.refresh_layout()
		var keys: Array = controls.buttons.keys()
		for i in keys.size():
			var a: Rect2 = controls.buttons[keys[i]]
			check(minf(a.size.x,a.size.y)*controls.layout_scale>=44.,"Every button is at least 44px")
			check(Rect2(Vector2.ZERO,controls.canvas).encloses(a),"Every control fits landscape")
			for j in range(i+1,keys.size()):
				var b: Rect2 = controls.buttons[keys[j]]
				check(not a.intersects(b),"Button hit regions do not overlap")
		if not capture_path.is_empty():
			await capture(capture_path.get_basename()+"-%dx%d.png" % [dimensions.x,dimensions.y])
	controls.safe_insets = Vector4(20,8,20,12)
	controls.layout_changed()
	check(controls.layout_origin==Vector2(20,8),"Safe area shifts touch and drawing together")
	tap("weapon")
	check(game.weapon==1,"Inset-adjusted button receives its tap")
	controls.safe_insets = Vector4.ZERO
	controls.layout_changed()

	# The static overlay does not request a new draw on every frame.
	controls.elapsed = 8.
	controls._process(0.)
	await process_frame
	await process_frame
	var before_draws := draws
	for i in 5: await process_frame
	if DisplayServer.get_name() != "headless":
		check(draws==before_draws,"Idle overlay must not redraw every frame")

	touch(0,Vector2(80,220),true)
	drag(0,Vector2(80,180))
	root.size = Vector2i(390,844)
	await process_frame
	await process_frame
	check(controls.contacts.is_empty() and controls.movement==Vector2.ZERO,"Rotation releases held movement")
	touch(0,Vector2(200,450),true)
	check(controls.contacts.is_empty(),"Portrait rejects gameplay fingers")
	root.size = Vector2i(844,390)
	await process_frame
	await process_frame
	touch(9,center("pause"),true)
	check(game.state=="pause" and controls.contacts.is_empty(),"Pause clears input")
	var menu_touch := InputEventScreenTouch.new()
	menu_touch.pressed = true
	check(not controls.handle_input(menu_touch),"Menus receive normal touch clicks")
	controls.enabled = false
	check(not controls.handle_input(menu_touch),"Disabled touch does not intercept input")
	check(not controls.firing and not controls.aiming,"Touch never turns on manual fire or zoom")
	if failures==0:
		print("SIMPLE TOUCH PASS: simultaneous movement/look, ownership and cancellation, weapon cycling, contextual use, focus/rotation/pause release, 44px safe layouts, and idle redraw suppression")
	else:
		printerr("SIMPLE TOUCH FAILED: %d checks" % failures)
	game.queue_free()
	controls.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
