extends SceneTree
const Main = preload("res://game/main.gd")
const Run = preload("res://game/run.gd")
const Pursuit = preload("res://ai/pursuit.gd")
var checks := 0
var failed := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene: Main = load("res://main.tscn").instantiate()
	scene.expanded=false
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	scene.reset(false)
	var game := scene.game
	var car := game.player
	var fov := scene.camera.fov
	game.started = true
	car.velocity = car.forward()*21.0
	car.load_shift = Vector2(0,19)
	car.steering = 0.8
	scene.update_camera(0.14)
	check(scene.camera.fov>fov and scene.camera.fov<fov+2,"speed response damped")
	for i in range(36): scene.update_camera(0.14)
	check(scene.camera.corner>0.3 and scene.camera.fov>fov+4,"camera leans in fast corner")
	for model in [scene.player,scene.police]:
		model.sync(car,0.0)
		var inner := 0.0
		var outer := 0.0
		for wheel in model.wheels:
			if wheel.position.x>0:
				if wheel.position.z>0: inner=absf(wheel.rotation.y)
				else: outer=absf(wheel.rotation.y)
				check(wheel.rotation.x>0.001 and wheel.rotation.x<0.08,"bounded front caster lean")
			else:
				check(is_zero_approx(wheel.rotation.y),"no rear steering")
		check(inner>outer and outer>0,"inside tire turns tighter")
	var sound := scene.sound
	var dry := sound.mix_levels(game)
	car.velocity = car.forward().rotated(0.45)*21.0
	car.impact = 1.0
	car.engine_load = 1.0
	var wet := sound.mix_levels(game)
	check(wet[1]>dry[1] and wet[4]>dry[4] and wet[5]>dry[5],"independent skid, engine and impact")
	game.stage=Run.RETURN
	check(sound.mix_levels(game)[2]==0.0,"no post-escape siren")
	scene.sync_world()
	check(scene.city.road.get_shader_parameter("patrol").x==game.police.position.x,"coasting car keeps shadow")
	var total := 0.0
	for amount in wet: total+=amount
	check(total<0.91,"conservative summed gain")
	for i in range(7):
		var stream := sound.waveform(i)
		var pcm := stream.data
		var peak := 0
		for j in range(0,pcm.size(),2): peak=maxi(peak,absi(pcm.decode_s16(j)))
		print("PCM ",i," peak ",peak)
		check(peak>500 and peak<32767,"nonempty PCM without clipping")
	sound.shutdown()
	var eye := Pursuit.new()
	eye.observe(Vector2(0,36),Vector2.RIGHT,Vector2(4,36),1.24)
	check(eye.contact_time>1.2,"pressure just below capture")
	eye.observe(Vector2(0,36),Vector2.RIGHT,Vector2(6,36),0.02)
	check(eye.contact_time==0 and not eye.finished(),"near miss clears pressure")
	print(checks," motion/audio checks, ",failed," failures")
	quit(1 if failed else 0)
