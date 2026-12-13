shader_type fog;

void fog(){
	vec3 local = UVW*2.0-1.0;
	float edge = 1.0-smoothstep(.12,1.0,dot(local,local));
	float drift = .54+.24*sin(WORLD_POSITION.x*.42+WORLD_POSITION.z*.24+TIME*.16)
		+.17*sin(WORLD_POSITION.z*.69-TIME*.12);
	ALBEDO = vec3(.56,.66,.70);
	DENSITY = edge*drift*.135;
}
