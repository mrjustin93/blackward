shader_type spatial;

uniform sampler2D loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D duff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D duff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D trail_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D duff_roughness : filter_linear_mipmap, repeat_enable;
varying vec3 ground_pos;

void vertex() {
	ground_pos = VERTEX;
}

void fragment() {
	vec2 uv = ground_pos.xz;
	vec3 gravel = texture(loam,uv*0.62).rgb;
	vec3 litter = texture(duff,uv*0.78).rgb;
	float worn = COLOR.r;
	float variation = 0.78 + COLOR.g*0.36;
	vec3 meadow = mix(litter*vec3(0.63,0.91,0.61),gravel,0.12);
	vec3 woods = litter*vec3(0.91,0.8,0.69);
	ALBEDO = mix(mix(meadow,woods,COLOR.b),gravel*vec3(1.04,1.0,0.91),worn)*variation;
	NORMAL_MAP = mix(texture(duff_normal,uv*0.78).rgb,texture(loam_normal,uv*0.62).rgb,worn);
	NORMAL_MAP_DEPTH = 0.65;
	ROUGHNESS = mix(texture(duff_roughness,uv*0.78).r,texture(trail_roughness,uv*0.62).r,worn);
}
