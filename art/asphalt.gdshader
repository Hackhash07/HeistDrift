shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://art/facade.gdshaderinc"
uniform float middle = 36.0;
uniform float inner_edge = 26.0;
uniform float outer_edge = 46.0;
uniform vec4 runner;
uniform vec4 patrol;
uniform vec4 patrol_1 = vec4(100000.0,100000.0,1.0,0.0);
uniform vec4 patrol_2 = vec4(100000.0,100000.0,1.0,0.0);
uniform vec4 patrol_3 = vec4(100000.0,100000.0,1.0,0.0);
uniform float pulse;
uniform bool metro = false;
uniform vec3 district_hue = vec3(1.0);
uniform bool asphalt_asset = false;
uniform sampler2D source_asphalt : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D source_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool alert = true;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float stripe(float d, float half_width) {
	return 1.0 - smoothstep(half_width - 0.035, half_width + 0.035, abs(d));
}

vec3 car_light(vec4 car, vec2 p, vec3 color) {
	vec2 diff = p - car.xy;
	if (dot(diff,diff)>900.0) return vec3(0.0);
	float x = dot(diff, car.zw);
	float y = dot(diff, vec2(-car.w, car.z));
	float lit = smoothstep(1.9, 2.4, x) * (1.0 - smoothstep(2.4, 13.0, x));
	lit *= 1.0 - smoothstep(0.15, 0.9 + max(x, 0.0)*0.24, abs(abs(y) - 0.78));
	float aura = exp(-0.16*x*x - 0.4*y*y);
	return vec3(0.24, 0.41, 0.61)*lit + color*aura
		+ vec3(0.58, 0.013, 0.024)*exp(-0.8*(x+2.7)*(x+2.7) - y*y*0.5);
}

float shadow_distance(vec4 car,vec2 p) {
	vec2 diff=p-car.xy;
	if (dot(diff,diff)>36.0) return 6.0;
	vec2 offset=abs(diff*mat2(car.zw,vec2(-car.w,car.z)));
	return length(max(offset-vec2(1.78,0.81),vec2(0.0)));
}

void fragment() {
	vec2 p = ground;
	vec2 a = abs(mod(p+36.0,72.0)-36.0);
	float across = max(a.x, a.y);
	float along = min(a.x, a.y);
	float grain = mix(0.5,hash21(floor(p*44.0)),1.0-smoothstep(5.0,28.0,length(p-CAMERA_POSITION_WORLD.xz)));
	float ripples = noise2d(p*vec2(3.0, 14.0)) + noise2d(p*vec2(1.4, 4.0));
	float local_pool = 0.5+0.5*sin(p.x*0.083+sin(p.y*0.059)*2.1);
	float wet = smoothstep(0.24, 0.80, noise2d(p*0.65)*0.30 + noise2d(p*0.18)*0.36 + local_pool*0.34);
	vec3 base = mix(vec3(0.018, 0.03, 0.062), vec3(0.006, 0.010, 0.024), wet);
	base *= (0.73 + 0.48*grain)*district_hue;
	if (asphalt_asset && length(p-CAMERA_POSITION_WORLD.xz)<95.0) {
		// Measured 2.1m CC0 road texture tile, gently modulates the existing
		// night road. Keep analytic lane paint and wet reflections intact.
		vec3 aggregate = texture(source_asphalt,p/2.1).rgb;
		float luma = dot(aggregate,vec3(0.2126,0.7152,0.0722));
		float close = 1.0-smoothstep(18.0,95.0,length(p-CAMERA_POSITION_WORLD.xz));
		base *= mix(1.0,0.77+0.65*luma,0.58*close);
		vec2 texnormal = texture(source_normal,p/2.1).rg-0.5;
		ripples += dot(texnormal,vec2(0.35,0.60))*close;
	}
	float paint = stripe(across - middle, 0.085)*step(along,20.8);
	paint += stripe(across - inner_edge - 0.65,0.087) + stripe(across - middle + 4.9,0.075)*stripe(mod(along+3.0,6.0)-3.0,1.45)*step(along,20.8);
	paint += stripe(along - 24.0,1.65)*stripe(mod(across,1.55)-0.775,0.41)*stripe(across-middle,8.2);
	paint += stripe(along - 21.0,0.16)*stripe(across-middle,8.2);
	if (metro) {
		vec2 cell=floor((p+36.0)/72.0);
		vec2 rel=p-cell*72.0;
		if(max(abs(cell.x),abs(cell.y))>1.0){
			if(mod(cell.x-cell.y,7.0)==2.0){
				float d=abs(rel.x-rel.y)*0.7071;
				paint=max(paint,stripe(d-6.5,0.12)+stripe(d,0.08)*step(mod(rel.x+rel.y,8.0),4.0));
				base*=1.0+0.55*step(d,7.0);
				wet=mix(wet,min(1.0,wet+0.13),1.0-smoothstep(6.6,7.1,d));
			} else if(mod(cell.x+cell.y*2.0,9.0)==3.0){
				float d=length(rel);
				paint=stripe(d-15.0,0.15)+stripe(d-22.0,0.11)*step(mod(atan(rel.y,rel.x)*12.0,3.14159),1.6);
				float ring_surface=smoothstep(10.0,11.0,d)*(1.0-smoothstep(25.0,26.0,d));
				wet=mix(wet,min(1.0,wet+0.22),ring_surface);
				base=mix(base,base*0.65,ring_surface);
			} else if(mod(cell.x,4.0)==2.0){
				paint+=stripe(across-21.0,0.13);
				base*=0.92+0.18*grain;
				wet*=0.9;
			}
		}
	}
	base += vec3(0.16,0.19,0.24)*paint*(0.55+grain*0.45);

	// Intersect the mirrored eye ray with the nearby street walls. Distort
	// the reflected shop windows by high-frequency puddle normals.
	vec2 eye = CAMERA_POSITION_WORLD.xz;
	vec2 ray = normalize(p-eye+vec2(0.00001));
	float slope = CAMERA_POSITION_WORLD.y / max(length(p-eye),0.15);
	vec2 tile = floor((p+36.0)/72.0)*72.0;
	vec2 dist = vec2(999.0);
	vec2 local = p - tile;
	for (int axis=0; axis<2; axis++) {
		float side = sign(ray[axis]);
		float wall = side*local[axis]<-23.9 ? -24.0 : 48.0;
		dist[axis] = (wall - local[axis]*side)/max(0.0001, abs(ray[axis]));
	}
	float depth = min(dist.x,dist.y);
	float warp = (ripples-1.0)*0.20 + (grain-0.5)*0.035;
	vec2 mirrored = p+ray*depth;
	vec3 sample_at = vec3(mirrored.x, depth*slope, mirrored.y);
	sample_at += vec3(-ray.y, 2.0, ray.x)*warp*min(depth*0.3,3.0);
	vec3 reflected = facade(sample_at,dist.x<dist.y);
	float blur = 0.06+0.40*wet+0.09*ripples;
	vec3 sheen = reflected*blur*(1.0-smoothstep(32.0,68.0,depth))*0.61;
	vec2 lamp = vec2(along-18.0+warp,across-28.5);
	sheen += vec3(0.28,0.16,0.095)*exp(-dot(lamp,lamp)*0.065);
	sheen += car_light(runner,p,vec3(0.01,0.36,0.46));
	if (alert) {
	sheen += car_light(patrol,p,mix(vec3(0.0,0.21,2.2),vec3(1.9,0.01,0.045),pulse));
	sheen += car_light(patrol_1,p,mix(vec3(0.0,0.21,2.2),vec3(1.9,0.01,0.045),1.0-pulse));
	sheen += car_light(patrol_2,p,mix(vec3(0.0,0.21,2.2),vec3(1.9,0.01,0.045),pulse));
	sheen += car_light(patrol_3,p,mix(vec3(0.0,0.21,2.2),vec3(1.9,0.01,0.045),1.0-pulse));
	}
	float under = min(shadow_distance(runner,p),shadow_distance(patrol,p));
	under=min(under,shadow_distance(patrol_1,p));
	under=min(under,shadow_distance(patrol_2,p));
	under=min(under,shadow_distance(patrol_3,p));
	ALBEDO = (base*0.71 + sheen*(0.45+0.31*ripples))*(0.025+0.975*smoothstep(0.22,1.01,under));
}
