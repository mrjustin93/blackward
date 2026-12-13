shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform float engagement = 1.0;
uniform bool night_vision = true;
uniform bool flashlight_on = false;
uniform float magnification = 1.0;

void fragment() {
	float zoom = mix(1.0, magnification, engagement);
	vec3 scene = texture(scene_color, vec2(.5) + (SCREEN_UV - .5) / zoom).rgb;
	vec3 lens = scene;
	if (night_vision) {
		float luminance = dot(scene, vec3(.2126, .7152, .0722));
		if (flashlight_on) {
			// The beam already exposes the subject. Preserve color and midtone contrast.
			float level = .94 * log(1.0 + 6.0 * luminance) / log(7.0);
			lens = mix(vec3(luminance), scene, .78) * level / max(luminance, .001);
		} else {
			float level = sqrt(luminance / (luminance + .15));
			lens = mix(vec3(.008, .016, .019), vec3(.70, .88, .78), level);
		}
	}
	// Keep the dot on the shot ray while the housing moves with recoil.
	float pixels = length((SCREEN_UV - .5) / SCREEN_PIXEL_SIZE);
	float radius = clamp(.0016 / SCREEN_PIXEL_SIZE.y, 1., 2.2);
	float dot_mask = 1. - smoothstep(radius - .45, radius + .45, pixels);
	vec3 result = mix(lens, vec3(1., .34, .16), dot_mask);
	COLOR = vec4(result, engagement);
}
