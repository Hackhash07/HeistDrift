extends SceneTree

# Foreground-only wall-clock sample. Use fixed inputs, one 60 Hz simulation
# tick per rendered frame so the path and number of draw calls are repeatable.
const Main = preload("res://game/main.gd")
const ChaseLap = preload("res://tests/chase_lap.gd")
const Run = preload("res://game/run.gd")
const WARMUP := 120
const MAX_FRAMES := 3600
const REPEATS := 1
var interruptions := 0
var measuring := false


func _initialize() -> void:
	run.call_deferred()


func lost_focus() -> void:
	if measuring:
		interruptions += 1


func run() -> void:
	var scene: Main = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	root.focus_exited.connect(lost_focus)
	var times := PackedFloat64Array()
	for frame in range(WARMUP):
		await process_frame
		await RenderingServer.frame_post_draw
	var size := root.get_texture().get_size()
	print("Window %s, 3D scale %.2f, VSync mode %d, focus %s" % [
		size,root.scaling_3d_scale,DisplayServer.window_get_vsync_mode(),DisplayServer.window_is_focused()])
	if not DisplayServer.window_is_focused() or size != Vector2(1920,1080):
		printerr("Discarded. Expected focused 1920 x 1080 window.")
		await scene.shutdown(2)
		return
	measuring = true
	var previous := Time.get_ticks_usec()
	for lap_index in range(REPEATS):
		var lap := ChaseLap.new()
		scene.reset(false)
		previous = Time.get_ticks_usec()
		for frame in range(MAX_FRAMES):
			var input := lap.input_for(scene.game)
			scene.game.step(input.x,input.y,false,1.0/60.0)
			scene.sync_world()
			await process_frame
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			times.append((now-previous)/1000.0)
			previous = now
			if not DisplayServer.window_is_focused() or root.get_texture().get_size()!=size or interruptions:
				printerr("Discarded. Focus or size changed at frame ",times.size())
				await scene.shutdown(2)
				return
			if scene.game.finished(): break
		if scene.game.finished() or scene.game.elapsed<59.9:
			printerr("Discarded. Chase ended before full 60-second sample.")
			await scene.shutdown(2)
			return
	measuring = false
	var total := 0.0
	var slow := 0
	for ms in times:
		total += ms
		if ms>33.33: slow += 1
	times.sort()
	var n := times.size()
	print("Focus losses %d, full chase samples %d, frames %d, %.2f FPS" % [interruptions,REPEATS,n,n*1000.0/total])
	print("Frame ms mean %.2f median %.2f p95 %.2f p99 %.2f max %.2f. Over 33.33 ms %d" % [
		total/n,times[n>>1],times[ceili(0.95*n)-1],times[ceili(0.99*n)-1],times[-1],slow])
	await scene.shutdown()
