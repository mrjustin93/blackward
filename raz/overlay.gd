extends "res://hud.gd"

func draw_objective() -> void:
	var s:Dictionary = game.stats(game.player)
	tracked(Vector2(38,37),"RAZzle-dazzle    /    %02d    /    %d CR    /    %d ARM" % [game.wave,game.credits,s.armor],14,INK,1.7)
	text_at(Vector2(38,64),game.wave_objective(),18,AMBER)
	text_at(Vector2(38,87),game.bottles.status(game.player)+"      B  BESTIARY",14,MUTED)
	if s.time>0: centered(Vector2(canvas_size.x*.5,205),"SHOCK" if s.shock else "DREAD",21,RED)
	if not game.joined: centered(Vector2(canvas_size.x*.5,136),game.network_label.text,20,RED)
	elif not game.hosting and game.host_phase=="pause": centered(Vector2(canvas_size.x*.5,136),"HOST PAUSED",18,INK)

func draw_map(rect:Rect2,_field:bool,_preview:bool) -> void:
	preload("res://raz/survey.gd").draw(self,game,rect,false)
