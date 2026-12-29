extends SceneTree
const Car=preload("res://game/car.gd")
const Block=preload("res://game/block.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func fresh(speed:=0.0)->Car:
	var c:=Car.new()
	c.realistic_dry=true;c.sport=true;c.district=true
	c.velocity=c.forward()*speed;c.last_velocity=c.velocity
	return c
func _initialize()->void:
	Block.unbounded=true
	var c:=fresh()
	var t100:=-1.0
	var peak:=0.0
	for i in 600:
		var before:=c.velocity
		c.drive(1,0,false,DT)
		peak=maxf(peak,c.velocity.distance_to(before)/DT)
		if c.velocity.length()>=100.0/3.6 and t100<0.0:t100=(i+1)*DT
	print("Dry acceleration 0-100 ",t100,"s, max ",peak," m/s², cap ",c.velocity.length())
	check(t100>2.5 and t100<12.0 and is_equal_approx(c.velocity.length(),30.0),"bounded acceleration and existing speed cap")
	check(peak<=Car.DRY_MU*Car.G+0.1,"no superhuman longitudinal acceleration")
	c=fresh(20.0)
	var count:=0
	var min_pitch:=0.0
	var decel:=0.0
	var start:=c.position
	while c.velocity.dot(c.forward())>0.05 and count<240:
		var before:=c.velocity
		c.drive(-1,0,false,DT)
		decel=maxf(decel,c.velocity.distance_to(before)/DT)
		min_pitch=minf(min_pitch,c.body_pitch)
		count+=1
	var distance:=start.distance_to(c.position)
	print("Dry braking 72km/h -> stop ",distance,"m / ",count*DT,"s peak ",decel," m/s² pitch ",min_pitch)
	check(distance>=14.0 and distance<=30.0 and count*DT>=1.4 and count*DT<3.5,"dry stop is in plausible ~1g range")
	check(decel<=Car.DRY_MU*Car.G+0.15 and min_pitch< -0.02,"braking obeys traction and transfers chassis weight")
	var circle_budget:=true
	for slip in [-0.4,-0.12,0.0,0.12,0.4]:
		for demand in [0.0,2000.0,5500.0]:
			var lateral:=Car.tire_lateral(slip,81000.0,demand,6000.0)
			circle_budget=circle_budget and Vector2(demand,lateral).length()<=6000.001 and lateral*slip<=0.001
	check(circle_budget,"combined longitudinal and lateral friction ellipse")
	c=fresh(25.0)
	var max_g:=0.0
	var turn_energy:=0.0
	for i in 60:
		var before:=c.velocity
		c.drive(0.0,1.0,false,DT)
		max_g=maxf(max_g,c.velocity.distance_to(before)/DT/Car.G)
		turn_energy=maxf(turn_energy,c.rear_slip_energy)
	print("Dry high-speed turn ",max_g,"g, rear slip energy ",turn_energy," yaw ",c.yaw_velocity)
	check(max_g<=Car.DRY_MU+0.02 and c.heading>0.05,"high-speed corner follows lateral-force limit rather than instant turn")
	c=fresh(23.0)
	var peak_slip:=0.0
	var rear_energy:=0.0
	var front_energy:=0.0
	var roll:=0.0
	var slide_ticks:=0
	for i in 48:
		c.drive(0.7,1.0,true,DT)
		peak_slip=maxf(peak_slip,absf(rad_to_deg(c.velocity.angle_to(c.forward()))))
		rear_energy=maxf(rear_energy,c.rear_slip_energy)
		front_energy=maxf(front_energy,c.front_slip_energy)
		roll=maxf(roll,absf(c.body_roll))
		slide_ticks+=int(c.sliding)
	var skid_speed:=c.velocity.length()
	for i in 180:
		var angle:=c.velocity.angle_to(c.forward())
		c.drive(0.15,clampf(-angle*1.7,-0.65,0.65),false,DT)
	var recovery:=absf(rad_to_deg(c.velocity.angle_to(c.forward())))
	print("Dry drift peak ",peak_slip,"° speed ",skid_speed," rear energy ",rear_energy," front energy ",front_energy," slide ticks ",slide_ticks," roll ",roll," recovery ",recovery," final rear energy ",c.rear_slip_energy)
	check(peak_slip>=12.0 and peak_slip<80.0 and skid_speed>9.0 and slide_ticks>0,"real rear slip and preserved momentum")
	check(rear_energy>0.09 and roll>0.01,"slip energy and body roll drive tire effects")
	check(recovery<8.0 and c.rear_slip_energy<0.12 and not c.sliding,"countersteer and release recover grip and extinguish smoke input")
	print(checks," dry tire physics checks, ",failures," failures")
	quit(1 if failures else 0)
