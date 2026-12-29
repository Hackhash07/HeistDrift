shader_type sky;
// Same photographed dawn panorama, warmer color grade; static IBL.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb;
	// Keep cloud detail in the brilliant low sun and prevent the
	// below-horizon panorama from lighting the diffuser like the sky.
	float horizon=smoothstep(-0.09,0.035,EYEDIR.y);
	vec3 amber=c*vec3(1.27,0.64,0.235)*0.69;
	COLOR=mix(vec3(0.047,0.041,0.039),amber/(1.0+amber*0.033),horizon);
}
