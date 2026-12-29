extends SceneTree
## CPU/headless resource and policy verification, not a rendered image/FPS.
const City=preload("res://art/city.gd")
var passed:=0
var failed:=0
func ck(value:bool,label:String)->void:
	if value:passed+=1;print("PASS ",label)
	else:failed+=1;push_error(label)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var city:=City.new()
	city.road_only=true;city.plain_asphalt=true
	root.add_child(city)
	var mat:=city.env.sky.sky_material as ShaderMaterial
	ck(mat!=null and mat.get_shader_parameter("cinematic_daylight")==true,"plain scene uses cinematic photographic dome")
	var tex:=mat.get_shader_parameter("panorama") as Texture2D
	ck(tex!=null and tex.resource_path=="res://assets/environment/citrus_orchard_road_puresky_2k.hdr" and tex.get_width()==2048 and tex.get_height()==1024,"licensed actual 2K source, not replacement gradient")
	var dir:=City.daylight_sun_direction()
	var az:=atan2(dir.x,dir.z)
	var elevation:=asin(dir.y)
	var source_alt:=PI/2.0*pow(elevation/(PI/2.0),City.SKY_ALTITUDE_POWER)
	var uv:=Vector2(fposmod(1186.5/2048.0+(az-City.SUN_AZIMUTH)/TAU,1.0),0.5-source_alt/PI)
	var source_xy:=uv*Vector2(2048,1024)
	print("solar world direction ",dir," azimuth ",rad_to_deg(az)," elevation ",rad_to_deg(elevation)," texture center ",source_xy)
	ck(source_xy.distance_to(Vector2(1186.5,491.5))<0.1,"sky mapping samples measured solar centroid")
	ck((-city.moon.basis.z).dot(-dir)>0.99999 and rad_to_deg(elevation)>16.0 and rad_to_deg(elevation)<19.0,"directional key aligns with lifted visible photographed sun")
	ck(city.env.fog_enabled and city.env.fog_density>=0.002 and city.env.fog_density<=0.003 and city.env.fog_sky_affect==0.0,"gentle distance haze without hiding clouds")
	ck(city.env.ambient_light_energy>=0.55 and city.env.ambient_light_energy<=0.7 and city.moon.light_energy>=1.1 and city.moon.light_energy<=1.4,"balanced road exposure parameters")
	ck(city.env.reflected_light_source==Environment.REFLECTION_SOURCE_SKY and city.env.sky.process_mode==Sky.PROCESS_MODE_QUALITY and city.env.sky.radiance_size==Sky.RADIANCE_SIZE_128,"static 128px photographic radiance and IBL")
	ck(city.moon.shadow_enabled and city.moon.shadow_bias<=0.1 and city.moon.shadow_normal_bias<=0.8,"grounded key shadow settings")
	city.configure_daylight_quality(true)
	ck(city.moon.directional_shadow_max_distance==42.0 and city.moon.directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL and not city.env.ssao_enabled and not city.env.ssil_enabled and not city.env.ssr_enabled and city.moon.light_angular_distance==0.0,"bounded mobile shadow, no unsupported costly AO")
	city.configure_daylight_quality(false)
	var high:=OS.get_cmdline_user_args().has("--cinematic") and RenderingServer.get_current_rendering_method()=="forward_plus" and not OS.has_feature("web") and not OS.has_feature("mobile")
	ck(city.moon.directional_shadow_max_distance==(100.0 if high else 68.0) and city.moon.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and city.env.ssao_enabled==high,"desktop policy gates optional native AO")
	ck(city.env.ssil_enabled==high and city.env.ssr_enabled==high and city.env.ssr_max_steps==24 and city.road.get_shader_parameter("high_detail")==high,"dynamic visible-scene bounce and reflections only in optional Forward+ quality mode")
	ck(city.dry_terrain!=null and city.open_road_scene==null and city.environment_pack==null and city.outside==null,"no added scenery geometry")
	city.free()
	var legacy:=City.new()
	legacy.road_only=true;legacy.plain_asphalt=false
	root.add_child(legacy)
	var legacy_mat:=legacy.env.sky.sky_material as ShaderMaterial
	ck(legacy_mat.get_shader_parameter("cinematic_daylight")==false and legacy.moon.light_color==Color("ffdb9d") and is_equal_approx(legacy.moon.light_energy,1.35),"golden highway retains prior sky and light")
	legacy.free()
	print("CINEMATIC DAYLIGHT ",passed," passed, ",failed," failed; method=",RenderingServer.get_current_rendering_method(),"; no rendered validation")
	quit(1 if failed else 0)
