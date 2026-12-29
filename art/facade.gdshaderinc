// Shared by the skyline and the reflected street. Stable per-building variation.
float seed2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 neon(float k) {
	if (k < 0.21) return vec3(0.05, 1.26, 1.96);
	if (k < 0.39) return vec3(1.87, 0.08, 0.49);
	if (k < 0.58) return vec3(0.55, 0.28, 1.8);
	if (k < 0.76) return vec3(1.35, 0.55, 0.17);
	return vec3(0.15, 0.55, 1.6);
}

vec3 facade(vec3 pos, bool face_x) {
	float along = face_x ? pos.z : pos.x;
	float depth = face_x ? pos.x : pos.z;
	float bay = floor((along+6.0)/12.0);
	float k = seed2(vec2(bay, floor(depth*0.25)));
	vec3 tint = neon(k);
	vec2 block_id = floor((pos.xz+36.0)/72.0);
	float archetype = mod(block_id.x*3.0+block_id.y*5.0,6.0);
	vec3 masonry = mix(vec3(0.014,0.016,0.034),vec3(0.068,0.065,0.082),k);
	if (archetype==1.0) masonry = mix(masonry,vec3(0.17,0.10,0.065),0.48);
	if (archetype==2.0) masonry = mix(masonry,vec3(0.13,0.058,0.036),0.56);
	if (archetype==5.0) masonry = mix(masonry,vec3(0.17,0.16,0.15),0.38);
	float y = pos.y;
	float u = fract((along + 6.0)/12.0);
	float seam = min(u, 1.0-u);
	float pitch = archetype==1.0 ? 0.61 : (archetype==2.0 ? 0.34 : (archetype==3.0 ? 0.86 : (k>0.42 ? 0.5 : 0.75)));
	float panel = fract(along*pitch);
	float level = (y-5.0)/3.25;
	float v = fract(level);
	float w = abs(panel - 0.5);
	float lit = seed2(vec2(floor(level)*7.4 + k, floor(along*pitch)));
	vec3 light = mix(vec3(0.22,0.43,0.81),vec3(1.0,0.64,0.33),step(0.72,lit));
	vec3 glass = vec3(0.005,0.009,0.023) + vec3(0.025,0.035,0.068)*v;
	vec3 c = masonry;
	if (y < 4.2) {
		float top = smoothstep(0.0,4.2,y);
		c = glass + tint*(0.014+0.08*top+0.12*step(0.55,lit)) + light*0.16*top;
		if (y < 0.65 || w > 0.469 || abs(y-3.31)<0.058 || seam<0.052) c = masonry*0.47;
		if (y>3.96 && u>0.34 && u<0.70 && k>0.60) c = tint*1.1;
	} else if (y < 5.0) {
		c *= 0.41;
		if (y>4.90 && k>0.82 && u>0.2 && u<0.8) c = tint*0.7;
	} else {
		if (v > (k>0.5 ? 0.12 : 0.25) && v<0.92 && w<0.445 && seam>0.032) {
			c = glass;
			if (lit > 0.76) c += light*(0.075 + 1.05*pow(lit,10.0))*(0.52+0.48*v);
			if (abs(v-0.76)<0.017 || (k>0.55 && w < 0.016)) c *= 0.22;
		}
		if (v<0.047 || seam<0.019) c *= 0.28;
		if (archetype==2.0 && fract(y*3.0)<0.045) c *= 0.66;
		if (archetype==5.0 && v<0.17) c = masonry*0.8;
		if ((k>0.78 && v<0.029) || (k<0.25 && seam<0.016)) c = tint*1.25;
	}
	return c*0.61 + tint*exp(-abs(y-4.4)*1.3)*0.035;
}
