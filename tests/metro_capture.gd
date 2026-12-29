extends SceneTree
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Lap=preload("res://tests/metro_lap.gd")
var scene: Main
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func snap(id: String) -> void:
	for n in 5: await process_frame
	await RenderingServer.frame_post_draw
	var result:=root.get_texture().get_image().save_png("res://screenshots/metro-"+id+".png")
	print(id," ",error_string(result))
	if result!=OK: failures+=1

func run() -> void:
	scene=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.reset(true)
	scene.set_physics_process(false)
	scene.hud.playback=true
	for n in 30: await process_frame
	await snap("pickup")
	var lap:=Lap.new()
	for tick in 3000:
		var u:=lap.input_for(scene.game)
		scene.game.step(u.x,u.y,false,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
		if tick==236:
			await snap("roadblock")
			scene.hud.overview=true
			await snap("map")
			scene.hud.overview=false
		if tick==708: await snap("outskirts")
		if tick==1030: await snap("pursuit")
		if scene.game.finished(): break
	print("delivery run ",scene.game.stage," ",scene.game.elapsed)
	if scene.game.stage!=Run.DELIVERED: failures+=1
	await snap("delivery")
	scene.reset(true)
	for tick in 700:
		scene.game.step(1.0 if scene.game.stage==Run.PICKUP else -1.0,0,false,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
		if scene.game.finished(): break
	if not scene.game.finished(): failures+=1
	await snap("capture")
	scene.reset(true)
	for tick in 185:
		scene.game.step(1,1 if tick>140 else 0,tick>140,1.0/60)
		scene.sync_world()
		scene.update_camera(0.13)
	await snap("drift")
	await scene.shutdown(1 if failures else 0)
