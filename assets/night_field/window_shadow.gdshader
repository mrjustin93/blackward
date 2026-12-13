shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float crossing = -1.0;

void fragment() {
	vec2 p = UV - vec2(mix(-.6,1.6,crossing), .69+.013*sin(crossing*19.0));
	float head = length((p-vec2(.035,0.0))/vec2(.115,.068));
	float shoulder = length((p-vec2(-.025,.125))/vec2(.31,.086));
	float coat = length((p-vec2(-.035,.33))/vec2(.25,.25));
	float neck = length((p-vec2(.011,.066))/vec2(.066,.058));
	float silhouette = min(min(head,neck),min(shoulder,coat));
	ALBEDO = vec3(.025,.028,.032);
	ALPHA = (1.0-smoothstep(.79,1.06,silhouette))*.82;
}
