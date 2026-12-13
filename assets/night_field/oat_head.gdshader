shader_type spatial;
render_mode cull_disabled;
#include "res://assets/night_field/meadow_wind.gdshaderinc"
uniform sampler2D panicle : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 mobile_fade_range = vec2(0.0);

void vertex(){
	VERTEX += grass_wind(MODEL_MATRIX,.90+.1*(1.0-UV.y),UV.x,TIME);
	if (mobile_fade_range.y > mobile_fade_range.x) {
		float fade = 1.0-smoothstep(mobile_fade_range.x,mobile_fade_range.y,distance(MODEL_MATRIX[3].xyz,INV_VIEW_MATRIX[3].xyz));
		VERTEX *= fade;
	}
	NORMAL = normalize(mix(NORMAL,vec3(0.0,1.0,0.0),.55));
}
void fragment(){
	vec4 hull = texture(panicle,UV);
	ALBEDO = hull.rgb*vec3(.78,.77,.68);
	ROUGHNESS = .89;
	BACKLIGHT = hull.rgb*.18;
	ALPHA = hull.a;
	ALPHA_SCISSOR_THRESHOLD = .28;
}
