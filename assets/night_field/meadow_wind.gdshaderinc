uniform float wind_speed = 1.0;
uniform vec2 rush_origin;
uniform float rush_time = -1.0;
uniform vec4 crawler_tips = vec4(10000.0);

vec3 grass_wind(mat4 model, float h, float side, float clock){
	vec3 centre = model[3].xyz;
	float gust = sin(clock*1.1*wind_speed+centre.x*.40+centre.z*.24);
	float shimmer = sin(clock*3.1*wind_speed+centre.z*.71+side);
	vec3 shift = vec3(.105*gust+.027*shimmer,0.0,.048*gust)*h*h;
	vec2 near_a = centre.xz - crawler_tips.xy;
	vec2 near_b = centre.xz - crawler_tips.zw;
	vec2 track = dot(near_a,near_a)<dot(near_b,near_b) ? near_a : near_b;
	float bend = max(0.0,1.0-dot(track,track));
	shift += transpose(mat3(model))*vec3(track.x,-.46,track.y)*bend*h*h;
	if (rush_time>=0.0) {
		vec2 wake = centre.xz-(rush_origin+vec2(.67,-.92)*rush_time);
		float pulse = exp(-dot(wake,wake)*.71)*sin(3.14159*clamp(rush_time/3.4,0.0,1.0));
		shift += transpose(mat3(model))*vec3(wake.x,-.32,wake.y)*pulse*h*h;
	}
	return shift;
}
