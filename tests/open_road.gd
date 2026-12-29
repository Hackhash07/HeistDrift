extends SceneTree
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,description:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",description)
func _initialize()->void: run.call_deferred()
func run()->void:
	var start:=Time.get_ticks_usec()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	print("Default open road scene setup CPU ",(Time.get_ticks_usec()-start)/1000.0,"ms")
	var g:=scene.game
	check(scene.road_only and scene.city.road_only and g.road_only and g.damage_capture and not g.mission,"actual default is dry road-only damage pursuit")
	check(scene.city.outside==null and scene.city.environment_pack==null and scene.city.architecture_counts.reduce(func(a,b):return a+b,0)==0,"no building, river, vegetation or city meshes instantiated")
	check(scene.commuters.is_empty() and g.squad.traffic_cars.is_empty() and not scene.hud.drone_preview,"only player and police, no civilian traffic")
	check(not scene.rain.visible and scene.rain.material==null and scene.spray==null,"no rain material or spray particles")
	check(not g.player.wet_road and is_equal_approx(g.player.surface_grip,1.0) and g.squad.cars.all(func(c):return not c.wet_road),"dry physics player and every cruiser")
	check(scene.sound.mix_levels(g)[7]==0.0,"rain ambience is silent")
	var sky:=scene.city.env.sky.sky_material as ShaderMaterial
	check(scene.city.env.background_mode==Environment.BG_SKY and sky.get_shader_parameter("panorama").resource_path.ends_with("citrus_orchard_road_puresky_2k.hdr") and scene.city.moon.light_energy>=1.0,"warm daylight panorama and directional light")
	check(scene.city.road.shader.resource_path.ends_with("dry_road.gdshader") and scene.player.finishes["carbodymat"].get_shader_parameter("daylight"),"dry asphalt and actual source car daylight paint")
	var road=scene.city.open_road_scene
	check(road.live_cells.size()>0 and road.live_cells.size()<=289 and road.perimeter.get_child_count()==4,"bounded plain shoulder geometry, visible perimeter")
	var legal:=true
	for p in [Vector2(12,36),Vector2(3000,36),Vector2(-4480,-4400),Vector2(4480,4400)]:
		road.around(p)
		for cell in road.live_cells:
			legal=legal and Metro.half_width(cell)>0.0 and Block.curb(Vector2(cell)*72.0,1.19,true)!=Vector2(cell)*72.0
	check(legal,"raised shoulders match actual blocked lots and no collision on cut-through cells")
	check(Pursuit.sees(Vector2(-36,0),Vector2.RIGHT,Vector2(36,0),true,80.0,true) and not Pursuit.sees(Vector2(-36,0),Vector2.RIGHT,Vector2(36,0),true,80.0),"short clear view over low shoulder unlike old buildings")
	check(g.squad.open_road and not g.squad.occluded_dispatch_allowed and not g.squad.pressure_hidden(Vector2.ZERO,Vector2(300,0),150.0),"no teleport justified by removed buildings")
	var times:=PackedFloat64Array()
	var encounters:={}
	var maximum_gap:=0.0
	var gap:=0.0
	var hit_monotonic:=true
	var last_damage:=0.0
	var last_hits:=0
	for tick in 7200:
		var before:=Time.get_ticks_usec()
		# Actual straight westbound open road, no teleports or fabricated damage.
		var target:=Vector2(-4300,36)
		var angle:=g.player.forward().angle_to(target-g.player.position)
		g.step(1.0 if g.player.velocity.length()<27.0 else 0.0,clampf(angle*3.0,-1.0,1.0),false,DT)
		scene.sync_world()
		times.append((Time.get_ticks_usec()-before)/1000.0)
		var front:=false
		for i in Squad.MOBILE:
			var c:=g.squad.cars[i]
			var d:=c.position-g.player.position
			if d.dot(g.player.forward())>8.0 and d.length()<140.0 and absf(d.cross(g.player.forward()))<13.0 and c.forward().dot(g.player.forward())< -0.65 and c.velocity.length()>4.0:
				front=true;encounters[i]=true
		if front:gap=0.0
		else:gap+=DT;maximum_gap=maxf(gap,maximum_gap)
		hit_monotonic=hit_monotonic and g.squad.police_damage>=last_damage and (g.squad.police_damage==last_damage or g.squad.damaging_hits>last_hits)
		last_damage=g.squad.police_damage;last_hits=g.squad.damaging_hits
		if tick%120==0:await process_frame
		if g.finished():break
	times.sort()
	var safe:=true
	for e in g.squad.forward_dispatches:
		safe=safe and e.from.distance_to(e.player_position)>=550.0 and e.to.distance_to(e.player_position)>=550.0
	print("Dry chase ",g.elapsed,"s distance ",g.player.position.distance_to(Vector2(12,36)),"m dispatches ",g.squad.forward_dispatches.size()," actual opposing units ",encounters.size()," max no front encounter ",maximum_gap," damage ",g.squad.police_damage," hits ",g.squad.damaging_hits," headless tick+sync p95 ",times[int(times.size()*0.95)],"ms")
	check(g.elapsed>=7.0 and encounters.size()>=2 and g.squad.count_active()==22,"real police converge and player gets time to drive")
	check(safe and g.squad.forward_dispatches.size()>0 and hit_monotonic,"all redeployments beyond 550m and only genuine hits add capture damage")
	check(not g.finished() or g.squad.police_damage>=1.0,"capture still requires full police damage")
	scene.reset()
	check(scene.game.road_only and scene.game.squad.count_active()==22 and scene.game.squad.police_damage==0.0 and not scene.game.started,"restart remains dry road only")
	# A braking/stationary player should be catchable by genuine collisions,
	# never because the hold/contact timer alone elapsed.
	g=scene.game
	for tick in 7200:
		g.step(1.0 if tick<150 else -1.0 if g.player.velocity.length()>1.0 and g.player.velocity.dot(g.player.forward())>0.0 else 0.0,0.0,false,DT)
		if tick%120==0:await process_frame
		if g.finished():break
	print("Dry slow-driver capture trial ",g.elapsed,"s damage ",g.squad.police_damage," actual hits ",g.squad.damaging_hits," state ",g.pursuit.state)
	check(g.finished() and g.pursuit.state==Pursuit.CAUGHT and g.squad.police_damage==1.0 and g.squad.damaging_hits>0 and g.elapsed>3.0,"slow driver caught by actual full damage; not instant surrounding")
	print(checks," open road checks, ",failures," failures")
	quit(1 if failures else 0)
