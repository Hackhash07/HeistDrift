extends SceneTree
# Native chase-only tests. No window or synthesized inputs to the user's desktop.
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Car=preload("res://game/car.gd")
const Block=preload("res://game/block.gd")
const Chaser=preload("res://ai/chaser.gd")
const Graph=preload("res://ai/road_graph.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const ChaseLap=preload("res://tests/chase_lap.gd")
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

func straight_speed(tuned:bool, cruise:float)->float:
	var car:=Car.new()
	car.district=true
	car.position=Vector2(12,36)
	car.heading=PI
	var driver:=Chaser.new()
	driver.district=true
	driver.pursuit_tuning=tuned
	driver.cruise=cruise
	for tick in 600:
		driver.drive(car,Vector2(-1000,36),DT)
	return car.velocity.length()

func run()->void:
	Metro.enabled=true
	Metro.build()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	scene.reset(false,false) # Historical contact-capture replay; new default tested separately.
	var g:=scene.game
	check(g.metro and not g.mission and g.stage==Run.HUNT and g.route.is_empty(),"actual default entry is cargo-free endless chase")
	check(not scene.beacon.visible and not scene.player.cargo.visible and not scene.beacon.signboard.visible,"no cargo, pickup or safehouse visible")
	var old_mode:=scene.game
	var mode_key:=InputEventKey.new()
	mode_key.keycode=KEY_C
	mode_key.pressed=true
	scene._unhandled_key_input(mode_key)
	check(scene.game==old_mode and not scene.game.mission,"no reachable cargo switch in playable controls")
	check(g.squad.count_active()==22 and g.squad.endless,"20 moving police and two blocks dispatched before first input")
	var ahead:=0
	var visible_count:=0
	var valid:=true
	var separated:=true
	var positions:Array[Vector2]=[]
	for i in Squad.TOTAL:
		var unit:=g.squad.cars[i]
		positions.append(unit.position)
		if i<Squad.MOBILE and (unit.position-g.player.position).dot(g.player.forward())>35.0:
			ahead+=1
			if i>0 and scene.backup[i-1].visible: visible_count+=1
		for axle in [-Car.AXLE,Car.AXLE]:
			var p:=unit.position+unit.forward()*float(axle)
			valid=valid and p.distance_to(Block.curb(p,Car.RADIUS,true))<0.02
		for j in i:
			var other:=g.squad.cars[j]
			for a in [-Car.AXLE,Car.AXLE]:
				for b in [-Car.AXLE,Car.AXLE]:
					var gap:float=(unit.position+unit.forward()*a).distance_to(other.position+other.forward()*b)
					if gap<2.0*Car.RADIUS-0.01: print("Initial overlapping ",i," ",j," gap ",gap)
					separated=separated and gap>=2.0*Car.RADIUS-0.01
	check(ahead>=8 and visible_count==ahead,"ahead units are already deployed and their models enabled")
	check(valid and separated,"legal distinct initial footprints")
	for tick in 180: g.step(0,0,false,DT)
	check(not g.started and g.elapsed==0.0 and g.squad.cars[0].position==positions[0],"no idle-screen capture or movement")
	var base:=straight_speed(false,22.2)
	var fast:=straight_speed(true,g.squad.drivers[0].cruise)
	print("Opening ahead=",ahead," ahead models=",visible_count," baseline=",base*3.6," km/h tuned=",fast*3.6," km/h")
	check(fast>g.player.speed_limit() and fast>base+4.0,"measured straight cruise closes on top-speed player")
	var lap:=ChaseLap.new()
	var passed_block:=false
	var max_intercept:=0
	var disciplined:=true
	var travel:Array[float]=[]
	var speeds:Array[float]=[]
	for i in Squad.MOBILE: travel.append(0.0);speeds.append(0.0)
	var previous_radio:=-INF
	var reports:={}
	var genuine:=true
	var times:=PackedFloat64Array()
	var maximum_blind:=0.0
	var reached_intercept:=false
	for tick in 4500:
		var before:=Time.get_ticks_usec()
		var controls:=lap.input_for(g)
		g.step(controls.x,controls.y,false,DT)
		scene.sync_world()
		times.append((Time.get_ticks_usec()-before)/1000.0)
		maximum_blind=maxf(maximum_blind,g.pursuit.unseen_time)
		passed_block=passed_block or (g.player.position.x<-80.0 and g.player.position.y>34.0 and g.player.position.y<44.0)
		if g.squad.seen_count>0: reports[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
		if g.squad.radio_at!=previous_radio:
			genuine=genuine and reports.has(g.squad.radio_at) and reports[g.squad.radio_at][0]==g.squad.radio_report and reports[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
			previous_radio=g.squad.radio_at
		max_intercept=maxi(max_intercept,g.squad.intercepting.count(true))
		for i in Squad.MOBILE:
			var unit:=g.squad.cars[i]
			var delta:=positions[i].distance_to(unit.position)
			disciplined=disciplined and delta<8.0
			positions[i]=unit.position
			travel[i]+=delta
			speeds[i]=maxf(speeds[i],unit.velocity.length())
			if g.squad.intercepting[i]:
				var goal:=g.squad.intercept_targets[i]
				disciplined=disciplined and Block.curb(goal,Block.PADDING,true).distance_to(goal)<0.03
				reached_intercept=reached_intercept or (unit.position.distance_to(goal)<15.0 and (unit.position-g.player.position).dot(g.player.forward())>8.0)
		if tick%90==0: await process_frame
		if g.finished(): break
	times.sort()
	print("Chase: time=",g.elapsed," state=",g.pursuit.state," completed legs=",lap.completed," max simultaneous intercept=",max_intercept," intercept reached ahead=",reached_intercept," min travel=",travel.min()," peak unit speed=",speeds.max()*3.6," km/h blind max=",maximum_blind," s CPU tick+sync p95=",times[ceili(times.size()*0.95)-1]," ms max=",times[-1]," ms")
	check(g.elapsed>45 and lap.completed>=4 and passed_block,"moving driver survives several junctions and initial interception")
	check(max_intercept>=2 and reached_intercept and genuine and disciplined,"multiple interceptors, actual delayed reports, legal goals and no position jumps")
	check(travel.min()>40 and g.squad.count_active()==22,"all mobile units participate, remain dispatched")
	check(not g.mission and g.stage==Run.HUNT and g.route.is_empty() and g.pursuit.state!=Pursuit.ESCAPED,"no cargo or auto-escape outcome in chase")
	# The same tuned driver must follow straight, diagonal, ring and
	# perimeter routes, not merely drive faster on the opening street.
	for pair in [[Vector2(108,-36),Vector2(180,36)],[Vector2(195,0),Vector2(237,0)],[Vector2(12,36),Vector2(-252,-108)],[Vector2(-4500,4500),Vector2(-4200,4400)]]:
		var unit:=Car.new()
		unit.district=true
		unit.position=pair[0]
		var ctrl:=Chaser.new()
		ctrl.district=true
		ctrl.pursuit_tuning=true
		ctrl.cruise=g.squad.drivers[0].cruise
		unit.sport=true
		var path:=Graph.route(unit.position,pair[1],true)
		unit.heading=(path[0]-unit.position).angle()
		var legal:=true
		var remaining:=INF
		var ticks:=0
		for tick in 2400:
			ctrl.drive(unit,pair[1],DT)
			ticks=tick+1
			for axle in [-Car.AXLE,Car.AXLE]:
				var p:=unit.position+unit.forward()*float(axle)
				legal=legal and p.distance_to(Block.curb(p,Car.RADIUS,true))<0.45
			remaining=unit.position.distance_to(pair[1])
			if remaining<5.0:break
		print("Road driver ",pair," waypoints=",path.size()," remaining=",remaining," time=",ticks*DT," legal=",legal)
		check(remaining<5 and legal,"tuned cruiser takes varied legal road route")
	# Scripted distant hidden start solely tests blind persistence; no
	# teleport is used in the playable route or in normal game logic.
	var blind:=Run.new(true,false,true,true,true,false)
	blind.player.position=Vector2(3000,3204)
	blind.started=true
	var last:=blind.pursuit.last_seen
	var hidden_ok:=true
	var motion:Array[float]=[]
	for i in Squad.MOBILE: motion.append(0.0)
	for tick in 1200:
		var before:Array[Vector2]=[]
		for i in Squad.MOBILE: before.append(blind.squad.cars[i].position)
		blind.step(0,0,false,DT)
		hidden_ok=hidden_ok and blind.squad.seen_count==0 and blind.pursuit.last_seen==last and blind.squad.radio_at==-INF
		for i in Squad.MOBILE: motion[i]+=blind.squad.cars[i].position.distance_to(before[i])
	print("Blind search ",blind.elapsed," s, unseen ",blind.pursuit.unseen_time," min motion ",motion.min())
	check(hidden_ok and not blind.finished() and blind.pursuit.state==Pursuit.LOST and motion.min()>30.0,"persistent genuinely blind police search with no hidden tracking")
	# A reckless straight drive is a separate actual capture scenario,
	# not a timeout and not a guaranteed win for the scripted replay.
	var reckless:=Run.new(true,false,true,true,true,false)
	for tick in 1200:
		var angle:=reckless.player.forward().angle_to(Vector2(-1200,39)-reckless.player.position)
		reckless.step(1.0,clampf(angle*4,-1,1),false,DT)
		if reckless.finished(): break
	print("Straight reckless attempt ",reckless.elapsed," s, state ",reckless.pursuit.state)
	check(reckless.pursuit.state==Pursuit.CAUGHT and reckless.elapsed<20.0,"reckless drive meets actual pursuit pressure")
	# Force a fresh stationary-player capture through the actual simulation.
	scene.reset(false,false)
	g=scene.game
	for tick in 1500:
		g.step(1.0 if tick==0 else 0.0,0,false,DT)
		if g.finished():break
	var witness:=false
	for eye in g.squad.eyes:
		witness=witness or (eye.state==Pursuit.CAUGHT and eye.contact_time>=Pursuit.HOLD_TIME)
	print("Idle capture at ",g.elapsed," s genuine=",witness)
	check(g.finished() and g.pursuit.state==Pursuit.CAUGHT and witness and g.player.velocity==Vector2.ZERO,"capture from genuine sustained contact and correct frozen state")
	var old:=g
	var e:=InputEventKey.new()
	e.keycode=KEY_R
	e.pressed=true
	scene._unhandled_key_input(e)
	check(scene.game!=old and not scene.game.finished() and not scene.game.started and not scene.game.mission and scene.hud.best_survival>=old.elapsed,"R restarts same chase and session best persists")
	print(checks," endless chase checks, ",failures," failures")
	quit(1 if failures else 0)
