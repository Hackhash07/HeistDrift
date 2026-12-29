extends SceneTree
# 1080p isolated foreground benchmark; actual default, deterministic
# 60-Hz reactive chase input, no game-state teleports. Tire effects arise from real tire slip.
const Main=preload("res://game/main.gd")
const Squad=preload("res://ai/squad.gd")
const DT:=1.0/60.0
var interruptions:=0
var measuring:=false
func _initialize()->void:run.call_deferred()
func lost_focus()->void:
	if measuring:interruptions+=1
func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	root.focus_exited.connect(lost_focus)
	for i in 120:
		await process_frame
		await RenderingServer.frame_post_draw
	var size:=root.get_texture().get_size()
	print("Viewport ",size," focused ",DisplayServer.window_is_focused()," scale ",root.scaling_3d_scale," vsync ",DisplayServer.window_get_vsync_mode())
	if size!=Vector2(1920,1080) or not DisplayServer.window_is_focused() or not is_equal_approx(root.scaling_3d_scale,1.0):
		printerr("INVALID 1080p benchmark: initial viewport/focus/scale mismatch")
		await scene.shutdown(2);return
	var stress:=OS.get_cmdline_user_args().has("--drift-stress")
	var restarts:=0
	var hits:=0
	var times:=PackedFloat64Array()
	var choice:=PI
	var peak_draws:=0
	var peak_smoke:=0
	var max_marks:=0
	var before:=Time.get_ticks_usec()
	measuring=true
	for tick in 3600:
		var g:=scene.game
		if tick%36==0:
			var best:=-INF
			var heading_choice:=choice
			for offset in [0.0,-0.38,0.38,-0.82,0.82,-1.25,1.25]:
				var heading:=g.player.heading+float(offset)
				var motion:=Vector2.from_angle(heading)*26.0
				var nearest:=100.0
				for i in g.squad.mobile_count:
					var unit:=g.squad.cars[i]
					var d:=unit.position-g.player.position
					if d.length()>135.0:continue
					var rel:=unit.velocity-motion
					var t:=clampf(-d.dot(rel)/maxf(rel.length_squared(),0.01),0.0,3.0)
					nearest=minf(nearest,(d+rel*t).length())
				var score:=nearest-absf(float(offset))*6.0
				if score>best:best=score;heading_choice=heading
			choice=heading_choice
		var steer:=clampf(wrapf(choice-g.player.heading,-PI,PI)*3.0,-1.0,1.0)
		var drift:=stress and tick%236>=163 and tick%236<201
		if drift:steer=1.0 if tick%472<236 else -1.0
		scene.step_simulation(1.0 if drift or g.player.velocity.length()<28.0 else 0.0,steer,drift,DT)
		scene._process(DT)
		peak_smoke=maxi(peak_smoke,scene.dry_fx.smoke.size())
		max_marks=maxi(max_marks,scene.dry_fx.mark_count)
		await process_frame
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append(float(now-before)/1000.0);before=now
		if interruptions or not DisplayServer.window_is_focused() or root.get_texture().get_size()!=size or not is_equal_approx(root.scaling_3d_scale,1.0):
			printerr("INVALID 1080p benchmark: lost focus, size or scale at frame ",times.size())
			await scene.shutdown(2);return
		peak_draws=maxi(peak_draws,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if g.finished():
			if not stress:break
			restarts+=1
			hits+=g.squad.damaging_hits
			scene.reset()
	measuring=false
	var elapsed:=scene.game.elapsed
	if stress:
		elapsed=times.size()*DT
		print("Stress restarts ",restarts," hits ",hits+scene.game.squad.damaging_hits)
	if elapsed<59.9 or scene.game.finished() or (stress and peak_smoke==0):
		printerr("INVALID full benchmark: chase ended at ",elapsed,"s / ",times.size()," frames")
		await scene.shutdown(2);return
	var total:=0.0
	var slow:=0
	for ms in times:
		total+=ms;slow+=int(ms>33.33)
	times.sort()
	var n:=times.size()
	print("VALID 1080p simulation ",elapsed,"s frames ",n," FPS ",n*1000.0/total," focus losses ",interruptions," peak smoke ",peak_smoke," peak marks ",max_marks)
	print("Peak draw calls ",peak_draws," damage ",scene.game.squad.police_damage," active ",scene.game.squad.count_active())
	print("Frame ms mean ",total/n," median ",times[n>>1]," p95 ",times[ceili(n*0.95)-1]," p99 ",times[ceili(n*0.99)-1]," max ",times[-1]," >33.33ms ",slow)
	await scene.shutdown()
