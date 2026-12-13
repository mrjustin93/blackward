extends SceneTree
## Gameplay regression checks for replacing the supply-drop art.
const Supplies = preload("res://pickup_visual.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func run() -> void:
	for kind in ["health","ammo","battery"]:
		var first := Supplies.build(kind)
		var second := Supplies.build(kind)
		var mesh: MeshInstance3D = first.get_child(0)
		check(is_equal_approx(mesh.position.y+mesh.mesh.get_aabb().position.y,0.0),kind+" art bottom must be local y=0")
		check(mesh.mesh==second.get_child(0).mesh,kind+" instances must share cached mesh resources")
		check(first.get_child_count()==1 and first.find_children("*","CollisionObject3D").is_empty(),kind+" art must not add physics or per-part nodes")
		first.free()
		second.free()
	for scene_path in ["res://main.tscn","res://night_field.tscn"]:
		check_scene(scene_path)
		await process_frame
	await process_frame
	if failures.is_empty():
		print("PASS: Wards and Field pickups preserve healing/cap, ammo amounts, 1.4m collection boundary, fixed grounded pose and shared visual resources")
		quit(0)
	else:
		print("FAIL: ",failures.size()," pickup checks")
		quit(1)

func check_scene(scene_path: String) -> void:
	var game: Node3D = load(scene_path).instantiate()
	root.add_child(game)
	game.state = "photo"
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.bot_run = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for pickup: Dictionary in game.pickups:
		pickup.node.free()
	game.pickups.clear()
	var origin: Vector3 = game.player.position
	var tag := "Field" if game.field_mode else "Wards"

	game.health = 100.0
	game.spawn_pickup(origin+Vector3.UP*.4,"health")
	var root_pose: Transform3D = game.pickups[0].node.transform
	var visual: Node3D = game.pickups[0].node.get_child(0)
	var visual_pose := visual.transform
	var mesh: MeshInstance3D = visual.get_child(0)
	var bottom: float = mesh.global_position.y+mesh.mesh.get_aabb().position.y
	check(is_equal_approx(bottom,origin.y),tag+" medical pouch must rest below its original collection root")
	game.age += 3.0
	game.update_pickups(1.25)
	check(game.health==100 and game.pickups.size()==1,tag+" full health must not consume the medical pickup")
	check(game.pickups[0].node.transform.is_equal_approx(root_pose) and visual.transform.is_equal_approx(visual_pose),tag+" supply art must not bob or rotate during updates")
	game.health = 50.0
	game.update_pickups(0.0)
	check(game.health==74 and game.pickups.is_empty(),tag+" medical pickup must restore 24 HP once")
	check(game.pickup_message=="+24 HEALTH",tag+" normal heal feedback must report the amount received")

	game.health = 90.0
	game.spawn_pickup(origin+Vector3.UP*.4,"health")
	game.update_pickups(0.0)
	check(game.health==100 and game.pickups.is_empty(),tag+" medical pickup must cap health at 100")
	check(game.pickup_message=="+10 HEALTH",tag+" capped heal feedback must report 10, not 24")

	game.ammo = [17,81]
	game.spawn_pickup(origin+Vector3.RIGHT*1.401,"ammo")
	var ammo_root: Node3D = game.pickups[0].node
	game.update_pickups(0.0)
	check(game.ammo==[17,81] and game.pickups.size()==1,tag+" supplies outside 1.4m must remain uncollected")
	ammo_root.position = origin+Vector3.RIGHT*1.399
	game.update_pickups(0.0)
	check(game.ammo==[23,106] and game.pickups.is_empty(),tag+" one ammunition pickup must give 6 shells and 25 rounds")
	game.update_pickups(0.0)
	check(game.ammo==[23,106],tag+" collected ammunition must not award twice")
	game.state = "run"
	if game.field_mode:
		game.battery_charge = .1
		game.set_flashlight(false)
		game.advance_level(.2)
		check(is_equal_approx(game.battery_charge,.1),"Switching off must conserve the remaining charge")
		game.toggle_flashlight()
		game.advance_level(.2)
		check(game.battery_charge==0 and not game.lamp.visible and not game.lamp_spill.visible,"Both lights must extinguish on empty")
		game.toggle_flashlight()
		check(not game.lamp.visible,"An empty light must stay off")
		game.spawn_pickup(origin+Vector3.UP*.4,"battery")
		game.update_pickups(0.)
		check(game.battery_charge==game.BATTERY_REFILL and game.pickups.is_empty(),"A cell restores usable charge")
		game.toggle_flashlight()
		check(game.lamp.visible and game.lamp_spill.visible,"A replenished light can turn on again")
		game.battery_charge = game.BATTERY_SECONDS
		game.spawn_pickup(origin+Vector3.UP*.4,"battery")
		game.update_pickups(0.)
		check(game.pickups.size()==1,"A full battery leaves the spare on the ground")
	for slot in [0,1]:
		game.weapon = slot
		game.ammo = [1,1]
		game.shot_cd = 0.0
		game.shoot()
		check(game.weapon==1-slot and game.ammo[slot]==0 and game.ammo[1-slot]==1,tag+" last round equips the loaded gun")
		game.shoot()
		check(game.ammo[1-slot]==1,tag+" switching preserves the last shot's cooldown")
		game.shot_cd = 0.0
		game.shoot()
		check(game.weapon==1-slot and game.ammo==[0,0],tag+" two empty guns keep the current selection")
	print("CHECK: ",tag," pickup gameplay and grounding")
	game.free()
