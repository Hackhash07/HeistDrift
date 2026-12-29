extends SceneTree
# Game-only Metro police audit; no renderer or player-window control.
const Run = preload("res://game/run.gd")
const Lap = preload("res://tests/metro_lap.gd")
const Metro = preload("res://game/metro.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const Squad = preload("res://ai/squad.gd")
const Block = preload("res://game/block.gd")
const Car = preload("res://game/car.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",what)

func _initialize() -> void:
	Metro.enabled=true
	Metro.build()
	var g := Run.new(true,true,true,true)
	var lap := Lap.new()
	var origins: Array[Vector2] = []
	var travel: Array[float] = []
	var closest: Array[float] = []
	var tracked: Array[int] = []
	var radio: Array[int] = []
	var search: Array[int] = []
	var drift: Array[float] = []
	for i in Squad.TOTAL:
		origins.append(g.squad.cars[i].position)
		travel.append(0.0)
		closest.append(INF)
		tracked.append(0)
		radio.append(0)
		search.append(0)
		drift.append(0.0)
	var observed_reports := {}
	var radio_at := -INF
	var genuine := true
	var hidden_private := true
	var activated := false
	var blind_peak := 0.0
	var continuous := true
	var pass_open := false
	for tick in range(2800):
		var before: Array[Vector2] = []
		var reports: Array[Vector2] = []
		for i in Squad.TOTAL:
			before.append(g.squad.cars[i].position)
			reports.append(g.squad.eyes[i].last_seen)
		var old := g.stage
		var input := lap.input_for(g)
		g.step(input.x,input.y,false,DT)
		if old==Run.PICKUP and g.stage==Run.HUNT:
			activated=g.squad.count_active()==Squad.TOTAL
		if old==Run.HUNT or g.stage==Run.HUNT:
			continuous=continuous and g.stage!=Run.RETURN and g.pursuit.state!=Pursuit.ESCAPED
			blind_peak=maxf(blind_peak,g.pursuit.unseen_time)
			pass_open=pass_open or (g.player.position.x < -77 and g.player.position.y>34)
			if g.squad.seen_count>0: observed_reports[g.squad.elapsed]=g.pursuit.last_seen
			if g.squad.radio_at!=radio_at:
				genuine=genuine and observed_reports.has(g.squad.radio_at) and observed_reports.get(g.squad.radio_at)==g.squad.radio_report and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
				radio_at=g.squad.radio_at
			for i in Squad.TOTAL:
				var car := g.squad.cars[i]
				var eye := g.squad.eyes[i]
				if i>=Squad.MOBILE: drift[i]=maxf(drift[i],car.position.distance_to(origins[i]))
				if not g.squad.active[i]: continue
				travel[i]+=car.position.distance_to(before[i])
				closest[i]=minf(closest[i],car.position.distance_to(g.player.position))
				if eye.state==Pursuit.CHASING or eye.state==Pursuit.CAUGHT: tracked[i]+=1
				elif old==Run.HUNT: hidden_private=hidden_private and eye.last_seen==reports[i]
				if g.squad.radio_following[i]:
					radio[i]+=1
					genuine=genuine and g.squad.elapsed-g.squad.radio_at<=Squad.RADIO_TTL and eye.state==Pursuit.LOST
				if eye.sweeping or g.squad.sweeps[i]>0: search[i]+=1
		if g.finished(): break
	print("Metro detour stage=%d time=%.2fs active=%d unseen_max=%.2fs" % [g.stage,g.elapsed,g.squad.count_active(),blind_peak])
	for i in Squad.TOTAL:
		print("Unit %02d %s move %.2fm minimum gap %.2fm track %.2fs radio %.2fs sweep %.2fs drift %.3fm" % [i+1,"car" if i<Squad.MOBILE else "block",travel[i],closest[i],tracked[i]*DT,radio[i]*DT,search[i]*DT,drift[i]])
	check(activated,"all 22 activate at pickup")
	check(g.stage==Run.DELIVERED and continuous,"delivery under continuous pressure")
	check(travel.slice(0,Squad.MOBILE).min()>50,"all 20 mobile travel materially")
	check(genuine and hidden_private,"no hidden target, genuine delayed bounded radio")
	check(pass_open,"safe bypass on open half of road")
	check(drift.slice(Squad.MOBILE).max()<0.00001 and travel.slice(Squad.MOBILE).max()<0.00001,"both parked car poses immutable for full delivery")
	check(not g.squad.radio_following[20] and not g.squad.radio_following[21] and g.squad.drivers[20].path.is_empty() and g.squad.drivers[21].path.is_empty(),"parked blockers do not falsely follow mobile routes")
	check_roadblock()
	check_long_search()
	check_capture()
	print(checks," metro pursuit checks, ",failures," failures")
	quit(1 if failures else 0)


func check_roadblock() -> void:
	var g := Run.new(true,true,true,true)
	var a := g.squad.cars[Squad.MOBILE]
	var b := g.squad.cars[Squad.MOBILE+1]
	var a_start := a.position
	var b_start := b.position
	var legal := true
	var pair_min := INF
	for unit in [a,b]:
		for axle in [-Car.AXLE,Car.AXLE]:
			var center: Vector2=unit.position+unit.forward()*axle
			legal=legal and Block.curb(center,Car.RADIUS,true).is_equal_approx(center)
	for x in [-Car.AXLE,Car.AXLE]:
		for y in [-Car.AXLE,Car.AXLE]:
			pair_min=minf(pair_min,(a.position+a.forward()*x).distance_to(b.position+b.forward()*y))
	print("Roadblock legal=",legal," disc center min clearance=",pair_min," required=",2.0*Car.RADIUS)
	check(legal and pair_min>=Car.RADIUS*2.0,"two parked vehicles legally placed, independent collider footprints")
	var hit := Car.new()
	hit.district=true
	hit.position=Vector2(-60,30)
	hit.heading=PI
	hit.velocity=Vector2(-18,0)
	var impact:=0.0
	for tick in range(45):
		hit.drive(1,0,false,DT)
		for unit in [a,b]:
			if hit.position.distance_squared_to(unit.position)<Squad.OVERLAP_REACH_SQ: hit.separate(unit)
		impact=maxf(impact,hit.impact)
	print("Closed half test final=",hit.position," peak impact=",impact," damage=",hit.damage)
	check(impact>0.1 and hit.damage>0.0,"blocked half is physical and produces collision feedback")
	check(a.position.is_equal_approx(a_start) and b.position.is_equal_approx(b_start) and a.velocity==Vector2.ZERO and b.velocity==Vector2.ZERO,"parked barriers stay anchored under hit")
	var open := Car.new()
	open.district=true
	open.position=Vector2(-60,39)
	open.heading=PI
	open.velocity=Vector2(-18,0)
	var peak:=0.0
	for tick in range(90):
		open.drive(1,0,false,DT)
		for unit in [a,b]:
			if open.position.distance_squared_to(unit.position)<Squad.OVERLAP_REACH_SQ: open.separate(unit)
		peak=maxf(peak,open.impact)
	print("Open half test final=",open.position," peak impact=",peak)
	check(open.position.x<-80.0 and peak==0.0,"open side pass without collision")

func check_long_search() -> void:
	var g := Run.new(true,true,true,true)
	var blind_since := -1.0
	var move: Array[float]=[]
	for i in Squad.MOBILE: move.append(0.0)
	var blind_peak:=0.0
	for tick in range(2100):
		var previous: Array[Vector2]=[]
		for i in Squad.MOBILE: previous.append(g.squad.cars[i].position)
		g.step(1,0,false,DT)
		if g.stage==Run.HUNT:
			blind_peak=maxf(blind_peak,g.pursuit.unseen_time)
			if g.pursuit.unseen_time>Squad.RADIO_TTL:
				if blind_since<0.0: blind_since=g.elapsed
				for i in Squad.MOBILE: move[i]+=g.squad.cars[i].position.distance_to(previous[i])
		if g.finished(): break
	var swept:=0
	for i in Squad.MOBILE:
		if g.squad.sweeps[i]>0: swept+=1
	print("Long straight stage=",g.stage," state=",g.pursuit.state," unseen_peak=",blind_peak," after-radio-expiry motion min=",move.min()," max=",move.max()," patrols=",swept)
	check(g.stage==Run.HUNT and g.pursuit.state==Pursuit.LOST and blind_peak>Squad.RADIO_TTL,"Metro stays in pursuit beyond expired radio and blind timer")
	check(blind_since>=0.0 and move.min()>5.0 and swept>0,"all mobile continue meaningful movement after prolonged blind search")


func check_capture() -> void:
	var g := Run.new(true,true,true,true)
	for tick in range(900):
		g.step(1 if g.stage==Run.PICKUP else -1,0,false,DT)
		if g.finished(): break
	var witness := -1
	for i in Squad.TOTAL:
		if g.squad.eyes[i].state==Pursuit.CAUGHT and g.squad.eyes[i].contact_time>=Pursuit.HOLD_TIME:
			witness=i
			break
	print("Capture stage=",g.stage," state=",g.pursuit.state," time=",g.elapsed," witness=",witness+1," frozen speed=",g.player.velocity.length())
	check(g.pursuit.state==Pursuit.CAUGHT and g.player.velocity==Vector2.ZERO and witness>=0 and g.squad.count_active()==Squad.TOTAL,"capture needs one real close-contact hold and freezes player")
