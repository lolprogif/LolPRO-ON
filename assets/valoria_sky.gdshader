shader_type sky;
uniform sampler2D sky_panorama : source_color, filter_linear, repeat_enable;
uniform bool has_hdr = false;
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
	// Only sample the upper sky band of the photographic HDRI. The horizon
	// and lower hemisphere are synthesized, so its grass/ground never appears.
	if(has_hdr && dir.y>=0.0){
		float elevation = asin(clamp(dir.y,0.0,1.0))/1.57079632679;
		vec2 sky_uv = vec2(SKY_COORDS.x,mix(0.30,0.015,elevation));
		vec3 photo_sky = texture(sky_panorama,sky_uv).rgb;
		COLOR = mix(vec3(0.10,0.14,0.21),photo_sky*0.55,smoothstep(0.0,0.20,dir.y));
	}
	else if(dir.y<0.0){
		COLOR=mix(vec3(0.18,0.22,0.30),vec3(0.06,0.08,0.11),clamp(-dir.y*2.0,0.0,1.0));
	}
	else {
	float y=max(dir.y,0.0);
	vec3 base=mix(vec3(0.18,0.22,0.30),vec3(0.015,0.025,0.06),smoothstep(0.0,0.72,y));
	vec2 p=dir.xz/(y+0.30)*3.3;
	float n=clouds(p);
	float n2=clouds(p+vec2(0.13,-0.18));
	float cover=smoothstep(0.37,0.63,n);
	vec3 moon_dir=normalize(vec3(0.46,0.35,-0.82));
	float angle=acos(clamp(dot(dir,moon_dir),-1.0,1.0));
	float halo=exp(-angle*14.0)*0.45;
	float moon=1.0-smoothstep(0.024,0.029,angle);
	float rim=clamp((n-n2)*5.0+0.5,0.0,1.0);
	vec3 cloud=mix(vec3(0.045,0.055,0.09),vec3(0.45,0.49,0.60),rim*0.80+halo*0.20);
	COLOR=mix(base+vec3(0.54,0.65,0.91)*halo+vec3(0.88,0.91,1.0)*moon*1.8,cloud,cover*0.89);

	}
}
