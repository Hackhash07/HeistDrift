shader_type spatial;
render_mode cull_disabled;
#include "res://art/facade.gdshaderinc"
uniform vec3 lacquer : source_color;
uniform float damage = 0.0;
uniform vec2 origin_xz;
uniform vec2 facing;
uniform float clearcoat = 0.42;
uniform float color_presence = 0.0;
uniform bool glazing=false;
uniform vec4 panel_wear=vec4(0.0);
uniform mat4 body_inverse;
uniform bool daylight = false;
varying vec3 wp;
void vertex(){
	wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec3 n = normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	vec3 v = normalize(CAMERA_POSITION_WORLD-wp);
	if(dot(n,v)<0.0) n=-n;
	vec3 r = reflect(-v,n);
	float fresnel = pow(1.0-max(dot(n,v),0.0),3.0);
	vec3 sample_at = wp + r*(13.5/max(0.43,max(abs(r.x),abs(r.z))));
	// Broad softbox-like highlights approximate neon without tiny, aliased
	// reflected window grids across the low-poly body.
	vec3 reflection = mix(neon(seed2(floor(sample_at.xz/24.0))),vec3(0.14,0.22,0.34),0.58);
	float broad = 0.25+0.75*smoothstep(0.05,0.65,abs(r.x));
	reflection *= broad;
	reflection *= smoothstep(-0.3,0.04,r.y);
	vec3 sky = vec3(0.13,0.24,0.36)*smoothstep(0.0,1.0,r.y);
	float strip = exp(-abs(r.y-0.29)*13.0) + 0.32*exp(-abs(r.y-0.02)*19.0);
	ALBEDO = lacquer*(0.40+max(0.0,n.y)*0.45+0.17*smoothstep(0.22,0.68,wp.y));
	EMISSION = (reflection*0.22+sky*0.45+vec3(0.64,0.85,1.0)*strip*0.62)*(clearcoat+fresnel*0.64)+lacquer*color_presence;
	METALLIC = 0.26;
	ROUGHNESS = 0.31;
	if(daylight) {
		// Use the actual daylight environment and direct light, no fake city neon.
		ALBEDO = lacquer * (glazing ? 0.19 : 0.57);
		EMISSION = lacquer * 0.006;
		METALLIC = glazing ? 0.04 : 0.23;
		ROUGHNESS = glazing ? 0.115 : 0.275;
		SPECULAR = glazing ? 0.29 : 0.38;
		CLEARCOAT = glazing ? 0.0 : 0.64;
		CLEARCOAT_ROUGHNESS = 0.16;
	}
	if(damage>0.0){
		vec2 p=wp.xz-origin_xz;
		float x=dot(p,facing);
		float z=dot(p,vec2(-facing.y,facing.x));
		float wear=0.0;
		if(dot(panel_wear,vec4(1.0))>0.0){
			// Chassis coordinates in metres keep scoring fixed to the
			// panels, even under suspension motion or a negative grade.
			vec3 q=(body_inverse*vec4(wp,1.0)).xyz;
			float ends=smoothstep(1.54,2.24,abs(q.x))*(q.x>0.0 ? panel_wear.x : panel_wear.y);
			float sides=smoothstep(0.77,1.07,abs(q.z))*(q.z<0.0 ? panel_wear.z : panel_wear.w);
			float severity=max(ends,sides)*(1.0-smoothstep(0.56,0.97,q.y));
			vec2 coord=vec2(q.x+q.z,q.y+0.045*q.z+0.013*sin(q.x*9.0));
			float scratch=seed2(floor(coord*vec2(6.0,160.0)));
			float grit=seed2(floor(coord*vec2(59.0,91.0)));
			wear=smoothstep(0.96-severity*0.50,1.0,scratch)*smoothstep(0.0,0.2,severity)*(0.25+0.75*grit);
		}else{
			float scar=seed2(floor(vec2((x+z)*5.0,wp.y*124.0+z*5.0)));
			wear=smoothstep(0.95-damage*0.55,1.0,scar)*smoothstep(1.55,2.3,abs(x));
		}
		ALBEDO=mix(ALBEDO,vec3(0.105,0.095,0.09),wear);
		ROUGHNESS+=wear*0.57;
		if(daylight) CLEARCOAT=(glazing ? 0.0 : 0.64)*(1.0-wear);
		EMISSION*=1.0-wear;
	}
}
