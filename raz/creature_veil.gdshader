shader_type spatial;
render_mode cull_disabled,depth_prepass_alpha;
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color;
void vertex() {
	float trail = 1.-smoothstep(.05,1.15,UV2.y);
	VERTEX.x += .124*trail*sin(4.*UV2.y+TIME*2.8);
	VERTEX.z += .09*trail*cos(3.*UV2.y+TIME*1.9);
}
void fragment() {
	vec2 p = UV2;
	float streak = texture(grain,p*vec2(6.,.54)+vec2(.0,TIME*.25)).r;
	float grainy = texture(grain,p*vec2(2.2,1.74)).r;
	float surface = abs(dot(normalize(NORMAL),VIEW));
	float edge = pow(1.-surface,2.);
	float voids = 1.-smoothstep(.01,.052,length(vec2(abs(p.x)-.029,p.y-1.578)));
	vec3 c = texture(base_map, UV).rgb * tint.rgb * COLOR.rgb;
	c = vec3(.38,.6,.68)*dot(c,vec3(.32,.57,.11))*(1.-voids)*(.57+.5*grainy);
	ALBEDO = c;
	EMISSION = c*.36+vec3(.22,.52,.6)*edge*(.35+streak);
	ROUGHNESS = .96;
	ALPHA = min(1.,.43+.54*grainy+.32*edge)*smoothstep(.38,1.19,p.y+.44*streak);
}
