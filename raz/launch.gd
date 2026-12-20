extends Control
const UI = preload("res://ui_theme.gd")
var screen := Control.new()
var address := LineEdit.new()
var note: Label
var gallery := preload("res://raz/portrait.gd").new()

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(screen)
	screen.size = Vector2(1280,720)
	resized.connect(arrange)
	arrange()
	var back := TextureRect.new()
	back.texture = preload("res://raz/night.png")
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.size = Vector2(1536,864)
	back.position = Vector2(-12,-92)
	screen.add_child(back)
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.colors = PackedColorArray([Color("060909fa"),Color("060909e7"),Color("06090900")])
	shade.gradient.offsets = PackedFloat32Array([0,.32,.72])
	var wash := TextureRect.new()
	wash.texture = shade
	wash.size = screen.size
	screen.add_child(wash)
	caption("B L A C K W A R D      /      0 3",72,65,17,UI.TEAL,UI.HUD)
	caption("RAZzle-dazzle",67,90,72,UI.INK,UI.TITLE)
	caption("SOUTH STREET     •     LAST DEPARTURE",73,191,15,UI.AMBER,UI.HUD)
	var line := ColorRect.new()
	line.position = Vector2(74,232)
	line.size = Vector2(350,1)
	line.color = UI.AMBER
	screen.add_child(line)
	for i in 4:
		var btn := Button.new()
		btn.text = ["Enter alone","Host co-op","Join co-op","Bestiary"][i]
		btn.position = Vector2(69,255+i*53)
		btn.size = Vector2(310,46)
		btn.flat = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_override("font",UI.BODY)
		btn.add_theme_font_size_override("font_size",22)
		btn.add_theme_color_override("font_color",UI.INK)
		btn.add_theme_color_override("font_hover_color",UI.AMBER)
		btn.pressed.connect(choose.bind(i))
		screen.add_child(btn)
		if i==0: btn.grab_focus()
	caption("HOST ADDRESS    /    LAN",74,489,14,UI.TEAL,UI.HUD)
	address.position = Vector2(73,517)
	address.size = Vector2(352,42)
	address.text = "127.0.0.1"
	address.placeholder_text = "Host IP"
	address.add_theme_font_override("font",UI.BODY)
	screen.add_child(address)
	note = caption("Enter the host’s LAN IP on both machines.",74,572,14,UI.DIM,UI.BODY)
	caption("Survive six waves. Kill the alpha. Take the gravel road or stay for endless waves.",74,654,17,UI.INK,UI.BODY)
	add_child(gallery)

func arrange():
	screen.scale = Vector2.ONE*minf(size.x/1280.,size.y/720.)
	screen.position = (size-screen.size*screen.scale)*.5

func caption(words:String,x:int,y:int,point:int,tint:Color,font:Font) -> Label:
	var label := Label.new()
	label.text = words
	label.position = Vector2(x,y)
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",point)
	label.add_theme_color_override("font_color",tint)
	screen.add_child(label)
	return label

func choose(mode:int):
	if gallery.visible: return
	if mode==3:
		gallery.open()
		return
	var ip := address.text.strip_edges()
	if mode!=0 and (not ip.is_valid_ip_address() or ":" in ip or ip=="0.0.0.0"):
		note.text = "Use a specific IPv4 address for the host."
		return
	get_tree().set_meta("raz_options",{"mode":mode,"ip":ip})
	get_tree().change_scene_to_file("res://raz/razzle.tscn")
