shader_type sky;

uniform vec3 moon_direction = vec3(0.10, 0.29, -0.95);
uniform vec3 zenith : source_color = vec3(0.018, 0.032, 0.07);
uniform vec3 horizon : source_color = vec3(0.12, 0.16, 0.22);

float hash12(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash12(i),hash12(i+vec2(1,0)),f.x),
		mix(hash12(i+vec2(0,1)),hash12(i+vec2(1)),f.x),f.y);
}

float cloud_noise(vec2 uv) {
	return noise2(uv)*0.52 + noise2(uv*2.07+13.2)*0.27
		+ noise2(uv*4.25-8.7)*0.14 + noise2(uv*8.61)*0.07;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 moon = normalize(moon_direction);
	float altitude = max(dir.y, 0.0);
	vec3 clear_sky = mix(horizon, zenith, smoothstep(-0.08,0.58,altitude));
	float d = length(dir-moon);
	clear_sky += vec3(0.018,0.030,0.048) * exp(-d*9.5);
	vec2 cloud_uv = dir.xz / (0.20 + altitude) * vec2(1.8,4.2);
	float clouds = smoothstep(0.39,0.76,cloud_noise(cloud_uv));
	float moon_disc = 1.0-smoothstep(0.0185,0.020, d);
	vec2 lunar_uv = vec2(dot(dir-moon,normalize(cross(moon,vec3(0,1,0)))),
		dot(dir-moon,normalize(cross(cross(moon,vec3(0,1,0)),moon))))*125.0;
	float mares = 0.68+0.32*cloud_noise(lunar_uv*2.0);
	vec3 disc_light = vec3(1.05,1.13,1.14)*mares*moon_disc;
	vec2 stars = SKY_COORDS*vec2(1700.0,880.0);
	float seed = hash12(floor(stars));
	float star = step(0.996,seed) * (1.0-smoothstep(0.04,0.4,length(fract(stars)-0.5)));
	star *= smoothstep(0.06,0.43,altitude)*smoothstep(0.04,0.15,d);
	vec3 cloud_color = vec3(0.009,0.014,0.023) + vec3(0.035,0.042,0.055)*exp(-d*6.0);
	vec3 evening = mix(clear_sky+disc_light+vec3(star*0.36),cloud_color,clouds*0.78);
	vec2 bearing = dir.xz/max(length(dir.xz),.001);
	float ridge = .012+.062*noise2(bearing*7.2)+.014*noise2(bearing*25.0);
	float land = 1.0-smoothstep(ridge-.002,ridge+.002,dir.y);
	COLOR = mix(evening,vec3(.010,.015,.023),land);
}
