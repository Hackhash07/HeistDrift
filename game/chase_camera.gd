extends Camera3D

const Car = preload("res://game/car.gd")
const Block = preload("res://game/block.gd")
const RoadProfile=preload("res://game/road_profile.gd")
# Include near-plane corners and a small motion margin in the swept ray.
const CAMERA_MARGIN := 0.72
const AIM_MARGIN := 0.36
const VIEW_LIMIT := 117.25

var heading := PI
var pace := 0.0
var corner := 0.0
var pitch_load := 0.0
var arm := 5.9
var lift := 0.0
var capture_heading := PI
var capture_locked := false
var aim_at := Vector3.ZERO
# Keep the world-scale authored car and collider intact. The closer
# view enlarges its screen presence without distorting its proportions.
var close_car_view := true
var terrain_contact:=false
# Presentation-only camera suspension. Driven by existing simulated
# acceleration, spring travel and impact, never by input or random noise.
var camera_heave:=0.0
var camera_recoil:=0.0
var camera_load:=0.0
var camera_roll:=0.0

func reset_cinematic_motion()->void:
	camera_heave=0.0
	camera_recoil=0.0
	camera_load=0.0
	camera_roll=0.0

func update_cinematic_motion(car:Car,blend:float,driving:bool)->void:
	if not terrain_contact or not driving or blend>=0.999:
		reset_cinematic_motion()
		return
	var weight:=1.0-pow(1.0-clampf(blend,0.0,1.0),0.60)
	var speed_weight:=smoothstep(1.5,12.0,car.velocity.length())
	camera_heave=lerpf(camera_heave,clampf(car.compression*0.85+car.spring_speed*0.009,-0.075,0.075)*speed_weight,weight)
	camera_load=lerpf(camera_load,clampf(car.load_shift.x/18.0,-1.0,1.0),weight)
	camera_roll=lerpf(camera_roll,clampf(car.body_roll*0.28+car.load_shift.y*0.0009,-0.035,0.035)*speed_weight,weight)
	# Collision impulse has already been accumulated by the arcade game.
	# Soft response rather than artificial high-frequency screen shake.
	camera_recoil=lerpf(camera_recoil,clampf(car.impact,0.0,1.0)*0.18,weight)



func safe_ray(origin: Vector2, direction: Vector2, reach: float, padding: float, district: bool) -> float:
	var clearance := Block.trace(origin,direction,reach,padding,district)
	var extent := Block.boundary()-0.75 if district else Block.OUTER-CAMERA_MARGIN
	for axis in range(2):
		if absf(direction[axis])>0.0001:
			var barrier := signf(direction[axis])*extent
			clearance = minf(clearance,(barrier-origin[axis])/direction[axis])
	return clampf(clearance,0.0,reach)


func ground_point(p:Vector2,offset:float=0.0)->Vector3:
	return Vector3(p.x,(RoadProfile.height(p) if terrain_contact else 0.0)+offset,p.y)

# A crest can rise behind a descending car. Lift the optical boom just
# enough to keep the camera/near plane and the sampled look ray above the
# same analytic terrain; never alter the simulated car or its heading.
func terrain_clear_look(target:Vector3)->void:
	if not terrain_contact:return
	position.y=maxf(position.y,RoadProfile.height(Vector2(position.x,position.z))+0.80)
	var required:=0.0
	for i in range(1,16):
		var t:=float(i)/16.0
		var at:=position.lerp(target,t)
		var terrain:=RoadProfile.height(Vector2(at.x,at.z))+0.055
		required=maxf(required,(terrain-at.y)/(1.0-t))
	position.y+=maxf(0.0,required)

func safe_look(target: Vector3, fallback: Vector3) -> void:
	terrain_clear_look(target)
	aim_at = target
	var direction := (target-position).normalized()
	# A zero horizontal boom may occur at a corner; use a non-collinear up
	# vector instead of asking look_at to construct a singular basis.
	var up := fallback if absf(direction.dot(Vector3.UP))>0.999 else Vector3.UP
	look_at(target,up)


func choose_capture_heading(origin: Vector2, preferred: float, district: bool) -> float:
	var best := preferred
	var best_score := -INF
	# Prefer the current view. Only choose a modest alternative at a wall.
	for offset: float in [0.0,PI/6.0,-PI/6.0,PI/3.0,-PI/3.0,PI/2.0,-PI/2.0,PI]:
		var angle := preferred+offset
		var back := -Vector2.from_angle(angle)
		var distance := safe_ray(origin,back,5.9,CAMERA_MARGIN,district)
		var score := distance-absf(offset)*0.72
		if score>best_score:
			best_score=score
			best=angle
	return best


func follow(car: Car, overview: bool, t: float, gap: float, ready_view: bool, captured := false, rear_override := -1, side_override := 2) -> void:
	var speed := car.velocity.length()
	# A sequential collision response can move the car centre very close to
	# a curb. Project the optical pivot outside padded footprints before
	# testing either camera arm. Simulation coordinates aren't modified.
	var pivot := Block.curb(car.position,CAMERA_MARGIN,car.district)
	var anchor := ground_point(pivot)
	var direction := car.forward()
	if car.velocity.dot(direction)>3.0:
		direction=direction.lerp(car.velocity.normalized(),0.48)
	var rear := bool(rear_override) if rear_override>=0 else Input.is_key_pressed(KEY_SHIFT)
	var side_view:=side_override
	if side_override==2:
		side_view=int(Input.is_physical_key_pressed(KEY_E))-int(Input.is_physical_key_pressed(KEY_Q))
	side_view=clampi(side_view,-1,1)
	# Damped speed, slip and load response. The boom is still swept after
	# applying yaw, so the offset cannot sidestep the building clearance test.
	var driving := not captured and not ready_view and not rear and side_view==0
	update_cinematic_motion(car,t,driving and not overview)
	var weight := 1.0-pow(1.0-t,0.54)
	pace = lerpf(pace,smoothstep(1.0,car.speed_limit()+1.0,speed) if driving else 0.0,weight)
	var lateral := car.load_shift.y/32.0
	var slip := car.forward().angle_to(direction)
	var bend := clampf(0.6*lateral+0.4*car.steering-0.48*slip,-1.0,1.0)
	corner = lerpf(corner,bend*smoothstep(2.0,12.0,speed) if driving else 0.0,weight)
	pitch_load = lerpf(pitch_load,clampf(car.load_shift.x/16.0,-1,1) if driving else 0.0,weight)
	var angle := direction.angle()-corner*0.095-(0.36 if ready_view and not rear else 0.0)
	if captured:
		if not capture_locked:
			capture_heading=choose_capture_heading(pivot,heading,car.district)
			capture_locked=true
		angle=capture_heading
	else:
		capture_locked=false
	heading=lerp_angle(heading,angle,t)
	var close_view:=car.sport and close_car_view and not captured
	var desired_lift := 0.25 if captured else (1.0-smoothstep(4.0,12.0,gap))*(0.85 if close_view else 2.0)
	lift=lerpf(lift,desired_lift,t)
	if overview:
		projection=PROJECTION_ORTHOGONAL
		size=284.0
		position=anchor+Vector3(0,252,2) if Block.unbounded else Vector3(0,252,2)
		safe_look(anchor if Block.unbounded else Vector3.ZERO,Vector3.FORWARD)
		return
	projection=PROJECTION_PERSPECTIVE
	near=0.08
	if rear and not captured:
		var face := car.forward()
		var nose := Vector3(face.x,0,face.y)
		var reach := safe_ray(pivot,-face,1.96,CAMERA_MARGIN,car.district)
		position=anchor-nose*reach+Vector3.UP*1.615
		var here := Vector2(position.x,position.z)
		var sight := safe_ray(here,-face,12.0,AIM_MARGIN,car.district)
		var rear_target:=position-nose*sight-Vector3.UP*0.86
		if terrain_contact:rear_target=ground_point(Vector2(rear_target.x,rear_target.z),0.755)
		safe_look(rear_target,nose)
		fov=56.0
		return
	# Hold Q/E to inspect the actual scenery alongside the car. Keep this
	# camera close to the same safe swept pivot; no free flying into walls.
	if side_view!=0 and not captured:
		var face:=car.forward()
		var side:=face.rotated(float(side_view)*PI/2.0)
		var reach:=safe_ray(pivot,-face,0.9,CAMERA_MARGIN,car.district)
		position=anchor-Vector3(face.x,0,face.y)*reach+Vector3.UP*1.95
		var from:=Vector2(position.x,position.z)
		var side_reach:=safe_ray(from,side,18.0,AIM_MARGIN,car.district)
		var axis:=Vector3(side.x,0,side.y)
		var side_target:=position+axis*maxf(0.10,side_reach)-Vector3.UP*0.35
		if terrain_contact:side_target=ground_point(Vector2(side_target.x,side_target.z),1.60)
		safe_look(side_target,axis)
		fov=62.0
		return
	var ahead := Vector2.from_angle(heading)
	var back := -ahead
	var span := (4.65+1.05*pace+0.43*absf(corner)+0.18*pitch_load) if close_view else ((5.38+1.25*pace+0.50*absf(corner)+0.24*pitch_load) if car.sport and not captured else (5.92+0.82*pace+0.38*absf(corner)+0.15*pitch_load))
	if terrain_contact and close_view:
		span+=0.52+0.30*absf(slip)+camera_load*0.16+camera_recoil*0.55
	var clearance := safe_ray(pivot,back,span,CAMERA_MARGIN,car.district)
	# Never damp past clearance when a turn or collision reduces the arm.
	arm=clampf(minf(clearance,lerpf(arm,span,t*0.7)),0.0,span)
	var tight := 1.0-smoothstep(1.0,span-0.12 if close_view else 6.2,arm)
	var axis := Vector3(ahead.x,0,ahead.y)
	var camera_lift := minf(lift,0.35) if captured else lift
	position=anchor-axis*arm+Vector3.UP*((1.92+0.51*pace if close_view else 2.10+0.61*pace)+0.26*absf(corner)-0.10*pitch_load+(2.35 if captured else 4.15)*tight+camera_lift+car.impact*0.13)
	# Look-ahead should never enter the next building or perimeter wall.
	var close_look:=0.65 if ready_view else lerpf(1.35,6.4,pace)
	var close_height:=0.30 if ready_view else lerpf(0.45,0.88,pace)
	var look_len := safe_ray(pivot,ahead,lerpf(close_look if close_view else 5.0+3.4*pace,1.9,tight),AIM_MARGIN,car.district)
	var look := ground_point(pivot+ahead*look_len,close_height if close_view else 0.94)
	if terrain_contact and driving:
		# Short damped recoil, deterministic and independent of frame rate.
		position.y+=camera_heave+camera_recoil*0.65
		look.y-=0.15+0.10*pace+camera_load*0.07-camera_recoil*0.20
	safe_look(look,axis)
	if driving:
		rotate_object_local(Vector3.BACK,corner*(0.026 if car.sport else 0.014)+camera_roll)
	fov=55.0+(10.0 if car.sport else 7.0)*pace+tight*14.0
