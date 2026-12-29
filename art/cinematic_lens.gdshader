shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float pace : hint_range(0.0,1.0)=0.0;
uniform float focus_y=0.39;
void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 ray=uv-vec2(0.5,focus_y);
	// Keep car, pursuit cues and the central driving corridor sharp.
	float sides=smoothstep(0.24,0.51,abs(ray.x));
	float ground=smoothstep(0.52,0.94,uv.y);
	float edge=sides*(0.32+0.68*ground);
	vec2 offset=ray*(0.009*pace*edge);
	// Restrained distant-road heat shimmer: subpixel-height bands
	// just beneath the horizon. Camera centre stays sharp.
	float band = smoothstep(focus_y+0.012,focus_y+0.045,uv.y)*(1.0-smoothstep(focus_y+0.09,focus_y+0.16,uv.y));
	vec2 heat=vec2(sin(uv.y*103.0+sin(uv.x*19.0-TIME*1.11)*1.5+TIME*2.7),sin(uv.x*81.0+TIME*1.4))*0.00075*band*pace;
	uv=clamp(uv+heat,vec2(0.0),vec2(1.0));
	vec3 center=texture(screen_tex,uv).rgb;
	vec3 a=texture(screen_tex,clamp(uv+offset,vec2(0.0),vec2(1.0))).rgb;
	vec3 b=texture(screen_tex,clamp(uv-offset,vec2(0.0),vec2(1.0))).rgb;
	COLOR=vec4(mix(center,(a+2.0*center+b)*0.25,edge),1.0);
}
