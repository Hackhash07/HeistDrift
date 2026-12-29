extends SceneTree
const Run = preload("res://game/run.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const HardLap = preload("res://tests/hard_lap.gd")
const Main = preload("res://game/main.gd")
const Car = preload("res://game/car.gd")
var checks := 0
var failed := 0
const DT := 1.0/60.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",what)

func run() -> void:
	var scene: Main = load("res://main.tscn").instantiate()
	scene.expanded=false # Keep the original four-unit regression fixture.
	root.add_child(scene)
	scene.reset(true)
	scene.set_physics_process(false)
	await process_frame
	check(scene.game.hard_mode and scene.game.player.wet_road,"hard wet mode default")
	check(scene.backup.size()==3 and not scene.police.visible,"four cruiser nodes, none chasing before pickup")
	check(scene.rain.visible and scene.rain.material!=null,"rain overlay wired")
	check(scene.city.architecture_counts.size()==6 and scene.city.architecture_counts.min()>0,"six building archetypes instantiated")
	var lap := HardLap.new()
	var g := scene.game
	var got_cargo := false
	var all_active := false
	var every_visible := false
	var saw_lock := false
	var saw_search := false
	var release_time := -1.0
	var pickup_tick := -1
	var return_tick := -1
	var delivered_tick := -1
	var no_illegal_escape := true
	var no_hidden_updates := true
	var disengaged_visible := false
	for tick in range(2400):
		var old_stage := g.stage
		var prior_report := g.pursuit.last_seen
		var input := lap.input_for(g)
		g.step(input.x,input.y,false,DT)
		scene.sync_world()
		if g.stage == Run.HUNT and old_stage == Run.PICKUP: pickup_tick=tick
		got_cargo = got_cargo or scene.player.cargo.visible
		all_active = all_active or g.squad.count_active()==4
		if g.stage==Run.HUNT:
			var shown := int(scene.police.visible)
			for c in scene.backup: shown += int(c.visible)
			every_visible = every_visible or shown==4
			saw_lock = saw_lock or g.squad.seen_count>0
			saw_search = saw_search or g.pursuit.state==Pursuit.LOST
			if g.squad.seen_count>0: no_illegal_escape = no_illegal_escape and g.pursuit.unseen_time==0.0
			elif old_stage==Run.HUNT: no_hidden_updates = no_hidden_updates and g.pursuit.last_seen==prior_report
		if g.stage==Run.RETURN and old_stage==Run.HUNT:
			return_tick=tick
			release_time=g.pursuit.unseen_time
			disengaged_visible=scene.police.visible and scene.police.blue.light_energy==0.0 and scene.backup[2].visible
		if g.finished():
			if g.stage==Run.DELIVERED: delivered_tick=tick
			break
	check(got_cargo and pickup_tick>=0,"pickup mounts cargo")
	check(all_active and every_visible,"all four cruisers activate and show")
	check(saw_lock and saw_search and no_illegal_escape,"all-unit perception reset and search")
	check(no_hidden_updates,"no new shared sighting when all units blind")
	check(return_tick>pickup_tick and release_time>=g.escape_seconds() and disengaged_visible,"escape only after all eyes lose sight; cruisers remain and siren lights off")
	check(g.stage==Run.DELIVERED and delivered_tick>return_tick,"hard route delivers through real simulation inputs")
	print("Hard mission ticks pickup %d, escape %d, delivered %d; %.2f s" % [pickup_tick,return_tick,delivered_tick,g.elapsed])
	var caught := Run.new(true,false,true)
	for i in range(1200):
		caught.step(1.0 if i==0 else 0.0,0.0,false,DT)
		if caught.finished(): break
	check(caught.pursuit.state==Pursuit.CAUGHT,"stationary runner caught in hard mode")
	check(caught.player.velocity==Vector2.ZERO and caught.capture_speed>=0.0,"capture freezes driving speed, records captured speed")
	var held := false
	for eye in caught.squad.eyes:
		held = held or (eye.state==Pursuit.CAUGHT and eye.contact_time>=Pursuit.HOLD_TIME)
	check(held,"one cruiser must maintain continuous close visible contact")
	var wall := Run.new(true,true,true)
	wall.player.position=Vector2(36,0)
	wall.player.heading=PI
	wall.player.velocity=wall.player.forward()*20.0
	for i in range(60): wall.step(1.0,0.0,false,DT)
	check(not wall.finished() and wall.stage==Run.PICKUP,"wall hit alone not capture")
	var before := scene.game
	scene.reset(true)
	check(scene.game!=before and scene.game.squad.count_active()==1 and scene.game.stage==Run.PICKUP,"restart resets squad")
	print("%d hard-mode checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
