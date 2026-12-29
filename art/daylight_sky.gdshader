shader_type sky;
// Same photographed dawn panorama, warmer color grade; static IBL.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb;
	COLOR = c * vec3(1.18, 0.76, 0.40) * 0.72;
}
