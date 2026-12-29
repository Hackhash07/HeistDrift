extends SceneTree
# Game-only participation audit. Run headlessly; no renderer or player-window control.
const Run = preload("res://game/run.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const HardLap = preload("res://tests/hard_lap.gd")
const DT := 1.0/60.0
var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",what)

func _initialize() -> void:
	var g := Run.new(true,true,true)
	var lap := HardLap.new()
	var activation: Array[float] = [-1.0,-1.0,-1.0,-1.0]
	var travelled: Array[float] = [0.0,0.0,0.0,0.0]
	var min_gap: Array[float] = [INF,INF,INF,INF]
	var visible_frames: Array[int] = [0,0,0,0]
	var near_frames: Array[int] = [0,0,0,0]
	var sweep_frames: Array[int] = [0,0,0,0]
	var radio_frames: Array[int] = [0,0,0,0]
	var genuine_radio := true
	var prior_radio_at := -INF
	var observed_reports := {}
	var inactive_stationary := true
	var blind_private_unchanged := true
	var no_sight_no_escape := true
	var pickup_tick := -1
	var escape_tick := -1
	var delivered_tick := -1
	for tick in range(2400):
		var old_stage := g.stage
		var old_positions: Array[Vector2] = []
		var old_reports: Array[Vector2] = []
		for i in g.squad.cars.size():
			old_positions.append(g.squad.cars[i].position)
			old_reports.append(g.squad.eyes[i].last_seen)
		var input := lap.input_for(g)
		g.step(input.x,input.y,false,DT)
		if old_stage==Run.PICKUP and g.stage==Run.HUNT:
			pickup_tick=tick
		if old_stage==Run.HUNT or g.stage==Run.HUNT:
			if g.squad.seen_count>0:
				observed_reports[g.squad.elapsed] = g.pursuit.last_seen
			if g.squad.radio_at!=prior_radio_at:
				genuine_radio = genuine_radio and observed_reports.has(g.squad.radio_at) and observed_reports.get(g.squad.radio_at)==g.squad.radio_report and g.squad.elapsed-g.squad.radio_at>=g.squad.RADIO_DELAY
				prior_radio_at=g.squad.radio_at
			for i in g.squad.cars.size():
				var car := g.squad.cars[i]
				var eye := g.squad.eyes[i]
				if not g.squad.active[i]:
					inactive_stationary = inactive_stationary and car.position.is_equal_approx(old_positions[i])
					continue
				if activation[i] < 0: activation[i]=g.squad.elapsed
				travelled[i]+=car.position.distance_to(old_positions[i])
				var gap := car.position.distance_to(g.player.position)
				min_gap[i]=minf(min_gap[i],gap)
				if gap<=Pursuit.RANGE: near_frames[i]+=1
				var sees := eye.state==Pursuit.CHASING or eye.state==Pursuit.CAUGHT
				if sees: visible_frames[i]+=1
				elif old_stage==Run.HUNT: blind_private_unchanged=blind_private_unchanged and eye.last_seen==old_reports[i]
				if eye.sweeping: sweep_frames[i]+=1
				if g.squad.radio_following[i]:
					radio_frames[i]+=1
					genuine_radio=genuine_radio and g.squad.elapsed-g.squad.radio_at<=g.squad.RADIO_TTL and eye.state==Pursuit.LOST
			if g.squad.seen_count>0: no_sight_no_escape=no_sight_no_escape and g.pursuit.unseen_time==0.0
		if old_stage==Run.HUNT and g.stage==Run.RETURN: escape_tick=tick
		if g.finished():
			if g.stage==Run.DELIVERED: delivered_tick=tick
			break
	print("Hard lap pickup=%d escape=%d delivery=%d final=%d time=%.3f" % [pickup_tick,escape_tick,delivered_tick,g.stage,g.elapsed])
	for i in 4:
		print("UNIT %02d activation=%.3fs travelled=%.2fm closest=%.2fm in_range=%.2fs track=%.2fs sweep=%.2fs radio=%.2fs" % [i+1,activation[i],travelled[i],min_gap[i],near_frames[i]*DT,visible_frames[i]*DT,sweep_frames[i]*DT,radio_frames[i]*DT])
	check(activation.min()>=0.0 and g.squad.count_active()==4,"all four units dispatched")
	check(travelled.min()>10.0,"all four units materially move")
	check(inactive_stationary,"pending units remain stationary until activation")
	check(blind_private_unchanged,"blind units retain their own last report; no hidden tracking")
	check(no_sight_no_escape,"shared escape timer resets if any unit sees player")
	check(genuine_radio,"radio reports originate in actual sight, delayed and expiry bounded")
	check(visible_frames[0]>0 and radio_frames.slice(1).min()>0,"primary tracked and every backup followed a genuine report")
	check(g.stage==Run.DELIVERED and delivered_tick>escape_tick,"hard regression still solvable")
	# A short run that brakes to a stop near the pickup can be caught before full dispatch.
	var caught := Run.new(true,true,true)
	for tick in range(1200):
		caught.step(1.0 if caught.stage==Run.PICKUP else 0.0,0.0,false,DT)
		if caught.stage==Run.HUNT: caught.player.velocity=Vector2.ZERO
		if caught.finished(): break
	print("Short cargo capture elapsed=%.2fs pursuit=%.2fs deployed=%d/%d" % [caught.elapsed,caught.squad.elapsed,caught.squad.count_active(),caught.squad.cars.size()])
	check(caught.pursuit.state==Pursuit.CAUGHT,"stationary cargo runner caught")
	# Two normal alternative routes: independent from the fixed benchmark.
	audit_route("inner-west",[Vector2(-36,36),Vector2(-36,-36),Vector2(-108,-36),Vector2(-108,-108),Vector2(108,-108),Vector2(108,-36),Vector2(36,-36),Vector2(36,-86)])
	audit_route("south-loop",[Vector2(-36,36),Vector2(-36,108),Vector2(108,108),Vector2(108,-108),Vector2(36,-108),Vector2(36,-86)])
	print("%d squad checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)

func audit_route(label: String, path: Array) -> void:
	var g := Run.new(true,true,true)
	var leg := 0
	var minimum: Array[float] = [INF,INF,INF,INF]
	var observed: Array[int] = [0,0,0,0]
	for tick in range(3000):
		var c := g.player
		if c.position.distance_to(path[leg])<12.0 and leg<path.size()-1: leg+=1
		var delta: Vector2 = path[leg]-c.position
		var err := c.forward().angle_to(delta)
		var speed := c.velocity.length()
		var target := 26.0 if absf(err)<0.30 else 13.0
		if g.stage==Run.RETURN: target=minf(target,18.0)
		if leg<path.size()-1 and delta.length()<23.0: target=minf(target,18.0)
		var throttle := 1.0 if speed<target else (-1.0 if speed>target+2.0 else 0.0)
		var old := g.stage
		g.step(throttle,clampf(err*4.0,-1,1),false,DT)
		if old==Run.HUNT or g.stage==Run.HUNT:
			for i in 4:
				if g.squad.active[i]:
					minimum[i]=minf(minimum[i],g.squad.cars[i].position.distance_to(g.player.position))
					if g.squad.eyes[i].state==Pursuit.CHASING or g.squad.eyes[i].state==Pursuit.CAUGHT: observed[i]+=1
		if g.finished(): break
	print("Alt %s outcome=%d state=%d time=%.2fs active=%d closest=%s track_frames=%s" % [label,g.stage,g.pursuit.state,g.elapsed,g.squad.count_active(),str(minimum),str(observed)])
	check(g.squad.count_active()==4,"all four dispatched on alternative %s" % label)
	if label=="inner-west":
		check(minimum.max()<Pursuit.RANGE and observed.min()>0,"every cruiser actually observes player on inner-west route")
