extends RefCounted
# A staggered inbound response. Commit through the observed course,
# then clear the encounter. Reserve identities may redeploy only beyond
# the same 550 m exclusion radius on both ends as the core dispatcher.
const STREAM:=84
const FLANK:=36
const COUNT:=STREAM+FLANK
var time:=0.0
const MIN_RANGE:=550.0
var center:=Vector2.ZERO
var axis:=Vector2.LEFT
var motion:=Vector2.ZERO
var age:=0.0
var routes:Array[Vector2]=[]
var lanes:Array[float]=[]
var serial:=0
var redeployed:=0

func start(origin:Vector2,heading:Vector2)->void:
	center=origin
	axis=heading
	motion=Vector2.ZERO
	age=0.0
	routes.clear()
	lanes.clear()
	for i in COUNT:
		routes.append(-heading)
		lanes.append(lane(i))

func lane(i:int)->float:
	# Leave two passing gaps near the middle. A minority aim for a
	# close clipping pass. Core interceptors still attack the center.
	return (-1.0 if i%2 else 1.0)*[7.0,18.0,32.0,12.0,24.0,43.0,5.5][(i*3)%7]

func track(seen:bool,report:Vector2,velocity:Vector2,dt:float)->void:
	time+=dt
	if seen:
		center=report
		motion=motion.lerp(velocity.limit_length(33.0),1.0-exp(-dt*7.0))
		age=0.0
	else:
		age+=dt
		motion=motion.move_toward(Vector2.ZERO,dt*8.0)
		center+=motion*dt
	if motion.length()>9:axis=motion.normalized()

func offset(slot:int)->Vector2:
	if slot>=STREAM:
		var j:=slot-STREAM
		var phase:=TAU*(j+0.24)/FLANK+time*0.072
		var radius:=137.0+24.0*sin(time*0.46+j*2.3)
		return Vector2.from_angle(phase)*radius
	var along:=50.0+float(slot)*13.6
	if along>590:along-=1142.4
	return axis*along+axis.orthogonal()*lanes[slot]

func drive(slot:int,unit,dt:float,player:Vector2,cars:Array)->Vector2:
	if slot>=STREAM:return flank(slot,unit,dt)
	var relative:Vector2=unit.position-center
	var along:=axis.dot(relative)
	var side:=axis.orthogonal()
	var range_sq:float=unit.position.distance_squared_to(player)
	if age<0.35 and range_sq>MIN_RANGE*MIN_RANGE and (along<0 or range_sq>780*780):
		var candidate:=center+axis*566+side*lane(serial)
		var clear:=candidate.distance_squared_to(player)>MIN_RANGE*MIN_RANGE
		for other in cars:
			if candidate.distance_squared_to(other.position)<225:
				clear=false
				break
		serial+=1
		if clear:
			unit.position=candidate
			lanes[slot]=side.dot(candidate-center)
			unit.heading=(-axis).angle()
			routes[slot]=-axis
			relative=candidate-center
			along=566.0
			redeployed+=1
	# Cross the runner's forecast corridor from the flank. Freeze steering
	# inside the final 40m to leave a deliberate dodge window.
	if age<0.6 and along>40.0:
		var horizon:=clampf(along/(motion.length()+26.0),0.45,3.0)
		var aim:=center+motion*horizon+side*lanes[slot]
		routes[slot]=(aim-unit.position).normalized()
	var desired:=routes[slot]
	var speed:float=unit.velocity.length()
	var angle:=wrapf(desired.angle()-unit.heading,-PI,PI)
	var yaw_limit:=minf(2.8,15.0/maxf(6,speed))
	var yaw:=clampf(angle*4.8,-yaw_limit,yaw_limit)
	unit.heading+=yaw*dt
	unit.steering=clampf(yaw/2.0,-1,1)
	var target:float=(26.0+float(slot%4)*0.55)*maxf(0.24,cos(angle))
	unit.braking=target<speed-1.5
	speed=move_toward(speed,target,dt*(18.5 if unit.braking else 13.8))
	unit.velocity=unit.forward()*speed
	unit.advance(dt)
	return unit.position+desired*85.0

# Units on the flanks sweep across possible exits instead of sitting at
# a fixed lead distance. The projected center coasts to a stop when blind.
func flank(slot:int,unit,dt:float)->Vector2:
	var mark:=center+offset(slot)
	var v:Vector2=(motion+(mark-unit.position)*0.84).limit_length(44.0)
	var yaw:=wrapf(v.angle()-unit.heading,-PI,PI)
	var speed:float=unit.velocity.length()
	var limit:=minf(2.7,22.0/maxf(6,speed))
	var rate:=clampf(yaw*4.0,-limit,limit)
	unit.heading+=rate*dt
	unit.steering=clampf(rate/2.0,-1,1)
	var target:=v.length()*maxf(0.14,cos(yaw))
	unit.braking=speed>target+2.0
	speed=move_toward(speed,target,dt*(17.0 if unit.braking else 14.0))
	unit.velocity=unit.forward()*speed
	unit.advance(dt)
	return mark
