extends SceneTree

const Main = preload("res://game/main.gd")
const Lap = preload("res://tests/lap.gd")
const Run = preload("res://game/run.gd")
var scene: Main
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func snap(id: String) -> void:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("res://screenshots/"+id+".png")
	print("Captured ",id, " ",error_string(result))
	if result!=OK:
		failures += 1


func run() -> void:
	scene = load("res://main.tscn").instantiate()
	scene.expanded=false # Preserve original compact-district replay; Metro has its own capture.
	root.add_child(scene)
	scene.hard_mode = false # Preserve original classic capture scenario.
	scene.reset(true)
	scene.set_physics_process(false)
	scene.hud.playback = true
	for i in range(65):
		await process_frame
	await snap("pickup")
	var lap := Lap.new()
	for i in range(700):
		var car := scene.game.player
		scene.game.step(1.0,lap.steer(car.position,car.heading),false,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
		if i==202:
			await snap("pursuit")
			scene.hud.debug_on = true
			scene.hud.overview = true
			scene.sync_world()
			await snap("district")
			scene.hud.overview = false
			scene.hud.debug_on = false
		if i==439:
			await snap("search")
		if i==568:
			await snap("escape")
		if scene.game.finished(): break
	if scene.game.stage!=Run.DELIVERED:
		failures += 1
	await snap("delivery")
	scene.reset(true)
	for i in range(185):
		scene.game.step(1.0,1.0 if i>=140 else 0.0,i>=140,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
	await snap("drift")
	scene.reset(false)
	for i in range(250):
		scene.game.step(1.0 if i==0 else 0.0,0.0,false,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
		if i==90:
			var event := InputEventKey.new()
			event.keycode = KEY_SHIFT
			event.pressed = true
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await snap("cruiser")
			event.pressed = false
			Input.parse_input_event(event)
			Input.flush_buffered_events()
	await snap("caught")
	await scene.shutdown(1 if failures else 0)
