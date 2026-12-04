extends Control

var game: Node3D
var ink := Color("d4e9e7")
var cyan := Color("65c9bc")
var red := Color("ee6958")
var font: Font = ThemeDB.fallback_font
var visible_strings: Array[String] = []

func text_at(p: Vector2, value: String, point_size: int = 18, color: Color = ink) -> void:
	visible_strings.append(value)
	draw_string(font,p,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)

func _process(_dt: float) -> void:
	queue_redraw()

func panel(rect: Rect2) -> void:
	draw_rect(rect,Color(0.008,0.017,0.022,0.87))

func _draw() -> void:
	visible_strings.clear()
	draw_set_transform(Vector2.ZERO,0,Vector2(size.x/1280.0,size.y/720.0))
	var hints: Dictionary = game.controls()
	var pad: bool = game.controller_active
	if game.state == "settings":
		draw_rect(Rect2(0,0,1280,720),Color(0.006,0.012,0.016,0.98))
		text_at(Vector2(120,92),"CONTROLLER SETUP",42,cyan)
		text_at(Vector2(124,132),"ACTIVE INPUT / XBOX CONTROLLER" if pad else "ACTIVE INPUT / KEYBOARD AND MOUSE",16)
		var connected: bool = game.gamepads.accepts(game.active_pad)
		text_at(Vector2(124,171),game.gamepads.display_name(game.active_pad) if connected else "No supported Xbox gamepad connected",16,Color("879d95"))
		var rows := [
			["LOOK SENSITIVITY","%.1f" % game.look_speed,hints.sensitivity],
			["STICK DEAD ZONE","%d%%" % roundi(game.dead_zone*100),hints.deadzone],
			["AIM ASSIST","ON" if game.aim_assist else "OFF",hints.assist],
			["INVERT VERTICAL","ON" if game.invert_y else "OFF",hints.invert],
			["RUMBLE","ON" if game.rumble else "OFF",hints.rumble]]
		for i in rows.size():
			var y := 217+i*51
			text_at(Vector2(124,y),rows[i][0],21)
			text_at(Vector2(570,y),rows[i][1],23,cyan)
			text_at(Vector2(740,y),rows[i][2],17,Color("9bb4aa"))
		text_at(Vector2(124,495),hints.move,17,cyan)
		text_at(Vector2(124,527),hints.actions,17)
		text_at(Vector2(124,559),hints.extra,15)
		text_at(Vector2(124,588),hints.more,15)
		text_at(Vector2(124,628),hints.back,22,cyan)
		text_at(Vector2(124,662),hints.setup_footer,15,Color("81958d"))
		return
	if game.state == "menu":
		draw_rect(Rect2(0,0,1280,720),Color(0.004,0.011,0.015,0.82))
		for i in 20:
			draw_line(Vector2(800+i*23,0),Vector2(550+i*23,720),Color(0.2,0.6,0.6,0.025),1)
		text_at(Vector2(82,104),"A S T E R   /   N E U R O M E D I C A L",17,cyan)
		text_at(Vector2(76,220),"BLACKWARD",86)
		text_at(Vector2(83,262),"N E U R A L   Q U A R A N T I N E",23,red)
		draw_line(Vector2(84,294),Vector2(730,294),cyan,2)
		text_at(Vector2(84,340),"Ten wards. No rescue. One way out.",26)
		text_at(Vector2(84,382),"Clear the infected. Break quarantine. Beat your time.",18,Color("94a8a0"))
		text_at(Vector2(84,454),hints.begin,25,cyan)
		text_at(Vector2(84,503),hints.move,17)
		text_at(Vector2(84,535),hints.actions,17)
		text_at(Vector2(84,567),hints.extra,15)
		text_at(Vector2(84,598),hints.more,15)
		text_at(Vector2(84,634),hints.setup,18,cyan)
		text_at(Vector2(84,688),"VERSION 0.5.1 / XBOX ACTIVE" if pad else "VERSION 0.5.1 / KEYBOARD AND MOUSE ACTIVE",14,Color("718d83"))
		text_at(Vector2(885,688),"BEST  " + game.format_time(game.best) if game.best > 0 else "NO RECORDED RUN",18,cyan)
		text_at(Vector2(84,710),"Infected models adapted from vinish.dev / CC BY 4.0 / see CREDITS.txt",12,Color("6d8179"))
		return
	for i in 12:
		draw_rect(Rect2(i*7,i*4,1280-i*14,720-i*8),Color(0,0,0,0.01*(12-i)/12.0),false,8)
	panel(Rect2(28,24,390,79))
	draw_rect(Rect2(28,24,3,79),cyan)
	text_at(Vector2(47,51),"ASTER / QUARANTINE RUN",14,cyan)
	text_at(Vector2(47,82),"%02d / 10   %s" % [game.current_ward+1,game.names[game.current_ward]],21)
	panel(Rect2(1030,24,222,79))
	text_at(Vector2(1048,51),"RUN TIME",13,cyan)
	text_at(Vector2(1048,84),game.format_time(game.elapsed),29)
	text_at(Vector2(44,133),"EXIT SEALED / %d HOSTILES" % game.remaining() if game.remaining() > 0 else "QUARANTINE LIFTED / MOVE TO NEXT WARD",15,red if game.remaining() > 0 else cyan)
	if game.remaining() == 0: text_at(Vector2(44,162),game.exit_hint(),17,cyan)
	var center := Vector2(640,360)
	if game.ads_blend < 0.55:
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(center+direction*6,center+direction*11,cyan,1.3)
	if game.hit_confirm > 0:
		for direction in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
			draw_line(center+direction*16,center+direction*22,red,2)
	panel(Rect2(28,550,350,144))
	text_at(Vector2(46,576),"VITALS",13,cyan)
	text_at(Vector2(46,605),"%03d" % ceili(game.health),29,red if game.health < 30 else ink)
	draw_rect(Rect2(46,611,310,7),Color("25373c"))
	draw_rect(Rect2(46,611,310*clampf(game.health/100,0,1),7),red)
	var ability_status := "READY" if game.ability_cd <= 0 else "%.1fs" % game.ability_cd
	text_at(Vector2(46,633),"%s  %s  %s" % [game.ability_names[game.ability_index],hints.ability_use,ability_status],12,cyan)
	draw_rect(Rect2(46,641,310,5),Color("25373c"))
	draw_rect(Rect2(46,641,310*game.ability_charge(),5),cyan)
	var grenade_status := "READY" if game.grenade_cd <= 0 else "%.1fs" % game.grenade_cd
	var grenade_color: Color = [Color("d1ad72"),cyan,red][game.grenade_index]
	text_at(Vector2(46,665),"%s  %s  %s" % [game.grenade_names[game.grenade_index],hints.grenade_use,grenade_status],12,grenade_color)
	draw_rect(Rect2(46,675,310,5),Color("25373c"))
	draw_rect(Rect2(46,675,310*game.grenade_charge(),5),grenade_color)
	panel(Rect2(950,626,302,68))
	text_at(Vector2(968,651),"BREACH-8 SHOTGUN" if game.weapon == 0 else "N-14 RIFLE",14,cyan)
	text_at(Vector2(968,681),"%03d" % game.ammo[game.weapon],29)
	text_at(Vector2(1060,677),hints.switch,13)
	text_at(Vector2(420,653),hints.ability_cycle+" ABILITY / "+hints.grenade_cycle+" GRENADE",13,cyan)
	text_at(Vector2(512,684),hints.crouch+(" STAND" if game.crouched else " CROUCH"),14,Color("81998c"))
	text_at(Vector2(40,529),hints.light+(" ON" if game.lamp.visible else " OFF"),14,cyan if game.lamp.visible else Color("718d83"))
	text_at(Vector2(1110,604),hints.focus,14,Color("81998c"))
	if game.restart_hold > 0:
		text_at(Vector2(490,581),hints.hold_restart,18,red)
		draw_rect(Rect2(490,594,240*game.restart_hold,5),red)
	if game.banner_time > 0:
		var alpha := minf(1,game.banner_time)
		draw_rect(Rect2(340,170,600,66),Color(0.01,0.02,0.03,0.85*alpha))
		text_at(Vector2(365,211),game.banner,22,Color(0.8,0.95,0.95,alpha))
	if game.hurt_flash > 0: draw_rect(Rect2(0,0,1280,720),Color(0.7,0.015,0.01,game.hurt_flash*0.5))
	if game.scare_flash > 0:
		var alpha: float = game.scare_flash
		draw_rect(Rect2(0,0,1280,720),Color(0.6,0.7,0.7,alpha*0.18))
		for i in 18: draw_line(Vector2(0,i*42),Vector2(1280,i*42),Color(0.8,0.2,0.1,alpha*0.1),2)
	if game.state in ["dead","win","pause"]:
		draw_rect(Rect2(0,0,1280,720),Color(0.004,0.012,0.02,0.95))
		var title := "SIGNAL LOST" if game.state == "dead" else ("QUARANTINE BROKEN" if game.state == "win" else "RUN PAUSED")
		text_at(Vector2(190,180),title,48,red if game.state == "dead" else cyan)
		text_at(Vector2(194,229),"TIME %s / INFECTED NEUTRALIZED %d" % [game.format_time(game.elapsed),game.kills],22)
		for i in game.splits.size():
			var col: int = i/5
			var row: int = i%5
			text_at(Vector2(195+col*470,285+row*41),"%02d  %-18s  %s" % [i+1,game.names[i],game.format_time(game.splits[i])],18)
		var restart: String = hints.hold_restart if game.state == "pause" else hints.restart
		if game.restart_hold > 0: restart += "  %d%%" % roundi(game.restart_hold*100)
		text_at(Vector2(194,550),restart,22,cyan)
		text_at(Vector2(194,593),hints.resume if game.state == "pause" else hints.main_menu,18)
		if game.state == "pause": text_at(Vector2(740,593),hints.pause_setup,18,cyan)
		text_at(Vector2(194,650),"BEST COMPLETE RUN  " + game.format_time(game.best) if game.best > 0 else "COMPLETE ALL TEN WARDS TO RECORD A BEST TIME",16,Color("92a7ac"))
