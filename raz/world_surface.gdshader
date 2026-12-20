// SPDX-License-Identifier: CC0-1.0
// World-locked damp surfaces. Each scale has an independent rotation.
shader_type spatial;
uniform vec3 pigment : source_color;
uniform int finish;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
varying vec3 n;
void vertex() {
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec2 seed(vec2 q){
	vec3 a=fract(q.xyx*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.xx+a.yz)*a.zy);
}
// Distorted cell boundary, individual face tint and chipped edges.
vec3 rock(vec2 uv) {
	vec2 f=fract(uv), cell=floor(uv);
	vec3 result=vec3(4.,4.,0.);
	for(int j=-1;j<=1;j++) {
		for(int i=-1;i<=1;i++) {
			vec2 offset=vec2(float(i),float(j));
			vec2 h=seed(cell+offset);
			vec2 v=abs(offset+mix(vec2(.5),h,.81)-f);
			float d=dot(v,v)+.19*max(v.x,v.y);
			if(d<result.x) {result=vec3(d,result.x,h.y);}
			else result.y=min(d,result.y);
		}
	}
	return vec3(result.y-result.x,result.z,result.x);
}
void fragment() {
	vec2 uv = abs(n.y)>.64?p.xz:(abs(n.x)>.64?p.zy:p.xy);
	mat2 turn=mat2(vec2(.812,.584),vec2(-.584,.812));
	vec2 a=turn*uv;
	float broad=texture(grain,uv*.0073).r;
	float stain=texture(grain,a*.034).r;
	float grit=texture(grain,a*.67).r;
	float fleck=texture(grain,uv*2.9).r;
	float scale=.50+.55*broad+.33*stain+.35*(grit-.5)+.59*(fleck-.5);
	vec3 tint=pigment*scale;
	float h=(grit*.0019+fleck*.00085);
	float r=.86;
	float spec=.42;
	if(finish==1) {
		// Frost heave, crushed aggregate, low irregular patches of standing rain.
		float wet=smoothstep(.538,.688,stain*.57+broad*.43+.1*(grit-.5));
		float split=abs(texture(grain,uv*.062+vec2(grit,stain)*.003).r-.475);
		float fissure=(1.-smoothstep(.0001,.004+min(.01,fwidth(split)),split))*smoothstep(.55,.69,broad)*(1.-smoothstep(8.,30.,length(VERTEX)));
		h=(h+.002*grit-fissure*.004)*(1.-wet*.94);
		tint*=mix(vec3(.99,.96,.92),vec3(.76,.80,.86),wet)*(1.-fissure*.56);
		r=mix(.82,.29,wet);
		spec=.28+.15*wet;
	} else if(finish==2) {
		vec3 field=rock(uv*vec2(1.63,2.81)+vec2(stain,broad)*.6+vec2(grit,fleck)*.068);
		float stone=smoothstep(.017,.19,field.x);
		float moss=smoothstep(.56,.85,stain+.13*(grit-.5)+.19*exp(-max(0.,p.y)));
		tint=mix(vec3(.039,.033,.022),tint*(.81+field.y*.52),smoothstep(.006,.071,field.x));
		tint=mix(tint,tint*vec3(.69,.77,.48),moss);
		h+=.026*stone-.017*min(.9,field.z)+grit*.008;
	} else if(finish==3) {
		float run=texture(grain,uv*vec2(.15,.004)).r;
		tint=mix(tint,pigment,.43);
		tint*=mix(vec3(.79,.73,.68),vec3(1.04),smoothstep(.14,.68,run*.58+stain*.42));
		tint*=.53+.47*smoothstep(.05,1.55,p.y+grit*.48);
	} else if(finish==4) {
		tint*=.8;
		r=.21+.23*stain;
		h*=.05;
	} else if(finish==5) {
		tint*=vec3(.75,.81,.85);
		r=.09;
		h=.0005*sin(a.x*13.+TIME*1.6+6.*stain)*grit;
	}
	vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
	vec3 s=cross(dy,NORMAL),t=cross(NORMAL,dx);
	float det=dot(dx,s);
	vec3 g=(s*dFdx(h)+t*dFdy(h))*sign(det)/max(.0000001,abs(det));
	NORMAL=normalize(NORMAL-g*clamp(1.-length(VERTEX)*.012,.0,1.));
	ALBEDO=tint;
	ROUGHNESS=r;
	METALLIC=finish==4?.31:.02;
	SPECULAR=spec;
}
