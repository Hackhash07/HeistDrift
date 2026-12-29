shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;
// Original tinted dielectric glazing. Transparent enough to reveal the
// fitted cabin; real environment highlights, not a painted orange sky.
uniform vec3 tint : source_color = vec3(0.075,0.11,0.14);
uniform bool daylight = false;
uniform float damage = 0.0;
uniform vec4 panel_wear = vec4(0.0);
uniform mat4 body_inverse;
varying vec3 world_point;
void vertex(){
	world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	float nv=abs(dot(normalize(NORMAL),normalize(VIEW)));
	float fres=pow(1.0-nv,4.0);
	vec3 q=(body_inverse*vec4(world_point,1.0)).xyz;
	ALBEDO=tint;
	METALLIC=0.0;
	ROUGHNESS=0.105;
	SPECULAR=0.48;
	CLEARCOAT=0.22;
	CLEARCOAT_ROUGHNESS=0.09;
	ALPHA=0.39+0.37*fres;
	// A restrained, fixed local star fracture appears only after a severe
	// actually scored panel impact. It is a visual crack, not fragmentation.
	float side=abs(q.z)>0.59 ? (q.z<0.0 ? panel_wear.z : panel_wear.w): (q.x>0.0 ? panel_wear.x : panel_wear.y);
	float severity=smoothstep(0.45,0.94,side)*smoothstep(0.45,0.85,damage);
	vec2 uv=abs(q.z)>0.59 ? vec2(q.x+0.08,q.y-0.99) : vec2(q.z-0.23,q.y-0.97);
	float rr=length(uv);
	float ang=atan(uv.y,uv.x);
	float spokes=1.0-smoothstep(0.011,0.032,abs(sin(ang*4.0+rr*15.0)));
	float rings=1.0-smoothstep(0.0016,0.004,abs(fract(rr*9.0+0.12*sin(ang*7.0))-0.5)/9.0);
	float crack=clamp(spokes+rings*0.40,0.0,1.0)*(1.0-smoothstep(0.15,0.28,rr))*severity;
	ALBEDO=mix(ALBEDO,vec3(0.53,0.58,0.61),crack*0.72);
	ROUGHNESS=mix(ROUGHNESS,0.56,crack);
	ALPHA=min(0.92,ALPHA+crack*0.48);
}
