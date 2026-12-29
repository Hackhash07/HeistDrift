extends SceneTree
# Reproduces the user's escaped-car complaint with a synthetic far start,
# then only genuine steering, braking and handbrake inputs for 120 seconds.
# This tests the actual full scene; no foreground window or forced hits.
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Squad=preload("res://ai/squad.gd")
const Layout=preload("res://art/district_layout.gd")
const Hud=preload("res://game/hud.gd")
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
	Metro.enabled=true
	Metro.build()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	var g:=scene.game
	check(g.damage_capture and g.squad.pressure_director,"actual playable entry enables persistent director and damage-only capture")
	# Only initial escaped-state fixture placement, never gameplay teleport.
	g.player.position=Vector2(1450,36)
	g.player.heading=0.0
	g.player.velocity=Vector2(23,0)
	g.player.last_velocity=g.player.velocity
	g.started=true
	scene.sync_world()
	var initial:=Hud.mobile_metrics(g)
	check(initial.nearby==0 and initial.nearest>500,"HUD truthfully reports no mobile police nearby at distant start")
	var pts:Array[Vector2]=[Vector2(1764,36),Vector2(1764,-180),Vector2(2124,-180),Vector2(2124,108),Vector2(2412,108),Vector2(2412,-252),Vector2(2772,-252),Vector2(2772,324),Vector2(3060,324),Vector2(3060,-396)]
	var leg:=0
	var window:=0.0
	var near_gap:=0.0
	var max_near_gap:=0.0
	var sight_gap:=0.0
	var max_sight_gap:=0.0
	var first_near:=-1.0
	var first_sight:=-1.0
	var first_hit:=-1.0
	var drift_ticks:=0
	var brake_ticks:=0
	var near_ticks:=0
	var visible_ticks:=0
	var mobile_seen:={}
	var police_sight_ticks:=0
	var closest:=INF
	var honest:=true
	var last_damage:=0.0
	var last_hits:=0
	var times:=PackedFloat64Array()
	for tick in 7200:
		var car:=g.player
		if car.position.distance_to(pts[leg])<14.0 and leg<pts.size()-1:
			leg+=1
			window=0.22
		var angle:=car.forward().angle_to(pts[leg]-car.position)
		var target:=26.0 if absf(angle)<0.30 else 14.0
		var handbrake:=window>0.0 and absf(angle)>0.35 and car.velocity.length()>12.0
		window=maxf(0.0,window-DT)
		var throttle:=1.0 if car.velocity.length()<target else (-1.0 if car.velocity.length()>target+2.0 else 0.0)
		var time_before:=Time.get_ticks_usec()
		g.step(throttle,clampf(angle*4.0,-1,1),handbrake,DT)
		scene.sync_world()
		times.append((Time.get_ticks_usec()-time_before)/1000.0)
		drift_ticks+=int(car.sliding)
		brake_ticks+=int(car.braking)
		police_sight_ticks+=int(g.squad.seen_count>0)
		var nearest:=INF
		var near_count:=0
		var seen:=false
		for i in Squad.MOBILE:
			var unit:=g.squad.cars[i]
			if not g.squad.active[i]:continue
			var gap:=unit.position.distance_to(car.position)
			nearest=minf(nearest,gap)
			if gap<=200.0:near_count+=1
			var model_visible:=scene.police.visible if i==0 else scene.backup[i-1].visible
			if gap<140.0 and model_visible and Block.line_clear(car.position,unit.position,0.0,true):
				seen=true
				mobile_seen[i]=true
		closest=minf(closest,nearest)
		var ui:=Hud.mobile_metrics(g)
		honest=honest and ui.nearby==near_count and is_equal_approx(ui.nearest,nearest)
		honest=honest and g.squad.police_damage>=last_damage and (g.squad.police_damage==last_damage or g.squad.damaging_hits>last_hits)
		last_damage=g.squad.police_damage
		last_hits=g.squad.damaging_hits
		if nearest<200.0:
			near_ticks+=1
			if first_near<0:first_near=g.elapsed
			near_gap=0.0
		else:
			near_gap+=DT
			max_near_gap=maxf(max_near_gap,near_gap)
		if seen:
			visible_ticks+=1
			if first_sight<0:first_sight=g.elapsed
			sight_gap=0.0
		else:
			sight_gap+=DT
			max_sight_gap=maxf(max_sight_gap,sight_gap)
		if first_hit<0.0 and g.squad.police_damage>0:first_hit=g.elapsed
		if tick%120==0:await process_frame
		if g.finished():break
	times.sort()
	print("Distant escape fixture: ",g.elapsed,"s legs ",leg," drift ",drift_ticks*DT,"s brake ",brake_ticks*DT,"s damage ",g.squad.police_damage," hits ",g.squad.damaging_hits," state ",g.pursuit.state)
	print("First mobile <200m ",first_near,"s first enabled LOS <140m ",first_sight,"s first hit ",first_hit,"s; maximum no mobile <200m ",max_near_gap,"s maximum no LOS <140m ",max_sight_gap,"s; near time ",near_ticks*DT,"s LOS time ",visible_ticks*DT,"s unique visible ",mobile_seen.size()," closest ",closest,"m dispatch ",g.squad.forward_dispatches.size()," CPU tick+sync p95 ",times[ceili(times.size()*0.95)-1]," ms max ",times[-1]," ms")
	check(first_near>=0 and first_near<=20.0 and max_near_gap<=28.0,"far escape re-engages quickly instead of 50s without a nearby cruiser")
	check(first_sight>=0 and first_sight<=40.0 and visible_ticks*DT>=20.0 and mobile_seen.size()>=4,"actual scene-visible enabled police with unobstructed sight recurs, not just dispatch counts")
	check(closest<30.0 and police_sight_ticks>0,"actual pressure and a genuine sight witness")
	check(g.elapsed>=30.0 and leg>=2 and drift_ticks>0 and brake_ticks>0,"real drift/brake driver has opportunity to evade rather than instant defeat")
	check(honest and (not g.finished() or g.squad.police_damage>=Squad.DAMAGE_CAP),"HUD counts only physical mobile cars; no forced damage/capture")
	check(g.squad.count_active()==22 and scene.game.stage==Run.HUNT,"fleet, roadblocks and endless chase preserved")
	# Actual region ambience switches with the same seeded classifier. It
	# never increases fog density or lowers the directional/ambient energy.
	var themes:={}
	for x in range(-20,21):
		for y in range(-20,21):
			var cell:=Vector2i(x,y)
			var kind:=Layout.district(cell)
			if not themes.has(kind): themes[kind]=cell
	var colors:={}
	var fog:=scene.city.env.fog_density
	var ambient:=scene.city.env.ambient_light_energy
	var moon_energy:=scene.city.moon.light_energy
	for kind in themes:
		scene.city.update_atmosphere(Vector2(themes[kind])*72.0,10.0)
		colors[scene.city.env.background_color.to_html(false)]=true
	check(themes.size()==5 and colors.size()==5 and is_equal_approx(fog,scene.city.env.fog_density) and is_equal_approx(ambient,scene.city.env.ambient_light_energy) and is_equal_approx(moon_energy,scene.city.moon.light_energy),"five distinct actual region palettes with visibility/lighting energy preserved")
	print(checks," persistence checks, ",failures," failures")
	quit(1 if failures else 0)
