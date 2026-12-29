shader_type spatial;
render_mode cull_disabled;
// Poly Haven Clean Asphalt (Dimitrios Savva, CC0): full source 2K diffuse
// and packed linear normal XY, roughness, height. Original local finish
// adds subtle fractured aggregate and patch wear, not painted markings.
// The world-fixed actual terrain mesh already supplies RoadProfile height,
// analytic normals and tangents, so the texture never swims with the car.
uniform sampler2D asphalt_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_pbr : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 chassis;
uniform bool high_detail=false;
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
// A staggered jittered cell of coarse exposed mineral chips. The
// photographed maps supply the finer asphalt microstructure; this layer
// represents irregular 3–5 cm exposed chips at the nearest view only.
vec2 mineral(vec2 p) {
	vec2 cell=floor(p);
	float closest=2.0;
	float tint=0.5;
	for (int y=0; y<=1; y++) {
		for (int x=0; x<=1; x++) {
			vec2 index=cell+vec2(float(x),float(y));
			vec2 offset=vec2(hash21(index+vec2(13.1,7.2)),hash21(index+vec2(-6.9,18.4)));
			vec2 stone=index+0.43*(offset-0.5);
			vec2 v=abs(p-stone);
			float d=mix(length(v),max(v.x,v.y),0.37);
			if (d<closest) {
				closest=d;
				tint=hash21(index+vec2(77.0,-53.0));
			}
		}
	}
	return vec2(closest,tint);
}
void vertex() {
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}

void fragment() {
	float distance_m=length(world_xz-CAMERA_POSITION_WORLD.xz);
	float far_mix=smoothstep(38.0,68.0,distance_m);
	float macro=noise2(world_xz/7.5);
	vec3 far_color=(0.034+0.009*(macro-0.5))*vec3(0.94,0.98,1.04);
	if (distance_m>68.0 && !high_detail) {
		ALBEDO=far_color;
		ROUGHNESS=0.88;
		METALLIC=0.0;
		SPECULAR=0.065;
	} else {
	// Stable world sampling, two offset phases of actual asphalt.
	vec2 uv=world_xz/2.1;
	// A second, coarser photographic mix. Rotate the normal back as
	// well as the UVs. The non-integer ratio avoids a shared tile period.
	mat2 rotation=mat2(vec2(0.8,0.6),vec2(-0.6,0.8));
	vec2 uv_b=rotation*uv*0.92+vec2(0.371,0.618);
	float patch_noise=macro;
	float phase=smoothstep(0.22,0.78,patch_noise);
	vec4 coarse=texture(asphalt_pbr,uv_b);
	coarse.rg=transpose(rotation)*(coarse.rg-0.5)+0.5;
	vec3 c=mix(texture(asphalt_color,uv).rgb,texture(asphalt_color,uv_b).rgb,phase);
	vec4 pbr_data=mix(texture(asphalt_pbr,uv),coarse,phase);
	// Smooth loss of fine contrast with distance/obliquity avoids mobile
	// WebGL moiré rather than fading toward a bright beige tile.
	float detail=1.0-smoothstep(22.0,125.0,distance_m);
	float luma=dot(c,vec3(0.2126,0.7152,0.0722));
	// Preserve contrast as two independent patches crossfade.
	luma=0.060+(luma-0.060)*inversesqrt(1.0-2.0*phase*(1.0-phase));
	float grain=clamp((luma-0.060)*1.52+0.060,0.019,0.25);
	grain=mix(0.050+0.012*(patch_noise-0.5),grain,detail);
	float height_mod=mix(0.86,1.09,pbr_data.a);
	float worn=smoothstep(0.48,0.84,patch_noise);
	float broad=mix(0.84,1.09,worn);
	// Irregular resurfaced islands with a darker bitumen lip.
	float edge=noise2(world_xz*0.82)+0.38*(pbr_data.a-0.31);
	float field=patch_noise+0.105*(edge-0.50);
	float aa=max(0.003,fwidth(field));
	float repair=smoothstep(0.66-aa,0.67+aa,field);
	float lip=1.0-smoothstep(0.002,0.005+aa,abs(field-0.665));
	broad*=1.0-(0.17*repair+0.14*lip)*detail;
	// Sparse irregular hairline fractures. Noise contours are locally
	// gated by age/patches, warped by coarse variation and antialiased.
	float seam_field=noise2(world_xz*0.48+0.12*(edge-0.5)+0.058*(noise2(world_xz*4.6)-0.5)+vec2(patch_noise*1.7,-patch_noise*1.3));
	float seam_width=clamp(fwidth(seam_field)*0.45,0.003,0.014);
	float crack_age=smoothstep(0.25,0.56,patch_noise)*smoothstep(0.38,0.64,noise2(world_xz*0.96+vec2(15.1,-8.2)))*(1.0-smoothstep(13.0,65.0,distance_m));
	float crack_distance=abs(seam_field-0.48);
	float fissure=(1.0-smoothstep(0.004,0.004+seam_width,crack_distance))*crack_age;
	// Eroded granular shoulders on either side of the narrow dark void.
	float shoulder=max(0.0,1.0-smoothstep(0.010,0.034+seam_width,crack_distance)-fissure)*crack_age;
	float fracture_branch=(1.0-smoothstep(0.002,0.005+seam_width,abs(edge-0.54)))*
		(1.0-smoothstep(0.018,0.060,crack_distance))*crack_age*0.34;
	fissure=max(fissure,fracture_branch);
	vec3 asphalt=grain*mix(1.0,height_mod,detail)*broad*vec3(0.94,0.98,1.04)*0.74;
	// Distinct close-range aggregate pebbles and an anti-aliased
	// coarser grit layer. This is not a repeating tile or painted pattern.
	float grit_fade=(1.0-smoothstep(0.10,0.48,length(fwidth(world_xz))))*(1.0-smoothstep(9.0,44.0,distance_m));
	float grit=noise2(world_xz*13.0+vec2(5.2,-17.3));
	float chips=noise2(world_xz*5.8+vec2(7.1,9.5));
	float texture_relief=mix(1.0,mix(0.92,1.12,grit)*mix(0.96,1.06,chips),grit_fade);
	float chip_fade=(1.0-smoothstep(0.020,0.065,length(fwidth(world_xz))))*(1.0-smoothstep(5.0,18.0,distance_m));
	if (high_detail && chip_fade>0.001) {
		vec2 aggregate=mineral(world_xz*26.0);
		float chip_mask=1.0-smoothstep(0.24,0.35,aggregate.x);
		float chip_luma=mix(0.70,1.55,aggregate.y);
		texture_relief*=mix(1.0,mix(0.92,chip_luma,chip_mask),chip_fade*0.38);
	}
	ALBEDO=asphalt*texture_relief*mix(1.0,1.27,shoulder*(0.42+0.58*grit))*mix(1.0,0.39,fissure);
	// Tangent-space detail rides the real analytic terrain normal.
	vec2 xy=(pbr_data.rg*2.0-1.0)*1.60*detail;
	xy*=min(1.0,0.92/max(length(xy),0.001));
	NORMAL_MAP=vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))))*0.5+0.5;
	NORMAL_MAP_DEPTH=0.86;
	ROUGHNESS=clamp(pbr_data.b+0.14-worn*0.035+repair*0.09+fissure*0.05,0.72,0.96);
	// Contact occlusion stays attached to the footprint over uneven grades.
	vec2 delta=world_xz-chassis.xy;
	vec2 local=abs(vec2(dot(delta,chassis.zw),dot(delta,vec2(-chassis.w,chassis.z))));
	float under=length(max(local-vec2(1.68,0.65),vec2(0.0)));
	ALBEDO*=mix(0.20,1.0,smoothstep(0.08,0.81,under));
	if (!high_detail) {
		ALBEDO=mix(ALBEDO,far_color,far_mix);
		NORMAL_MAP_DEPTH*=1.0-far_mix;
		ROUGHNESS=mix(ROUGHNESS,0.88,far_mix);
	}
	METALLIC=0.0;
	SPECULAR=0.065;
	}
}
