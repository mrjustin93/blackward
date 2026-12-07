shader_type spatial;
render_mode cull_disabled;
varying float stem_height;
varying float seed;
varying float tint;
uniform vec3 deep : source_color = vec3(0.18,0.225,0.145);
uniform vec3 pale : source_color = vec3(0.53,0.52,0.33);
uniform vec3 husk : source_color = vec3(0.64,0.56,0.38);
uniform vec2 mobile_fade_range = vec2(0.0);
#include "res://assets/night_field/meadow_wind.gdshaderinc"
void vertex(){
	vec3 centre = MODEL_MATRIX[3].xyz;
	stem_height = UV.y;
	seed = COLOR.r;
	tint = fract(sin(dot(floor(centre.xz*1.2),vec2(31.31,15.17)))*4142.14);
	VERTEX += grass_wind(MODEL_MATRIX,UV.y,UV.x,TIME);
	if (mobile_fade_range.y > mobile_fade_range.x) {
		float fade = 1.0-smoothstep(mobile_fade_range.x,mobile_fade_range.y,distance(centre,INV_VIEW_MATRIX[3].xyz));
		VERTEX *= fade;
	}
	// Thin upward-facing leaves share skylight across both faces.
	NORMAL = normalize(mix(NORMAL,vec3(0.0,1.0,0.0),0.66));
}
void fragment(){
	vec3 straw = mix(deep,pale,clamp(0.1+stem_height*0.76+tint*0.18,0.0,1.0));
	ALBEDO = mix(straw,husk*(0.82+0.25*tint),seed);
	ROUGHNESS = 0.88;
	BACKLIGHT = ALBEDO*0.28;
}
