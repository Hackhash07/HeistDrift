extends RefCounted

const Car = preload("res://game/car.gd")
const Block = preload("res://game/block.gd")
const Graph = preload("res://ai/road_graph.gd")
const COUNT := 12
var cars: Array[Car] = []
var directions: Array[Vector2] = []
var yielding := 0
var nearby := 0.0
var navigation: Array[Array] = []
var replans: Array[int] = []
var respawns := 0
var respawn_wait: Array[float] = []
var turn_wait: Array[float] = []


func _init() -> void:
	for i in COUNT:
		var car := Car.new()
		car.district=true
		car.wet_road=true
		var dir := Vector2.from_angle(PI*0.5*(i%4))
		directions.append(dir)
		navigation.append([])
		replans.append(0)
		respawn_wait.append(0.0)
		turn_wait.append(0.0)
		car.heading=dir.angle()
		car.position=dir*(-140.0+float(i/4)*130.0)+dir.orthogonal()*(-40.4 if i%4<2 else -112.0)
		car.velocity=dir*9.0
		cars.append(car)


# AI cars follow their own destination, independent from police and player.
# Preserve straight lane trajectories until road geometry actually requires a
# turn. A deterministic next street is selected using the verified graph.
func plan_turn(index:int)->void:
	if turn_wait[index]>0.0: return
	turn_wait[index]=0.45
	var car:=cars[index]
	var dir:=directions[index]
	var cell:=((car.position-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
	var turn_sign:=1.0 if (index+replans[index])%2==0 else -1.0
	var extent:=Block.boundary()-10.0
	var options: Array[Vector2]=[cell+dir.orthogonal()*turn_sign*72.0,cell-dir.orthogonal()*turn_sign*72.0,cell-dir*72.0]
	for goal in options:
		goal=goal.clampf(-extent,extent)
		if goal.distance_to(car.position)<18.0: continue
		var path:=Graph.route(car.position,goal,true)
		if not path.is_empty():
			navigation[index]=path.duplicate()
			replans[index]+=1
			return

func steering_target(index:int)->Vector2:
	var car:=cars[index]
	var path:=navigation[index]
	while path.size()>1 and car.position.distance_to(path[0])<5.0 and Block.line_clear(car.position,path[1],Car.RADIUS+0.25,true):
		path.pop_front()
	if not path.is_empty() and car.position.distance_to(path[0])<4.5:
		path.pop_front()
		var angle:=roundf(car.heading/(PI*0.5))*PI*0.5
		directions[index]=Vector2.from_angle(angle)
	if path.is_empty():
		var dir:=directions[index]
		var forward_point:=car.position+dir*24.0
		var extent:=Block.boundary()-Car.RADIUS
		if absf(forward_point.x)>extent or absf(forward_point.y)>extent or not Block.line_clear(car.position,forward_point,Car.RADIUS+0.25,true):
			plan_turn(index)
			path=navigation[index]
	if not path.is_empty():
		var diff:Vector2=path[0]-car.position
		if diff.length_squared()>0.01: return diff.normalized()
	return directions[index]

func refresh_far(index:int,player:Car,police:Array)->void:
	var car:=cars[index]
	var dir:=directions[index]
	var cell:=((player.position-Vector2.ONE*36.0)/72.0).round()
	# Only refresh cars that are already far away. Select a valid, empty
	# position behind the player's heading, never onto a nearby street user.
	var behind:=player.position-player.forward()*260.0
	var base:=((behind-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
	var extent:=Block.boundary()-8.0
	for attempt in range(6):
		var p:=base+dir*(float(attempt-2)*72.0)+dir.orthogonal()*(float(index%3-1)*72.0-4.2)
		p=Block.curb(p.clampf(-extent,extent),Car.RADIUS+0.3,true)
		if p.distance_to(player.position)<180.0 or player.forward().dot(p-player.position)>-30.0: continue
		if not Block.line_clear(p,p+dir*10.0,Car.RADIUS+0.25,true): continue
		var empty:=true
		for other in cars:
			if other!=car and p.distance_squared_to(other.position)<100: empty=false
		for unit in police:
			if p.distance_squared_to(unit.position)<100: empty=false
		if not empty: continue
		car.position=p
		car.heading=dir.angle()
		car.velocity=dir*8.0
		car.last_velocity=car.velocity
		navigation[index].clear()
		respawns+=1
		return

func step(player: Car, police: Array, dt: float) -> void:
	yielding=0
	nearby=0.0
	for i in cars.size():
		var car := cars[i]
		car.impact=move_toward(car.impact,0.0,2.7*dt)
		respawn_wait[i]=maxf(0.0,respawn_wait[i]-dt)
		turn_wait[i]=maxf(0.0,turn_wait[i]-dt)
		if car.position.distance_to(player.position)>380 and respawn_wait[i]==0.0:
			respawn_wait[i]=1.0
			refresh_far(i,player,police)
		var desired_dir:=steering_target(i)
		var turn_angle:=wrapf(desired_dir.angle()-car.heading,-PI,PI)
		car.heading+=clampf(turn_angle,-1.45*dt,1.45*dt)
		car.steering=clampf(turn_angle*1.2,-1,1)
		var dir:=car.forward()
		var gap := car.position.distance_to(player.position)
		var danger := gap<24
		nearby=maxf(nearby,1.0-smoothstep(4,46,gap))
		for unit in police:
			var d := car.position.distance_squared_to(unit.position)
			if d<700: danger=true
			if d<25: car.separate(unit)
		for other in cars:
			if other==car: continue
			var offset := other.position-car.position
			if offset.length_squared()<144 and offset.dot(dir)>0 and absf(offset.cross(dir))<3:
				danger=true
		if danger: yielding+=1
		car.braking=danger or absf(turn_angle)>0.4
		car.surface_grip=car.wet_grip(car.velocity.length())
		var cruise:=10.5 if absf(turn_angle)<0.35 else lerpf(10.5,4.4,smoothstep(0.35,1.6,absf(turn_angle)))
		car.velocity=car.velocity.move_toward(dir*(0.0 if danger else cruise),dt*(9.8 if danger else 3.2))
		car.advance(dt)
		if gap<6: player.separate(car)
	for i in cars.size():
		for j in range(i+1,cars.size()):
			if cars[i].position.distance_squared_to(cars[j].position)<25.0: cars[i].separate(cars[j])
