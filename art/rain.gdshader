shader_type canvas_item;
render_mode unshaded;
uniform float pace : hint_range(0.0,1.0) = 0.0;

// A deterministic, inexpensive hash; no texture or noise lookup.
float rain_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*0.1031);
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

// Sparse lanes of elongated, tapered rain streaks. A cell travels DOWN
// the screen with time. The sheared x-coordinate gives the head a slight
// wind angle rather than drawing dot-like radial masks.
float rain_layer(vec2 uv, vec2 cells, float fall_speed, float lean, float density, float near_layer, float seed) {
	vec2 rain_uv=vec2(uv.x-lean*uv.y,uv.y)*cells;
	rain_uv.y-=TIME*fall_speed*cells.y;
	vec2 id=floor(rain_uv);
	vec2 f=fract(rain_uv);
	float h=rain_hash(id+seed);
	float h2=rain_hash(id+seed+vec2(17.7,9.1));
	float start=0.06+0.16*h2;
	float stroke_length=0.51+0.12*h2+0.14*pace;
	float along=(f.y-start)/stroke_length;
	// A faint trailing tip, a longer translucent body and soft bright head.
	float body=smoothstep(0.0,0.20,along)*(1.0-smoothstep(0.84,1.0,along));
	float profile=mix(0.44,1.0,smoothstep(0.20,0.84,along));
	float center=0.12+0.76*h2;
	float width=mix(0.021,0.035,near_layer)*mix(0.48,1.0,smoothstep(0.08,0.78,along));
	float aa=max(0.006,0.48*fwidth(rain_uv.x));
	float coverage=1.0-smoothstep(max(0.0,width-aa),width+aa,abs(f.x-center));
	return body*profile*coverage*step(1.0-density,h)*mix(0.68,1.0,h2);
}

void fragment() {
	float wind=0.075+pace*0.075;
	float far_rain=rain_layer(UV,vec2(68.0,13.0),1.15+pace*0.35,wind,0.15,0.0,7.3);
	float near_rain=rain_layer(UV+vec2(0.15,0.37),vec2(39.0,8.0),1.80+pace*0.55,wind*1.22,0.085,1.0,31.1);
	// Keep rain translucent and subtly cool, never a white opaque dot field.
	float alpha=clamp(far_rain*0.27+near_rain*0.39,0.0,0.48);
	COLOR=vec4(vec3(0.65,0.77,0.88),alpha);
}
