extends Control

var game: Node3D
var open_button := Button.new()
var dialog := AcceptDialog.new()
var url := LineEdit.new()
var code := LineEdit.new()
var message := Label.new()

func setup(owner_game: Node3D) -> void:
	game = owner_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(open_button)
	open_button.text = "Play with friends   [Y]"
	open_button.set_anchor_and_offset(SIDE_LEFT,.64,0)
	open_button.set_anchor_and_offset(SIDE_TOP,.76,0)
	open_button.pressed.connect(open_menu)
	add_child(dialog)
	dialog.title = "Night Field co-op"
	dialog.ok_button_text = "Join team"
	dialog.dialog_hide_on_ok = false
	dialog.add_button("Host on this PC",false,"host")
	dialog.add_cancel_button("Back")
	var form := VBoxContainer.new()
	dialog.add_child(form)
	var address_label := Label.new()
	address_label.text = "Host address"
	form.add_child(address_label)
	url.text = "wss://blackward.saganweb.com/team"
	url.custom_minimum_size.x = 365
	form.add_child(url)
	var code_label := Label.new()
	code_label.text = "Team invite code"
	form.add_child(code_label)
	code.secret = true
	form.add_child(code)
	form.add_child(message)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.confirmed.connect(join_team)
	dialog.custom_action.connect(func(action): if action=="host": launch(true))
	dialog.canceled.connect(close_menu)

func _process(_dt: float) -> void:
	if game!=null: open_button.visible = game.state=="menu"

func _input(event: InputEvent) -> void:
	if game==null or game.state!="menu": return
	var shortcut: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_Y
	if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_Y:
		shortcut = game.gamepads.accepts(event.device)
	if shortcut:
		open_menu()
		get_viewport().set_input_as_handled()

func open_menu() -> void:
	if game.state!="menu": return
	game.state = "friends"
	message.text = "Host a team for up to three players, or enter your host’s address and invite code."
	dialog.popup_centered(Vector2i(420,230))
	url.grab_focus()

func close_menu() -> void:
	game.state = "menu"
	game.sync_cursor()

func join_team() -> void:
	var address := url.text.strip_edges()
	if not (address.begins_with("wss://") or address.begins_with("ws://127.0.0.1:") or address.begins_with("ws://localhost:")):
		message.text = "Enter the secure WebSocket address from your host."
		return
	if code.text.strip_edges().is_empty():
		message.text = "Enter the invite code shown in the host’s game."
		return
	launch(false)

func launch(host: bool) -> void:
	get_tree().set_meta("friends_options",{"host":host,"url":url.text.strip_edges(),"code":"" if host else code.text.strip_edges()})
	if game.controller_active: get_tree().set_meta("field_pad",game.active_pad)
	get_tree().change_scene_to_file("res://friends_field.tscn")
