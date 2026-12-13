shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never;

global uniform vec4 rifle_window_p1;
global uniform vec4 rifle_window_p2;
global uniform bool rifle_passive_p1;
global uniform bool rifle_passive_p2;
uniform sampler2D coverage : hint_default_white;
uniform float cutoff = 0.0;
uniform float fade_end;
varying flat vec4 window_uv;
varying float edge_strength;

void vertex() {
	// Only the first player's camera sees the first-person gun on layer 2.
	bool first_player = (CAMERA_VISIBLE_LAYERS & 2u) != 0u;
	window_uv = first_player ? rifle_window_p1 : rifle_window_p2;
	bool passive_night_vision = first_player ? rifle_passive_p1 : rifle_passive_p2;
	float distance_to_eye = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	if (passive_night_vision) {
		// The unlit lens picks up nearby edges, then loses them in the field.
		edge_strength = .132 * (1.0 - smoothstep(5.0, 12.0, distance_to_eye));
	} else {
		edge_strength = 1.0 - smoothstep(3.0, fade_end, distance_to_eye);
	}
}

void fragment() {
	if (any(lessThanEqual(SCREEN_UV, window_uv.xy)) || any(greaterThanEqual(SCREEN_UV, window_uv.zw))) {
		discard;
	}
	if (cutoff > 0.0 && texture(coverage, UV).a < cutoff) {
		discard;
	}
	float rim = smoothstep(.50, .94, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALBEDO = vec3(.21, .32, .31);
	ALPHA = .14 * rim * edge_strength;
}
