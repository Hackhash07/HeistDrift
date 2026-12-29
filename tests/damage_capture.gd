extends SceneTree
# Actual collision-driven capture. Synthetic positioning is confined to
# test fixtures, not game logic, and no graphical window is opened.
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Car=preload("res://game/car.gd")
const Metro=preload("res://game/metro.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const Lap=preload("res://tests/chase_lap.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()

# Start a genuine capsule impact at a known physical closing speed. This
# calls the exact collision manifold and damage handler used in the chase.
func impact_fixture(g:Run,index:int,speed:float)->void:
	var c:=g.player
	var other:=g.squad.cars[index]
	c.position=Vector2(0,36)
	c.heading=0.0
	c.velocity=Vector2.ZERO
	other.position=Vector2(4.1,36)
	other.heading=PI
	other.velocity=Vector2(-speed,0)
	g.squad.collide_player(index,c)

func run()->void:
	Metro.enabled=true
	Metro.build()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	var g:=scene.game
	check(g.damage_capture and g.squad.damage_capture and g.player.sport and not g.mission,"actual entry enables only damage-cap chase")
	check(g.squad.police_damage==0.0 and g.squad.damaging_hits==0 and not g.finished(),"fresh meter empty")
	# Two nearby parked witnesses stay visible within the historical capture
	# radius but outside the actual capsule overlap test.
	var boxed:=Run.new(true,false,true,true)
	boxed.started=true
	boxed.player.position=Vector2(0,36)
	boxed.player.heading=0
	boxed.squad.active.fill(false)
	for i in [20,21]:
		boxed.squad.active[i]=true
		var unit:=boxed.squad.cars[i]
		unit.position=Vector2(5.4 if i==20 else -5.4,36)
		unit.heading=PI if i==20 else 0.0
	for i in 600:boxed.step(0,0,false,DT)
	print("Boxed fixture ",boxed.elapsed," s nearest ",boxed.nearest_gap()," damage ",boxed.squad.police_damage," visible ",boxed.squad.seen_count)
	check(boxed.elapsed>9.9 and boxed.squad.seen_count==2 and boxed.nearest_gap()<Pursuit.CAPTURE_DISTANCE and not boxed.finished(),"10s within old hold range never arrests without impact")
	check(boxed.squad.police_damage==0 and boxed.squad.damaging_hits==0 and boxed.pursuit.contact_time==0,"close sight alone never adds damage")
	# Matched mild/heavy collisions, separated fixtures with equal full budget.
	var light:=Run.new(true,false,true,true)
	var heavy:=Run.new(true,false,true,true)
	impact_fixture(light,0,8.0)
	impact_fixture(heavy,0,25.0)
	print("Actual 8m/s hit damage ",light.squad.police_damage," 25m/s hit damage ",heavy.squad.police_damage)
	check(light.squad.police_damage>0 and heavy.squad.police_damage>light.squad.police_damage*1.8 and heavy.squad.police_damage<=0.16,"damage scales by actual impact severity without one-hit arrest")
	check(light.player.damage>=light.squad.police_damage and heavy.player.damage>=heavy.squad.police_damage,"damage updates visible body state")
	var prior:=heavy.squad.police_damage
	impact_fixture(heavy,0,25.0)
	check(heavy.squad.police_damage==prior and heavy.squad.damaging_hits==1,"same pair cooldown prevents multiple capsule/frame counting")
	for i in range(1,Squad.MOBILE): impact_fixture(heavy,i,25.0)
	check(heavy.squad.police_damage<=Squad.DAMAGE_BURST+0.00001 and not heavy.finished(),"simultaneous hard impacts obey bounded damage burst")
	# Even artificially clustered heavy physical impacts cannot burn through
	# the meter in the first three seconds. The limiter has both an initial
	# burst allowance and a refill per simulated second.
	var rush:=Run.new(true,false,true,true)
	rush.started=true
	rush.squad.active.fill(false)
	for i in range(4):rush.squad.active[i]=true
	for tick in 180:
		for j in range(4):rush.squad.cars[j].position=Vector2(500+j*20,36)
		rush.step(0,0,false,DT)
		for j in range(4):impact_fixture(rush,j,30.0)
	check(not rush.finished() and rush.squad.police_damage<=Squad.DAMAGE_BURST+3.0*Squad.DAMAGE_REFILL+0.002,"even repeated heavy impacts cannot cause unfair 3-second arrest")
	print("Three-second hard-impact stress damage ",rush.squad.police_damage," hits ",rush.squad.damaging_hits)
	# A zero-closing overlap must still resolve physically but cannot fill
	# an arrest meter just because a body is touching the player.
	var touching:=Run.new(true,false,true,true)
	impact_fixture(touching,0,0.0)
	check(touching.squad.police_damage==0.0 and touching.squad.damaging_hits==0,"resting overlap alone does not damage arrest meter")
	# Wall impact exercises actual player motion without a police cruiser in
	# contact. Body scratches persist, arrest remains police-only.
	var wall:=Run.new(true,false,true,true)
	wall.squad.active.fill(false)
	wall.player.position=Vector2(32,-12)
	wall.player.heading=PI
	wall.player.velocity=wall.player.forward()*Car.SPORT_SPEED
	for tick in 30:wall.step(1,0,false,DT)
	check(wall.player.damage>0.5 and wall.squad.police_damage==0.0 and not wall.finished(),"wall collision can scar body but cannot arrest")
	# Actual normal game simulation with repeated collision events.
	# Park unneeded vehicles far away in a deterministic fixture; one mobile
	# cruiser is repositioned ahead for each independent physical hit.
	var cap:=Run.new(true,false,true,true)
	cap.squad.active.fill(false)
	cap.squad.active[0]=true
	cap.started=true
	var monotonic:=true
	var before_damage:=0.0
	var before_cap:=true
	for hit in 14:
		cap.squad.cars[0].position=Vector2(500,36)
		for tick in 60:
			cap.step(0,0,false,DT)
			if cap.finished():break
		if cap.finished():break
		impact_fixture(cap,0,25.0)
		cap.step(0,0,false,DT)
		monotonic=monotonic and cap.squad.police_damage>=before_damage
		if cap.squad.police_damage<Squad.DAMAGE_CAP:before_cap=before_cap and not cap.finished()
		before_damage=cap.squad.police_damage
		if cap.finished():break
	print("Repeated impacts ",cap.squad.damaging_hits," damage ",cap.squad.police_damage," state ",cap.pursuit.state," time ",cap.elapsed)
	check(monotonic and before_cap and cap.squad.police_damage>=Squad.DAMAGE_CAP and cap.pursuit.state==Pursuit.CAUGHT and cap.player.velocity==Vector2.ZERO,"only hitting the damage cap captures and freezes")
	# Default uninterrupted driving replay, with current full environment
	# and squad. No test-time placement edits or artificial hit amounts.
	var lap:=Lap.new()
	var times:=PackedFloat64Array()
	var first_damage:=-1.0
	var last:=0.0
	for tick in 7200:
		var t:=Time.get_ticks_usec()
		var u:=lap.input_for(g)
		g.step(u.x,u.y,false,DT)
		scene.sync_world()
		times.append((Time.get_ticks_usec()-t)/1000.0)
		if first_damage<0 and g.squad.police_damage>0:first_damage=g.elapsed
		if g.squad.police_damage+0.000001<last:failures+=1;break
		last=g.squad.police_damage
		if tick%90==0:await process_frame
		if g.finished():break
	times.sort()
	print("Full chase damage mode: ",g.elapsed," s state ",g.pursuit.state," legs ",lap.completed," damage ",g.squad.police_damage," hits ",g.squad.damaging_hits," first ",first_damage," CPU tick p95 ",times[ceili(times.size()*0.95)-1],"ms max ",times[-1])
	check(g.elapsed>=45 and lap.completed>=3,"active chase with collision cap remains playable across multiple streets")
	check(g.squad.damaging_hits>0 and first_damage>=0 and (not g.finished() or g.squad.police_damage>=Squad.DAMAGE_CAP),"actual driving accrues collision damage, capture only at cap")
	# Restart the actual scene via same in-game R handler.
	var former:=scene.game
	var event:=InputEventKey.new()
	event.keycode=KEY_R
	event.pressed=true
	scene._unhandled_key_input(event)
	check(scene.game!=former and scene.game.damage_capture and scene.game.squad.police_damage==0 and scene.game.squad.damaging_hits==0 and not scene.game.started,"R fully resets collision meter and keeps current game mode")
	print(checks," damage capture checks, ",failures," failures")
	quit(1 if failures else 0)
