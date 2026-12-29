extends SceneTree
# Temporary in-process tap of this game's master bus. No microphone access.
const Main=preload("res://game/main.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	var out:=AudioEffectRecord.new()
	AudioServer.add_bus_effect(0,out)
	await create_timer(0.4).timeout
	out.set_recording_active(true)
	for frame in range(360):
		scene.game.step(1.0,1.0 if frame>=142 and frame<187 else 0.0,frame>=142 and frame<180,1.0/60.0)
		scene.sync_world()
		await process_frame
	out.set_recording_active(false)
	var recording:=out.get_recording()
	print("Sample seconds ",recording.get_length()," status ",recording.save_to_wav("res://.checks/current/mix.wav"))
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	await scene.shutdown()
