extends RefCounted
# Fictional arcade pursuit target. Same exact Car dynamics as the player;
# only the controller and paint differ. Never passed to the police AI.
const Car=preload("res://game/car.gd")
const START_GAP:=52.0
const CATCH_RADIUS:=7.0
const CATCH_HOLD:=0.65
var car:=Car.new()
var base_heading:=0.0
var elapsed:=0.0
var lock_time:=0.0
var caught:=false

func _init(player:Car,police:Array=[])->void:
	car.district=player.district
	car.sport=player.sport
	car.wet_road=player.wet_road
	car.realistic_dry=player.realistic_dry
	car.arcade_dry_fx=player.arcade_dry_fx
	car.rolling_dry=player.rolling_dry
	car.heading=player.heading
	base_heading=player.heading
	car.position=player.position+player.forward()*START_GAP
	# Spawn only once, before play, in a clear neighboring position.
	var best:=car.position
	var best_score:=-INF
	for side in [0.0,-3.5,3.5,-7.0,7.0]:
		var candidate:=player.position+player.forward()*START_GAP+player.forward().orthogonal()*float(side)
		var clearance:=INF
		for unit in police:clearance=minf(clearance,candidate.distance_to(unit.position))
		var score:=minf(clearance,9.0)-absf(float(side))*0.17
		if score>best_score:best_score=score;best=candidate
	car.position=best

func gap(player:Car)->float:
	return car.position.distance_to(player.position)

func progress()->float:
	return clampf(lock_time/CATCH_HOLD,0.0,1.0)

func step(player:Car,police:Array,dt:float)->void:
	if caught:return
	elapsed+=dt
	var away:=car.position-player.position
	var distance:=away.length()
	# Hard rival uses the exact player drivetrain. Fast stretches and
	# periodic lifting of the accelerator create real opportunities to
	# catch it while the police interfere. No boost or teleport.
	var nominal:=Vector2.from_angle(base_heading+0.27*sin(elapsed*0.21)+0.13*sin(elapsed*0.51))
	var desired:=nominal
	if distance>0.1:
		var reaction:=lerpf(0.74,0.19,smoothstep(10.0,95.0,distance))
		desired=nominal.lerp(away.normalized(),reaction).normalized()
		if desired.length_squared()<0.01:desired=away.normalized()
	var error:=wrapf(desired.angle()-car.heading,-PI,PI)
	var turn:=clampf(error*1.65,-0.65,0.65)
	var speed_goal:=clampf(27.6+0.8*sin(elapsed*0.31)+0.40*sin(elapsed*0.82),26.4,28.8)
	speed_goal=minf(car.speed_limit()-0.4,speed_goal+0.5*(1.0-smoothstep(7.0,35.0,distance)))
	var throttle:=1.0 if car.velocity.length()<speed_goal else 0.0
	car.drive(throttle,turn,false,dt)
	# Incidental physical clearance only: police continue targeting player.
	# One-way collision response changes rival pose/velocity, never police
	# state, so the original 156-car chase remains independent.
	for unit in police:
		if car.position.distance_squared_to(unit.position)>36.0:continue
		clear_incidental_contact(unit)
	# Close physical player/rival contact uses ordinary arcade car physics.
	if car.position.distance_squared_to(player.position)<36.0:
		car.separate(player)
	if gap(player)<=CATCH_RADIUS:
		lock_time=minf(CATCH_HOLD,lock_time+dt)
	else:
		lock_time=0.0
	caught=lock_time>=CATCH_HOLD-0.00001

func clear_incidental_contact(unit:Car)->void:
	for a in [-Car.AXLE,Car.AXLE]:
		for b in [-Car.AXLE,Car.AXLE]:
			var offset:=car.position+car.forward()*float(a)-unit.position-unit.forward()*float(b)
			var depth:=2.0*Car.RADIUS-offset.length()
			if depth<=0.0:continue
			var normal:=offset.normalized() if offset.length_squared()>0.000001 else car.forward()
			car.position+=normal*depth
			var closing:=minf(0.0,(car.velocity-unit.velocity).dot(normal))
			car.velocity=car.velocity.move_toward(Vector2.ZERO,minf(0.20,-closing*0.035))
			car.impact=maxf(car.impact,clampf((-closing-2.0)/12.0,0.0,1.0))
