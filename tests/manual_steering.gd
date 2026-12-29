extends SceneTree
const Main=preload("res://game/main.gd")
const RunCar=preload("res://game/car.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()
func key(k:Key,pressed:bool,physical:=false)->void:
	var e:=InputEventKey.new()
	e.pressed=pressed
	if physical:e.physical_keycode=k
	else:e.keycode=k
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	for case in [[KEY_RIGHT,false,1.0],[KEY_LEFT,false,-1.0],[KEY_D,true,1.0],[KEY_A,true,-1.0]]:
		scene.reset()
		var g:=scene.game
		g.squad.active.fill(false);g.squad.pressure_director=false;g.squad.opposing_waves=false
		key(KEY_W,true,true)
		for i in 220:scene._physics_process(DT)
		var starting_speed:=g.player.velocity.length()
		var starting_heading:=g.player.heading
		var starting_position:=g.player.position
		key(case[0],true,case[1])
		var input_read:=scene.held(KEY_D,KEY_RIGHT)-scene.held(KEY_A,KEY_LEFT)
		var peak_steer:=0.0
		for i in 75:
			scene._physics_process(DT)
			peak_steer=maxf(peak_steer,absf(g.player.steering))
		key(case[0],false,case[1]);key(KEY_W,false,true)
		var delta:=wrapf(g.player.heading-starting_heading,-PI,PI)
		var across:=(g.player.position-starting_position).dot(Vector2.from_angle(starting_heading).rotated(PI*0.5))
		print("Key ",case[0]," physical ",case[1]," speed ",starting_speed," input ",input_read," angle ",rad_to_deg(delta),"deg lateral travel ",across,"m steer ",peak_steer)
		check(input_read==case[2] and starting_speed>15.0,"actual key handling drives and reads turn")
		check(delta*case[2]>0.13 and across*case[2]>1.0 and peak_steer>0.05,"actual input turns both the body and travel path")
	# An exact paired control trajectory: visual slip-energy updates cannot
	# change old arcade motion, speed, steering, damage or grip.
	var a:=RunCar.new()
	var b:=RunCar.new()
	a.sport=true;b.sport=true;a.district=true;b.district=true
	b.arcade_dry_fx=true
	for i in 600:
		var throttle:=1.0 if i<330 else (-0.5 if i<380 else 0.0)
		var steer:=0.0 if i<150 else (0.8 if i<240 else -0.45)
		var drift:=i>=175 and i<240
		a.drive(throttle,steer,drift,DT);b.drive(throttle,steer,drift,DT)
	check(a.position==b.position and a.velocity==b.velocity and a.heading==b.heading and a.grip==b.grip and a.damage==b.damage,"matched old and visual-only arcade trajectory exactly equal")
	print(checks," manual steering checks, ",failures," failures")
	quit(1 if failures else 0)
