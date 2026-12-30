shader_type spatial;
render_mode cull_disabled;
// Lightweight one-surface distant cruiser. Real painted vertex colors,
// small alternating roof lamps, and an ordered distance dissolve.
// No omni lights or heat/damage effects added at long range.
uniform bool wrecked = false;
uniform float fade_start = 335.0;
uniform float fade_end = 415.0;
varying float camera_range;
varying float flash_phase;
varying float roof_height;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	camera_range = length(origin.xz - CAMERA_POSITION_WORLD.xz);
	// Different actual positions phase the lamps without per-car uniforms.
	flash_phase = TIME * 16.0 + dot(origin.xz, vec2(0.043, 0.027));
	roof_height = VERTEX.y;
}

float ordered_threshold(vec2 xy) {
	vec2 p = mod(floor(xy),4.0);
	vec2 lo = mod(p,2.0);
	vec2 hi = floor(p/2.0);
	float a = mod(2.0*lo.x+3.0*lo.y,4.0);
	float b = mod(2.0*hi.x+3.0*hi.y,4.0);
	return (4.0*a+b+0.5)/16.0;
}

void fragment() {
	// Dithered cutout keeps the opaque geometry path and gradually reveals
	// more of a real car, instead of a hard visibility step at 340m.
	float visibility = 1.0-smoothstep(fade_start,fade_end,camera_range);
	if(visibility < ordered_threshold(FRAGCOORD.xy)) discard;
	vec3 paint = clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
	vec3 linear_paint = pow(paint,vec3(2.2));
	float haze_readability = smoothstep(70.0,280.0,camera_range);
	ALBEDO = mix(linear_paint,clamp(linear_paint*1.09+vec3(0.012),vec3(0.0),vec3(1.0)),haze_readability);
	if (wrecked) {
		ALBEDO = ALBEDO * vec3(0.48, 0.43, 0.38);
	}
	ROUGHNESS = wrecked ? 0.92 : 0.52;
	METALLIC = 0.04;
	SPECULAR = 0.24;
	float red_lamp = float(roof_height>1.72 && paint.r>paint.g*1.8 && paint.r>paint.b*1.8);
	float blue_lamp = float(roof_height>1.72 && paint.b>paint.r*1.8 && paint.b>paint.g*1.5);
	float wave = 0.5+0.5*sin(flash_phase);
	// Emissive roof lens only. No fake world illumination or oversized dots.
	EMISSION = red_lamp*vec3(1.0,0.035,0.045)*(0.28+1.65*smoothstep(0.45,0.75,wave))
		+ blue_lamp*vec3(0.04,0.24,1.0)*(0.28+1.65*smoothstep(0.45,0.75,1.0-wave));
	if (wrecked) EMISSION = vec3(0.0);
}
