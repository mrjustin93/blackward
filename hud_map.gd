extends RefCounted
## Actual level geography. Terrain tint never affects navigation markers.
const UI = preload("res://ui_theme.gd")
const Field = preload("res://night_field.gd")
const CELL: float = preload("res://level.gd").CELL
const FIELD_PLAN: Texture2D = preload("res://assets/night_field/field-survey.png")
const FIELD_ORIGIN := Vector2(-42,-42)
const INK := Color("d8d7c8")
const TEAL := Color("9fb8aa")
const AMBER := Color("d5b35e")

static func xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func field_texture(game: Node3D) -> Texture2D:
	if game.preferences.field_daylight: return FIELD_PLAN
	if game.has_meta("hud_field_plan"): return game.get_meta("hud_field_plan")
	var image := FIELD_PLAN.get_image()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	# One-time cached slate conversion; never modify the source survey asset.
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x,y)
			var luminance := pixel.r*.2126+pixel.g*.7152+pixel.b*.0722
			var value := .018+luminance*.105
			image.set_pixel(x,y,Color(value*.80,value*.94,value,pixel.a))
	var texture := ImageTexture.create_from_image(image)
	game.set_meta("hud_field_plan",texture)
	return texture

static func ward_texture(game: Node3D) -> Dictionary:
	var level: Node3D = game.level
	if not is_instance_valid(level): return {}
	var cache: Dictionary = game.get_meta("hud_ward_plan",{})
	if cache.get("level_id",0)==level.get_instance_id(): return cache
	if game.field_mode: return cache
	var bounds := Rect2i(Vector2i.ZERO,Vector2i.ONE)
	for cell: Vector2i in level.cells: bounds = bounds.expand(cell)
	var origin := bounds.position-Vector2i.ONE
	var image := Image.create_empty((bounds.size.x+3)*4,(bounds.size.y+3)*4,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for cell: Vector2i in level.cells:
		var tile := (cell-origin)*4
		image.fill_rect(Rect2i(tile,Vector2i(4,4)),Color("152023") if level.blocked.has(cell) else Color("253135"))
		for dir: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			if level.cells.has(cell+dir): continue
			var edge := tile+Vector2i(maxi(dir.x,0),maxi(dir.y,0))*3
			image.fill_rect(Rect2i(edge,Vector2i(4,1) if dir.x==0 else Vector2i(1,4)),Color("556267"))
	cache = {"texture":ImageTexture.create_from_image(image),"origin":(Vector2(origin)-Vector2.ONE*.5)*CELL,"level_id":level.get_instance_id()}
	game.set_meta("hud_ward_plan",cache)
	return cache

static func text(canvas: Control,p: Vector2,caption: String,point_size: int=12,color: Color=INK) -> void:
	canvas.draw_string_outline(UI.BODY,p,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,2,Color("080e10d9"))
	canvas.draw_string(UI.BODY,p,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)
	if canvas.get("visible_strings") is Array: canvas.visible_strings.append(caption)

static func label(canvas: Control,p: Vector2,caption: String) -> void:
	var width: float = UI.BODY.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+10
	canvas.draw_rect(Rect2(p+Vector2(-4,-13),Vector2(width,17)),Color("0c1319d9"))
	text(canvas,p,caption,12)

static func diamond(canvas: Control,p: Vector2,scale_value: float=1.0) -> void:
	var radius := 5.*scale_value
	var points := PackedVector2Array([p+Vector2(0,-radius),p+Vector2(radius,0),p+Vector2(0,radius),p+Vector2(-radius,0),p+Vector2(0,-radius)])
	canvas.draw_polyline(points,Color("0b1115"),4,true)
	canvas.draw_polyline(points,AMBER,1.5,true)

static func player_marker(canvas: Control,p: Vector2,yaw: float,scale_value: float=1.0) -> void:
	var ahead := Vector2.UP.rotated(-yaw)*scale_value
	var side := ahead.orthogonal()
	var points := PackedVector2Array([p+ahead*7,p-ahead*5+side*4,p-ahead*2,p-ahead*5-side*4])
	canvas.draw_colored_polygon(points,TEAL)
	points.append(points[0])
	canvas.draw_polyline(points,Color("092019"),1,true)

static func draw_to(canvas: Control,game: Node3D,rect: Rect2,field: bool,preview: bool) -> void:
	if game==null or rect.size.x<20 or rect.size.y<20: return
	canvas.draw_rect(rect,Color("080e12e8"))
	canvas.draw_rect(rect,Color("b4ae9a99"),false,1)
	var plan: Texture2D
	var origin := FIELD_ORIGIN
	var unit := 84./FIELD_PLAN.get_width()
	if field: plan = field_texture(game)
	else:
		var cache := ward_texture(game)
		if cache.is_empty(): return
		plan = cache.texture
		origin = cache.origin
		unit = CELL/4.
	var extent := plan.get_size()*unit
	var player_position := xz(game.player.position) if is_instance_valid(game.player) else origin+extent*.5
	var show_navigation: bool = field==game.field_mode and is_instance_valid(game.player)
	var goal := Vector2.ZERO
	if show_navigation:
		goal = xz(game.level.relay.anchor if game.level.powered else Field.BREAKER) if field else xz(game.level.rooms[game.current_ward].trigger)
	var center := origin+extent*.5 if preview else player_position
	var area := rect.grow(-24 if preview else -7)
	var span := extent if preview else Vector2.ONE*(48 if field else 28)
	var overview := Rect2()
	if preview and field:
		overview = Rect2(area.position,Vector2(area.size.y*extent.x/extent.y,area.size.y))
		var gutter := overview.size.x+14
		area.position.x += gutter
		area.size.x -= gutter
		center = Vector2(0,clampf(player_position.y,0,160)) if game.field_mode else Vector2(0,160)
		span = Vector2(84,84)
	if area.size.x<=0 or area.size.y<=0: return
	var zoom := minf(area.size.x/span.x,area.size.y/span.y)
	var project := func(p: Vector2) -> Vector2: return area.get_center()+(p-center)*zoom
	if overview.has_area():
		canvas.draw_texture_rect(plan,overview,false)
		var loc_y := overview.position.y+(center.y-origin.y)/extent.y*overview.size.y
		var local_height := area.size.y/zoom/extent.y*overview.size.y
		var frame := Rect2(overview.position.x,loc_y-local_height*.5,overview.size.x,local_height)
		canvas.draw_rect(frame.intersection(overview),Color(TEAL,.65),false,1)
		if show_navigation:
			var objective_dot := overview.position+(goal-origin)/extent*overview.size
			objective_dot = objective_dot.clamp(overview.position+Vector2.ONE*6,overview.end-Vector2.ONE*6)
			diamond(canvas,objective_dot)
			var player_dot := overview.position+(player_position-origin)/extent*overview.size
			if overview.has_point(player_dot): canvas.draw_circle(player_dot,2.5,TEAL)
	var dest := Rect2(project.call(origin),extent*zoom)
	var clipped := area.intersection(dest)
	if clipped.has_area():
		canvas.draw_texture_rect_region(plan,clipped,Rect2((clipped.position-dest.position)/(unit*zoom),clipped.size/(unit*zoom)))
	if preview:
		text(canvas,rect.position+Vector2(13,17),"THE FIELD / SURVEY" if field else "THE WARDS / FLOOR PLAN",11,INK)
		if field:
			for landmark in [[xz(Field.CHAPEL_ORIGIN),"Japanese Church"],[Vector2(3,0),"Woods"],[xz(Field.START),"Field relay"],[xz(Field.PLAYER_START),"Start"]]:
				var marker: Vector2 = project.call(landmark[0])
				if area.grow(-30).has_point(marker): label(canvas,marker+Vector2(8,0),landmark[1])
			var ruler := area.position+Vector2(8,area.size.y-9)
			canvas.draw_line(ruler,ruler+Vector2(zoom*10,0),INK,1.5,true)
			label(canvas,ruler-Vector2(0,5),"10 m")
		elif not game.field_mode:
			for i in [0,9]:
				var room: Vector3 = game.level.cell_to_world(game.level.rooms[i].center)
				var point: Vector2 = project.call(xz(room))
				if area.grow(-20).has_point(point): label(canvas,point+Vector2(9,0),"Entry" if i==0 else "Evac")
		var legend := "TEAL / YOU    AMBER / OBJECTIVE"
		if show_navigation and field:
			var delta := goal-player_position
			var compass: String = ["N","NE","E","SE","S","SW","W","NW"][posmod(roundi(rad_to_deg(atan2(delta.x,-delta.y))/45.),8)]
			legend += "    |    OBJECTIVE %s / %d m" % [compass,roundi(delta.length())]
		text(canvas,rect.position+Vector2(13,rect.size.y-7),legend,10,Color("a4aaa3"))
	if show_navigation:
		var target: Vector2 = project.call(goal)
		# Keep the true map coordinates while pointing toward offscreen objectives.
		var offset: Vector2 = target-area.get_center()
		var half := area.size*.5-Vector2.ONE*6
		var limit := maxf(1,maxf(absf(offset.x)/half.x,absf(offset.y)/half.y))
		diamond(canvas,area.get_center()+offset/limit,1. if preview else .8)
		var player_at: Vector2 = project.call(player_position)
		if area.grow(-7).has_point(player_at): player_marker(canvas,player_at,game.player.rotation.y,1. if preview else .8)
	text(canvas,area.position+Vector2(3,13 if preview else 9),"N",12 if preview else 9,INK)
