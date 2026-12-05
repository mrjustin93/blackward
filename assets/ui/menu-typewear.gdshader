shader_type canvas_item;
render_mode unshaded;

uniform float wear = 0.065;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	vec2 p = FRAGCOORD.xy;
	float small_chip = step(1.0 - wear, grain(floor(p / 1.2)));
	float broad_chip = step(0.975, grain(floor(p / 3.5)));
	float weathering = 1.0 - max(small_chip, broad_chip) * 0.88;
	COLOR = vec4(COLOR.rgb * ink.rgb, COLOR.a * ink.a * weathering);
}
