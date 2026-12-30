shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool flame = false;
varying vec4 particle;

void vertex() {
	particle = INSTANCE_CUSTOM;
	vec3 right = INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz);
	vec3 up = INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz);
	vec3 toward = INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0), vec4(toward, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float age = particle.x;
	float seed = particle.y;
	float opacity = particle.z;
	float raw = texture(scene_depth, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
	#else
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	#endif
	float opaque_depth = -scene_view.z / max(0.00001, scene_view.w);
	float soft = smoothstep(0.0, 0.45, opaque_depth + VERTEX.z);
	if (flame) {
		// Integrate a shallow turbulent volume through each plume. The
		// changing density gives a soft, irregular silhouette and hot core.
		float y = 1.0 - UV.y;
		float x = UV.x * 2.0 - 1.0;
		float width = pow(max(0.001, 1.0 - y), 0.58) * 0.91;
		vec3 accumulated = vec3(0.0);
		float coverage = 0.0;
		for (int step_index = 0; step_index < 12; step_index++) {
			float z = -1.0 + (float(step_index) + 0.5) / 6.0;
			vec2 coord = vec2(x * 0.82 + z * 0.31 + seed * 0.137,
				y * 1.24 - age * 0.51 + seed * 0.293 + z * 0.23);
			vec3 n = texture(turbulence, coord).rgb;
			float turbulence_value = dot(n, vec3(0.52, 0.30, 0.18));
			float warp = (texture(turbulence, coord * 1.83 + vec2(z * 0.19, age * 0.21)).g - 0.5);
			float shifted_x = x + (turbulence_value - 0.5) * (0.32 + 0.70 * y);
			float radius = length(vec2(shifted_x, z * 0.66)) / width;
			float density = max(0.0, 1.0 - radius + (turbulence_value - 0.52) * 2.5 + warp * 0.65);
			density *= smoothstep(0.0, 0.12, y) * (1.0 - smoothstep(0.78, 1.0, y));
			float a = clamp(density * 0.27, 0.0, 0.30);
			float heat = clamp(density * 0.88 + (turbulence_value - 0.45) * 0.75 - y * 0.12, 0.0, 1.0);
			vec3 color = mix(vec3(0.40, 0.055, 0.008), vec3(1.0, 0.34, 0.035), smoothstep(0.02, 0.53, heat));
			color = mix(color, vec3(1.0, 0.79, 0.42), smoothstep(0.55, 0.97, heat));
			accumulated += (1.0 - coverage) * a * color;
			coverage += (1.0 - coverage) * a;
		}
		ALBEDO = accumulated / max(coverage, 0.001);
		ALPHA = coverage * opacity * soft;

	} else {
		float angle = particle.w;
		vec2 p = UV * 2.0 - 1.0;
		mat2 rotation = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		p = rotation * p;
		vec2 uv = p * 0.42 + vec2(seed * 0.371, seed * 0.713);
		vec3 n = texture(turbulence, uv + vec2(age * 0.11, age * 0.19)).rgb;
		vec3 detail = texture(turbulence, uv * 2.17 + vec2(-age * 0.18, age * 0.28)).rgb;
		float noise = dot(n, vec3(0.53, 0.30, 0.17));
		float fine = dot(detail, vec3(0.50, 0.31, 0.19));
		float density = 1.0 - smoothstep(0.20, 0.95, length(p) + (0.50 - noise) * 0.90);
		density *= 1.0 - smoothstep(0.80, 1.0, max(abs(UV.x * 2.0 - 1.0), abs(UV.y * 2.0 - 1.0)));
		float volume = clamp(density * (0.40 + fine * 0.70), 0.0, 1.0);
		float lighting = 0.64 + 0.27 * (1.0 - UV.y) + 0.20 * fine;
		ALBEDO = mix(vec3(0.075, 0.067, 0.057), vec3(0.24, 0.23, 0.21), age) * lighting;
		ALPHA = volume * opacity * soft;
	}
}
