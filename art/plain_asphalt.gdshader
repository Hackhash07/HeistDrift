shader_type spatial;
render_mode cull_disabled;
// Poly Haven Clean Asphalt (Dimitrios Savva, CC0): full source 2K diffuse
// and packed linear normal XY, roughness, height. Original local finish
// adds subtle fractured aggregate and patch wear, not painted markings.
// The world-fixed actual terrain mesh already supplies RoadProfile height,
// analytic normals and tangents, so the texture never swims with the car.
uniform sampler2D asphalt_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_pbr : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 world_xz;

float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),
		mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void vertex() {
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}

void fragment() {
	// Stable world sampling, two offset phases of actual asphalt.
	vec2 uv=world_xz/2.1;
	vec2 uv_b=uv+vec2(0.371,0.618);
	float patch_noise=noise2(world_xz/7.5);
	float phase=smoothstep(0.23,0.77,patch_noise);
	vec3 c=mix(texture(asphalt_color,uv).rgb,texture(asphalt_color,uv_b).rgb,phase);
	vec4 pbr_data=mix(texture(asphalt_pbr,uv),texture(asphalt_pbr,uv_b),phase);
	float distance_m=length(world_xz-CAMERA_POSITION_WORLD.xz);
	// Smooth loss of fine contrast with distance/obliquity avoids mobile
	// WebGL moiré rather than fading toward a bright beige tile.
	float detail=1.0-smoothstep(22.0,125.0,distance_m);
	float luma=dot(c,vec3(0.2126,0.7152,0.0722));
	float grain=clamp((luma-0.060)*1.52+0.060,0.019,0.25);
	grain=mix(0.050+0.012*(patch_noise-0.5),grain,detail);
	float height_mod=mix(0.86,1.09,pbr_data.a);
	float worn=smoothstep(0.48,0.84,patch_noise);
	float broad=mix(0.90,1.06,worn);
	// Sparse irregular hairline fractures. Noise contours are locally
	// gated by age/patches, warped by coarse variation and antialiased.
	float seam_field=noise2(world_xz*0.48+vec2(patch_noise*1.7,-patch_noise*1.3));
	float seam_width=clamp(fwidth(seam_field)*0.45,0.003,0.014);
	float fissure=1.0-smoothstep(0.004,0.004+seam_width,abs(seam_field-0.48));
	fissure*=smoothstep(0.53,0.81,patch_noise)*smoothstep(0.38,0.64,noise2(world_xz*0.96+vec2(15.1,-8.2)))*(1.0-smoothstep(13.0,65.0,distance_m));
	vec3 asphalt=grain*mix(1.0,height_mod,detail)*broad*vec3(0.94,0.98,1.04)*0.66;
	// Distinct close-range aggregate pebbles and an anti-aliased
	// coarser grit layer. This is not a repeating tile or painted pattern.
	float grit_fade=(1.0-smoothstep(0.10,0.48,length(fwidth(world_xz))))*(1.0-smoothstep(9.0,44.0,distance_m));
	float grit=noise2(world_xz*13.0+vec2(5.2,-17.3));
	float chips=noise2(world_xz*5.8+vec2(7.1,9.5));
	float texture_relief=mix(1.0,mix(0.68,1.34,grit)*mix(0.87,1.14,chips),grit_fade);
	ALBEDO=asphalt*texture_relief*mix(1.0,0.62,fissure*0.70);
	// Tangent-space detail rides the real analytic terrain normal.
	vec2 xy=(pbr_data.rg*2.0-1.0)*1.60*detail;
	xy*=min(1.0,0.92/max(length(xy),0.001));
	NORMAL_MAP=vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))))*0.5+0.5;
	NORMAL_MAP_DEPTH=0.86;
	ROUGHNESS=clamp(pbr_data.b+0.12+worn*0.035+fissure*0.05,0.65,0.94);
	METALLIC=0.0;
	SPECULAR=0.15;
}
