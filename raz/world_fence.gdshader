// SPDX-License-Identifier: CC0-1.0
shader_type spatial;
render_mode cull_disabled;
varying vec2 uv;
void vertex(){uv=(MODEL_MATRIX*vec4(VERTEX,1.)).xy;}
void fragment(){
	vec2 lattice=vec2(uv.x+uv.y*.72,uv.x-uv.y*.72)*9.;
	float wire=min(abs(fract(lattice.x)-.5),abs(fract(lattice.y)-.5));
	if(wire>.032) discard;
	ALBEDO=vec3(.17,.21,.22);
	ROUGHNESS=.52;
	METALLIC=.7;
}
