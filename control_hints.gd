extends RefCounted

# Every on-screen binding comes from the currently active device family.
static func for_device(controller: bool) -> Dictionary:
	if controller:
		return {
			"begin":"[ A ]   BEGIN RUN",
			"move":"LS move / RS aim / RT fire / LT aim down sights",
			"actions":"A jump / B crouch / LB ability / RB grenade",
			"extra":"D-pad left ability / right grenade / up shotgun / down rifle",
			"more":"X flashlight / RS click quick turn / Start pause / Hold Y restart",
			"setup":"[ X ] CONTROLLER SETUP / [ VIEW ] FULLSCREEN",
			"sensitivity":"D-PAD LEFT / RIGHT",
			"deadzone":"D-PAD UP / DOWN",
			"assist":"X", "invert":"Y", "rumble":"LB",
			"back":"[ A / B / START ]  SAVE AND BACK",
			"setup_footer":"Changes apply immediately and are saved when you return.",
			"switch":"[ D-UP / DOWN ]", "dash":"[ LB ] ",
			"ability_use":"[ LB ]", "grenade_use":"[ RB ]", "ability_cycle":"[ D-LEFT ]", "grenade_cycle":"[ D-RIGHT ]", "crouch":"[ B ]",
			"light":"[ X ] LIGHT", "focus":"[ LT ] ADS",
			"restart":"[ Y ] RESTART RUN", "hold_restart":"[ HOLD Y ] RESTART RUN",
			"resume":"[ START / B ] RESUME", "main_menu":"[ A ] MAIN MENU",
			"pause_setup":"[ X ] CONTROLLER SETUP"
		}
	return {
		"begin":"[ ENTER / CLICK ]   BEGIN RUN",
		"move":"WASD move / MOUSE aim / LMB fire / RMB aim down sights",
		"actions":"SPACE jump / CTRL crouch / SHIFT ability / G grenade",
		"extra":"Q ability type / E grenade type / 1 shotgun / 2 rifle",
		"more":"F flashlight / ESC pause / R restart / F11 fullscreen",
		"setup":"[ C ] CONTROLLER SETUP",
		"sensitivity":"LEFT / RIGHT ARROW",
		"deadzone":"UP / DOWN ARROW",
		"assist":"X", "invert":"Y", "rumble":"V",
		"back":"[ ENTER / ESC ]  SAVE AND BACK",
		"setup_footer":"Changes apply immediately and are saved when you return.",
		"switch":"[ 1 / 2 ] SWITCH", "dash":"[ SHIFT ] ",
		"ability_use":"[ SHIFT ]", "grenade_use":"[ G ]", "ability_cycle":"[ Q ]", "grenade_cycle":"[ E ]", "crouch":"[ CTRL ]",
		"light":"[ F ] LIGHT", "focus":"[ RMB ] ADS",
		"restart":"[ R ] RESTART RUN", "hold_restart":"[ R ] RESTART RUN",
		"resume":"[ ESC ] RESUME", "main_menu":"[ ENTER ] MAIN MENU",
		"pause_setup":"[ C ] CONTROLLER SETUP"
	}
