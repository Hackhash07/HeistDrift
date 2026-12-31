extends SceneTree
const Main=preload("res://game/main.gd")
const Block=preload("res://game/block.gd")
const Graph=preload("res://ai/road_graph.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const Car=preload("res://game/car.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()
func run()->void:
	var before:=Time.get_ticks_usec()
	var scene:Main=load("res://main.tscn").instantiate()
	# Retain the historical survival scenario; rival_chase tests the new default.
	scene.rival_enabled=false
	root.add_child(scene);scene.set_physics_process(false);scene.set_process(false)
	print("Plain asphalt scene CPU setup ",(Time.get_ticks_usec()-before)/1000.0,"ms")
	var g:=scene.game
	check(scene.plain_asphalt and g.plain_asphalt and Block.unbounded and not g.mission,"actual default is uninterrupted asphalt")
	check(scene.city.open_road_scene==null and scene.city.outside==null and scene.city.environment_pack==null and scene.city.surface is MeshInstance3D,"no shoulder, city, perimeter or scenery nodes")
	check(scene.rain.material==null and not scene.rain.visible and scene.spray==null and g.traffic==null and scene.commuters.is_empty(),"no weather, civilian simulation or background city")
	var no_parked:=true
	for unit in g.squad.cars:no_parked=no_parked and not unit.parked
	check(g.squad.count_active()==Squad.PLAIN_MOBILE and g.squad.mobile_count==Squad.PLAIN_MOBILE and g.squad.cars.size()==Squad.PLAIN_MOBILE and scene.backup.size()==Squad.PLAIN_MOBILE-1 and no_parked,"156 actual mobile cruisers, matching models, no parked or roadblock slots")
	check(scene.city.road.shader.resource_path.ends_with("plain_asphalt.gdshader") and scene.city.road.get_shader_parameter("asphalt_color") is Texture2D and scene.city.road.get_shader_parameter("asphalt_pbr") is Texture2D and not scene.city.road.shader.code.contains("stripe("),"downloaded actual dry asphalt color and packed normal/roughness/height, no painted lane code")
	check(not g.player.wet_road and g.player.surface_grip==1.0 and scene.sound.mix_levels(g)[7]==0.0,"dry grip and no rain audio")
	var clear:=true
	for x in [-6000,-72,0,72,6000]:
		for z in [-6000,-72,0,72,6000]:
			var a:=Vector2(x,z)
			var b:=a+Vector2(144.2,107.3)
			var route:=Graph.route(a,b,true)
			clear=clear and Block.curb(a,3.0,true).is_equal_approx(a) and Block.line_clear(a,b,3.0,true) and route.size()==1 and route[0].is_equal_approx(b)
	check(clear,"all former lot centers and old perimeter passable; direct routing")
	# Actual physical car drives through old barriers and former perimeter.
	var probe:=Car.new();probe.district=true;probe.sport=true
	probe.position=Vector2(4580,0);probe.heading=0.0;probe.velocity=Vector2(27,0)
	for i in 180:probe.drive(1.0,0,false,DT)
	check(probe.position.x>4650.0 and probe.damage==0.0 and probe.impact==0.0,"real car crosses old perimeter without damage")
	var pose:=g.squad.wave_pose(Vector2(0,0),Vector2.from_angle(0.84),0,0)
	check(pose.heading.dot(-Vector2.from_angle(0.84))>0.999 and pose.position.length()>550.0,"non-cardinal oncoming dispatch follows arbitrary travel direction")
	for scenario in range(2):
		scene.reset()
		g=scene.game
		var target_heading:=PI if scenario==0 else PI+0.70
		var seen:={}
		var genuine:=true
		var last_damage:=0.0
		var last_hits:=0
		var times:=PackedFloat64Array()
		for tick in 7200:
			var angle:=wrapf(target_heading-g.player.heading,-PI,PI)
			var steer:=clampf(angle*3.0,-1.0,1.0)
			var start:=Time.get_ticks_usec()
			g.step(1.0 if g.player.velocity.length()<27.0 else 0.0,steer,false,DT)
			scene.sync_world()
			times.append((Time.get_ticks_usec()-start)/1000.0)
			for i in g.squad.mobile_count:
				var c:=g.squad.cars[i]
				var d:=c.position-g.player.position
				if d.dot(g.player.forward())>8.0 and d.length()<150.0 and absf(d.cross(g.player.forward()))<22.0 and c.forward().dot(g.player.forward())< -0.60 and c.velocity.length()>4.0:seen[i]=true
			genuine=genuine and g.squad.police_damage>=last_damage and (g.squad.police_damage==last_damage or g.squad.damaging_hits>last_hits)
			last_damage=g.squad.police_damage;last_hits=g.squad.damaging_hits
			if tick%120==0:await process_frame
			if g.finished():break
		var safe:=true
		for e in g.squad.forward_dispatches:
			safe=safe and e.from.distance_to(e.player_position)>=550.0 and e.to.distance_to(e.player_position)>=550.0
		times.sort()
		print("Plain chase scenario ",scenario," elapsed ",g.elapsed," distance ",g.player.position.distance_to(Vector2(12,36))," opposing units ",seen.size()," dispatches ",g.squad.forward_dispatches.size()," hits ",g.squad.damaging_hits," damage ",g.squad.police_damage," CPU p95 ",times[int(times.size()*0.95)],"ms")
		check(g.elapsed>=7.0 and seen.size()>=2 and g.squad.count_active()==Squad.PLAIN_MOBILE,"opposing units actually approach arbitrary course, player has time to evade")
		check(safe and g.squad.forward_dispatches.size()>0 and genuine,"distant-only dispatch, real physical damage")
		check(not g.finished() or g.squad.police_damage>=1.0,"capture still only full police damage")
	# Skilled input fixture: reselect a direction only using nearby actual
	# police motion; player steering/throttle still use the real car model.
	scene.reset();g=scene.game
	var chosen:=PI
	var steering_changes:=0
	for tick in 7200:
		if tick%36==0:
			var best:=-INF
			var next_heading:=chosen
			for offset in [0.0,-0.38,0.38,-0.82,0.82,-1.25,1.25]:
				var heading:=g.player.heading+float(offset)
				var motion:=Vector2.from_angle(heading)*26.0
				var min_dist:=100.0
				for i in g.squad.mobile_count:
					var unit:=g.squad.cars[i]
					var d:=unit.position-g.player.position
					if d.length()>135.0:continue
					var rel:=unit.velocity-motion
					var closest:=clampf(-d.dot(rel)/maxf(rel.length_squared(),0.01),0.0,3.0)
					min_dist=minf(min_dist,(d+rel*closest).length())
				var score:=min_dist-absf(float(offset))*6.0
				if score>best:best=score;next_heading=heading
			if absf(wrapf(next_heading-chosen,-PI,PI))>0.15:steering_changes+=1
			chosen=next_heading
		var angle:=wrapf(chosen-g.player.heading,-PI,PI)
		g.step(1.0 if g.player.velocity.length()<28.0 else 0.0,clampf(angle*3.0,-1.0,1.0),false,DT)
		if tick%120==0:await process_frame
		if g.finished():break
	print("Reactive steering survival ",g.elapsed,"s, changes ",steering_changes," damage ",g.squad.police_damage," actual hits ",g.squad.damaging_hits)
	check(g.elapsed>=30.0 and steering_changes>=3,"reactive real steering has meaningful opportunity to evade")
	scene.reset();g=scene.game
	for tick in 7200:
		g.step(1.0 if tick<150 else -1.0 if g.player.velocity.length()>1.0 and g.player.velocity.dot(g.player.forward())>0.0 else 0.0,0.0,false,DT)
		if tick%120==0:await process_frame
		if g.finished():break
	print("Plain slow-driver capture ",g.elapsed,"s ",g.squad.police_damage," damage, ",g.squad.damaging_hits," hits")
	check(not g.finished() and g.pursuit.state!=Pursuit.CAUGHT and g.squad.police_damage==0.0 and g.player.damage==0.0 and g.elapsed>3.0,"slow driver survives police contact with infinite health")
	scene.reset()
	check(scene.game.plain_asphalt and scene.game.squad.police_damage==0.0 and scene.game.squad.count_active()==Squad.PLAIN_MOBILE,"restart stays open asphalt")
	print(checks," plain asphalt checks, ",failures," failures")
	quit(1 if failures else 0)
