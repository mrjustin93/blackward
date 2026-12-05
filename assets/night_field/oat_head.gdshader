shader_type spatial;
render_mode cull_disabled;
#include "res://assets/night_field/meadow_wind.gdshaderinc"
uniform sampler2D panicle : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex(){
	VERTEX += grass_wind(MODEL_MATRIX,.90+.1*(1.0-UV.y),UV.x,TIME);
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
