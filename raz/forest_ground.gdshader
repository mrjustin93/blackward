// SPDX-License-Identifier: CC0-1.0
shader_type spatial;
uniform sampler2D loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D duff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D duff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D loam_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D duff_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D contact : filter_linear, repeat_disable;
varying vec2 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float grain(vec2 p) {
	vec3 q = fract(p.xyx*vec3(.1431,.1381,.1277));
	q += dot(q, q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}

float noise2(vec2 p) {
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	vec2 q = floor(p);
	return mix(mix(grain(q),grain(q+vec2(1.,0.)),f.x),
		mix(grain(q+vec2(0.,1.)),grain(q+vec2(1.)),f.x),f.y);
}

void fragment() {
	float cloud = noise2(pos*.145);
	float grit = noise2(pos*3.);
	float ramp = pos.y-105.;
	float road = abs(pos.x+68.-ramp*.27-5.5*sin(ramp*.083));
	float track = (1.-smoothstep(.08,.43,abs(road-.88+(cloud-.5)*.4)+(grit-.5)*.15))*smoothstep(0.,5.,ramp);
	float trail = 1.-smoothstep(2.05,3.25,road+(cloud-.5)*1.2+(grit-.5)*.72);
	float street = 1.-smoothstep(4.83,5.08,abs(pos.y-100.)+.2*(grit-.5));
	float verge = 1.-smoothstep(91.4,95.2,pos.y+grit*.3);
	float gravel = max(max(street,verge),trail);
	vec2 a = pos*.51 + .115*cloud;
	vec2 b = vec2(pos.y,-pos.x)*.319 - .22*cloud;
	vec3 pavement = mix(texture(loam,a).rgb,texture(loam,b).rgb,cloud);
	vec3 organic = mix(texture(duff,a).rgb,texture(duff,b).rgb,cloud);
	organic *= mix(vec3(.54,.58,.37),vec3(.84,.71,.6),noise2(pos*.37));
	vec3 gravel_color = pavement*vec3(1.18,1.23,1.21)*(1.-track*.37);
	vec3 asphalt = vec3(dot(pavement,vec3(.26,.4,.34)))*vec3(.31,.36,.41);
	float line = 1.-smoothstep(.047,.069,abs(abs(pos.y-100.)-.119));
	float paint = line*smoothstep(.18,.55,grit)*smoothstep(.02,.32,cloud);
	asphalt = mix(asphalt,vec3(.52,.35,.08),paint);
	float occlusion = texture(contact,(pos-vec2(-102.,90.))/vec2(272.,140.)).r;
	ALBEDO = mix(organic,mix(gravel_color,asphalt,street),gravel)*(.65+.57*cloud)*occlusion;
	// Sky bounce keeps the dark road and path legible beneath the canopies.
	EMISSION = ALBEDO * vec3(.035,.05,.068) * (.24+.76*gravel);
	NORMAL_MAP = mix(texture(duff_normal,a).rgb,texture(loam_normal,a).rgb,gravel);
	NORMAL_MAP_DEPTH = .78-.5*street;
	ROUGHNESS = clamp(mix(texture(duff_rough,a).r,texture(loam_rough,a).r,gravel)
		-.16*trail*track - .31*street*cloud,.24,.98);
}
