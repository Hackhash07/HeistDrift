shader_type spatial;
render_mode cull_disabled;
#include "res://art/facade.gdshaderinc"
uniform vec3 lacquer : source_color;
uniform float damage = 0.0;
uniform vec2 origin_xz;
uniform vec2 facing;
uniform float clearcoat = 0.42;
uniform float color_presence = 0.0;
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
		ALBEDO = lacquer * 0.70;
		EMISSION = lacquer * 0.006;
		METALLIC = 0.14;
		ROUGHNESS = 0.31;
		CLEARCOAT = 0.47;
		CLEARCOAT_ROUGHNESS = 0.24;
	}
	if(damage>0.0){
		vec2 p=wp.xz-origin_xz;
		float x=dot(p,facing);
		float z=dot(p,vec2(-facing.y,facing.x));
		float scar=seed2(floor(vec2((x+z)*4.0,wp.y*112.0+z*5.0)));
		float wear=smoothstep(0.95-damage*0.65,1.0,scar)*smoothstep(1.55,2.3,abs(x));
		ALBEDO=mix(ALBEDO,vec3(0.105,0.095,0.09),wear);
		ROUGHNESS+=wear*0.57;
		EMISSION*=1.0-wear;
	}
}
