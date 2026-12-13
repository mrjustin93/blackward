extends RefCounted

const SHELL := Color("#243234")
const EDGE := Color("#83938c")
const INSET := Color("#101a1d")
const LINE := Color("#86b4a8")

static func body_shape() -> PackedVector2Array:
	var curve := Curve2D.new()
	curve.add_point(Vector2(502,266),Vector2(-26,9),Vector2(24,-12))
	curve.add_point(Vector2(640,264),Vector2(-62,0),Vector2(62,0))
	curve.add_point(Vector2(778,266),Vector2(-24,-12),Vector2(31,12))
	curve.add_point(Vector2(836,426),Vector2(-10,-61),Vector2(9,52))
	curve.add_point(Vector2(800,468),Vector2(22,16),Vector2(-23,-14))
	curve.add_point(Vector2(729,409),Vector2(23,22),Vector2(-16,-12))
	curve.add_point(Vector2(551,409),Vector2(18,-12),Vector2(-23,22))
	curve.add_point(Vector2(480,468),Vector2(23,-14),Vector2(-22,16))
	curve.add_point(Vector2(444,426),Vector2(-9,52),Vector2(10,-61))
	curve.add_point(Vector2(502,266),Vector2(-31,12),Vector2.ZERO)
	return curve.tessellate(5,3)

static func stick(ui: Control, at: Vector2) -> void:
	ui.draw_circle(at,25,INSET,true,-1,true)
	ui.draw_circle(at,18,Color("#465756"),true,-1,true)
	ui.draw_arc(at,18,0,TAU,30,EDGE,1.5,true)

static func callout(ui, start: Vector2, finish: Vector2, title: String, right := false) -> void:
	var normal := -1 if right else 1
	var elbow := Vector2(start.x+normal*24,start.y)
	var direction := (finish-elbow).normalized()
	var tip := finish-direction*5
	ui.draw_polyline(PackedVector2Array([start,elbow,tip]),LINE,1.5,true)
	ui.draw_colored_polygon(PackedVector2Array([finish,tip-direction*3+direction.orthogonal()*3,tip-direction*3-direction.orthogonal()*3]),LINE)
	ui.text_at(Vector2(start.x+12 if right else 99,start.y+6),title,17,ui.INK)

static func draw(ui) -> void:
	for x in [520,760]:
		ui.draw_rect(Rect2(x-19,228,38,31),INSET)
		ui.draw_rect(Rect2(x-19,228,38,31),EDGE,false,1.5)
		ui.draw_rect(Rect2(x-35,250,70,18),SHELL)
		ui.draw_rect(Rect2(x-35,250,70,18),EDGE,false,1.5)
	var shape := body_shape()
	ui.draw_colored_polygon(shape,SHELL)
	ui.draw_polyline(shape,EDGE,2,true)
	stick(ui,Vector2(527,320))
	stick(ui,Vector2(687,382))
	var dpad := Vector2(579,382)
	ui.draw_circle(dpad,25,INSET,true,-1,true)
	ui.draw_rect(Rect2(dpad-Vector2(7,20),Vector2(14,40)),EDGE)
	ui.draw_rect(Rect2(dpad-Vector2(20,7),Vector2(40,14)),EDGE)
	for data in [[Vector2(748,298),"Y","efca72"],[Vector2(771,321),"B","ec978a"],[Vector2(725,321),"X","8cb6db"],[Vector2(748,344),"A","a4c998"]]:
		ui.draw_circle(data[0],12,INSET,true,-1,true)
		ui.text_at(data[0]+Vector2(-5,5),data[1],15,Color(data[2]))
	for x in [614,665]:
		ui.draw_circle(Vector2(x,326),9,INSET,true,-1,true)
	ui.draw_rect(Rect2(610,323,6,4),EDGE,false,1)
	ui.draw_rect(Rect2(613,325,6,4),EDGE,false,1)
	for y in [323,326,329]: ui.draw_line(Vector2(661,y),Vector2(669,y),EDGE,1)
	callout(ui,Vector2(337,217),Vector2(513,231),"LT    Aim down sights")
	callout(ui,Vector2(337,258),Vector2(492,256),"LB    Use ability")
	callout(ui,Vector2(337,310),Vector2(504,318),"Left stick    Move")
	callout(ui,Vector2(337,365),Vector2(555,379),"D-pad    Select equipment")
	ui.text_at(Vector2(99,397),"Left / right    Ability / grenade",15,ui.MUTED)
	ui.text_at(Vector2(99,423),"Up / down    Shotgun / rifle or flamer",15,ui.MUTED)
	callout(ui,Vector2(929,217),Vector2(767,231),"RT    Fire",true)
	callout(ui,Vector2(929,256),Vector2(788,255),"RB    Throw grenade",true)
	callout(ui,Vector2(929,294),Vector2(760,296),"Y    Hold to restart",true)
	callout(ui,Vector2(929,326),Vector2(785,321),"B    Crouch",true)
	callout(ui,Vector2(929,360),Vector2(759,349),"A    Jump / interact" if ui.game.field_mode or ui.game.selected_level==1 else "A    Jump",true)
	callout(ui,Vector2(929,406),Vector2(709,385),"Right stick    Look",true)
	ui.text_at(Vector2(941,434),"Click    Quick turn",15,ui.MUTED)
	caption(ui,Vector2(506,503),Vector2(614,338),"View   Fullscreen")
	caption(ui,Vector2(651,503),Vector2(665,338),"Menu   Pause")
	caption(ui,Vector2(708,202),Vector2(722,306),"X   Flashlight")

static func caption(ui, at: Vector2, pin: Vector2, title: String) -> void:
	var up := at.y>pin.y
	var stem := Vector2(pin.x,at.y-20 if up else at.y+6)
	var tip := pin+Vector2.DOWN*(7 if up else -7)
	ui.draw_line(stem,tip,LINE,1.5,true)
	ui.draw_colored_polygon(PackedVector2Array([pin,tip+Vector2.LEFT*3,tip+Vector2.RIGHT*3]),LINE)
	ui.text_at(at,title,17,ui.INK)
