extends Control
## Shared gameplay presentation; non-gameplay screens are owned by menu_ui.
const UI = preload("res://ui_theme.gd")
const Map = preload("res://hud_map.gd")
const INK := Color("e2dfce")
const MUTED := Color("a4a69c")
const TEAL := Color("8fa79b")
const AMBER := Color("c8a94f")
const RED := Color("d17b6d")
const HEALTH := Color("9c5147")
const TRACK := Color("282b29b0")
const NUMERAL_SIZE := 36
const HP_WIDTH := 125.0
var game: Node3D
var font: Font = UI.HUD
var visible_strings: Array[String] = []
var canvas_size := Vector2(1280,720)
var flashlight_known := false
var flashlight_on := false
var flashlight_notice := 0.0

func _process(dt: float) -> void:
	flashlight_notice = maxf(0,flashlight_notice-dt)
	if game!=null and is_instance_valid(game.lamp):
		var aiming: bool = game.weapon==1 and game.health>0 and game.state in ["run","photo","capture"]
		game.rifle_optic.update_view(game.ads_blend*(1.-game.weapon_change) if aiming else 0., not (game.field_mode and game.preferences.field_daylight), game.lamp.visible)
		if flashlight_known and flashlight_on!=game.lamp.visible:
			flashlight_notice = 1.5
		flashlight_on = game.lamp.visible
		flashlight_known = true
	queue_redraw()

func text_at(p: Vector2,value: String,point_size: int=16,color: Color=INK) -> void:
	visible_strings.append(value)
	draw_string_outline(font,p,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,1,Color(.01,.02,.02,.75))
	draw_string(font,p,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)

func tracked(p: Vector2,value: String,point_size: int=13,color: Color=INK,spacing: float=2.5) -> void:
	visible_strings.append(value)
	for letter in value:
		draw_string_outline(font,p,letter,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,1,Color(0,0,0,.7))
		draw_string(font,p,letter,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)
		p.x += font.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size).x+spacing

func centered(p: Vector2,value: String,point_size: int=16,color: Color=INK) -> void:
	p.x -= font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size).x*.5
	text_at(p,value,point_size,color)

func _draw() -> void:
	visible_strings.clear()
	if game==null or not game.state in ["run","photo","capture"]: return
	if bool(game.get("touch_mode")):
		canvas_size = size
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		draw_mobile_hud()
		return
	var factor := minf(size.x/1280.,size.y/720.)
	if factor<=0: return
	canvas_size = size/factor
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	draw_damage()
	var hints: Dictionary = game.controls()
	draw_objective()
	var map_rect := Rect2(canvas_size.x-140,28,106,106)
	draw_map(map_rect,game.field_mode,false)
	centered(Vector2(map_rect.get_center().x,156),"%02d:%02d" % [int(game.elapsed)/60,int(game.elapsed)%60],18)
	draw_vitals(hints)
	draw_equipment(hints)
	draw_weapon(hints)
	draw_reticle()
	draw_context(hints)
	draw_team()
	draw_revive_feedback()

func draw_objective() -> void:
	if game.field_mode:
		tracked(Vector2(38,37),"THE FIELD",13,INK,2.2)
		var objective := "Restore power at the Japanese Church"
		if game.level.powered: objective = "Return to the field relay"
		var guard: CharacterBody3D = game.level.samurai
		if game.level.guard_seen and is_instance_valid(guard) and not guard.dead:
			objective = "Defeat the samurai at the relay"
		elif game.level.powered and game.level.relay.ready_signal: objective = "Reach the relay to extract"
		text_at(Vector2(38,63),objective,19)
		if is_instance_valid(guard) and guard.active and not guard.dead and guard.position.distance_to(game.player.position)<16:
			centered(Vector2(canvas_size.x*.5,44),"SAMURAI",12,INK)
			bar(Rect2(canvas_size.x*.5-130,54,260,4),clampf(guard.hp/900.,0,1),RED)
	else:
		tracked(Vector2(38,37),"THE WARDS  /  %02d OF 10" % [game.current_ward+1],13,INK,1.6)
		text_at(Vector2(38,63),game.names[game.current_ward],19)
		var remaining: int = game.remaining()
		text_at(Vector2(38,83),"%d HOSTILES  /  EXIT SEALED" % remaining if remaining>0 else "QUARANTINE LIFTED  /  "+game.exit_hint(),12,AMBER if remaining>0 else TEAL)

func draw_vitals(hints: Dictionary) -> void:
	var y := canvas_size.y-59
	var critical: bool = game.health<30
	var number := str(maxi(0,ceili(game.health)))
	text_at(Vector2(30,y),number,NUMERAL_SIZE,RED if critical else INK)
	var number_width := font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,NUMERAL_SIZE).x
	text_at(Vector2(35+number_width,y-1),"HP",10,INK)
	var hp_rect := Rect2(30,y+5,HP_WIDTH,5)
	bar(hp_rect,clampf(game.health/100.,0,1),RED if critical else HEALTH)
	draw_rect(hp_rect,Color("b4ae9a99"),false,.8)
	if critical:
		text_at(Vector2(30,y-42),"DOWN" if game.health<=0 else "LOW HEALTH",12,RED)
	var pickup_time: float = game.pickup_flash
	if pickup_time>0:
		var alpha := minf(pickup_time,1.)
		text_at(Vector2(30,y-62 if critical else y-42),str(game.pickup_message),14,Color(INK,alpha))
		draw_rect(hp_rect.grow(1),Color(INK,alpha*.55),false,1)
	if game.crouched: text_at(Vector2(30,y-82),"CROUCHED  "+str(hints.crouch),11,MUTED)
	if flashlight_notice>0:
		text_at(Vector2(30,y-102),"FLASHLIGHT "+("ON" if flashlight_on else "OFF"),12,Color(INK,minf(1,flashlight_notice)))

func draw_equipment(_hints: Dictionary) -> void:
	var y := canvas_size.y-34
	ability_icon(Vector2(38,y),game.ability_index,INK)
	grenade_icon(Vector2(106,y),game.grenade_index,INK)
	bar(Rect2(53,y-1,35,3),game.ability_charge(),INK)
	bar(Rect2(120,y-1,35,3),game.grenade_charge(),AMBER)
	if game.field_mode:
		var charge: float = game.battery_charge/game.BATTERY_SECONDS
		var tint := AMBER if charge<.25 else (TEAL if game.lamp.visible else MUTED)
		var cell := Rect2(173,y-6,40,11)
		draw_rect(cell,tint,false,1)
		draw_rect(Rect2(214,y-3,2,5),tint)
		draw_rect(Rect2(176,y-3,34*charge,5),tint)

func draw_weapon(_hints: Dictionary) -> void:
	var number := str(game.ammo[game.weapon])
	var unit: String = ["SHELLS","ROUNDS","FUEL"][game.weapon]
	var number_width := font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,NUMERAL_SIZE).x
	var unit_width := font.get_string_size(unit,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var x := canvas_size.x-30-number_width-10-unit_width
	var y := canvas_size.y-46
	text_at(Vector2(x,y),number,NUMERAL_SIZE,RED if game.ammo[game.weapon]==0 else INK)
	text_at(Vector2(x+number_width+10,y-2),unit,15,INK)

func draw_reticle() -> void:
	var center := canvas_size*.5
	var hip_reticle: bool = not game.rifle_optic.visible if game.weapon==1 else game.ads_blend<.55
	if hip_reticle and game.health>0:
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(center+direction*6,center+direction*11,Color(INK,.9),1.2,true)
	if game.hit_confirm>0:
		for direction in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
			draw_line(center+direction*12,center+direction*17,AMBER,1.8,true)

func draw_context(hints: Dictionary) -> void:
	if game.field_mode and game.health>0 and game.level.can_use_breaker():
		centered(canvas_size*.5+Vector2(0,49),"[ A ]  Throw breaker" if game.controller_active else "[ E ]  Throw breaker",17)
	if game.restart_hold>0:
		centered(Vector2(canvas_size.x*.5,canvas_size.y-146),str(hints.hold_restart),15,RED)
		bar(Rect2(canvas_size.x*.5-90,canvas_size.y-135,180,3),game.restart_hold,RED)
	if game.banner_time>0:
		var alpha: float = minf(game.banner_time,1.)
		centered(Vector2(canvas_size.x*.5,canvas_size.y-171),str(game.banner),18,Color(INK,alpha))

func draw_team() -> void:
	if game.has_method("room_roster"):
		draw_room_team()
		return
	if not game.has_method("show_team"): return
	var people: Dictionary = {}
	if game.hosting:
		for id: int in game.teammates: people[id] = float(game.teammates[id].hp)
	else:
		for id: int in game.remote_people: people[id] = float(game.remote_people[id][2])
	var ids: Array = people.keys()
	ids.sort()
	var y := canvas_size.y-168-ids.size()*23
	text_at(Vector2(44,y),"TEAM  %d / %d" % [1+ids.size(),game.team_capacity()],11,MUTED)
	var slot := 1
	for id: int in ids:
		y += 23
		var hp: float = people[id]
		var caption := "HOST" if id==1 else "TEAMMATE %d" % slot
		text_at(Vector2(44,y),caption,11,INK)
		text_at(Vector2(145,y),"DOWN" if hp<=0 else "%d" % ceili(hp),11,RED if hp<=0 else MUTED)
		bar(Rect2(190,y-7,70,3),clampf(hp/100.,0,1),RED if hp<=0 else TEAL)
		slot += 1
	var status: String = game.network_label.text
	if game.health>0 and status.contains("Host paused"):
		centered(canvas_size*.5+Vector2(0,60),"HOST PAUSED",20,INK)
	if status.contains("invite copied"): text_at(Vector2(44,y+27),"Team invite copied",12,TEAL)

func draw_room_team() -> void:
	var roster: Array = game.room_roster()
	var others: Array = roster.filter(func(member: Dictionary): return not member.local)
	others.sort_custom(func(a: Dictionary,b: Dictionary): return int(a.id)<int(b.id))
	var y := canvas_size.y-168-others.size()*23
	text_at(Vector2(44,y),"ROOM  %d / 3" % roster.size(),11,TEAL)
	for i in others.size():
		y += 23
		var hp := float(others[i].hp)
		text_at(Vector2(44,y),"TEAMMATE %d" % (i+1),11,INK)
		text_at(Vector2(145,y),"DOWN" if hp<=0 else "%d" % ceili(hp),11,RED if hp<=0 else MUTED)
		bar(Rect2(190,y-7,70,3),clampf(hp/100.,0,1),RED if hp<=0 else TEAL)

func draw_damage() -> void:
	if game.hurt_flash>0:
		var alpha: float = clampf(game.hurt_flash*.24,0,.35)
		draw_rect(Rect2(Vector2.ZERO,canvas_size),Color(.55,.025,.015,alpha*.25))
		for edge in 10:
			var inset := float(edge*5)
			draw_rect(Rect2(Vector2.ONE*inset,canvas_size-Vector2.ONE*inset*2),Color(.6,.025,.015,alpha*(1.-edge/10.)),false,5)
	if game.scare_flash>0:
		var alpha: float = game.scare_flash
		draw_rect(Rect2(Vector2.ZERO,canvas_size),Color(.6,.7,.7,alpha*.12))
		for row in 18:
			draw_line(Vector2(0,row*canvas_size.y/18.),Vector2(canvas_size.x,row*canvas_size.y/18.),Color(.8,.2,.1,alpha*.07),1)

func bar(rect: Rect2,charge: float,color: Color) -> void:
	draw_rect(rect,TRACK)
	if charge>0: draw_rect(Rect2(rect.position,Vector2(rect.size.x*clampf(charge,0,1),rect.size.y)),color)

func ability_icon(p: Vector2,index: int,color: Color) -> void:
	match index:
		0:
			for row in 3:
				var dy := float(row*3-3)
				var shift := float(2-abs(row-1)*2)
				draw_polyline(PackedVector2Array([p+Vector2(-7+shift,dy),p+Vector2(6+shift,dy),p+Vector2(3+shift,dy+2)]),color,1.1,true)
		1:
			draw_circle(p,1.5,color)
			for radius in [4.,7.]: draw_arc(p,radius,-2.6,2.6,18,color,1,true)
		2:
			draw_rect(Rect2(p-Vector2(5,6),Vector2(10,12)),color,false,1)
			draw_line(p+Vector2(-3,0),p+Vector2(3,0),color,1.3,true)
			draw_line(p+Vector2(0,-3),p+Vector2(0,3),color,1.3,true)

func grenade_icon(p: Vector2,index: int,color: Color) -> void:
	draw_polyline(PackedVector2Array([p+Vector2(-2,-5),p+Vector2(-5,0),p+Vector2(-4,5),p+Vector2(0,7),p+Vector2(4,5),p+Vector2(5,0),p+Vector2(2,-5)]),color,1,true)
	draw_rect(Rect2(p+Vector2(-2,-8),Vector2(4,3)),color,false,1)
	draw_circle(p+Vector2(3,-7),1.8,color,false,.8,true)
	if index==0:
		for row in [-1,2,5]: draw_line(p+Vector2(-3,row),p+Vector2(3,row),Color(color,.75),.8,true)
		draw_line(p+Vector2(0,-4),p+Vector2(0,6),color,.8,true)
	elif index==1:
		draw_polyline(PackedVector2Array([p+Vector2(2,-3),p+Vector2(-2,1),p+Vector2(2,1),p+Vector2(-1,5)]),color,1,true)
	else:
		draw_polyline(PackedVector2Array([p+Vector2(-3,3),p+Vector2(-2,-1),p+Vector2(0,1),p+Vector2(2,-3),p+Vector2(3,3),p+Vector2(0,5),p+Vector2(-3,3)]),color,1,true)

func draw_map(rect: Rect2,field: bool,preview: bool) -> void:
	Map.draw_to(self,game,rect,field,preview)

func level_row(index: int) -> Rect2:
	# Temporary compatibility for callers during menu migration.
	return Rect2(84,342+index*55,585,46)

func draw_mobile_hud() -> void:
	draw_damage()
	# Keep both thumb areas free; only essential status occupies the top edge.
	var critical: bool = game.health<30
	var hp_tint := RED if critical else INK
	draw_rect(Rect2(14,9,139,49),Color(.012,.024,.026,.57))
	text_at(Vector2(24,34),str(maxi(0,ceili(game.health))),26,hp_tint)
	text_at(Vector2(78,33),"HP",13,MUTED)
	bar(Rect2(24,43,116,4),game.health/100.,RED if critical else HEALTH)
	var weapon_at := Vector2(size.x-202,29)
	draw_rect(Rect2(size.x-212,9,125,49),Color(.012,.024,.026,.57))
	text_at(weapon_at,["SHOTGUN","RIFLE","FLAMER"][game.weapon],12,MUTED)
	text_at(weapon_at+Vector2(0,22),str(game.ammo[game.weapon])+" "+["SHELLS","ROUNDS","FUEL"][game.weapon],18,RED if game.ammo[game.weapon]==0 else INK)
	if game.field_mode:
		var charge: float = game.battery_charge/game.BATTERY_SECONDS
		var tint := AMBER if charge<.25 else (TEAL if game.lamp.visible else MUTED)
		text_at(Vector2(166,30),"LIGHT",11,tint)
		bar(Rect2(166,39,49,5),charge,tint)
	var objective := ""
	if game.has_method("wave_objective"): objective = game.wave_objective()
	elif game.field_mode:
		objective = "Restore power at the Japanese Church"
		if game.level.powered: objective = "Return to the field relay"
		var guard: CharacterBody3D = game.level.samurai
		if game.level.guard_seen and is_instance_valid(guard) and not guard.dead:
			objective = "Defeat the samurai at the relay"
		elif game.level.powered and game.level.relay.ready_signal:
			objective = "Reach the relay to extract"
		if is_instance_valid(guard) and guard.active and not guard.dead and guard.position.distance_to(game.player.position)<16:
			centered(Vector2(size.x*.5,91),"SAMURAI",12,INK)
			bar(Rect2(size.x*.5-90,98,180,4),clampf(guard.hp/900.,0,1),RED)
	else:
		var remaining: int = game.remaining()
		objective = "%02d  %s   ·   %d hostiles" % [game.current_ward+1,game.names[game.current_ward],remaining] if remaining>0 else game.exit_hint()
	text_at(Vector2(24,76),objective,14,INK)
	var map_rect := Rect2(size.x-110,69,80,64)
	draw_map(map_rect,game.field_mode,false)
	if game.pickup_flash>0:
		centered(Vector2(size.x*.5,124),str(game.pickup_message),14,Color(INK,minf(1,game.pickup_flash)))
	if game.crouched: text_at(Vector2(24,98),"CROUCHED",12,TEAL)
	if critical: text_at(Vector2(24,119),"DOWN" if game.health<=0 else "LOW HEALTH",13,RED)
	draw_reticle()
	if game.field_mode and game.health>0 and game.level.can_use_breaker():
		centered(size*.5+Vector2(0,35),"Tap USE to restore power",14,INK)
	draw_revive_feedback()


func revive_feedback() -> Dictionary:
	# Seconds come from the authoritative room/host; the HUD never starts or
	# advances a revive. Missing fields remain compatible with older hosts.
	if game==null or not ("joined" in game) or not game.joined: return {}
	if "dedicated" in game and game.dedicated: return {}
	if game.health<=0:
		var seconds := float(game.revive_time.get(1,0.)) if game.hosting else float(game.get("local_revive_seconds") if game.get("local_revive_seconds")!=null else 0.)
		return {"mode":"being_revived" if seconds>0 else "downed","target":0,"number":0,"seconds":seconds,"progress":clampf(seconds/2.,0.,1.),"distance":0.,"helping":false,"local":true}
	var nearest := {}
	for marker: Dictionary in Map.teammates(game):
		if marker.hp>0: continue
		var body = game.teammates[marker.id].body if game.hosting else game.avatars.get(marker.id)
		if not is_instance_valid(body): continue
		var distance: float = game.player.position.distance_to(body.position)
		if not nearest.is_empty() and distance>=nearest.distance: continue
		var seconds := 0.
		if game.hosting: seconds = float(game.revive_time.get(marker.id,0.))
		else:
			var person: Array = game.remote_people[marker.id]
			if person.size()>7: seconds = float(person[7])
		var helping := distance<2. and seconds>0
		var mode := "reviving" if helping else ("nearby" if distance<2. else ("teammate_reviving" if seconds>0 else "approach"))
		nearest = {"mode":mode,"target":marker.id,"number":marker.number,"seconds":seconds,"progress":clampf(seconds/2.,0.,1.),"distance":distance,"helping":helping,"local":false}
	return nearest

func draw_revive_feedback() -> void:
	var info := revive_feedback()
	if info.is_empty(): return
	var title := ""
	var detail := ""
	var tint := TEAL if info.seconds>0 else RED
	var percent := "%d%%" % roundi(info.progress*100.)
	match info.mode:
		"downed":
			title = "DOWNED"
			detail = "A teammate must stay beside you for 2 seconds"
		"being_revived":
			title = "BEING REVIVED  /  "+percent
			detail = "Your teammate is helping you up"
		"reviving":
			title = "REVIVING TEAMMATE %d  /  %s" % [info.number,percent]
			detail = "Stay close until the bar fills"
		"nearby":
			title = "TEAMMATE %d DOWN" % info.number
			detail = "Stay beside them for 2 seconds to revive"
		"teammate_reviving":
			title = "TEAMMATE %d BEING REVIVED  /  %s" % [info.number,percent]
			detail = "A teammate is helping them up"
		_:
			title = "TEAMMATE %d DOWN  /  %d m" % [info.number,ceili(info.distance)]
			detail = "Move within 2 m to revive them"
	var compact: bool = bool(game.get("touch_mode"))
	var width := minf(430.,canvas_size.x-32.)
	var top := canvas_size.y*.65
	var panel := Rect2(canvas_size.x*.5-width*.5,top,width,87.)
	draw_rect(panel,Color("081115e8"))
	draw_rect(panel,Color(tint,.8),false,1.)
	centered(Vector2(canvas_size.x*.5,top+25.),title,16 if compact else 20,tint)
	centered(Vector2(canvas_size.x*.5,top+46.),detail,12 if compact else 14,INK)
	var progress := Rect2(panel.position+Vector2(18,61),Vector2(width-36,9))
	bar(progress,info.progress,tint)
	draw_rect(progress,Color(tint,.7),false,1.)
