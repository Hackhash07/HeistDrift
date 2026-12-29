shader_type spatial;
// Original angular fragment geometry shaded by actual downloaded asphalt
// map, scattered mineral tint, and base-contact ambient occlusion.
uniform sampler2D asphalt_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 chip_tint;
varying vec3 chip_world;
varying float chip_height;
void vertex() {
	chip_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	chip_height=VERTEX.y;
	chip_tint=COLOR.rgb;
}
void fragment() {
	vec2 uv=chip_world.xz/2.1+vec2(chip_world.y*0.11,0.0);
	float mineral=dot(texture(asphalt_color,uv).rgb,vec3(0.2126,0.7152,0.0722));
	float detail=clamp(0.64+mineral*6.2,0.64,1.58);
	ALBEDO=chip_tint*detail*mix(0.72,1.0,smoothstep(0.0,0.48,chip_height));
	AO=mix(0.42,0.97,smoothstep(0.04,0.68,chip_height));
	AO_LIGHT_AFFECT=0.55;
	ROUGHNESS=clamp(0.88-mineral*0.33,0.76,0.94);
	METALLIC=0.0;
	SPECULAR=0.18;
}
