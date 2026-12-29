extends SceneTree
# Native headless pure-chase encounter measurement. No graphical run.
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const Block=preload("res://game/block.gd")
const Car=preload("res://game/car.gd")
const Lap=preload("res://tests/chase_lap.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void:
	Metro.enabled=true
	Metro.build()
	var g:=Run.new(true,false,true,true,true,false) # Historical matched front-pursuit replay.
	var lap:=Lap.new()
	var positions:Array[Vector2]=[]
	var travel:Array[float]=[]
	var front_time:Array[float]=[]
	var front_events:Array[int]=[]
	var prev_front:Array[bool]=[]
	var min_front_gap:=INF
	var earliest:=INF
	var simultaneous:=0
	var frame_front:=0
	var frame_rear:=0
	var front_any_seconds:=0.0
	var front_any_units: Array[int]=[]
	var front_cross_seconds:=0.0
	var seen:=0
	var max_interceptor:=0
	var discipline:=true
	var initial_ahead:=0
	var first_front_15:=0
	var genuine:=true
	var valid_targets:=true
	var age_extended_frames:=0
	var old_radio:=-INF
	var known:={}
	for i in Squad.TOTAL:
		positions.append(g.squad.cars[i].position)
		if i<Squad.MOBILE:
			travel.append(0.0)
			front_time.append(0.0)
			front_events.append(0)
			prev_front.append(false)
			initial_ahead+=int((g.squad.cars[i].position-g.player.position).dot(g.player.forward())>35)
	for tick in 4500:
		var input:=lap.input_for(g)
		g.step(input.x,input.y,false,DT)
		if g.squad.seen_count>0: known[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
		if g.squad.radio_at!=old_radio:
			genuine=genuine and known.has(g.squad.radio_at) and known[g.squad.radio_at][0]==g.squad.radio_report and known[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
			old_radio=g.squad.radio_at
		var n:=0
		var rear:=0
		for i in Squad.TOTAL:
			var unit:=g.squad.cars[i]
			var step_dist:=unit.position.distance_to(positions[i])
			discipline=discipline and (step_dist<8.0 if i<Squad.MOBILE else step_dist<0.0001)
			positions[i]=unit.position
			if i>=Squad.MOBILE:continue
			travel[i]+=step_dist
			if g.squad.intercepting[i] and g.squad.radio_following[i]:
				var age:=g.squad.elapsed-g.squad.radio_at
				var expected:=g.squad.lead_point(g.squad.radio_report,g.squad.radio_velocity,i,age)
				var unadjusted:=g.squad.lead_point(g.squad.radio_report,g.squad.radio_velocity,i,0.0)
				valid_targets=valid_targets and age>=Squad.RADIO_DELAY and age<=Squad.RADIO_TTL and expected.is_equal_approx(g.squad.intercept_targets[i])
				if expected.distance_to(unadjusted)>0.5:age_extended_frames+=1
			var diff:=unit.position-g.player.position
			var dot_product:=diff.dot(g.player.forward())
			# Real visible oncoming encounter (not just a target marked ahead).
			var front_any:=dot_product>8.0 and diff.length()<62.0 and unit.velocity.length()>4.0 and Block.line_clear(unit.position,g.player.position,0,true)
			if front_any:
				front_any_seconds+=DT
				if i not in front_any_units:front_any_units.append(i)
				if unit.forward().dot(g.player.forward())<0.65:front_cross_seconds+=DT
			var front:=dot_product>8.0 and diff.length()<62.0 and unit.forward().dot(g.player.forward())< -0.15 and unit.velocity.length()>4.0 and Block.line_clear(unit.position,g.player.position,0,true)
			if front:
				n+=1
				front_time[i]+=DT
				min_front_gap=minf(min_front_gap,diff.length())
				earliest=minf(earliest,g.elapsed)
				if not prev_front[i]:front_events[i]+=1
				if g.elapsed<15:first_front_15+=1
			prev_front[i]=front
			if dot_product< -8.0 and diff.length()<62.0 and Block.line_clear(unit.position,g.player.position,0,true):rear+=1
		if n>0:frame_front+=1
		if rear>0:frame_rear+=1
		simultaneous=maxi(simultaneous,n)
		seen=maxi(seen,g.squad.seen_count)
		max_interceptor=maxi(max_interceptor,g.squad.intercepting.count(true))
		if g.finished():break
	print("Chase elapsed %.3fs state %d legs %d deployed %d initial ahead %d" % [g.elapsed,g.pursuit.state,lap.completed,g.squad.count_active(),initial_ahead])
	print("Oncoming encounters: %d distinct units, %d events, %.2f total unit-seconds, %.2f frame-seconds, %.2fs first, %.2fm closest, %d concurrent; first 15s unit-seconds %.2f; rear frame-seconds %.2f" % [front_time.filter(func(t):return t>0).size(),front_events.reduce(func(a,b):return a+b),front_time.reduce(func(a,b):return a+b),frame_front*DT,earliest,min_front_gap,simultaneous,first_front_15*DT,frame_rear*DT])
	print("Front-time by unit: ",front_time)
	print("Broad front visible units ",front_any_units.size()," unit-seconds ",front_any_seconds," cross/oncoming unit-seconds ",front_cross_seconds)
	for i in Squad.TOTAL:
		if g.squad.eyes[i].state==Pursuit.CAUGHT:print("Capture witness ",i+1," player pose ",g.player.position," car pose ",g.squad.cars[i].position," eye hold ",g.squad.eyes[i].contact_time," speed ",g.capture_speed)
	print("Min unit travel ",travel.min()," max sight units ",seen," max interceptors ",max_interceptor)
	check(g.elapsed>=60.0 and lap.completed>=4,"benchmark can run full 60s")
	check(g.squad.count_active()==22 and travel.min()>40.0 and not g.mission,"entire squad participates in pure chase")
	check(discipline and genuine,"genuine delayed observations and no teleport / movable block")
	check(valid_targets and age_extended_frames>0,"intercepts use only fresh delivered reports and bounded age allowance")
	var events: int=front_events.reduce(func(a,b):return a+b)
	# Baseline recorded 8 broad ahead-visible units, 5 strict oncoming events,
	# 4.83 unit-seconds/64.83s. Require modest improvement on same replay.
	check(front_any_units.size()>=9 and events>=6 and front_any_seconds/g.elapsed>0.075,"modestly more actual frontal encounters, not only labels")
	var start:=Vector2(-36,36)
	var motion:=Vector2(-26,0)
	var direct:=g.squad.lead_point(start,motion,1,0.0)
	var delayed:=g.squad.lead_point(start,motion,1,2.5)
	var saturated:=g.squad.lead_point(start,motion,1,100.0)
	print("Straight projected lead current ",direct.distance_to(start)," m, aged2.5s ",delayed.distance_to(start)," m, bounded ",saturated.distance_to(start)," m; adjusted interceptor frames ",age_extended_frames)
	check(delayed.distance_to(start)>direct.distance_to(start) and direct.distance_to(start)<=76.01 and saturated.distance_to(start)<=86.01,"forward allowance on actual motion is small and capped")
	print(checks," front checks, ",failures," failures")
	quit(1 if failures else 0)
