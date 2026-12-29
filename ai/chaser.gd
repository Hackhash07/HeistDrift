extends RefCounted

const Graph = preload("res://ai/road_graph.gd")
const Car = preload("res://game/car.gd")
const CRUISE := 21.0
const REPLAN := 0.12

var district := false
var cruise := CRUISE
var pursuit_tuning := false
var open_physics := false
var target_speed := 0.0
var team_speed_limit := INF
var path: Array[Vector2] = []
var aim := Vector2.ZERO
var refresh := 0.0
var integral := 0.0
var previous_speed := 0.0


func speed_control(target: float, speed: float, dt: float) -> float:
	var error := target - speed
	integral = clampf(integral + error * dt, -3.0, 3.0)
	var derivative := (speed - previous_speed) / dt
	previous_speed = speed
	return clampf(4.0 * error + 0.65 * integral - 0.12 * derivative, -24.0, 11.0)


func lookahead(origin: Vector2, distance: float) -> Vector2:
	var cursor := origin
	for waypoint in path:
		var length := cursor.distance_to(waypoint)
		if length > distance:
			return cursor.lerp(waypoint, distance / length)
		distance -= length
		cursor = waypoint
	return cursor


func plan(origin: Vector2, report: Vector2) -> void:
	path = Graph.route(origin, report, district)
	aim = lookahead(origin, 5.0)
	refresh = REPLAN


func drive(car: Car, report: Vector2, dt: float) -> void:
	car.impact=move_toward(car.impact,0.0,2.7*dt)
	refresh -= dt
	if refresh <= 0.0:
		plan(car.position, report)
	while path.size() > 1 and car.position.distance_to(path[0]) < 3.0:
		path.pop_front()
	var speed := car.velocity.length()
	aim = lookahead(car.position, 5.0 + speed * 0.36)
	var delta := aim - car.position
	var distance := delta.length()
	var nose := car.forward()
	var angle := atan2(nose.cross(delta), nose.dot(delta))
	# Pure pursuit curvature with a low-speed pivot for targets behind us.
	var yaw := 2.0 * maxf(speed, 5.0) * sin(angle) / maxf(distance, 1.0)
	if absf(angle) > 1.35:
		yaw = signf(angle) * 2.8
	if open_physics:
		# Limit dry-road lateral acceleration to an arcade ~1g instead
		# of allowing a high-speed near-instantaneous pivot.
		var yaw_limit:=10.5/maxf(speed,5.0)
		yaw=clampf(yaw,-yaw_limit,yaw_limit)
	car.steering = clampf(yaw / 2.8, -1.0, 1.0)
	car.heading += car.steering * 2.8 * dt
	var desired := minf(minf(cruise,team_speed_limit), distance * 2.0)
	if pursuit_tuning:
		# Brake for actual corners, not every graph node on a straight road.
		desired = minf(cruise,team_speed_limit)
		if path.size() <= 1:
			desired = minf(desired, maxf(6.0,car.position.distance_to(report)*2.0))
		elif path.size()>1:
			var incoming := (path[0]-car.position).normalized()
			var outgoing := (path[1]-path[0]).normalized()
			var bend := absf(incoming.angle_to(outgoing))
			var corner_speed := lerpf(cruise,10.5,smoothstep(0.15,1.4,bend))
			var braking_distance := car.position.distance_to(path[0])
			desired = minf(desired,sqrt(corner_speed*corner_speed+2.0*13.0*braking_distance))
	else:
		if path.size() > 1:
			desired = minf(desired, 8.0 + car.position.distance_to(path[0]) * 0.7)
	desired *= clampf(1.1 - absf(angle) * 0.52, 0.0, 1.0)
	if open_physics:
		desired=minf(desired,lerpf(cruise,8.0,smoothstep(0.25,1.7,absf(angle))))
	target_speed = desired
	car.braking = desired < speed - 2.0
	speed = clampf(speed + speed_control(desired, speed, dt) * dt, 0.0, cruise)
	car.velocity = car.forward() * speed
	car.advance(dt)
