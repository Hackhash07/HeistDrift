extends SceneTree
# Pending rendered check. Never run while an interactive play window is open.
const Main = preload("res://game/main.gd")
const Run = preload("res://game/run.gd")
const HardLap = preload("res://tests/hard_lap.gd")
var failures := 0
var scene: Main

func _initialize() -> void:
	run.call_deferred()

func snap(label: String) -> void:
	for i in range(6): await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png("res://screenshots/hard-"+label+".png")
	print("Hard capture ",label," ",error_string(err))
	if err!=OK: failures+=1

func run() -> void:
	scene=load("res://main.tscn").instantiate()
	scene.expanded=false
	scene.expanded=false # Preserve original compact-district replay; Metro has its own capture.
	root.add_child(scene)
	scene.reset(true)
	scene.set_physics_process(false)
	scene.hud.playback=true
	for i in range(90): await process_frame
	await snap("pickup")
	var lap:=HardLap.new()
	for i in range(2400):
		var old_stage:=scene.game.stage
		var input:=lap.input_for(scene.game)
		scene.game.step(input.x,input.y,false,1.0/60.0)
		scene.sync_world()
		scene.update_camera(0.13)
		if i==430: await snap("four-units")
		if i==1080: await snap("search")
		if old_stage==Run.HUNT and scene.game.stage==Run.RETURN: await snap("escape")
		if scene.game.finished(): break
	if scene.game.stage!=Run.DELIVERED: failures+=1
	await snap("delivery")
	await scene.shutdown(1 if failures else 0)
