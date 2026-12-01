shader_type spatial;
render_mode cull_disabled, blend_mix, shadows_disabled;
uniform bool mobile_light = false;
uniform bool river_surface = false;

float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}

void fragment() {
	float t=TIME;
	float edge=smoothstep(0.0,0.13,UV.x)*smoothstep(0.0,0.13,1.0-UV.x);
	float fresnel=pow(1.0-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.0,1.0),4.0);
	if (river_surface) {
		vec2 flow=vec2(UV.x*6.0,UV.y*19.0-t*2.5);
		float n=noise2(flow);
		float wave=sin(flow.y*4.2+n*5.0+flow.x*2.8);
		float cross_wave=sin(flow.x*5.1-flow.y*1.6+t*0.65);
		float detail=n;
		if (!mobile_light) {
			detail=noise2(flow*2.4+vec2(n,t*0.7));
		}
		float impact=1.0-smoothstep(0.03,0.30,UV.y);
		float foam=smoothstep(0.48,0.78,n*0.7+detail*0.3)*impact;
		float ripples=smoothstep(0.73,0.98,0.5+0.5*wave);
		foam=max(foam,0.23*ripples*impact);
		ALBEDO=mix(vec3(0.035,0.17,0.19),vec3(0.71,0.85,0.88),foam);
		ALBEDO=mix(ALBEDO,vec3(0.23,0.36,0.40),fresnel*0.52);
		NORMAL_MAP=vec3(0.5+cross_wave*0.15,0.5+wave*0.18,1.0);
		NORMAL_MAP_DEPTH=0.85;
		ROUGHNESS=mix(0.12,0.72,foam);
		SPECULAR=0.65;
		EMISSION=vec3(0.12,0.16,0.17)*foam;
		ALPHA=edge*smoothstep(0.0,0.07,UV.y)*(1.0-smoothstep(0.75,1.0,UV.y))*mix(0.78,0.96,max(foam,fresnel));
	} else {
		float broad=noise2(vec2(UV.x*8.0,UV.y*9.0-t*3.5));
		float strands=noise2(vec2(UV.x*30.0+broad*1.6,UV.y*4.0-t*3.0));
		float fine=broad;
		if (!mobile_light) {
			fine=noise2(vec2(UV.x*66.0+strands*1.2,UV.y*20.0-t*9.0));
		}
		float foam=smoothstep(0.25,0.78,strands*0.6+fine*0.4);
		float impact=smoothstep(0.79,1.0,UV.y);
		foam=max(foam,impact*0.64);
		float entry=smoothstep(0.0,0.035,UV.y);
		float exit_fade=1.0-smoothstep(0.965,1.0,UV.y);
		ALBEDO=mix(vec3(0.12,0.30,0.36),vec3(0.82,0.89,0.93),foam);
		NORMAL_MAP=vec3(0.5+(strands-0.5)*0.55,0.5+(fine-0.5)*0.32,1.0);
		NORMAL_MAP_DEPTH=0.85;
		ROUGHNESS=mix(0.16,0.62,foam);
		SPECULAR=0.63;
		EMISSION=vec3(0.13,0.17,0.20)*foam;
		ALPHA=edge*entry*exit_fade*mix(0.48,0.95,max(foam,fresnel*0.45));
	}
}
