extends SceneTree
# Actual HDRI import, scene configuration, unchanged resource during movement,
# and source exposure sample. No graphics window or claimed GPU performance.
const PATH:="res://assets/environment/citrus_orchard_road_puresky_2k.hdr"
const Main=preload("res://game/main.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()
func run()->void:
	check(FileAccess.get_sha256(PATH)=="b4e5f7d0e7ba17e53d42ee01d2cc5a215d5faea3c703b7911d5cf4fd39a7f541","original user HDR byte-for-byte")
	var source:=Image.load_from_file(ProjectSettings.globalize_path(PATH))
	check(source!=null and source.get_size()==Vector2i(2048,1024) and source.get_format()>=Image.FORMAT_RF,"2K HDR decoded with high dynamic range")
	var luminances:=PackedFloat32Array()
	for y in range(0,512,8):
		for x in range(0,2048,8):
			var c:=source.get_pixel(x,y)
			luminances.append(c.r*0.2126+c.g*0.7152+c.b*0.0722)
	luminances.sort()
	var median:=luminances[luminances.size()/2]
	var p95:=luminances[int(luminances.size()*0.95)]
	print("Source upper sky luminance median ",median," p95 ",p95," max ",luminances[-1])
	check(median>0.25 and p95>1.0 and luminances[-1]>2.0,"actual bright cloud and HDR sky values rather than black")
	var start:=Time.get_ticks_usec()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_physics_process(false);scene.set_process(false)
	print("Headless scene setup CPU ",(Time.get_ticks_usec()-start)/1000.0,"ms")
	var env:Environment=scene.city.env
	var sky:Sky=env.sky
	var mat:PanoramaSkyMaterial=sky.sky_material as PanoramaSkyMaterial
	check(env.background_mode==Environment.BG_SKY and mat!=null and mat.panorama!=null and mat.panorama.resource_path==PATH,"actual downloaded HDRI used as visible sky, not just reflection")
	check(env.ambient_light_source==Environment.AMBIENT_SOURCE_SKY and env.reflected_light_source==Environment.REFLECTION_SOURCE_SKY,"photographed sky used for ambient and reflected light")
	check(env.fog_sky_affect==0.0 and env.fog_density>0.0 and env.fog_density<0.007,"city atmosphere remains, photographed sky not fogged black")
	check(sky.radiance_size==Sky.RADIANCE_SIZE_128 and sky.process_mode==Sky.PROCESS_MODE_QUALITY,"bounded static radiance with no per-frame sky script")
	check(is_equal_approx(mat.energy_multiplier,0.82) and is_equal_approx(env.ambient_light_energy,0.64),"moderate exposure / ambient energy")
	var times:=PackedFloat64Array()
	for i in range(600):
		var before:=Time.get_ticks_usec()
		scene.city.update_atmosphere(Vector2(i*11.0,-i*7.0),1.0/60.0)
		times.append(float(Time.get_ticks_usec()-before)/1000.0)
	times.sort()
	print("Atmosphere update CPU p95 ",times[int(times.size()*0.95)],"ms max ",times[-1],"ms")
	check(env.sky==sky and sky.sky_material==mat and mat.panorama.resource_path==PATH and env.background_mode==Environment.BG_SKY and is_equal_approx(mat.energy_multiplier,0.82),"sky resource and exposure fixed through varied city districts")
	check(scene.game.squad.count_active()==22 and scene.game.player.sport and scene.game.damage_capture and not scene.game.mission,"original current chase remains active")
	print(checks," natural sky checks, ",failures," failures")
	quit(1 if failures else 0)
