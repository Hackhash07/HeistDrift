shader_type spatial;
render_mode cull_disabled;
uniform sampler2D source_asphalt : source_color, repeat_enable, filter_linear_mipmap;
uniform bool asphalt_asset = false;
varying vec2 ground;
void vertex() { ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float band(float d, float w) {
	return 1.0-smoothstep(w-0.025,w+0.045,abs(d));
}
void fragment() {
	vec2 cell=floor((ground+36.0)/72.0);
	vec2 rel=ground-cell*72.0;
	vec2 a=abs(rel);
	float cross_axis=max(a.x,a.y);
	float along=min(a.x,a.y);
	float lot=26.0;
	bool diagonal=false;
	bool circle=false;
	if (max(abs(cell.x),abs(cell.y))>1.0) {
		if (mod(cell.x-cell.y,7.0)==2.0) {lot=0.0;diagonal=true;}
		else if (mod(cell.x+cell.y*2.0,9.0)==3.0) {lot=9.0;circle=true;}
		else if (mod(cell.x,4.0)==2.0) lot=20.0;
		else if (mod(cell.y,5.0)==2.0) lot=29.0;
	}
	float edge=cross_axis-lot;
	float dist=length(ground-CAMERA_POSITION_WORLD.xz);
	vec3 asphalt=vec3(0.125,0.120,0.112);
	if (asphalt_asset) {
		vec3 detail=texture(source_asphalt,ground/2.1).rgb;
		float t=1.0-smoothstep(30.0,140.0,dist);
		asphalt *= mix(1.0,0.68+dot(detail,vec3(0.2126,0.7152,0.0722))*1.3,t);
	}
	float paint=band(cross_axis-36.0,0.11)*step(along,lot-1.0)*step(mod(along+3.0,7.0),3.8);
	float shoulder=band(edge-0.65,0.14)*step(along,lot-0.4)*step(0.1,lot);
	if (diagonal) {
		float d=abs(rel.x-rel.y)*0.70710678;
		paint=max(paint,band(d,0.11)*step(mod(rel.x+rel.y,9.0),4.0));
		shoulder=max(shoulder,band(d-6.5,0.13)*step(cross_axis,26.0));
	}
	if (circle) {
		float d=length(rel);
		paint=max(paint,band(d-21.0,0.11)*step(mod(atan(rel.y,rel.x)*10.0,3.14159),1.6));
		shoulder=max(shoulder,band(d-15.0,0.10)+band(d-25.0,0.10));
	}
	vec3 col=mix(asphalt,vec3(0.82,0.64,0.29),clamp(paint,0.0,1.0)*0.82);
	col=mix(col,vec3(0.82,0.80,0.71),clamp(shoulder,0.0,1.0)*0.85);
	// The flat ground beneath raised shoulders carries matching pale sand.
	if (lot>0.0 && edge<0.0) col=vec3(0.48,0.36,0.24);
	if (max(abs(ground.x),abs(ground.y))>4582.0) col=vec3(0.45,0.32,0.20);
	ALBEDO=col;
	ROUGHNESS=0.89;
	SPECULAR=0.22;
}
