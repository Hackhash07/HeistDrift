extends SceneTree

# Matched headless measurements; simulated arcade physics, not real-car data.
const Car=preload("res://game/car.gd")
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Main=preload("res://game/main.gd")
const Camera=preload("res://game/chase_camera.gd")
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

func fresh(sport:bool,wet:bool)->Car:
	var c:=Car.new()
	c.sport=sport
	c.wet_road=wet
	c.district=true
	c.position=Vector2(12,36)
	c.heading=PI
	return c

func acceleration(sport:bool)->Dictionary:
	var c:=fresh(sport,true)
	var t80:=0.0
	var peak_pitch:=0.0
	var top:=0.0
	var distance:=0.0
	for i in 600:
		var before:=c.position
		c.drive(1,0,false,DT)
		distance+=before.distance_to(c.position)
		top=maxf(top,c.velocity.length())
		if c.velocity.length()>=80.0/3.6 and t80==0.0:t80=(i+1)*DT
		peak_pitch=maxf(peak_pitch,absf(c.body_pitch) if sport else absf(clampf(c.load_shift.x*0.002,-0.04,0.04)))
	return {"top":top,"t80":t80,"pitch":peak_pitch,"distance":distance}

func stop(sport:bool,wet:bool)->Dictionary:
	var c:=fresh(sport,wet)
	c.velocity=c.forward()*20.0
	c.last_velocity=c.velocity
	var origin:=c.position
	var t:=0
	var min_pitch:=0.0
	while c.velocity.dot(c.forward())>0.05 and t<240:
		c.drive(-1,0,false,DT)
		t+=1
		min_pitch=minf(min_pitch,c.body_pitch if sport else clampf(c.load_shift.x*0.002,-0.04,0.04))
	return {"distance":origin.distance_to(c.position),"time":t*DT,"pitch":min_pitch}

func drift(sport:bool,initial:float)->Dictionary:
	var c:=fresh(sport,true)
	# Open diagonal lot avoids contaminating the comparison with a curb hit.
	c.position=Vector2(144,0)
	c.heading=0.0
	c.velocity=c.forward()*initial
	c.last_velocity=c.velocity
	var roll:=0.0
	var maximum:=0.0
	for i in 30:
		c.drive(1,1,true,DT)
		maximum=maxf(maximum,absf(rad_to_deg(c.velocity.angle_to(c.forward()))))
		roll=maxf(roll,absf(c.body_roll) if sport else absf(-c.load_shift.y*0.0024))
	var speed:=c.velocity.length()
	var angle:=absf(rad_to_deg(c.velocity.angle_to(c.forward())))
	for i in 45:
		c.drive(0,-0.35 if i<9 else 0.0,false,DT)
	var recovery:=absf(rad_to_deg(c.velocity.angle_to(c.forward())))
	return {"peak":maximum,"slip":angle,"speed":speed,"recovery":recovery,"roll":roll,"impact":c.impact,"sliding":c.sliding}

func safe_camera(camera:Camera)->bool:
	var p:=camera.global_position
	var h:=tan(deg_to_rad(camera.fov*0.5))*camera.near
	var w:=h*16.0/9.0
	var basis:=camera.global_transform.basis
	var front:=p-basis.z*camera.near
	var corners: Array[Vector3]=[p,camera.aim_at]
	for x in [-1.0,1.0]:
		for y in [-1.0,1.0]:corners.append(front+basis.x*w*x+basis.y*h*y)
	for corner in corners:
		var planar:=Vector2(corner.x,corner.z)
		if not corner.is_finite() or planar.distance_to(Block.curb(planar,0.0,true))>0.001:return false
	return true

func run()->void:
	Metro.enabled=true
	Metro.build()
	var old:=acceleration(false)
	var now:=acceleration(true)
	print("Acceleration previous ",old," sport ",now)
	check(is_equal_approx(old.top,Car.MAX_SPEED) and is_equal_approx(now.top,Car.SPORT_SPEED),"new higher stable speed ceiling")
	check(now.t80>0 and now.t80<old.t80*0.9,"faster measured wet acceleration to 80km/h")
	check(now.pitch>old.pitch*1.5 and now.pitch<=0.085,"actual acceleration yields larger bounded suspension pitch")
	var old_stop:=stop(false,true)
	var new_stop:=stop(true,true)
	var dry:=stop(true,false)
	print("Braking previous wet ",old_stop," sport wet ",new_stop," sport dry ",dry)
	check(new_stop.distance<old_stop.distance*0.9 and new_stop.time<old_stop.time,"stronger braking from matched speed")
	check(new_stop.distance>dry.distance*1.05 and new_stop.distance<dry.distance*1.6,"wet road still reduces braking traction")
	check(new_stop.pitch<0 and absf(new_stop.pitch)>absf(old_stop.pitch)*1.3,"larger pitch under braking in opposite direction")
	for initial in [12.0,16.0,20.0]:
		var before:=drift(false,initial)
		var after:=drift(true,initial)
		print("Wet drift at ",initial," prior ",before," sport ",after)
		check(after.slip>12.0 and after.peak<50.0 and after.speed>initial*0.62,"expressive skid without runaway spin or dead stop")
		check(after.recovery<5.0 and not after.sliding,"release and countersteer recover the slip")
		check(after.roll>before.roll and after.roll<=0.125,"stronger bounded lateral body roll")
	var car:=fresh(true,true)
	car.position=Vector2(32,-12)
	car.heading=PI
	car.velocity=car.forward()*Car.SPORT_SPEED
	car.last_velocity=car.velocity
	var damage:=0.0
	var peak:=0.0
	for tick in 30:
		car.drive(1,0,false,DT)
		damage=maxf(damage,car.damage)
		peak=maxf(peak,car.impact)
	print("Sport impact damage=",damage," peak=",peak," final=",car.position)
	check(peak>0.1 and damage>0 and car.position.x>=26.0,"high-speed collision stays outside wall and registers damage")
	var camera:=Camera.new()
	root.add_child(camera)
	var poses:=0
	var unsafe:=0
	for point in [Vector2(27.4,0),Vector2(36,36),Vector2(-36,36),Vector2(4580,36),Vector2(195,0),Vector2(144,0)]:
		for i in 16:
			car=fresh(true,true)
			car.position=point
			car.heading=i*TAU/16.0
			car.velocity=car.forward()*Car.SPORT_SPEED
			car.load_shift=Vector2(17,26)
			car.steering=1.0
			car.resolve_curbs()
			camera.heading=car.heading+PI/4.0
			camera.arm=5.9
			camera.follow(car,false,0.13,3.0,false,false,0)
			poses+=1;unsafe+=int(not safe_camera(camera))
			camera.follow(car,false,0.13,3.0,false,false,1)
			poses+=1;unsafe+=int(not safe_camera(camera))
			car.velocity=Vector2.ZERO
			for frame in 8:
				camera.follow(car,false,0.13,3.0,false,true,0)
				poses+=1;unsafe+=int(not safe_camera(camera))
	print("Sport camera ",poses," poses unsafe ",unsafe)
	check(unsafe==0,"new camera boom, near-plane and aim safe during turns, rear view and capture")
	camera.queue_free()
	await process_frame
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	check(scene.game.player.sport and scene.game.squad.cars[0].sport and not scene.game.mission,"actual game enables sport physics without cargo mode")
	check(scene.game.squad.drivers[0].cruise>scene.game.player.speed_limit(),"primary police can close on new top speed")
	var g:=scene.game
	for tick in 45:g.step(1,0,false,DT)
	scene.sync_world()
	check(is_equal_approx(scene.player.chassis.rotation.z,g.player.body_pitch),"render scene consumes simulated pitch")
	scene.game.player.body_roll=0.10
	scene.sync_world()
	check(is_equal_approx(scene.player.chassis.rotation.x,0.10),"render scene consumes simulated roll")
	var ref:=Run.new(true,false,true,true,false)
	check(not ref.player.sport and ref.player.speed_limit()==Car.MAX_SPEED,"previous chase physics retained for matched comparison")
	print(checks," sport dynamics checks, ",failures," failures")
	quit(1 if failures else 0)
