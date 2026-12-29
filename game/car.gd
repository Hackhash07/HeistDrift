extends RefCounted

const Block = preload("res://game/block.gd")
const Metro = preload("res://game/metro.gd")
const RADIUS := 1.19
const AXLE := 1.18
const MAX_SPEED := 26.0
const SPORT_SPEED := 30.0

# Expanded chase profile only. The old constants remain for historical
# compact/delivery gates and matched before/after measurements.
var sport := false
# Physically grounded dry-road bicycle model, default plain asphalt only.
var realistic_dry := false
# Purely visual slip signal for the restored arcade handling.
var arcade_dry_fx := false
var rolling_dry := false
var brake_scrub := 0.0
const Profile=preload("res://game/road_profile.gd")
var rear_slip_energy := 0.0
var front_slip_energy := 0.0
var front_slip_angle := 0.0
var rear_slip_angle := 0.0
var steer_angle := 0.0
var wheel_spin_ratio := 1.0
const DRY_MASS := 1500.0
const DRY_INERTIA := 2380.0
const DRY_FRONT := 1.54
const DRY_REAR := 1.11
const DRY_MU := 1.10
const G := 9.81
var yaw_velocity := 0.0
var body_pitch := 0.0
var body_roll := 0.0
var pitch_velocity := 0.0
var roll_velocity := 0.0

func speed_limit() -> float:
	return SPORT_SPEED if sport else MAX_SPEED

var district := false
var parked := false
var wet_road := false
var surface_grip := 1.0
var surface_name := "ASPHALT"

# Deterministic broad wet zones; arcade coefficients, not measured tire data.
# Surface class is tied to the same Metro cells and diagonal/ring paint
# as the asphalt shader. Legacy district coefficients remain bit-identical.
static func metro_surface(p:Vector2)->String:
	var tile:=Vector2i((p/72.0).round())
	if maxi(absi(tile.x),absi(tile.y))<=1: return "ASPHALT"
	var rel:=p-Vector2(tile)*72.0
	var type:=Metro.kind(tile)
	if type==Metro.CUT and absf(rel.x-rel.y)*0.70710678<7.0: return "PATCHED"
	if type==Metro.CIRCLE and rel.length()>10.0 and rel.length()<26.0: return "POLISHED"
	if type==3: return "COARSE"
	return "ASPHALT"

func wet_grip(speed: float) -> float:
	var puddle := 0.5+0.5*sin(position.x*0.083+sin(position.y*0.059)*2.1)
	var base:=clampf(0.88-0.18*puddle*smoothstep(6.0,24.0,speed),0.67,0.88)
	surface_name=metro_surface(position) if district and Metro.enabled else "ASPHALT"
	# Modest friction differences, not empirically calibrated tire data.
	match surface_name:
		"PATCHED": base*=0.96
		"POLISHED": base*=0.91
		"COARSE": base*=1.035
	return clampf(base,0.62,0.93)
var position := Vector2.ZERO
var velocity := Vector2.ZERO
var heading := 0.0
var damage := 0.0
# Front, rear, left, right. Only scored impacts populate these channels.
var panel_wear := Vector4.ZERO

func score_panel(offset:Vector2,amount:float)->void:
	var nose:=forward()
	var index:=0 if nose.dot(offset)>0 else 1
	if absf(nose.cross(offset))>absf(nose.dot(offset))*0.72:
		index=2 if nose.cross(offset)<0 else 3
	panel_wear[index]=minf(1.0,panel_wear[index]+amount*2.7)


var compression := 0.0
var spring_speed := 0.0
var impact := 0.0
var engine_load := 0.0
var handbrake_time := 0.0
var steering := 0.0
var sliding := false
var grip := 1.0
var braking := false
var load_shift := Vector2.ZERO
var last_velocity := Vector2.ZERO


func forward() -> Vector2:
	return Vector2.from_angle(heading)


func drive(throttle: float, turn: float, brake: bool, dt: float) -> void:
	if realistic_dry:
		drive_dry(throttle,turn,brake,dt)
		return
	impact = move_toward(impact, 0.0, 2.7*dt)
	var speed := velocity.length()
	surface_grip = wet_grip(speed) if wet_road else 1.0
	var longitudinal := velocity.dot(forward())
	engine_load = lerpf(engine_load, absf(throttle) if throttle*longitudinal >= 0.0 else 0.0, 1.0-exp(-dt*8))
	var reverse := longitudinal < -0.1
	var handbrake := brake and speed > 5.0 and not reverse
	handbrake_time = handbrake_time + dt if handbrake else 0.0
	braking = brake or throttle * longitudinal < -0.5
	var sign_drive := -1.0 if reverse else 1.0
	var slip := (velocity * sign_drive).angle_to(forward()) if speed > 0.5 else 0.0
	var correcting := turn * slip < -0.025
	var steer_rate := (13.5 if correcting or turn == 0.0 else 7.8) if sport else (11.5 if correcting or turn == 0.0 else 6.4)
	steering = move_toward(steering, turn, dt * steer_rate)
	var recovery := ((5.3 if correcting else 3.5) if sport else (4.4 if correcting else 3.15)) * (surface_grip if wet_road else 1.0)
	grip = move_toward(grip, 0.11 if handbrake else 1.0, dt * (10.0 if handbrake else recovery))
	var yaw_rate := lerpf(2.18,1.52,clampf(speed/SPORT_SPEED,0.0,1.0)) if sport else lerpf(2.05,1.64,speed/MAX_SPEED)
	if wet_road: yaw_rate *= lerpf(1.0,surface_grip,smoothstep(5.0,24.0,speed))
	var authority := clampf(longitudinal / 6.0, -1.0, 1.0)
	var kick := (1.12 if handbrake_time<0.36 else 0.38) if sport else (0.94 if handbrake_time < 0.36 else 0.3)
	var yaw := steering * authority * (yaw_rate + kick * (1.0-grip))
	if correcting and absf(slip) > 0.26:
		yaw *= 0.61
	if sport:
		# A damped yaw-rate response gives the car rotational inertia;
		# countersteering remains fast enough to recover a wet slide.
		yaw_velocity = lerpf(yaw_velocity,yaw,1.0-exp(-dt*(22.0 if correcting else 15.0)))
		heading += yaw_velocity*dt
	else:
		heading += yaw*dt

	# Separate travel direction and speed. Redirect the tires' lateral impulse
	# into the turn instead of deleting the lateral speed every frame.
	var moving := velocity * sign_drive
	var angle := moving.angle_to(forward()) if speed > 0.5 else 0.0
	var slip_limit := lerpf(0.76,0.32,grip) if sport else lerpf(0.69,0.34,grip)
	var relaxation := 1.15+grip*8.9
	if wet_road:
		# Combined longitudinal/lateral budget: braking or accelerating
		# uses some available grip, leaving more residual sideslip.
		var demand := clampf(absf(throttle)*(0.6 if braking else 0.37)+(0.55 if handbrake else 0.0),0.0,0.93)
		relaxation *= surface_grip*sqrt(1.0-demand*demand)
		slip_limit *= 1.0+(1.0-surface_grip)*0.68
	# Service braking spends part of the lateral force budget. Keep
	# unbraked throttle and steering identical to the arcade reference.
	var service := rolling_dry and throttle*longitudinal < -0.5
	var corner_demand := smoothstep(0.025,0.26,absf(angle))*smoothstep(2,14,speed)
	if service:
		relaxation *= sqrt(1.0-0.54*absf(throttle))
	elif rolling_dry and handbrake:
		relaxation *= 0.94
	var residual := clampf(angle * exp(-dt*relaxation), -slip_limit, slip_limit)
	sliding = absf(residual) > 0.11 and (grip < 0.86 or (wet_road and absf(residual)>0.20)) and speed > 5.0
	var signed_speed := speed * sign_drive
	var drag := 0.85 + 0.0025*speed*speed
	if throttle == 0.0:
		signed_speed = move_toward(signed_speed, 0.0, drag*dt)
	else:
		var target := speed_limit() if throttle > 0.0 else (-10.5 if sport else -9.0)
		var power := (14.5-6.2*pow(clampf(speed/SPORT_SPEED,0,1),2.0)) if sport else (11.5-5.0*pow(speed/MAX_SPEED,2.0))
		var accel := (19.5 if sport else 15.5) if throttle*signed_speed<0.0 else power
		if service:
			accel *= 0.74*sqrt(1.0-0.48*corner_demand*corner_demand)
		if wet_road: accel *= surface_grip
		if handbrake and throttle > 0.0:
			accel *= 0.34
		signed_speed = move_toward(signed_speed,target,accel*dt)
	var scrub := absf(residual)*(3.1 if sport else 2.6) + ((6.1 if sport else 5.8) if brake else 0.0)
	if wet_road:
		scrub *= surface_grip
		if grip < 0.86:
			scrub += absf(residual)*(1.0-surface_grip)*8.0 + (1.0-surface_grip)*speed*0.22
	signed_speed = move_toward(signed_speed,0.0,scrub*dt)
	velocity = Vector2.from_angle(heading-residual) * signed_speed
	advance(dt)
	# Visual-only energy derived from the real velocity and actual sliding
	# state of the original arcade model. No forces, steering or grip change.
	if arcade_dry_fx:
		var decel := (speed-velocity.length())/dt
		brake_scrub = smoothstep(7.0,15.0,decel)*smoothstep(4.0,18.0,speed) if service else 0.0
		var lateral_speed:=absf(forward().cross(velocity))
		var visual_slip:=smoothstep(1.4,8.5,lateral_speed)*smoothstep(0.08,0.30,absf(residual)) if sliding else 0.0
		rear_slip_energy=lerpf(rear_slip_energy,visual_slip,1.0-exp(-dt*10.0))
		front_slip_energy=rear_slip_energy*0.45
		wheel_spin_ratio=lerpf(wheel_spin_ratio,clampf(1.0+(maxf(throttle,0.0)*0.32-(0.40 if handbrake else 0.0))*rear_slip_energy,0.60,1.35),1.0-exp(-dt*12.0))



# Friction-circle tire forces at two axles; values are a tunable
# dry sports-car approximation, not manufacturer telemetric calibration.
static func tire_lateral(slip:float, corner_stiffness:float, longitudinal:float, limit:float)->float:
	var available:=sqrt(maxf(0.0,limit*limit-longitudinal*longitudinal))
	if available<0.01:return 0.0
	return -available*tanh(corner_stiffness*slip/available)


func drive_dry(throttle:float,turn:float,brake:bool,dt:float)->void:
	impact=move_toward(impact,0.0,2.7*dt)
	var nose:=forward()
	var side:=nose.rotated(PI*0.5)
	# Vector2.orthogonal() points in the opposite direction to positive
	# heading angles. Pair the lateral axis with our right-positive yaw.
	var u:=velocity.dot(nose)
	var v:=velocity.dot(side)
	var speed:=velocity.length()
	var handbrake:=brake and speed>4.5 and u>0.0
	handbrake_time=handbrake_time+dt if handbrake else 0.0
	braking=brake or throttle*u< -0.5
	surface_name="DRY ASPHALT"
	surface_grip=1.0
	engine_load=lerpf(engine_load,maxf(throttle,0.0) if u>=0.0 else absf(throttle),1.0-exp(-dt*8.0))
	# Progressive steering angle with speed: a high-speed input cannot
	# demand the same steering lock as parking. A handbrake permits drift.
	var limit:=lerpf(0.56,0.12,smoothstep(5.0,30.0,speed))
	var desired:=clampf(turn,-1.0,1.0)*limit
	steer_angle=move_toward(steer_angle,desired,dt*(2.9 if absf(desired)<absf(steer_angle) else 2.1))
	steering=clampf(steer_angle/maxf(limit,0.01),-1.0,1.0)
	# Dynamic forward/rear normal loads shift with measured acceleration.
	var wheelbase:=DRY_FRONT+DRY_REAR
	var longitudinal_accel:=clampf(load_shift.x,-DRY_MU*G,DRY_MU*G)
	var transfer:=DRY_MASS*longitudinal_accel*0.48/wheelbase
	var fz_front:=clampf(DRY_MASS*G*DRY_REAR/wheelbase-transfer,DRY_MASS*G*0.24,DRY_MASS*G*0.76)
	var fz_rear:=DRY_MASS*G-fz_front
	var front_cap:=DRY_MU*fz_front
	var rear_cap:=DRY_MU*fz_rear*(0.69 if handbrake else 1.0)
	grip=move_toward(grip,0.68 if handbrake else 1.0,dt*(4.6 if handbrake else 2.8))
	var fx_front:=0.0
	var fx_rear:=0.0
	var power:=DRY_MASS*(8.1-2.8*pow(clampf(speed/SPORT_SPEED,0,1),2.0))
	if u>0.4 and throttle<0.0:
		var service:=DRY_MASS*G*1.00*absf(throttle)
		fx_front=-service*0.64
		fx_rear=-service*0.36
	elif u< -0.4 and throttle>0.0:
		var service:=DRY_MASS*G*0.95*throttle
		fx_front=service*0.64
		fx_rear=service*0.36
	elif throttle!=0.0:
		fx_rear=power*throttle*(0.57 if throttle<0.0 else 1.0)
	if handbrake:
		# Rear brake competes with rear drive; its friction circle shrinks
		# lateral force. This makes a turn break rear grip without deleting
		# velocity or teleporting heading.
		fx_rear-=rear_cap*0.82
		fx_front-=front_cap*0.08
	fx_front=clampf(fx_front,-front_cap,front_cap)
	# Reserve rear lateral grip under power (traction control), rather
	# than saturating the rear axle and letting tiny float noise spin the car.
	var drive_cap:=rear_cap*0.88 if not handbrake and not braking else rear_cap
	fx_rear=clampf(fx_rear,-drive_cap,drive_cap)
	var direction_sign:=1.0 if u>=0.0 else -1.0
	var denom:=maxf(absf(u),2.0)
	front_slip_angle=atan2((v+DRY_FRONT*yaw_velocity)*direction_sign,denom)-steer_angle*direction_sign
	rear_slip_angle=atan2((v-DRY_REAR*yaw_velocity)*direction_sign,denom)
	var fy_front:=tire_lateral(front_slip_angle,81000.0,fx_front,front_cap)*direction_sign
	var fy_rear:=tire_lateral(rear_slip_angle,83000.0,fx_rear,rear_cap)*direction_sign
	var low:=1.0-smoothstep(1.5,5.0,speed)
	if low>0.0:
		fy_front=lerpf(fy_front,clampf(-DRY_MASS*v*2.0,-front_cap,front_cap)*0.55,low)
		fy_rear=lerpf(fy_rear,clampf(-DRY_MASS*v*2.0,-rear_cap,rear_cap)*0.45,low)
	var cos_delta:=cos(steer_angle)
	var sin_delta:=sin(steer_angle)
	var f_forward:=fx_rear+fx_front*cos_delta-fy_front*sin_delta
	var f_side:=fy_rear+fy_front*cos_delta+fx_front*sin_delta
	var drag:=0.22+0.0018*speed*speed
	if speed>0.05:
		f_forward-=drag*DRY_MASS*u/speed
		f_side-=drag*DRY_MASS*v/speed
	var force:=Vector2(f_forward,f_side).limit_length(DRY_MASS*DRY_MU*G)
	var acceleration:=(nose*force.x+side*force.y)/DRY_MASS
	velocity+=acceleration*dt
	# Stop cleanly under service braking instead of flickering reverse.
	if braking and not handbrake and u*velocity.dot(nose)<0.0 and absf(u)>0.4:
		velocity=side*velocity.dot(side)
	var yaw_accel:=(DRY_FRONT*(fy_front*cos_delta+fx_front*sin_delta)-DRY_REAR*fy_rear)/DRY_INERTIA
	yaw_accel-=yaw_velocity*0.25
	var kinematic:=u*tan(steer_angle)/wheelbase
	if not handbrake:
		# Bounded stability-control yaw moment from velocity and actual
		# wheel angle. Keep normal turns within the road's lateral budget
		# while letting deliberately unlocked rear tires drift.
		var normal_yaw_limit:=DRY_MU*G/maxf(speed,4.0)*1.13
		var sideslip:=atan2(v,maxf(absf(u),2.0))*direction_sign
		var target_yaw:=clampf(kinematic+clampf(sideslip*1.4,-0.65,0.65),-normal_yaw_limit,normal_yaw_limit)
		yaw_accel+=clampf((target_yaw-yaw_velocity)*5.5,-4.0,4.0)
	yaw_velocity+=clampf(yaw_accel,-7.0,7.0)*dt
	yaw_velocity=lerpf(yaw_velocity,kinematic,low*(1.0-exp(-dt*18.0)))
	# Keep bounded yaw and energy. Lateral force saturates instead of
	# allowing the old 4g instant arcade yaw at full speed.
	yaw_velocity=clampf(yaw_velocity,-2.0,2.0)
	heading+=yaw_velocity*dt
	if velocity.length()>speed_limit():velocity=velocity.limit_length(speed_limit())
	if velocity.dot(forward())< -10.5:velocity=velocity.limit_length(10.5)
	if throttle==0.0 and velocity.length()<0.12:velocity=Vector2.ZERO
	# Tire energy is based on local patch sliding and force, not buttons.
	var rear_speed:=absf(v-DRY_REAR*yaw_velocity)
	var front_speed:=absf(v+DRY_FRONT*yaw_velocity-u*tan(steer_angle))
	var rear_heat:=absf(fy_rear)*rear_speed+absf(fx_rear)*maxf(0.0,absf(u)*(1.0-grip))*0.55
	var front_heat:=absf(fy_front)*front_speed
	rear_slip_energy=lerpf(rear_slip_energy,clampf(rear_heat/43000.0,0.0,1.0)*smoothstep(2.5,7.0,speed),1.0-exp(-dt*8.0))
	front_slip_energy=lerpf(front_slip_energy,clampf(front_heat/43000.0,0.0,1.0)*smoothstep(2.5,7.0,speed),1.0-exp(-dt*8.0))
	sliding=rear_slip_energy>0.09 and speed>5.0 and absf(velocity.angle_to(forward()))>0.10
	wheel_spin_ratio=lerpf(wheel_spin_ratio,clampf(1.0+(throttle*0.40 if throttle>0.0 else 0.0)*rear_slip_energy-(0.45 if handbrake else 0.0),0.40,1.45),1.0-exp(-dt*12.0))
	advance(dt)


func advance(dt: float) -> void:
	if parked: return
	position += velocity * dt
	resolve_curbs()
	# Low-pass acceleration in chassis coordinates for body pitch and roll.
	var accel := (velocity - last_velocity) / dt
	var local := Vector2(forward().dot(accel), forward().cross(accel))
	load_shift = load_shift.lerp(local.limit_length(32.0), 1.0 - exp(-dt * 9.0))
	last_velocity = velocity
	var local_road := (position+Vector2.ONE*36).posmod(72.0)-Vector2.ONE*36
	var seam := absf(minf(absf(local_road.x),absf(local_road.y))-22.0)
	var bump := 0.0 if Block.unbounded else (1.0-smoothstep(0.0,0.9,seam))*smoothstep(1.0,12.0,velocity.length())
	var heave := (0.058 if sport else 0.042)*bump
	if rolling_dry:
		# Vertical acceleration of the contact plane at current speed.
		# Crest unloads the springs, concave dip compresses them.
		var offset := velocity*0.05
		var rise := Profile.height(position+offset)+Profile.height(position-offset)-2.0*Profile.height(position)
		heave = clampf(-rise/(0.05*0.05*295.0),-0.030,0.035)
	spring_speed += ((heave-compression)*275.0-16.0*spring_speed)*dt
	compression = clampf(compression+spring_speed*dt,-0.05 if sport else -0.04,0.08 if sport else 0.06)
	if sport:
		# Two damped chassis axes driven by actual measured acceleration,
		# not a decorative animation tied directly to steering input.
		var pitch_target:=clampf(load_shift.x*0.0045,-0.09,0.075)
		var roll_target:=clampf(-load_shift.y*0.007,-0.12,0.12)
		pitch_velocity+=((pitch_target-body_pitch)*155.0-19.0*pitch_velocity)*dt
		roll_velocity+=((roll_target-body_roll)*175.0-17.0*roll_velocity)*dt
		body_pitch=clampf(body_pitch+pitch_velocity*dt,-0.095,0.085)
		body_roll=clampf(body_roll+roll_velocity*dt,-0.125,0.125)


# Two overlapping discs approximate a box car and slide along the curbs.
func resolve_curbs() -> void:
	if parked: return
	for axle in [-AXLE, AXLE]:
		var center: Vector2 = position + forward() * axle
		var safe := Block.curb(center, RADIUS, district)
		var shift := safe - center
		if shift.length_squared() > 0.0000001:
			position += shift
			var normal := shift.normalized()
			var approach := minf(0.0,normal.dot(velocity))
			impact = maxf(impact,clampf((-approach-2.0)/12.0,0.0,1.0))
			damage = minf(1.0,damage+maxf(0.0,-approach-5.0)*0.055)
			velocity -= normal * approach * 1.10


# Return largest physical closing-normal speed in this car-pair contact.
# The two-disc manifold can overlap several times; callers can score one
# actual impact using this return instead of counting every overlap.
func separate(other) -> float:
	if parked:
		if not other.parked: return float(other.separate(self))
		return 0.0
	var strongest := 0.0
	var fixed: bool = other.parked
	for a in [-AXLE, AXLE]:
		for b in [-AXLE, AXLE]:
			var offset: Vector2 = position + forward() * a - other.position - other.forward() * b
			var depth := 2.0 * RADIUS - offset.length()
			if depth <= 0.0:
				continue
			var normal := offset.normalized() if offset.length() > 0.0001 else forward()
			# Roadblock cars are anchored for this game mode. Moving vehicles
			# receive the entire separation and a small rebound instead of
			# pushing a parked barrier aside or silently imparting velocity.
			position += normal * depth * (1.0 if fixed else 0.5)
			if not fixed: other.position -= normal * depth * 0.5
			var closing := minf((velocity - other.velocity).dot(normal), 0.0)
			strongest = maxf(strongest,-closing)
			var impulse := clampf((-closing-2.0)/12.0,0.0,1.0)
			var wear := maxf(0.0,-closing-5.0)*0.028
			impact = maxf(impact,impulse)
			damage = minf(1.0,damage+wear)
			other.impact=maxf(other.impact,impulse*0.82)
			other.damage=minf(1.0,other.damage+wear*0.82)
			velocity -= normal * closing * (1.08 if fixed else 0.5)
			if not fixed: other.velocity += normal * closing * 0.5
	resolve_curbs()
	if not fixed: other.resolve_curbs()
	return strongest
