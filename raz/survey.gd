extends RefCounted
const UI = preload("res://ui_theme.gd")

static func draw(canvas:Control,game:Node3D,rect:Rect2,large:bool) -> void:
	var scale_factor := minf(rect.size.x/245.,rect.size.y/382.)
	var origin := rect.get_center()-Vector2(34,25)*scale_factor
	var point := func(p:Vector3): return origin+Vector2(p.x,p.z)*scale_factor
	canvas.draw_rect(rect,Color("0d1519e8"))
	canvas.draw_rect(Rect2(origin+Vector2(-82,106)*scale_factor,Vector2(232,104)*scale_factor),Color("1d302c"))
	for r in [Rect2(-82,-160,232,20),Rect2(-82,95,232,10),Rect2(64,-140,16,50),Rect2(81,-90,69,180),Rect2(-78,-90,157,180)]:
		canvas.draw_rect(Rect2(origin+r.position*scale_factor,r.size*scale_factor),Color("39403c"))
	for r in [Rect2(-82,-139,145,34),Rect2(82,-90,2,180),Rect2(-82,-90,3,180)]:
		canvas.draw_rect(Rect2(origin+r.position*scale_factor,r.size*scale_factor),Color("796e54"))
	for z in range(106,210):
		var a := Vector2(preload("res://raz/forest.gd").trail_x(z),z)
		var b := Vector2(preload("res://raz/forest.gd").trail_x(z+1),z+1)
		canvas.draw_line(origin+a*scale_factor,origin+b*scale_factor,UI.DIM,maxf(1,4*scale_factor))
	if large:
		for entry in [["PLAZA",-40,-117],["STATION",87,-15],["VACANT LOT",-35,-32],["SOUTH STREET",-15,105],["THE WOODS",-10,160],["GRAVEL ROAD",-52,194]]:
			canvas.draw_string(UI.HUD,origin+Vector2(entry[1],entry[2])*scale_factor,entry[0],0,-1,13,UI.INK)
		canvas.draw_string(UI.HUD,rect.position+Vector2(22,38),"N ↑",0,-1,18,UI.AMBER)
	if game.stage=="fight" and game.pending.is_empty() and game.actors.size()<=4:
		for unit in game.actors:
			if unit.kind!="ghost": canvas.draw_circle(point.call(unit.position),2.5,Color("de7557"))
	for body in game.avatars.values(): canvas.draw_circle(point.call(body.position),2.5,UI.TEAL)
	if game.stage=="extract": canvas.draw_circle(point.call(game.EXIT),5,UI.AMBER)
	var spot:Vector2 = point.call(game.player.position)
	canvas.draw_circle(spot,3,UI.INK)
	canvas.draw_line(spot,spot+Vector2.UP.rotated(-game.player.rotation.y)*9,UI.INK,1.5)
	canvas.draw_rect(rect,Color("837458"),false,1)
