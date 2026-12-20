shader_type spatial;
render_mode cull_disabled;
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D badge : source_color, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform bool living;
uniform bool beard;
uniform bool gaunt;
uniform bool officer;
uniform bool iris;
uniform bool checkered;
uniform bool clothing;
uniform bool is_uniform;
uniform float eye_level;
uniform float finish;
uniform float metal;
uniform float salt;
uniform float turn;
void fragment() {
	vec2 p = UV2;
	float n = texture(grain, p*vec2(4.2,2.2)+UV*.038).r;
	float m = texture(grain, p*vec2(11.0,.72)+salt).r;
	float blot = texture(grain, p*vec2(1.4,.81)+salt).r;
	vec3 c = texture(base_map,UV).rgb * tint.rgb * COLOR.rgb;
	float wet = 0.;
	if (iris) {
		float sep = gaunt ? .0300 : (beard ? .0315 : (officer ? .0325 : .035));
		vec2 xy = vec2(abs(p.x)-sep,p.y-eye_level-.0007);
		float radius = length(xy);
		float pupil = 1.-smoothstep(.0028,.0035,radius);
		float disc = 1.-smoothstep(.0056,.0063,radius);
		c = mix(vec3(.32,.23,.18),mix(vec3(.058,.042,.02),vec3(.94,.25,.026),turn),disc);
		c *= 1.-pupil;
		EMISSION = c*(turn*1.32+.065);
		wet = .99;
	} else if (living) {
		float socket = length((vec2(abs(p.x), p.y-eye_level)-vec2(.031,.0))*vec2(33.,46.));
		float hollows = 1.-smoothstep(.38,1.53,socket+n*.3);
		float mouth = 1.-smoothstep(.04,.086,length(vec2(p.x,(p.y-eye_level+.069)*.82)));
		float veins = 1.-smoothstep(.005,.044,abs(m+n*.24-.59));
		c = mix(c,c*vec3(.33,.22,.32),.22*veins);
		c *= 1.-.81*hollows;
		float streak = smoothstep(.40,.82,.78*m+.35*n);
		wet = smoothstep(.45,.94,mouth*.52+streak*.43+blot*.19);
		c = mix(c,vec3(.115,.016,.011),wet);
		float chin = eye_level-p.y;
		float visage = 1.-smoothstep(.069,.137,length(vec2(p.x,chin*.65)));
		c = mix(c,tint.rgb*(.37+.25*n)*(.98-.75*hollows),visage*.39*(1.-turn));
		if(beard||officer) {
			float stubble = texture(grain,p*vec2(48.,13.)).r;
			float line = .068-.048*smoothstep(.019,.064,abs(p.x))+.007*sin(p.x*71.)+stubble*.012;
			float beard_mask = smoothstep(line-.006,line+.008,chin)*(1.-smoothstep(.119,.145,chin));
			c = mix(c,vec3(.059,.032,.022)*(.1+stubble*1.04),beard_mask*(beard?.92:.38));
		}
		float hairline = smoothstep(eye_level-.006,eye_level+.076,p.y);
		c *= 1.-turn*.65*hairline;
		float fur = texture(grain,p*vec2(39.,4.)).r;
		c = mix(c, mix(vec3(.009,.006,.007),vec3(.097,.07,.054),fur)*(.32+.84*n),turn*.93);
	} else if (clothing) {
		if(checkered) {
			vec2 t = abs(fract(p*10. + .013*n)-.5);
			c *= .5+.3*smoothstep(.13,.17,t.x)+.25*smoothstep(.18,.2,t.y);
			c += .038*(1.-smoothstep(.005,.022,abs(t.x-.37)));
		}
		wet = smoothstep(.52,.81,n*.49+m*.29+blot*.28);
		c = mix(c,vec3(.058,.006,.004),wet);
		c *= 1.-.79*turn;
	} else if (is_uniform) {
		vec2 xy = vec2((p.x+.012)/.141,.5-(p.y-1.339)/.033)+vec2(.5,0.);
		if(xy.x>0.&&xy.x<1.&&xy.y>0.&&xy.y<1.) c = texture(badge,xy).rgb;
	}
	ALBEDO = c*(.57+.74*n);
	if(!FRONT_FACING) NORMAL=-NORMAL;
	NORMAL_MAP = texture(pores, UV).rgb;
	NORMAL_MAP_DEPTH = living ? .73 : .6;
	METALLIC = metal;
	ROUGHNESS = clamp((living ? .62 : finish)+.18*(n-.5)-.29*wet*(1.-turn),.12,1.);
}
