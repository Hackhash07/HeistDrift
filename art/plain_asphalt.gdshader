shader_type spatial;
render_mode cull_disabled;
// Poly Haven Clean Asphalt (Dimitrios Savva, CC0). Full 2K original
// diffuse plus packed linear normal XY, roughness and height. Dry road only.
uniform sampler2D asphalt_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_pbr : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 world_xz;

float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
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
	// Photographed tile width is 2.1 m. Two phases, blended with
	// low-frequency continuous noise, obscure seams without lane-like bands.
	vec2 uv=world_xz/2.1;
	vec2 uv_b=uv+vec2(0.371,0.618);
	float phase=smoothstep(0.23,0.77,noise2(world_xz/7.5));
	vec3 c=mix(texture(asphalt_color,uv).rgb,texture(asphalt_color,uv_b).rgb,phase);
	vec4 pbr_data=mix(texture(asphalt_pbr,uv),texture(asphalt_pbr,uv_b),phase);
	// Source median ~0.27 in sRGB (0.06 linear). Keep charcoal grain
	// instead of fading toward a beige constant at camera distance.
	float luma=dot(c,vec3(0.2126,0.7152,0.0722));
	float grain=clamp((luma-0.060)*1.45+0.060,0.017,0.29);
	float height_mod=mix(0.92,1.07,pbr_data.a);
	float broad=mix(0.93,1.07,noise2(world_xz/18.0));
	ALBEDO=grain*height_mod*broad*vec3(0.89,1.0,1.14)*0.68;
	// Original normal XY is unit-normalized during texture preparation.
	// Recreate Z and lightly strengthen small aggregate relief; mipmap
	// filtering suppresses subpixel sparkle in oblique distant views.
	vec2 xy=(pbr_data.rg*2.0-1.0)*1.72;
	xy*=min(1.0,0.92/max(length(xy),0.001));
	NORMAL_MAP=vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))))*0.5+0.5;
	NORMAL_MAP_DEPTH=1.0;
	// The photographed roughness ranges 0.526–0.756; preserve granularity.
	ROUGHNESS=clamp(pbr_data.b+0.12,0.63,0.92);
	METALLIC=0.0;
	SPECULAR=0.16;
}
