shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled;
uniform bool mobile_light = false;
float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	float t=TIME*0.8;
	float w=noise2(vec2(UV.x*8.0,UV.y*9.0-t*3.0));
	float fine=mobile_light ? w : noise2(vec2(UV.x*42.0+w*1.5,UV.y*15.0-t*7.0));
	float streak=noise2(vec2(UV.x*19.0+0.2*w,UV.y*5.0-t*2.5));
	float foam=smoothstep(0.23,0.82,streak*0.55+fine*0.45);
	float edge=smoothstep(0.0,0.17,UV.x)*smoothstep(0.0,0.17,1.0-UV.x);
	float entry=smoothstep(0.0,0.055,UV.y);
	float end=smoothstep(0.0,0.025,1.0-UV.y);
	float turbulence=0.65+0.35*w;
	ALBEDO=mix(vec3(0.42,0.52,0.62),vec3(0.90,0.95,1.0),foam);
	ALPHA=edge*entry*end*turbulence*(0.46+0.48*foam);
}
