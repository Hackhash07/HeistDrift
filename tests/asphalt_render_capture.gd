extends SceneTree
# Foreground-only user-approved visual audit. No user input/desktop automation.
const Main=preload("res://game/main.gd")
const Squad=preload("res://ai/squad.gd")
const DT:=1.0/60.0
const DIR:="res://.checks/dot-tire-pbr/rendered/"
var scene:Main
var failures:=0
func _initialize()->void:run.call_deferred()
func snap(name:String)->void:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var err:=img.save_png(DIR+name+".png")
	print("Rendered ",name," ",img.get_size()," ",error_string(err)," focused ",DisplayServer.window_is_focused())
	if err!=OK:failures+=1
func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	scene=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	scene.hud.playback=true
	for i in 90:await process_frame
	await snap("01-ready")
	var took:=false
	for tick in 480:
		scene.step_simulation(1,0,false,DT)
		scene.update_camera(0.17)
		if tick%12==0:await process_frame
		for i in scene.game.squad.mobile_count:
			var car:=scene.game.squad.cars[i]
			var delta:=car.position-scene.game.player.position
			if not took and tick>30 and delta.dot(scene.game.player.forward())>9.0 and delta.length()<65.0 and absf(delta.cross(scene.game.player.forward()))<16.0 and car.forward().dot(scene.game.player.forward())< -0.55 and car.velocity.length()>4.0:
				await snap("02-oncoming")
				took=true
		if took:break
	print("Actual moving front screenshot ",took)
	if not took:failures+=1
	# Isolated drift visual fixture; effects and source geometry are the
	# same as playable mode, only pursuers disabled for this camera check.
	scene.reset();scene.game.squad.active.fill(false);scene.game.squad.pressure_director=false;scene.game.squad.opposing_waves=false
	for i in 220:
		scene.step_simulation(1.0,0.0,false,DT)
		scene.update_camera(0.20)
	for i in 60:
		scene.step_simulation(0.7,1.0,true,DT)
		scene.update_camera(0.20)
		if i%12==0:await process_frame
	print("Drift slip ",scene.game.player.rear_slip_energy," puffs ",scene.dry_fx.smoke.size()," chips ",scene.dry_fx.debris.size()," marks ",scene.dry_fx.mark_count)
	await snap("03-drift-chase")
	var car:=scene.game.player
	var face:=car.forward()
	var side:=face.orthogonal()
	var base:=Vector3(car.position.x,0,car.position.y)
	scene.camera.position=base+Vector3(-face.x*5+side.x*4,2.25,-face.y*5+side.y*4)
	scene.camera.look_at(base+Vector3.UP*0.7,Vector3.UP)
	scene.camera.fov=54.0
	await snap("04-drift-three-quarter")
	for i in 200:
		var angle:=car.velocity.angle_to(car.forward())
		scene.step_simulation(0,clampf(-angle*1.7,-0.65,0.65),false,DT)
	scene.update_camera(1.0)
	await snap("05-recovered")
	# Look back toward the actual tire-mark field, not a fabricated scene.
	var mark=scene.dry_fx.mark_records[scene.dry_fx.mark_records.size()/2] if not scene.dry_fx.mark_records.is_empty() else null
	if mark!=null:
		var p:Vector3=mark.pose.origin
		scene.camera.position=p+Vector3(1.2,1.35,2.35)
		scene.camera.look_at(p,Vector3.UP)
		scene.camera.fov=53.0
		await snap("06-track-close")
	scene.reset()
	for tick in 300:
		var steer:=1.0 if tick>=147 and tick<163 else -1.0 if tick>=163 and tick<179 else 0.0
		scene.step_simulation(1,steer,false,DT)
		scene.update_camera(0.13)
		if tick==137:await snap("09-warning")
	if scene.game.squad.crossing.dodges<1:failures+=1
	await snap("10-dodge")
	scene.reset()
	var hit:=false
	for tick in 7200:
		var player:=scene.game.player
		var brake:=player.velocity.length()>1.0 and player.velocity.dot(player.forward())>0.0
		scene.step_simulation(1.0 if tick<150 else (-1.0 if brake else 0.0),0.0,false,DT)
		scene.update_camera(0.13)
		if tick%12==0:await process_frame
		if not hit and scene.game.squad.police_damage>0.05:
			await snap("07-impact")
			hit=true
		if scene.game.finished():break
	print("Rendered damage end ",scene.game.squad.police_damage," hits ",scene.game.squad.damaging_hits," elapsed ",scene.game.elapsed)
	if not hit or not scene.game.finished() or scene.game.squad.police_damage<1.0:failures+=1
	if scene.game.finished():await snap("08-caught")
	scene.reset()
	if scene.game.started or scene.game.squad.police_damage>0.0:failures+=1
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for phone in [Vector2i(320,568),Vector2i(360,800),Vector2i(390,844)]:
		root.size=phone
		for n in 4:await process_frame
		scene.refresh_touch_layout()
		scene.update_camera(1.0)
		await snap("portrait-%d"%phone.x)
	await scene.shutdown(failures)
