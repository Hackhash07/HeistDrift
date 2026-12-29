extends SceneTree

# Exercise Godot's input dispatch, HUD, route overlay and restart wiring.
const Run = preload("res://game/run.gd")
const Block = preload("res://game/block.gd")
const Main = preload("res://game/main.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL  ", message)
		failures += 1


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func run() -> void:
	var scene: Main = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	scene.hard_mode = false # Historical internal scenario, not a player mode.
	scene.reset(true)
	check(scene.game.mission and not scene.player.cargo.visible, "mission starts empty")
	check(scene.player.wheels.size()==4,"four imported wheels")
	tap(KEY_M)
	check(scene.sound.muted and scene.hud.muted,"mute")
	scene.reset(false)
	check(not scene.game.mission, "immediate chase")
	check(not scene.path_view.visible, "debug hidden on launch")
	tap(KEY_F3)
	scene._physics_process(1.0/60.0)
	check(scene.path_view.mesh.get_surface_count() == 1, "debug geometry present")
	tap(KEY_F3)
	check(not scene.path_view.visible and not scene.hud.debug_on, "hide path")
	tap(KEY_F3)
	check(scene.path_view.visible and scene.hud.debug_on, "restore path")
	tap(KEY_TAB)
	check(scene.hud.overview, "overview")
	tap(KEY_TAB)
	check(not scene.hud.overview, "follow camera")
	key(KEY_W, true)
	for tick in range(120):
		scene._physics_process(1.0/60.0)
	check(scene.game.started and scene.game.player.position.x < 0.0, "accelerate")
	key(KEY_D, true)
	key(KEY_SPACE, true)
	for tick in range(25):
		scene._physics_process(1.0/60.0)
	check(scene.game.player.sliding and scene.marks.multimesh.visible_instance_count > 0, "drift marks")
	key(KEY_W, false)
	key(KEY_D, false)
	key(KEY_SPACE, false)
	tap(KEY_R)
	check(not scene.game.started and scene.marks.multimesh.visible_instance_count == 0, "clean restart")
	key(KEY_DOWN, true)
	scene._physics_process(1.0/60.0)
	key(KEY_DOWN, false)
	check(scene.game.player.position.x > 12.0, "reverse arrow")
	for tick in range(360):
		scene._physics_process(1.0/60.0)
	check(scene.game.pursuit.finished(), "run ends")
	tap(KEY_R)
	check(not scene.game.pursuit.finished() and scene.hud.game == scene.game, "restart after end")
	tap(KEY_F3)
	scene.reset(true)
	key(KEY_W,true)
	var leg := 0
	var clear := true
	var saw_case := false
	for tick in range(900):
		var car := scene.game.player
		var distance: float = [car.position.x+36,car.position.y+36,36-car.position.x,100.0][leg]
		if leg<3 and distance<18.0:
			leg += 1
		var target: float = [PI,1.5*PI,TAU,1.5*PI][leg]
		var error := wrapf(target-car.heading,-PI,PI)-car.steering*0.058
		key(KEY_D,error>0.015)
		key(KEY_A,error< -0.015)
		scene._physics_process(1.0/60)
		scene.update_camera(0.13)
		var camera_pos := Vector2(scene.camera.position.x,scene.camera.position.z)
		clear = clear and Block.line_clear(car.position,camera_pos,0.0,true)
		saw_case = saw_case or (scene.player.cargo.visible and scene.police.visible)
		if scene.game.finished():
			break
	for code in [KEY_W,KEY_A,KEY_D]:
		key(code,false)
	check(saw_case,"case mounted on pickup")
	check(clear,"camera clear through three junctions")
	check(scene.game.stage==Run.DELIVERED,"keyboard event mission delivery")
	tap(KEY_R)
	check(scene.game.stage==Run.PICKUP and not scene.player.cargo.visible,"restart after delivery")
	await process_frame
	print("%d scene checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
