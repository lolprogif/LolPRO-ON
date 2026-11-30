shader_type sky;
float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float clouds(vec2 p) {
	float n=0.0;
	float a=0.5;
	for(int i=0;i<5;i++){
		n+=noise2(p)*a;
		p=mat2(vec2(1.6,1.2),vec2(-1.2,1.6))*p;
		a*=0.5;
	}
	return n;
}
void sky() {
	vec3 dir=normalize(EYEDIR);
	float y=max(dir.y,0.0);
	vec3 horizon=vec3(0.24,0.28,0.34);
	vec3 zenith=vec3(0.035,0.055,0.095);
	vec3 base=mix(horizon,zenith,smoothstep(0.0,0.82,y));
	vec2 p=dir.xz/(y+0.27)*2.1;
	float n=clouds(p);
	float cover=smoothstep(0.28,0.70,n);
	vec3 cloud=mix(vec3(0.055,0.065,0.085),vec3(0.29,0.31,0.35),smoothstep(0.39,0.77,n));
	COLOR=mix(base,cloud,cover*0.9);
	if(dir.y<0.0){ COLOR=mix(horizon,vec3(0.09,0.10,0.13),clamp(-dir.y*2.0,0.0,1.0)); }
}
