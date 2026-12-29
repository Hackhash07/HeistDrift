extends SceneTree

const Main=preload("res://game/main.gd")
const Metro=preload("res://game/metro.gd")
const Car=preload("res://game/car.gd")
const Traffic=preload("res://game/traffic.gd")
const Block=preload("res://game/block.gd")
const Outskirts=preload("res://art/outskirts.gd")
const Lap=preload("res://tests/metro_lap.gd")
const Run=preload("res://game/run.gd")
const Hud=preload("res://game/hud.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func _initialize()->void:
	run.call_deferred()

func single_traffic()->Traffic:
	var flow:=Traffic.new()
	flow.cars.resize(1)
	return flow

func run()->void:
	Metro.enabled=true
	Metro.build()
	var rect:=Rect2(0,0,100,100)
	var segment:=Hud.clip_map_segment(Vector2(20,20),Vector2(160,90),rect)
	check(segment.size()==2 and segment[0]==Vector2(20,20) and is_equal_approx(segment[1].x,100.0) and is_equal_approx(segment[1].y,60.0),"minimap line clipped along actual direction")
	check(Hud.clip_map_segment(Vector2(-20,-10),Vector2(-5,100),rect).is_empty(),"off-map line not drawn")
	check(Hud.atlas_position(Vector2(Metro.LIMIT,-Metro.LIMIT),Vector2(500,500),400.0).is_equal_approx(Vector2(900,100)),"whole-city atlas maps logical boundary exactly")
	var asphalt:=Car.new()
	asphalt.district=true
	asphalt.wet_road=true
	var positions:=[Vector2(12,36),Vector2(144,0),Vector2(231,0),Vector2(168,72)]
	var grips:Array[float]=[]
	var names:Array[String]=[]
	for p in positions:
		asphalt.position=p
		grips.append(asphalt.wet_grip(0.0))
		names.append(asphalt.surface_name)
	print("Same-speed surface grip ",names," ",grips)
	check(names==["ASPHALT","PATCHED","POLISHED","COARSE"],"surface zones match Metro road recipes")
	check(grips[2]<grips[1] and grips[1]<grips[0] and grips[0]<grips[3],"bounded distinct wet surface coefficients")

	var flow:=single_traffic()
	var civilian:=flow.cars[0]
	var runner:=Car.new()
	runner.position=Vector2(310,150)
	civilian.position=Vector2(195,0)
	civilian.heading=0.0
	civilian.velocity=Vector2(9,0)
	flow.directions[0]=Vector2.RIGHT
	var start:=civilian.position
	var travel:=0.0
	var clear:=true
	for i in range(720):
		var before:=civilian.position
		flow.step(runner,[],DT)
		travel+=civilian.position.distance_to(before)
		for axle in [-Car.AXLE,Car.AXLE]:
			var p:Vector2=civilian.position+civilian.forward()*float(axle)
			clear=clear and p.distance_to(Block.curb(p,Car.RADIUS,true))<0.4
	print("Civilian circle detour: replan ",flow.replans[0]," travel ",travel," displacement ",civilian.position.distance_to(start)," clear ",clear)
	check(flow.replans[0]>0 and travel>25.0 and civilian.position.distance_to(start)>18.0,"civilian selects road route rather than remaining stuck at round lot")
	check(clear,"civilian capsule stays near legal road bounds")
	flow=single_traffic();civilian=flow.cars[0]
	civilian.position=Vector2(0,36);civilian.heading=0.0;civilian.velocity=Vector2(10,0)
	flow.directions[0]=Vector2.RIGHT
	runner.position=Vector2(0,108)
	var barrier:=Car.new();barrier.position=Vector2(15,36);barrier.parked=true;barrier.district=true
	var anchor:=barrier.position
	var saw_yield:=false
	for i in range(120):
		flow.step(runner,[barrier],DT)
		saw_yield=saw_yield or flow.yielding>0
	check(saw_yield and civilian.velocity.length()<0.1 and barrier.position==anchor,"civilian yields to police without pushing parked car")
	for i in range(180): flow.step(runner,[],DT)
	check(civilian.velocity.length()>5.0,"civilian resumes when path clears")

	# Optional geometry import and chunk cache: no renderer or foreground window.
	var outside:=Outskirts.new()
	root.add_child(outside)
	outside.around(Vector2.ZERO)
	var initial:=outside.built
	check(outside.drone_placements==0 and outside.drone_shells.is_empty(),"default city does not load optional asset")
	var worst:=0
	var samples:=0
	var start_us:=Time.get_ticks_usec()
	for i in range(1,21):
		outside.around(Vector2(i*72.0,0))
		worst=maxi(worst,outside.last_built)
		samples+=outside.last_built
		await process_frame
	var elapsed_us:=Time.get_ticks_usec()-start_us
	print("Chunk stream initial ",initial," new across 20 crossings ",samples," max new ",worst," live ",outside.peak_live," cache meshes ",outside.mesh_cache.size()," wall ms ",elapsed_us/1000.0)
	check(initial>0 and outside.peak_live<=16 and worst<=4,"bounded incremental cardinal chunk streaming")
	# Five seeded landscape palettes add distinct shared primitive finishes
	# (old single-theme cache budget 35). Keep the cache bounded and also
	# verify the same resource objects are reused when revisiting exact cells.
	var cached:=outside.mesh_cache.duplicate()
	for i in range(19,-1,-1):
		outside.around(Vector2(i*72.0,0))
		await process_frame
	var identical:=outside.mesh_cache.size()==cached.size()
	for key in cached:
		identical=identical and outside.mesh_cache.get(key)==cached[key]
	print("Regional shared mesh cache ",cached.size()," after reverse traversal ",outside.mesh_cache.size()," same resources ",identical)
	check(samples<20*initial and cached.size()<=64 and identical,"bounded new palette variants, actual cache reuse and incremental rebuilds")
	outside.queue_free()
	await process_frame
	var preview:=Outskirts.new()
	preview.drone_preview_enabled=true
	root.add_child(preview)
	preview.around(Vector2.ZERO)
	print("Drone optional imported shells ",preview.drone_shells.size()," placed ",preview.drone_placements," footprint violations ",preview.drone_violations)
	check(preview.drone_shells.size()==5 and preview.drone_placements==5,"actual Godot import and optional building inclusion")
	check(preview.drone_violations==0,"all imported shells fit inside pre-existing blocked lots")
	preview.set_drone_preview(false)
	check(preview.find_children("DroneCity_*","MeshInstance3D",true,false).is_empty(),"optional skyline toggle restores original procedural lots")
	preview.set_drone_preview(true)
	check(preview.find_children("DroneCity_*","MeshInstance3D",true,false).size()==5,"optional skyline toggle re-instantiates all five building shells")
	preview.queue_free()
	await process_frame

	# Native scene connection + 8th rain PCM. CPU timing is not render FPS.
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.reset(true)
	scene.set_physics_process(false)
	scene.set_process(false)
	check(scene.commuters.size()==12 and scene.commuters[0].wheels.size()==4,"twelve commuter models have independent four-wheel assemblies")
	scene.game.police.damage=0.37
	scene.police.sync(scene.game.police,0.5)
	check(is_equal_approx(scene.police.body_finish.get_shader_parameter("damage"),0.37),"police scarring shader receives actual damage")
	scene.game.player.position=Vector2(600,600)
	scene.sync_world()
	check(scene.city.road.get_shader_parameter("patrol").x>Metro.LIMIT,"inactive police light shadow sentinel is outside huge city")
	scene.reset(true)
	var preview_requested:=OS.get_cmdline_user_args().has("--drone-city-preview")
	check(scene.hud.drone_preview==preview_requested and scene.city.outside.drone_preview_enabled==preview_requested,"full scene honors optional skyline mode")
	print("Full scene Drone preview mode ",scene.hud.drone_preview)
	var rain:=scene.sound.waveform(7)
	var peak:=0
	for i in range(0,rain.data.size(),2): peak=maxi(peak,absi(rain.data.decode_s16(i)))
	print("Rain PCM peak ",peak," bytes ",rain.data.size())
	check(peak>500 and peak<32767 and scene.sound.mix_levels(scene.game).size()==8,"original nonclipping rain audio PCM and eight-layer mix")
	var lap:=Lap.new()
	var times:=PackedFloat64Array()
	var visible_models:=0
	for tick in range(3000):
		var before:=Time.get_ticks_usec()
		var u:=lap.input_for(scene.game)
		scene.game.step(u.x,u.y,false,DT)
		scene.sync_world()
		times.append((Time.get_ticks_usec()-before)/1000.0)
		var shown:=0
		for node in scene.backup: shown+=int(node.visible)
		visible_models=maxi(visible_models,shown)
		if tick%50==0: await process_frame
		if scene.game.finished(): break
	times.sort()
	var n:=times.size()
	print("Full Metro CPU tick+sync: ",n," ticks, p50 ",times[n>>1]," ms, p95 ",times[ceili(0.95*n)-1]," ms, max ",times[-1]," ms; delivery ",scene.game.stage," at ",scene.game.elapsed," s")
	check(scene.game.stage==Run.DELIVERED and scene.game.squad.count_active()==22,"loaded full default Metro scene completes sustained pursuit to delivery")
	check(visible_models>0,"active police scene model visibility wired")
	print("%d metro system checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
