shader_type sky;
// Original CC0 photographic panorama. The legacy Golden Highway retains
// its original grading; the plain chase uses a calmer photographic dome.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform bool cinematic_daylight=false;
uniform float sun_azimuth=-1.10;
const float TAU_F=6.28318530718;
const float HALF_PI_F=1.57079632679;
// Measured brightest eight source texels centroid (1186,491) / 2048x1024.
const float SOURCE_SUN_U=1186.5/2048.0;
const float ALTITUDE_POWER=1.94;
// Tiny horizon-only silhouette layers. Angular periodic noise avoids
// seams, geometry streaming and fake obstacles; distant haze deliberately
// keeps the playable plane as the entire foreground. Static IBL.
float ridge_hash(float x,float period){
	return fract(sin(mod(x,period)*127.1+43.3)*43758.5453);
}
float ridge_noise(float x,float period){
	float i=floor(x);
	float f=fract(x);
	return mix(ridge_hash(i,period),ridge_hash(i+1.0,period),f*f*(3.0-2.0*f));
}
float distant_ridge(float a,float seed){
	float x=fract(a/TAU_F+seed);
	return 0.006+0.014*ridge_noise(x*11.0,11.0)+0.007*ridge_noise(x*31.0,31.0)+0.003*ridge_noise(x*83.0,83.0);
}
void sky() {
	if (!cinematic_daylight) {
		vec3 c=texture(panorama, SKY_COORDS).rgb;
		float horizon=smoothstep(-0.09,0.035,EYEDIR.y);
		vec3 amber=c*vec3(1.27,0.64,0.235)*0.69;
		COLOR=mix(vec3(0.047,0.041,0.039),amber/(1.0+amber*0.033),horizon);
	} else {
		// Lift the photographed low solar dome without tilting the horizon.
		// The same world azimuth and power law define the actual key light.
		float elevation=asin(clamp(EYEDIR.y,-1.0,1.0));
		float azimuth=length(EYEDIR.xz)>0.00001 ? atan(EYEDIR.x,EYEDIR.z) : sun_azimuth;
		float source_alt=HALF_PI_F*pow(clamp(elevation/HALF_PI_F,0.0,1.0),ALTITUDE_POWER);
		vec2 uv=vec2(fract(SOURCE_SUN_U+(azimuth-sun_azimuth)/TAU_F),0.5-source_alt/TAU_F*2.0);
		vec3 photo=max(texture(panorama,uv).rgb,vec3(0.0));
		float solar_alignment=0.5+0.5*cos(azimuth-sun_azimuth);
		float warm=exp(-max(elevation,0.0)*3.7)*pow(solar_alignment,2.4);
		// Avoid crushing blue/cloud detail or rendering a uniform orange bowl.
		vec3 grade=mix(vec3(0.88,0.80,0.65),vec3(1.23,0.86,0.46),0.22+warm*0.76);
		vec3 shaded=photo*grade*0.68;
		float luminance=dot(shaded,vec3(0.2126,0.7152,0.0722));
		// Preserve the photographed solar highlight, but a soft radiance
		// shoulder prevents a tiny saturated red pixel dominating the IBL.
		shaded=mix(shaded,vec3(luminance)*vec3(1.12,1.02,0.82),smoothstep(1.8,9.0,luminance)*0.68);
		shaded/=1.0+max(luminance-0.85,0.0)*0.075;
		// Distant asphalt merges into a soft neutral horizon. A very distant
		// atmospheric ridge is sky-only scenery, not a drivable boundary.
		vec3 horizon_color=mix(vec3(0.39,0.36,0.30),vec3(0.44,0.35,0.22),solar_alignment*0.46);
		float sky_weight=smoothstep(-0.018,0.060,elevation);
		vec3 ground_color=mix(vec3(0.07,0.075,0.084),horizon_color,smoothstep(-0.25,-0.012,elevation));
		vec3 result=mix(ground_color,shaded,sky_weight);
		// Two subtle mountain-haze layers only within 2 degrees of
		// horizon. Leave photographed clouds entirely intact above.
		if(elevation>0.0 && elevation<0.040){
			float far_ridge=distant_ridge(azimuth,0.21)+0.006;
			float near_ridge=distant_ridge(azimuth,0.68)*0.74;
			float far_mask=(1.0-smoothstep(far_ridge-0.0015,far_ridge+0.0015,elevation))*smoothstep(0.0,0.006,elevation);
			float near_mask=(1.0-smoothstep(near_ridge-0.0015,near_ridge+0.0015,elevation))*smoothstep(0.0,0.004,elevation);
			result=mix(result,horizon_color*0.91,far_mask*0.18);
			result=mix(result,horizon_color*0.77,near_mask*0.15);
		}
		COLOR=result;
	}
}
