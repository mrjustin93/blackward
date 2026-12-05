extends RefCounted

const FILE := "user://display-audio.cfg"
const FPS_LIMITS := [0,30,60,90,120,144,165,240]
const RESOLUTIONS := [Vector2i.ZERO,Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3440,1440),Vector2i(3840,2160)]
var resolution := 0
const BUSES := ["Master","Music","Effects"]
var brightness := 100
var field_daylight := false
var volumes := [100,100,100]
var fullscreen := false
var vsync := true
var cap := 0

func load_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	field_daylight = cfg.get_value("video","field_daylight",false)
	brightness = clampi(int(cfg.get_value("video","brightness",100)),50,180)
	resolution = clampi(int(cfg.get_value("video","resolution",0)),0,RESOLUTIONS.size()-1)
	fullscreen = cfg.get_value("video","fullscreen",DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN)
	vsync = cfg.get_value("video","vsync",DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED)
	cap = int(cfg.get_value("video","fps",Engine.max_fps))
	if not cap in FPS_LIMITS: cap = 0
	for i in BUSES.size():
		volumes[i] = clampi(int(cfg.get_value("audio",BUSES[i],100)),0,100)
		apply_volume(i)
	apply_display()

func apply_display() -> void:
	Engine.max_fps = cap
	if DisplayServer.get_name()=="headless": return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if fullscreen != (DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]):
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if not fullscreen and not OS.has_feature("web") and resolution==0:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	elif not fullscreen and not OS.has_feature("web"):
		if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_MAXIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var available := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var target: Vector2i = RESOLUTIONS[resolution]
		var scale_factor := minf(1.,minf(float(available.size.x)/target.x,float(available.size.y)/target.y))
		DisplayServer.window_set_size(Vector2i(Vector2(target)*scale_factor))
		DisplayServer.window_set_position(available.position+(available.size-DisplayServer.window_get_size())/2)

func apply_volume(i: int) -> void:
	var bus := AudioServer.get_bus_index(BUSES[i])
	if bus<0: return
	AudioServer.set_bus_mute(bus,volumes[i]==0)
	AudioServer.set_bus_volume_db(bus,linear_to_db(maxf(.001,volumes[i]/100.0)))

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video","brightness",brightness)
	cfg.set_value("video","field_daylight",field_daylight)
	cfg.set_value("video","resolution",resolution)
	cfg.set_value("video","fullscreen",fullscreen)
	cfg.set_value("video","vsync",vsync)
	cfg.set_value("video","fps",cap)
	for i in BUSES.size(): cfg.set_value("audio",BUSES[i],volumes[i])
	cfg.save(FILE)
