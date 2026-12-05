extends Control
## Draw with the same panel, type and phosphor colours as Blackward's ward HUD.
const INK := Color("d4e9e7")
const TEAL := Color("65c9bc")
const MUTED := Color("9bb4aa")
const PANEL := Color(0.008,0.017,0.022,0.85)
var field: Node3D
var font: Font = ThemeDB.fallback_font
var state: Array = []

func sync() -> void:
	var snapshot := [field.powered,field.finished,field.paused,field.using_pad,
		field.can_use_breaker(),field.tutorial_time>0.0]
	if snapshot!=state:
		state = snapshot
		queue_redraw()

func line(p: Vector2, caption: String, point_size: int, color: Color, centered := false) -> void:
	if centered: p.x -= font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size).x*.5
	draw_string(font,p,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)

func _draw() -> void:
	if state.is_empty(): return
	var factor := minf(size.x/1280.0,size.y/720.0)
	if factor<=0: return
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	var canvas := size/factor
	var mid := canvas*.5
	var powered: bool = state[0]
	var finished: bool = state[1]
	var paused: bool = state[2]
	var pad: bool = state[3]
	var near_switch: bool = state[4]
	if paused or finished:
		draw_rect(Rect2(Vector2.ZERO,canvas),Color(.008,.016,.02,.74))
		var left := mid-Vector2(224,86)
		draw_rect(Rect2(left,Vector2(448,171)),PANEL)
		draw_rect(Rect2(left,Vector2(3,171)),TEAL)
		line(left+Vector2(25,34),"ASTER  /  NIGHT FIELD",15,TEAL)
		line(left+Vector2(24,81),"Signal received" if finished else "Paused",36,INK)
		var resume := "[ Start ]  Resume" if pad else "[ Esc ]  Resume"
		var leave := "[ A ]  Main menu" if pad else "[ Enter ]  Main menu"
		line(left+Vector2(25,122),leave if finished else resume,17,INK)
		if paused: line(left+Vector2(25,149),leave,15,MUTED)
		return
	var objective := "Return to the field relay" if powered else "Restore power inside the Japanese Church"
	var plate := Vector2(font.get_string_size(objective,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+36,66)
	draw_rect(Rect2(Vector2(24,22),plate),PANEL)
	draw_rect(Rect2(Vector2(24,22),Vector2(3,66)),TEAL)
	line(Vector2(41,47),"ASTER  /  NIGHT FIELD",14,TEAL)
	line(Vector2(41,73),objective,19,INK)
	if near_switch and not powered:
		var use := "[ A ]  Throw breaker" if pad else "[ E ]  Throw breaker"
		var tag := font.get_string_size(use,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+30
		draw_rect(Rect2(mid+Vector2(-tag*.5,22),Vector2(tag,34)),PANEL)
		line(mid+Vector2(0,45),use,18,INK,true)
		draw_arc(mid,4.5,0,TAU,14,TEAL,1.4,true)
	elif state[5]:
		var caption := "[ X ]  Flashlight       [ Start ]  Pause" if pad else "[ F ]  Flashlight       [ Esc ]  Pause"
		var extent := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		draw_rect(Rect2(24,canvas.y-51,extent+28,30),PANEL)
		line(Vector2(38,canvas.y-30),caption,15,MUTED)
