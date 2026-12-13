extends SceneTree
## Actual HUD states driven by the authoritative people-row progress contract.
const Hud := preload("res://hud.gd")
const Shared := preload("res://shared_room.gd")
const Friends := preload("res://friends_field.gd")
var failures := 0
var capture_dir := ""

class ReviveCanvas extends Hud:
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		visible_strings.clear()
		canvas_size = size
		draw_rect(Rect2(Vector2.ZERO,size),Color("10191d"))
		draw_revive_feedback()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func render(hud: Control,name: String) -> String:
	hud.queue_redraw()
	for frame in 3: await process_frame
	if not capture_dir.is_empty() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")==OK,"Save revive feedback capture")
	return "\n".join(hud.visible_strings)

func prepare(game: Node3D) -> void:
	game.joined = true
	game.health = 100.
	# _ready never runs in this isolated fixture, so own its precreated label.
	game.add_child(game.network_label)
	game.player = CharacterBody3D.new()
	game.add_child(game.player)

func run() -> void:
	root.size = Vector2i(1280,720)
	capture_dir = OS.get_environment("BLACKWARD_REVIVE_CAPTURE_DIR")
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	var game := Shared.new()
	prepare(game)
	var other := CharacterBody3D.new()
	other.position = Vector3(1.2,0,0)
	game.add_child(other)
	game.avatars[30] = other
	game.remote_people[30] = [other.position,0.,0.,0.,false,100.,1,0.]
	var hud := ReviveCanvas.new()
	hud.size = root.size
	hud.game = game
	root.add_child(hud)
	var info: Dictionary = hud.revive_feedback()
	check(info.mode=="nearby" and not info.helping and info.progress==0.,"Nearby cue does not invent server progress")
	game.remote_people[30][7] = 1.
	info = hud.revive_feedback()
	check(info.mode=="reviving" and info.helping and info.target==30 and is_equal_approx(info.progress,.5),"Helper sees authoritative half-complete revive")
	check("REVIVING TEAMMATE 1  /  50%" in await render(hud,"helping-teammate"),"Helper has an obvious progress caption")
	game.player.position.x = 5.
	info = hud.revive_feedback()
	check(not info.helping,"Leaving the revive radius immediately stops claiming that this player is helping")
	game.remote_people[30][7] = 0.
	info = hud.revive_feedback()
	check(info.mode=="approach" and info.progress==0.,"Interrupted server revive resets the bar")
	check("Move within 2 m to revive them" in await render(hud,"approach-teammate"),"Downed teammate has a clear approach cue")
	game.health = 0.
	game.local_revive_seconds = 1.2
	info = hud.revive_feedback()
	check(info.mode=="being_revived" and info.local and is_equal_approx(info.progress,.6),"Downed player sees their authoritative progress")
	check("BEING REVIVED  /  60%" in await render(hud,"being-revived"),"Downed player sees the revive clearly")
	game.local_revive_seconds = 0.
	info = hud.revive_feedback()
	check(info.mode=="downed" and info.progress==0.,"Downed player's interrupted revive resets")
	game.health = 40.
	game.remote_people[30][2] = 40.
	check(hud.revive_feedback().is_empty(),"Completed revive removes the progress panel")
	game.remote_people[30][2] = 0.
	game.joined = false
	check(hud.revive_feedback().is_empty(),"Disconnect cannot leave a revive panel")
	game.joined = true
	game.player.position = Vector3.ZERO
	game.remote_people[30].resize(7)
	check(hud.revive_feedback().seconds==0.,"Older host rows without progress are compatible")
	var host := Friends.new()
	prepare(host)
	host.hosting = true
	var guest := CharacterBody3D.new()
	guest.position = Vector3(1.1,0,0)
	host.add_child(guest)
	host.teammates[2] = {"body":guest,"hp":0.}
	host.revive_time[2] = .8
	hud.game = host
	info = hud.revive_feedback()
	check(info.helping and is_equal_approx(info.progress,.4),"Host sees authoritative guest revive progress")
	host.health = 0.
	host.revive_time[1] = 1.6
	check(is_equal_approx(hud.revive_feedback().progress,.8),"Host downed state uses its own authoritative timer")
	hud.game = null
	hud.queue_free()
	game.free()
	host.free()
	await process_frame
	if failures==0: print("REVIVE HUD PASS: helper/downed progress, approach cue, interruption/reset, completion, disconnection, hosted mode, and older packet compatibility.")
	quit(int(failures>0))
