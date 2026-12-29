extends SceneTree
const Camera=preload("res://game/chase_camera.gd")
const Main=preload("res://game/main.gd")
const Car=preload("res://game/car.gd")
const Profile=preload("res://game/road_profile.gd")
const Block=preload("res://game/block.gd")
var checks:=0
var failures:=0
func check(ok:bool,name:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)
func _initialize()->void:run.call_deferred()
func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await process_frame
	var nearby_detail:=0
	var distant_detail:=0
	for unit in scene.backup:
		if unit.visible:
			if unit.distant.visible:distant_detail+=1
			else:nearby_detail+=1
	check(nearby_detail>0 and distant_detail>0 and nearby_detail<scene.game.squad.cars.size()/2 and scene.game.squad.cars.size()==156,"156 simulated, close detail and bounded distant meshes even on ready screen")
	print("Opening visible police: ",nearby_detail," detailed, ",distant_detail," distant (plus primary)")
	var camera:=scene.camera
	var car:=scene.game.player
	car.velocity=Vector2(30,0)
	car.heading=0.0
	car.load_shift=Vector2(12,20)
	car.compression=0.032
	car.spring_speed=0.35
	car.body_roll=0.08
	car.impact=0.8
	for i in 90:
		camera.follow(car,false,0.132,13.0,false,false,0,0)
	check(camera.camera_heave>0.022 and camera.camera_heave<0.075 and camera.camera_load>0.60 and camera.camera_roll>0.01 and camera.camera_recoil>0.10,"actual suspension/acceleration/roll and collision respond steadily")
	var min_clearance:=INF
	var peak_roll:=0.0
	for i in 720:
		car.position=Vector2(float(i)*0.39,sin(float(i)*0.02)*45.0)
		car.heading=float(i)*0.009
		car.velocity=car.forward()*32.0
		car.load_shift=Vector2(sin(i*0.10)*16,cos(i*0.09)*30)
		car.compression=sin(i*0.13)*0.035
		car.spring_speed=cos(i*0.16)*0.8
		car.body_roll=cos(i*0.09)*0.14
		car.impact=0.9 if i%97<10 else 0.0
		camera.follow(car,false,0.132,13.0,false,false,0,0)
		peak_roll=maxf(peak_roll,absf(camera.camera_roll))
		for x in [-0.16,0.16]:
			for y in [-0.16,0.16]:
				var near_corner:=camera.position+camera.basis.x*float(x)+camera.basis.y*float(y)-camera.basis.z*camera.near
				min_clearance=minf(min_clearance,near_corner.y-Profile.height(Vector2(near_corner.x,near_corner.z)))
	check(min_clearance>0.45 and peak_roll>0.01 and peak_roll<=0.035,"bounded camera dynamics stay above terrain at 720 moving samples")
	camera.follow(car,false,0.132,8.0,false,true,0,0)
	check(camera.camera_recoil==0.0 and camera.camera_heave==0.0 and camera.camera_roll==0.0,"capture resets optical recoil")
	scene.reset()
	scene.game.player.velocity=Vector2(30,0)
	scene.lens_requested=true
	scene.game.started=true
	scene.hud.mobile_mode=false
	scene.update_lens()
	check(scene.lens_effect.visible and scene.lens_effect.material.get_shader_parameter("pace")>0.25 and scene.lens_effect.mouse_filter==Control.MOUSE_FILTER_IGNORE,"optional desktop lens follows real speed; never intercepts input")
	check(scene.lens_effect.get_rect().size.distance_to(root.get_visible_rect().size)<2.0,"lens covers logical viewport")
	scene.game.player.velocity=Vector2(7,0)
	scene.update_lens()
	check(not scene.lens_effect.visible,"lens costs no screen pass at low speed")
	scene.game.player.velocity=Vector2(32,0)
	scene.hud.mobile_mode=true
	scene.update_lens()
	check(not scene.lens_effect.visible,"mobile skips lens pass")
	scene.hud.mobile_mode=false
	scene.hud.overview=true
	scene.update_lens()
	check(not scene.lens_effect.visible,"map skips lens pass")
	scene.hud.overview=false
	scene.lens_requested=false
	scene.update_lens()
	check(not scene.lens_effect.visible,"disabled mode skips lens pass")
	scene.hud.reset_performance()
	for i in 600:scene.hud.record_frame_interval(16.0 if i<540 else 42.0)
	check(scene.hud.perf_frames.size()==600 and scene.hud.perf_median==16.0 and scene.hud.perf_p95==42.0 and scene.hud.perf_slow==60,"rolling frame counter measures tail latency and slow frames")
	for i in 600:scene.hud.record_frame_interval(17.0)
	check(scene.hud.perf_frames.size()==600 and scene.hud.perf_median==17.0 and scene.hud.perf_p95==17.0 and scene.hud.perf_slow==0,"rolling performance ring remains bounded and replaces old readings")
	scene.reset()
	check(not scene.lens_effect.visible and camera.camera_heave==0.0,"restart resets cinematic effects")
	print("Cinematic camera: 720 dynamic poses; min clearance ",min_clearance," m, max optical roll ",rad_to_deg(peak_roll)," deg")
	print(checks," cinematic camera checks, ",failures," failures")
	scene.queue_free()
	await process_frame
	quit(1 if failures else 0)
