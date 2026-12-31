extends RefCounted

# Game-only squad coordinator. Pursuit targets require a real observation;
# a coarse streamed-sector patrol is independent of hidden runner motion.
const Pursuit = preload("res://ai/pursuit.gd")
const Graph = preload("res://ai/road_graph.gd")
const Block = preload("res://game/block.gd")
const Car = preload("res://game/car.gd")
const Chaser = preload("res://ai/chaser.gd")
const Metro = preload("res://game/metro.gd")
const DistrictLayout = preload("res://art/district_layout.gd")
const ESCAPE_SECONDS := 4.0
const DISPATCH_TIMES := [0.0,0.6,1.4,2.1]
const RADIO_DELAY := 1.25
const RADIO_TTL := 4.0
const MIN_CONTACT_RATE := 0.36
const MOBILE := 20
const TOTAL := 22
const Formation=preload("res://ai/containment.gd")
const CORE:=36
const PLAIN_MOBILE:=CORE+Formation.COUNT
var formation:=Formation.new()
var crashes:=preload("res://ai/pursuit_crashes.gd").new()
var crashes_enabled:=true
var contain:=true
var mobile_count:=MOBILE
var expanded_plain_fleet:=true
const OVERLAP_REACH_SQ := 23.0
var metro := false
var open_road := false
var plain_asphalt := false
var plain_front_waves := true
var endless := false
# Arrest in current playable chase is based on actual collision energy,
# never merely visible close contact. A bounded damage-rate shield prevents
# simultaneous multi-car contacts from filling the entire meter at once.
const DAMAGE_CAP := 1.0
const DAMAGE_BURST := 0.18
const DAMAGE_REFILL := 0.14
const DAMAGE_COOLDOWN := 0.65
const DAMAGE_MIN_CLOSING := 0.8
var damage_capture := false
var player_invulnerable := false
var adaptive_pursuit := false
var police_damage := 0.0
var damage_budget := DAMAGE_BURST
var last_damage_at: Array[float] = []
var latest_damage_time := -INF
var latest_damage_amount := 0.0
var latest_damage_unit := -1
var damaging_hits := 0
# Offscreen reinforcement dispatch recycles already distant mobile units.
# Their identity, damage and fleet count persist. Current player location is
# used solely for visibility/safety veto, never destination generation.
const DISPATCH_HIDDEN_RANGE := 550.0
const FORWARD_DISPATCH_GAP := 7.5
# Default arcade pressure layer, explicitly switchable for historic replays.
const PRESSURE_GAP := 2.75
const PRESSURE_NEAR := 170.0
const PRESSURE_SOURCE_MIN := 245.0
const PRESSURE_DEST_MIN := 150.0
var pressure_director := true
# Arcade opposing waves use the player's coarse travel road/heading only for
# selecting a distant entry. Once deployed, they drive a fixed patrol route,
# not the player's exact live pose, and keep going instead of U-turning.
const WAVE_ROLES := [3,6,12,13,14,15,18,19]
const PLAIN_WAVE_ROLES := [1,2,3,6,12,13,14,15,18,19]
const PLAIN_LARGE_WAVE_ROLES := [1,2,3,6,12,13,14,15,18,19,20,21,22,23,24,25,26,27]
const WAVE_GAP := 3.5
const WAVE_SOURCE_MIN := 245.0
const WAVE_DEST_MIN := 190.0
var opposing_waves := true
var line_intercepts:=true
var crossing:=preload("res://ai/line_intercept.gd").new()
var wave_at := 3.0
var wave_serial := 0
var wave_active: Array[bool] = []
var wave_goal: Array[Vector2] = []
var wave_direction: Array[Vector2] = []
var wave_coverage := 0
var wave_visible := 0
var wave_adjust_at: Array[float] = []
var wave_join_active: Array[bool] = []
var wave_join: Array[Vector2] = []
var wave_adjust_count:=0
var wave_adjusting: Array[bool] = []
var wave_adjust_sample: Array[Vector2] = []
var wave_adjust_motion: Array[Vector2] = []
var wave_adjust_radio: Array[bool] = []
var occluded_dispatch_allowed := true
var pressure_at := 5.0
var pressure_serial := 0
var pressure_quiet := 0.0
var pressure_near_count := 0
var pressure_approach_count := 0
var pressure_visible_count := 0
var pressure_blind := 0.0
var traffic_cars: Array[Car] = []
var forward_dispatch_at := 7.5
var forward_dispatches: Array[Dictionary] = []
var dispatch_serial := 0
var ambient_serial := 0
var ambient_patrol: Array[bool] = []
var ambient_goal: Array[Vector2] = []
var ambient_turn: Array[Vector2] = []
var dispatch_unit_at: Array[float] = []
var approach_kind: Array[int] = []
var approach_target: Array[Vector2] = []
var intercepting: Array[bool] = []
var intercept_targets: Array[Vector2] = []
var pending_velocity := Vector2.ZERO
var radio_velocity := Vector2.ZERO
var latest_velocity := Vector2.ZERO
var pending_turn_rate := 0.0
var radio_turn_rate := 0.0
var latest_turn_rate := 0.0
var latest_report := Vector2.ZERO
var sweeps: Array[int] = []
var cars: Array[Car] = []
var drivers: Array[Chaser] = []
var eyes: Array[Pursuit] = []
var active: Array[bool] = []
var team: Pursuit
var elapsed := 0.0
var seen_count := 0
var own_sight_at: Array[float] = []
var pending_report := Vector2.ZERO
var pending_at := -INF
var radio_report := Vector2.ZERO
var radio_at := -INF

# Extrapolate a visible turn for a short time, then continue along its
# tangent. Each role aims at a different part of the predicted corridor.
func adaptive_goal(index:int, unit:Car, sample:Vector2, motion:Vector2, turn_rate:float, age:float)->Vector2:
	var role:=index%5
	var distance:=unit.position.distance_to(sample)
	var horizon:=clampf(distance/maxf(drivers[index].cruise+motion.length(),1.0),0.35,2.8)
	if role==3:horizon*=0.45
	if role==4:horizon*=0.70
	var duration:=minf(4.8,horizon+clampf(age,0.0,RADIO_TTL))
	var point:=sample
	var velocity:=motion
	var remaining:=duration
	var rate:=clampf(turn_rate,-0.95,0.95)
	var turn_time:=minf(duration,1.5)
	while turn_time>0.0001:
		var slice:=minf(0.25,turn_time)
		point+=velocity.rotated(rate*slice*0.5)*slice
		velocity=velocity.rotated(rate*slice)
		rate*=exp(-slice*0.85)
		turn_time-=slice
		remaining-=slice
	point+=velocity*remaining
	if velocity.length()>1.0:
		var axis:=velocity.normalized()
		var side:=Vector2(-axis.y,axis.x)
		if role==0 or role==1:point+=side*(4.5 if role==0 else -4.5)
		elif role==3:point-=axis*4.0
		elif role==4:point+=side*(2.5 if index%2==0 else -2.5)
	return point

var radio_following: Array[bool] = []
var yielding: Array[bool] = []

func _init(primary: Car, controller: Chaser, status: Pursuit, expanded := false) -> void:
	metro = expanded
	mobile_count=MOBILE if expanded else 4
	team = status
	cars.append(primary)
	drivers.append(controller)
	for i in range(3):
		var c := Car.new()
		c.district = true
		c.position = [Vector2(-108,-36),Vector2(-36,-108),Vector2(-108,108)][i]
		c.heading = [PI/2.0,PI/2.0,-PI/2.0][i]
		var driver := Chaser.new()
		driver.district = true
		cars.append(c)
		drivers.append(driver)
	if metro:
		# Fixed initial staging points well away from the pickup. Legacy mission
		# units stay physical; current chase can recycle distant reserve patrols.
		for i in range(4,TOTAL):
			var c := Car.new()
			c.district = true
			if i>=MOBILE:
				# Two offset, oblique stationary cars span one half-lane;
				# neither capsule overlaps the other, nor crosses the curb.
				c.position = Vector2(-72,28.25+(i-MOBILE)*4.19)
				c.heading = PI*0.5-0.60
				c.parked = true
			else:
				var side := -1.0 if i%2==0 else 1.0
				c.position = Vector2(180.0*side, float(i-4>>1)*48.0-168.0)
				c.heading = PI if side>0.0 else 0.0
			cars.append(c)
			var extra_driver := Chaser.new()
			extra_driver.district = true
			drivers.append(extra_driver)
	for i in cars.size():append_state(i)

func append_state(i:int)->void:
	sweeps.append(0)
	var eye := Pursuit.new()
	eye.district = true
	eye.open_view=open_road
	eyes.append(eye)
	active.append(i==0)
	own_sight_at.append(-INF)
	radio_following.append(false)
	yielding.append(false)
	dispatch_unit_at.append(-INF)
	wave_active.append(false)
	wave_adjust_at.append(-INF)
	wave_join_active.append(false)
	wave_join.append(Vector2.ZERO)
	wave_adjusting.append(false)
	wave_adjust_sample.append(Vector2.ZERO)
	wave_adjust_motion.append(Vector2.ZERO)
	wave_adjust_radio.append(false)
	wave_goal.append(Vector2.ZERO)
	wave_direction.append(Vector2.ZERO)
	ambient_patrol.append(false)
	ambient_goal.append(Vector2.ZERO)
	ambient_turn.append(Vector2.ZERO)
	approach_kind.append(0)
	approach_target.append(Vector2.ZERO)
	intercepting.append(false)
	intercept_targets.append(Vector2.ZERO)
	last_damage_at.append(-INF)
	drivers[i].cruise = 22.2 if i==0 else (19.4 if i==3 else 18.4)
# The default plain chase has one real mobile object per fleet slot.
# Legacy Metro still has twenty mobile and two parked objects. A matched
# 20-car fixture can explicitly disable the enlarged default pool.
func prepare_plain_pool()->void:
	if not plain_asphalt:return
	var wanted:=(PLAIN_MOBILE if contain else CORE) if expanded_plain_fleet and plain_front_waves else MOBILE
	if wanted==mobile_count:return
	mobile_count=wanted
	if wanted>=CORE:
		# Replace the two historical inactive parked slots with real cars.
		for i in range(MOBILE,mini(cars.size(),TOTAL)):
			var replacement:=Car.new()
			replacement.district=true
			cars[i]=replacement
		while cars.size()<wanted:
			var car:=Car.new()
			car.district=true
			var driver:=Chaser.new()
			driver.district=true
			cars.append(car)
			drivers.append(driver)
			append_state(cars.size()-1)
	else:
		cars.resize(TOTAL)
		drivers.resize(TOTAL)
		eyes.resize(TOTAL)
		active.resize(TOTAL)
		sweeps.resize(TOTAL)
		own_sight_at.resize(TOTAL)
		radio_following.resize(TOTAL)
		yielding.resize(TOTAL)
		dispatch_unit_at.resize(TOTAL)
		wave_active.resize(TOTAL)
		wave_adjust_at.resize(TOTAL)
		wave_join_active.resize(TOTAL)
		wave_join.resize(TOTAL)
		wave_adjusting.resize(TOTAL)
		wave_adjust_sample.resize(TOTAL)
		wave_adjust_motion.resize(TOTAL)
		wave_adjust_radio.resize(TOTAL)
		wave_goal.resize(TOTAL)
		wave_direction.resize(TOTAL)
		ambient_patrol.resize(TOTAL)
		ambient_goal.resize(TOTAL)
		ambient_turn.resize(TOTAL)
		approach_kind.resize(TOTAL)
		approach_target.resize(TOTAL)
		intercepting.resize(TOTAL)
		intercept_targets.resize(TOTAL)
		last_damage_at.resize(TOTAL)
		for i in range(MOBILE,TOTAL):
			var parked:=Car.new()
			parked.district=true
			parked.parked=true
			parked.position=Vector2(-72,28.25+float(i-MOBILE)*4.19)
			parked.heading=PI*0.5-0.60
			cars[i]=parked

func wave_roles()->Array:
	if plain_asphalt and plain_front_waves:
		return PLAIN_LARGE_WAVE_ROLES if mobile_count> MOBILE else PLAIN_WAVE_ROLES
	return WAVE_ROLES


func start(report: Vector2) -> void:
	if metro:
		active.fill(true)
		for i in range(4,mobile_count):
			drivers[i].cruise = 19.0+float(i%4)
	team.last_seen = report
	for i in cars.size():
		eyes[i].last_seen = report
		if not (metro and i>=mobile_count): drivers[i].plan(cars[i].position,report)

# Endless mode has a distributed starting formation on legal roads,
# independent of crossing any marker. The damage-only chase additionally
# redispatches distant mobile units beyond both camera/render ranges.
# Positions below are relative to the opening street.
func start_chase(report: Vector2, direction: Vector2, sport_dynamics := false, damage_rule := true) -> void:
	endless = true
	crashes=preload("res://ai/pursuit_crashes.gd").new()
	damage_capture = damage_rule
	prepare_plain_pool()
	wave_active.fill(false)
	wave_join_active.fill(false)
	var offsets := [Vector2(-23,0),Vector2(94,72),Vector2(112,-72),
		Vector2(158,0),Vector2(168,72),Vector2(182,-72),
		Vector2(254,0),Vector2(240,72),Vector2(240,-72),
		Vector2(56,144),Vector2(56,-144),Vector2(-48,72),
		Vector2(-48,-72),Vector2(-90,0),Vector2(-122,72),
		Vector2(-122,-72),Vector2(136,144),Vector2(136,-144),
		Vector2(-160,144),Vector2(-160,-144)]
	# Extra incoming response is staged before the race begins, never popped
	# into view during a pursuit. Three units move from rear assignments to
	# the opening street and its two neighboring forward-turn roads.
	if damage_capture:
		offsets[3]=Vector2(158,4.2)
		offsets[6]=Vector2(254,4.2)
		offsets[13]=Vector2(330,4.2)
		offsets[14]=Vector2(220,144)
		offsets[15]=Vector2(220,-144)
		# Three distant reserve patrols can later receive a dispatch without
		# changing the visible fleet; before that they drive toward the report.
		offsets[12]=Vector2(-680,72)
		offsets[18]=Vector2(-740,144)
		offsets[19]=Vector2(-800,-144)
		if plain_asphalt and plain_front_waves:
			# Visible front vehicles are staged before input, not created in
			# the runner's immediate path. Separate approach lanes are open.
			offsets[3]=Vector2(88,2.6)
			offsets[6]=Vector2(154,-9)
			offsets[13]=Vector2(242,10)
			offsets[14]=Vector2(124,58)
			offsets[15]=Vector2(148,-64)
	if mobile_count> MOBILE:
		# Six additional front/flank approaches, two distant wave reserves,
		# eight distributed rear/side units. Distinct footprints and no
		# parked barriers; the nearest newly added car still has distance.
		offsets.append_array([Vector2(108,-28),Vector2(186,26),
			Vector2(264,-38),Vector2(340,58),Vector2(404,-72),
			Vector2(478,102),Vector2(-710,235),Vector2(744,-135),
			Vector2(-58,34),Vector2(-68,-36),Vector2(-112,65),
			Vector2(-118,-70),Vector2(-188,150),Vector2(-214,-158),
			Vector2(-320,220),Vector2(-340,-235)])
	if mobile_count>CORE:
		formation.start(report,direction)
		for slot in Formation.COUNT:
			var at:=formation.offset(slot)
			for attempt in 24:
				var clear:=true
				for other in offsets:
					if at.distance_to(direction*other.x+direction.orthogonal()*other.y)<7.0:
						clear=false
						break
				if clear:break
				at=at.rotated(0.095)
			offsets.append(Vector2(at.dot(direction),at.dot(direction.orthogonal())))
	for i in mobile_count:
		var car := cars[i]
		var offset:Vector2 = offsets[i]
		var pos := report+direction*offset.x+direction.orthogonal()*offset.y
		car.position = Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true)
		var route := Graph.route(car.position,report,true)
		car.heading = (route[0]-car.position).angle() if not route.is_empty() else (report-car.position).angle()
		if damage_capture and i in [3,6,13]: car.heading=(-direction).angle()
		if damage_capture and plain_asphalt and plain_front_waves and (i in [3,6,13,14,15] or (mobile_count>MOBILE and i>=20 and i<=25)):
			var goal:=report-direction*432.0+direction.orthogonal()*signf(offset.y)*(2.6 if i==3 else (6.5+float(i%3)*4.0 if i>=20 else 8.0))
			wave_active[i]=true
			wave_goal[i]=goal
			wave_direction[i]=(goal-car.position).normalized()
			car.heading=wave_direction[i].angle()
		if i>=CORE:car.heading=(-direction).angle() if i<CORE+Formation.STREAM else direction.angle()
		car.resolve_curbs()
		car.wet_road = not open_road
		car.sport = sport_dynamics
		drivers[i].pursuit_tuning = true
		drivers[i].open_physics=plain_asphalt and plain_front_waves
		eyes[i].vision_range = 120.0 if plain_asphalt else 62.0
	# Existing two-car half-road block stays unchanged and escapable.
	start(report)
	if plain_asphalt:
		for i in range(mobile_count,cars.size()): active[i]=false
	for i in mobile_count:
		drivers[i].cruise = (31.0 if i==0 else 28.6+float(i%4)*0.8) if sport_dynamics else (30.0 if i==0 else 27.0+float(i%4)*0.8)
		if plain_asphalt and plain_front_waves:
			drivers[i].cruise=31.0+float(i%3)*0.4 if i in wave_roles() else 32.4+float(i%3)*0.4
			if mobile_count>MOBILE and i>=28:drivers[i].cruise=30.0+float(i%3)*0.4
		# Give the player a head start: stationary police begin rolling only
		# when the run starts. No contact is accrued during the ready screen.
		cars[i].velocity = Vector2.ZERO
		if plain_asphalt and plain_front_waves and wave_active[i]:
			drivers[i].plan(cars[i].position,wave_lane_target(i))

# Select a bounded, forward road point from a visual sample (own or delayed
# team report). This is an arcade target, not access to the hidden car.
func lead_point(report: Vector2, velocity: Vector2, index: int, sample_age := 0.0) -> Vector2:
	if velocity.length()<5.0: return report
	var direction := velocity.normalized()
	# Three distinct prediction horizons for the seven lead units.
	var group:=floori(float(index)/3.0)%3
	var lead := clampf(velocity.length()*(2.6+float(group)*0.05+clampf(sample_age,0.0,RADIO_TTL)*0.20),22.0,76.0+minf(clampf(sample_age,0.0,RADIO_TTL)*5.0,10.0))
	var end := report+direction*lead
	var route := Graph.route(report,end,true)
	if route.is_empty(): return report
	# Seek the projected road position, never a building interior.
	var goal: Vector2 = route.back()
	return goal if (goal-report).dot(direction)>12.0 else report

# Current chase-only approach roles. A heading estimate is derived purely
# from a delivered or directly seen sample; destinations are existing roads.
# Cars already ahead approach in a separate lane rather than cutting across
# the runner. Cross-road units converge on the next junction, not the unseen
# car. This steering decision does not relocate a unit, close a road,
# or script a collision.
func forward_approach(index: int, sample: Vector2, motion: Vector2) -> Dictionary:
	if motion.length()<9.0:return {}
	if index not in [3,6,13,14,15] and dispatch_unit_at[index]==-INF and not (plain_asphalt and plain_front_waves and index%3==1):return {}
	if plain_asphalt:
		var axis:=motion.normalized()
		var delta:=cars[index].position-sample
		if delta.dot(axis)<( -15.0 if plain_front_waves and absf(delta.cross(axis))>25.0 else 24.0) or delta.length()>270.0:return {}
		# Flanking units aim at different predicted points, never a fake road junction.
		var side:=signf(delta.dot(axis.orthogonal()))
		var horizon:=clampf(delta.length()/maxf(drivers[index].cruise+motion.length(),1.0),0.8,4.5)
		return {"kind":2,"goal":sample+motion*horizon+axis.orthogonal()*side*5.5}
	var forward := Vector2.from_angle(roundf(motion.angle()/(PI*0.5))*PI*0.5)
	if forward.dot(motion.normalized())<0.92: return {}
	var across := forward.orthogonal()
	# Horizontal/vertical major-road centerlines sit at 36 + 72n.
	var center := sample+across*((roundf((sample.dot(across)-36.0)/72.0)*72.0+36.0)-sample.dot(across))
	if center.distance_to(sample)>12.0: return {}
	var unit := cars[index]
	var ahead := (unit.position-center).dot(forward)
	var lateral := (unit.position-center).dot(across)
	if ahead<24.0 or ahead>245.0: return {}
	var goal: Vector2
	var kind: int
	if absf(lateral)<12.0 and unit.forward().dot(forward)<0.2:
		# The incoming cruiser drives toward the last observed road segment,
		# preserving an adjacent lane for an avoidable encounter.
		goal=center+forward*8.0+across*4.2
		kind=1
	elif absf(lateral)>19.0 and absf(lateral)<160.0:
		var projected:=center+forward*45.0
		var junction:=((projected-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
		if (junction-center).dot(forward)<18.0: junction+=forward*72.0
		# Approach from the branch the cruiser is actually on; do not assign
		# multiple cars to close every exit.
		goal=junction+across*signf(lateral)*6.0+forward*3.8
		kind=2
	else: return {}
	if goal.distance_to(Block.curb(goal,Car.RADIUS+Car.AXLE+0.2,true))>0.08: return {}
	for j in range(mobile_count,cars.size()):
		if goal.distance_to(cars[j].position)<12.0: return {}
	return {"kind":kind,"goal":goal}

# Generate candidate spawn from the last delivered actual observation only.
# Alternating road and side-street positions are far ahead; the next dispatch
# is rate-limited independently of a successful interception.
func dispatch_pose(sample: Vector2, motion: Vector2, sequence: int, attempt: int) -> Dictionary:
	if motion.length()<9.0: return {}
	if plain_asphalt:
		var axis:=motion.normalized()
		var flank:=axis.orthogonal()*float(sequence%3-1)*80.0
		var pos:=sample+axis*(690.0+36.0*attempt)+flank
		return {"position":pos,"heading":(-axis-flank.normalized()*0.12).normalized(),"kind":1}
	var forward:=Vector2.from_angle(roundf(motion.angle()/(PI*0.5))*PI*0.5)
	if forward.dot(motion.normalized())<0.92:return {}
	var across:=forward.orthogonal()
	var center:=sample+across*((roundf((sample.dot(across)-36.0)/72.0)*72.0+36.0)-sample.dot(across))
	if center.distance_to(sample)>12.0:return {}
	var distance:=700.0+float(attempt)*36.0
	var pos:=center+forward*distance+across*4.2
	var heading:Vector2=-forward
	var kind:=1
	if sequence%3!=0:
		var side:float=1.0 if sequence%3==1 else -1.0
		var junction:=((pos-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
		pos=junction+across*side*float(76+attempt*12)+forward*3.8
		heading=-across*side
		kind=2
	if pos.distance_to(Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if not Block.line_clear(pos-heading*5.0,pos+heading*22.0,Car.RADIUS+0.2,true):return {}
	return {"position":pos,"heading":heading,"kind":kind}

# When all reports are stale, populate a coarse streamed city sector with
# independent patrols, not fresh pursuit guesses. Positions/directions are
# fixed by sector/sequence; they drive a road patrol until a real observation.
func ambient_pose(sector: Vector2, sequence: int, attempt: int) -> Dictionary:
	var outward:=Vector2.from_angle(float((sequence+attempt)%4)*PI*0.5)
	var pos:=sector+outward*720.0+outward.orthogonal()*4.2
	var heading:Vector2=-outward
	# Cross the whole preselected sector street before turning. Clamp the
	# independent leg at the city edge; do not steer from the hidden car.
	var extent:=Block.boundary()-Car.RADIUS-Car.AXLE-0.2
	var goal:=(pos+heading*864.0).clampf(-extent,extent)
	if pos.distance_to(Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if goal.distance_to(Block.curb(goal,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if not Block.line_clear(pos-heading*5.0,pos+heading*22.0,Car.RADIUS+0.2,true):return {}
	return {"position":pos,"heading":heading,"kind":3,"goal":goal}

func dispatch_forward(player: Car) -> void:
	if not endless or not damage_capture or elapsed<forward_dispatch_at:return
	var fresh:=elapsed-radio_at<=RADIO_TTL and elapsed-radio_at>=RADIO_DELAY and radio_velocity.length()>=9.0
	var ambient:=not fresh and team.unseen_time>8.0
	if not fresh and not ambient:return
	# Sector is used only for independent background patrol streaming. Its
	# 720m quantization carries no exact position, motion, or hidden target.
	var sector:=((player.position-Vector2.ONE*36.0)/720.0).round()*720.0+Vector2.ONE*36.0
	# Throttle attempts too; a failed safety check never creates a unit.
	forward_dispatch_at=elapsed+0.7
	var direction:=radio_velocity.normalized()
	var index:=-1
	var farthest:=0.0
	for i in range(1,mini(CORE,mobile_count)):
		if crashes.wrecks.has(i):continue
		if not active[i] or elapsed-dispatch_unit_at[i]<26.0:continue
		var unit:=cars[i]
		if unit.position.distance_to(player.position)<DISPATCH_HIDDEN_RANGE:continue
		var diff:=unit.position-(sector if ambient else radio_report)
		# Do not steal an already advancing reinforcement.
		if not ambient and diff.dot(direction)>-120.0:continue
		if diff.length()>farthest:
			farthest=diff.length()
			index=i
	if index<0:return
	for attempt in 4:
		var pose:=ambient_pose(sector,ambient_serial,attempt) if ambient else dispatch_pose(radio_report,radio_velocity,dispatch_serial,attempt)
		if pose.is_empty():continue
		var pos:Vector2=pose.position
		var heading:Vector2=pose.heading
		# Both endpoints beyond vehicle-render distance (430m) and camera
		# far clip (480m). This is a veto, not a target choice.
		if pos.distance_to(player.position)<DISPATCH_HIDDEN_RANGE:continue
		var clear:=true
		for j in cars.size():
			if j!=index and active[j] and pos.distance_to(cars[j].position)<15.0:clear=false
		for civilian in traffic_cars:
			if pos.distance_to(civilian.position)<15.0:clear=false
		if not clear:continue
		var car:=cars[index]
		forward_dispatches.append({"unit":index,"time":elapsed,"from":car.position,"to":pos,"report":radio_report,"radio_at":radio_at,"velocity":radio_velocity,"kind":pose.kind,"attempt":attempt,"player_position":player.position,"sector":sector,"sequence":ambient_serial if ambient else dispatch_serial})
		if forward_dispatches.size()>128:forward_dispatches.pop_front()
		if ambient:ambient_serial+=1
		else:dispatch_serial+=1
		dispatch_unit_at[index]=elapsed
		forward_dispatch_at=elapsed+FORWARD_DISPATCH_GAP
		car.position=pos
		car.heading=heading.angle()
		car.velocity=heading*12.0
		car.last_velocity=car.velocity
		var eye:=eyes[index]
		eye.state=Pursuit.LOST
		# Ambient patrol has no target observation; do not copy stale radio.
		if not ambient:
			eye.last_seen=radio_report
			eye.observed_velocity=radio_velocity
			eye.observed_direction=direction
		eye.contact_time=0.0
		eye.unseen_time=0.0
		eye.sweeping=false
		sweeps[index]=0
		drivers[index].integral=0.0
		drivers[index].previous_speed=12.0
		ambient_patrol[index]=ambient
		if ambient:
			ambient_goal[index]=pose.goal
			ambient_turn[index]=heading
		drivers[index].plan(pos,ambient_goal[index] if ambient else radio_report)
		return

# A closer offscreen placement must be genuinely hidden by an opaque tall
# building core, not merely a logical collision lot, river or low roundabout.
# This conservative inner box reflects the existing procedural exterior
# architecture; skip uncertain downtown geometry, split towers and preview lots.
static func core_occludes(origin: Vector2, target: Vector2) -> bool:
	var first:=Vector2i(Block.center(origin)/72.0)
	var last:=Vector2i(Block.center(target)/72.0)
	var ray:=target-origin
	for x in range(mini(first.x,last.x),maxi(first.x,last.x)+1):
		for y in range(mini(first.y,last.y),maxi(first.y,last.y)+1):
			var cell:=Vector2i(x,y)
			var core:=DistrictLayout.opaque_core(cell)
			if core<=0.0:continue
			if Block.ray_limit(origin-Vector2(cell)*72.0,ray,1.0,core-Block.INNER)<0.97:return true
	return false

# Chase camera follows within a ~8m horizontal arm and below 9m. Test an
# enclosing set of origin offsets, plus width of the car, not only its center.
func pressure_hidden(player_pos: Vector2, target: Vector2, minimum: float) -> bool:
	var gap:=player_pos.distance_to(target)
	if gap>=DISPATCH_HIDDEN_RANGE:return true
	if open_road or not occluded_dispatch_allowed or gap<minimum:return false
	for d in [Vector2.ZERO,Vector2(9,0),Vector2(-9,0),Vector2(0,9),Vector2(0,-9),Vector2(7,7),Vector2(7,-7),Vector2(-7,7),Vector2(-7,-7)]:
		for offset in [Vector2.ZERO,Vector2(2.5,0),Vector2(-2.5,0),Vector2(0,2.5),Vector2(0,-2.5)]:
			if not core_occludes(player_pos+d,target+offset):return false
	return true

# Fixed patrol assignment from a coarse 216m grid cell and rotating cardinal
# sequence. No live car heading, exact location or hidden-target steering.
func pressure_pose(sector: Vector2, sequence: int, attempt: int) -> Dictionary:
	var outward:=Vector2.from_angle(float((sequence+attempt)%4)*PI*0.5)
	var side:=1.0 if (sequence+attempt/4)%2==0 else -1.0
	var lateral:=outward.orthogonal()*side*(72.0 if attempt<8 else 144.0)
	var reach:=288.0+72.0*float(attempt/8)
	if attempt>=16:
		reach=720.0+72.0*float((attempt-16)/4)
		lateral=Vector2.ZERO
	var pos:=sector+outward*reach+lateral+outward.orthogonal()*4.2
	var heading:Vector2=-outward
	if attempt<8:
		# Branch cruiser traverses an adjacent junction, not just a parallel
		# street. The cardinal choice and cross direction are preselected.
		var across:=outward.orthogonal()*side
		pos=sector+outward*216.0+across*216.0+outward*4.2
		heading=-across
		reach=216.0
	var extent:=Block.boundary()-Car.RADIUS-Car.AXLE-0.2
	var goal:=(pos+heading*(reach+288.0)).clampf(-extent,extent)
	if pos.distance_to(Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if goal.distance_to(Block.curb(goal,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if not Block.line_clear(pos-heading*5.0,pos+heading*22.0,Car.RADIUS+0.2,true):return {}
	return {"position":pos,"heading":heading,"kind":4,"goal":goal}

# A presence monitor changes only the dispatch cadence, never target steering.
# Two nearby or already closing units suppress replenishment; when the local
# fleet is sparse, recycle one distant identity per bounded dispatch interval.
func pressure_step(player: Car,dt: float) -> void:
	if not endless or not damage_capture:return
	pressure_near_count=0
	pressure_approach_count=0
	pressure_visible_count=0
	for i in mobile_count:
		if not active[i] or crashes.wrecks.has(i):continue
		var delta:=cars[i].position-player.position
		if delta.length()<PRESSURE_NEAR:
			pressure_near_count+=1
			if delta.length()<140.0 and (open_road or Block.line_clear(player.position,cars[i].position,0.0,true)):pressure_visible_count+=1
		elif delta.length()<405.0 and delta.normalized().dot(cars[i].velocity-player.velocity)<-7.0:
			pressure_approach_count+=1
	pressure_quiet=pressure_quiet+dt if pressure_near_count==0 else 0.0
	pressure_blind=pressure_blind+dt if pressure_visible_count==0 else 0.0
	if elapsed<pressure_at:return
	pressure_at=elapsed+0.65
	if pressure_near_count>=(6 if plain_asphalt and mobile_count>MOBILE else 4):return
	var blind_need:=pressure_blind>5.0
	if not blind_need and (pressure_near_count>=(3 if plain_asphalt and mobile_count>MOBILE else 2) or (pressure_near_count+pressure_approach_count>=(5 if plain_asphalt and mobile_count>MOBILE else 3) and pressure_quiet<4.0)):return
	# The sector is an ambient streaming cell, not a pursuit target. Current
	# player location is otherwise used only to verify disappearance/arrival.
	var sector:=((player.position-Vector2.ONE*36.0)/216.0).round()*216.0+Vector2.ONE*36.0
	var fresh:=elapsed-radio_at<=RADIO_TTL and elapsed-radio_at>=RADIO_DELAY and radio_velocity.length()>=9.0
	var index:=-1
	var farthest:=0.0
	for i in range(1,mini(CORE,mobile_count)):
		if crashes.wrecks.has(i):continue
		if opposing_waves and i in wave_roles():continue
		if not active[i] or elapsed-dispatch_unit_at[i]<18.0:continue
		var delta:=cars[i].position-player.position
		if delta.length()<PRESSURE_SOURCE_MIN or delta.normalized().dot(cars[i].velocity-player.velocity)<-9.0:continue
		if delta.length()>farthest and pressure_hidden(player.position,cars[i].position,PRESSURE_SOURCE_MIN):
			index=i
			farthest=delta.length()
	if index<0:return
	# Combine real-radio long approaches with independent side-road patrols.
	# A failed sight/occupancy check only delays a dispatch; nothing is forced.
	for attempt in 28:
		var directed:=fresh and pressure_serial%3==0 and attempt<4
		var pose:=dispatch_pose(radio_report,radio_velocity,dispatch_serial,attempt) if directed else pressure_pose(sector,pressure_serial,attempt)
		if pose.is_empty():continue
		var pos:Vector2=pose.position
		var heading:Vector2=pose.heading
		if not pressure_hidden(player.position,pos,PRESSURE_DEST_MIN):continue
		var clear:=true
		for j in cars.size():
			if j!=index and active[j] and pos.distance_to(cars[j].position)<15.0:clear=false
		for civilian in traffic_cars:
			if pos.distance_to(civilian.position)<15.0:clear=false
		if not clear:continue
		var car:=cars[index]
		var sequence:=dispatch_serial if directed else pressure_serial
		forward_dispatches.append({"unit":index,"time":elapsed,"from":car.position,"to":pos,"report":radio_report,"radio_at":radio_at,"velocity":radio_velocity,"kind":pose.kind,"attempt":attempt,"player_position":player.position,"sector":sector,"sequence":sequence,"pressure":true,"near_count":pressure_near_count,"approach_count":pressure_approach_count,"quiet":pressure_quiet,"visible_count":pressure_visible_count,"blind":pressure_blind})
		if forward_dispatches.size()>128:forward_dispatches.pop_front()
		pressure_serial+=1
		if directed:dispatch_serial+=1
		dispatch_unit_at[index]=elapsed
		pressure_at=elapsed+PRESSURE_GAP
		car.position=pos
		car.heading=heading.angle()
		car.velocity=heading*12.0
		car.last_velocity=car.velocity
		var eye:=eyes[index]
		eye.state=Pursuit.LOST
		if directed:
			eye.last_seen=radio_report
			eye.observed_velocity=radio_velocity
			eye.observed_direction=radio_velocity.normalized()
		eye.contact_time=0.0
		eye.unseen_time=0.0
		eye.sweeping=false
		sweeps[index]=0
		drivers[index].integral=0.0
		drivers[index].previous_speed=12.0
		ambient_patrol[index]=not directed
		if not directed:
			ambient_goal[index]=pose.goal
			ambient_turn[index]=heading
		drivers[index].plan(pos,ambient_goal[index] if not directed else radio_report)
		return

# A deterministic coarse road anchor. Cardinal selection follows the current
# game travel vector; the entry/exit is fixed to a lane, not a pursuit target.
func wave_anchor(player_pos: Vector2, heading: Vector2) -> Vector2:
	if plain_asphalt and plain_front_waves:
		var side:=heading.orthogonal()
		return heading*(roundf(player_pos.dot(heading)/36.0)*36.0)+side*(roundf(player_pos.dot(side)/6.0)*6.0)
	return (player_pos/36.0).round()*36.0 if plain_asphalt else ((player_pos-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0

func wave_pose(anchor: Vector2, direction: Vector2, sequence: int, attempt: int) -> Dictionary:
	var lateral:=direction.orthogonal()
	if plain_asphalt and plain_front_waves:
		var side:=1.0 if sequence%2==0 else -1.0
		var lane:=lateral*side*(2.2 if sequence%3==0 else (6.5 if sequence%3==1 else 10.0))
		# A minority enters diagonally from the front flank. Others retain
		# separate lane passes with a short lateral cell quantization.
		var flank:=lateral*side*100.0 if sequence%4==3 else Vector2.ZERO
		var pos:=anchor+direction*(612.0+72.0*attempt)+lane+flank
		var goal:=anchor-direction*504.0+lane
		return {"position":pos,"heading":(goal-pos).normalized(),"goal":goal,"kind":5}
	if plain_asphalt:
		# Far, continuously moving oncoming patrols in any observed driving
		# direction. Alternate modest lateral offsets rather than fake junctions.
		var offset:=lateral*(5.5 if sequence%3==0 else (-12.0 if sequence%3==1 else 12.0))
		var pos_open:=anchor+direction*(648.0+72.0*attempt)+offset
		return {"position":pos_open,"heading":-direction,"goal":anchor-direction*432.0+offset,"kind":5}
	var pos:Vector2
	var goal:Vector2
	var incoming:Vector2
	var kind:=5
	var extent:=Block.boundary()-Car.RADIUS-Car.AXLE-0.2
	# Most waves run down the actual road ahead. A minority additionally
	# populate plausible forward-turn branches; no roadblock closes the lane.
	var branch:=sequence%4==3 or attempt>=5
	var dist:=648.0+72.0*float(attempt)
	if not branch:
		pos=anchor+direction*dist+lateral*4.2
		incoming=-direction
		goal=anchor-direction*432.0+lateral*4.2
	else:
		var side:=1.0 if (sequence+attempt)%2==0 else -1.0
		var junction:=anchor+direction*(216.0+72.0*float(attempt%3))
		var across:=lateral*side
		pos=junction+across*(288.0+72.0*float(attempt/3))+direction*4.2
		incoming=-across
		goal=junction-across*432.0+direction*4.2
		kind=6
	goal=goal.clampf(-extent,extent)
	if pos.distance_to(Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if goal.distance_to(Block.curb(goal,Car.RADIUS+Car.AXLE+0.2,true))>0.08:return {}
	if not Block.line_clear(pos-incoming*5.0,pos+incoming*25.0,Car.RADIUS+0.2,true):return {}
	# Both stationary roadblocks remain untouched; crossing its half-road is
	# not a valid dispatch pose or a forced road closure.
	for i in range(mobile_count,cars.size()):
		if pos.distance_to(cars[i].position)<20.0:return {}
	return {"position":pos,"heading":incoming,"goal":goal,"kind":kind}

# Replan against a short point on the fixed lane. A long graph route
# otherwise cuts through junction centerlines, creating avoidable head-on
# collisions with a player who correctly stays in the middle/opposite lane.
func wave_lane_target(index:int) -> Vector2:
	var car:=cars[index]
	if plain_asphalt and plain_front_waves and wave_join_active[index]:return wave_join[index]
	var goal:=wave_goal[index]
	var direction:=wave_direction[index]
	var ahead:float=(goal-car.position).dot(direction)
	if ahead>90.0:
		var local:=goal-direction*(ahead-90.0)
		if Block.line_clear(car.position,local,Car.RADIUS+0.2,true):return local
	return goal

# An existing forward/flank patrol can reorient when an actual observation
# shows a materially different travel corridor. The decision uses the sampled
# pose/velocity only and is rate limited. Once behind that sample, continue
# away instead of trying to turn into yet another rear pursuer.
func realign_plain_wave(index:int, sample:Vector2, motion:Vector2, radio:bool) -> void:
	if not plain_asphalt or not plain_front_waves or motion.length()<8.0:return
	if elapsed-wave_adjust_at[index]<1.25:return
	var unit:=cars[index]
	var axis:=motion.normalized()
	var relative:=unit.position-sample
	if relative.dot(axis)<-18.0 or relative.length()>530.0:return
	if relative.dot(axis)<22.0 and absf(relative.cross(axis))<40.0:return
	var cross:=absf(relative.cross(axis))
	if wave_direction[index].dot(-axis)>0.92 and cross<20.0 and not wave_join_active[index]:return
	var side:=signf(relative.dot(axis.orthogonal()))
	if side==0.0:side=1.0 if index%2==0 else -1.0
	# Join the predicted forward corridor first, then traverse it away
	# from the sampled runner. Steering is ordinary vehicle motion and
	# the horizon is bounded even for a far/delayed observation.
	var age:=clampf(elapsed-radio_at,0.0,RADIO_TTL) if radio else 0.0
	var horizon:=clampf(relative.length()/maxf(drivers[index].cruise+motion.length()*0.65,1.0)+age*0.30,0.7,4.0)
	var join:=sample+motion*horizon+axis.orthogonal()*side*(2.8 if index%3==0 else 6.5)
	wave_join[index]=join
	wave_join_active[index]=true
	wave_goal[index]=join-axis*420.0
	wave_direction[index]=-axis
	wave_adjust_at[index]=elapsed
	wave_adjust_count+=1
	wave_adjusting[index]=true
	wave_adjust_sample[index]=sample
	wave_adjust_motion[index]=motion
	wave_adjust_radio[index]=radio
	drivers[index].refresh=0.0

# Escalate the cadence of distant reinforcements for long survivors.
# A heavily damaged car gets the opening cadence. Distance, observation,
# spacing, maximum coverage and collision budgets are unchanged.
func wave_interval()->float:
	if not plain_asphalt or not plain_front_waves:return WAVE_GAP
	if mobile_count<=MOBILE:return 2.5
	var pressure:=smoothstep(42.0,90.0,elapsed)*(1.0-smoothstep(0.45,0.75,police_damage))
	return lerpf(2.0,1.72,pressure)


func wave_step(player: Car) -> void:
	if not damage_capture or not endless or not pressure_director or not opposing_waves:return
	var travel:=player.velocity.normalized() if player.velocity.length()>7.0 else player.forward()
	var direction:=travel.normalized() if plain_asphalt else Vector2.from_angle(roundf(travel.angle()/(PI*0.5))*PI*0.5)
	var anchor:=wave_anchor(player.position,direction)
	wave_coverage=0
	wave_visible=0
	for i in mini(mobile_count,CORE):
		if not active[i] or crashes.wrecks.has(i):continue
		var unit:=cars[i]
		var delta:=unit.position-player.position
		var ahead:=delta.dot(direction)
		var across:=absf((unit.position-player.position if plain_asphalt and plain_front_waves else unit.position-anchor).cross(direction))
		if ahead>12.0 and ahead<900.0 and across<(20.0 if plain_asphalt and plain_front_waves else 13.0) and unit.forward().dot(direction)<-0.6:
			wave_coverage+=1
			if delta.length()<140.0 and (open_road or Block.line_clear(player.position,unit.position,0.0,true)):wave_visible+=1
	if elapsed<wave_at:return
	wave_at=elapsed+0.65
	# Keep a staggered pipeline rather than flooding an intersection. The
	# original 12 pursuit units continue their own visibility/radio chase.
	if wave_coverage>=(5 if plain_asphalt and mobile_count>MOBILE else 3):return
	if player.velocity.length()<5.0 and wave_coverage>=1:return
	if not forward_dispatches.is_empty() and elapsed-float(forward_dispatches.back().time)<1.25:return
	var index:=-1
	var farthest:=0.0
	for i in wave_roles():
		if crashes.wrecks.has(i):continue
		if not active[i] or elapsed-dispatch_unit_at[i]<15.0:continue
		var unit:=cars[i]
		var diff:=unit.position-player.position
		# Never remove an oncoming cruiser that is already providing road
		# coverage. Other distant, passed, or wrong-road identities can recycle.
		if diff.dot(direction)>0.0 and diff.dot(direction)<1100.0 and absf((unit.position-anchor).cross(direction))<20.0 and unit.forward().dot(direction)<-0.4:continue
		if diff.length()>farthest and pressure_hidden(player.position,unit.position,WAVE_SOURCE_MIN):
			index=i
			farthest=diff.length()
	if index<0:return
	for attempt in 12:
		var pose:=wave_pose(anchor,direction,wave_serial,attempt)
		if pose.is_empty():continue
		var pos:Vector2=pose.position
		var heading:Vector2=pose.heading
		# Same-road entries are never closer than the camera far range. An
		# adjacent branch may use the stricter verified opaque-core veto.
		if not pressure_hidden(player.position,pos,DISPATCH_HIDDEN_RANGE if pose.kind==5 else WAVE_DEST_MIN):continue
		var clear:=true
		for j in cars.size():
			if j!=index and active[j] and pos.distance_to(cars[j].position)<15.0:clear=false
		for civilian in traffic_cars:
			if pos.distance_to(civilian.position)<15.0:clear=false
		if not clear:continue
		var car:=cars[index]
		forward_dispatches.append({"unit":index,"time":elapsed,"from":car.position,"to":pos,"kind":pose.kind,"attempt":attempt,"player_position":player.position,"sector":anchor,"sequence":wave_serial,"direction":direction,"pressure":true,"wave":true,"front_coverage":wave_coverage})
		if forward_dispatches.size()>128:forward_dispatches.pop_front()
		wave_serial+=1
		wave_at=elapsed+wave_interval()
		pressure_at=maxf(pressure_at,elapsed+1.25)
		dispatch_unit_at[index]=elapsed
		car.position=pos
		car.heading=heading.angle()
		car.velocity=heading*12.0
		car.last_velocity=car.velocity
		var eye:=eyes[index]
		eye.state=Pursuit.LOST
		eye.contact_time=0.0
		eye.unseen_time=0.0
		eye.sweeping=false
		sweeps[index]=0
		drivers[index].integral=0.0
		drivers[index].previous_speed=12.0
		ambient_patrol[index]=false
		wave_active[index]=true
		wave_join_active[index]=false
		wave_goal[index]=pose.goal
		wave_direction[index]=heading
		drivers[index].plan(pos,wave_lane_target(index))
		return

func count_active() -> int:
	return active.count(true)

func dispatch_eta(index: int) -> float:
	if metro: return 0.0
	return maxf(0.0,float(DISPATCH_TIMES[index])-elapsed)

func status_name(index: int) -> String:
	if not active[index]: return "PENDING"
	var eye := eyes[index]
	if eye.state==Pursuit.CAUGHT or eye.contact_time>0.0 or (damage_capture and elapsed-last_damage_at[index]<0.55): return "CONTACT"
	if metro and index>=mobile_count: return "ROADBLOCK"
	if intercepting[index]: return "INTERCEPT"
	if eye.state==Pursuit.CHASING: return "TRACKING"
	if yielding[index]: return "YIELDING"
	if radio_following[index]: return "RADIO SEARCH"
	if eye.sweeping: return "SWEEP"
	return "SEARCHING"

func nearest_gap(player: Vector2) -> float:
	var best := INF
	for i in cars.size():
		if active[i]: best = minf(best,player.distance_to(cars[i].position))
	return best

# Contact pressure builds less rapidly during fast rolling contact. A
# cruiser remains dangerous: sustained close contact still captures, and
# low-speed/stationary contact preserves the original 1.25 s hold.
static func pressure_rate(speed: float) -> float:
	return lerpf(1.0,MIN_CONTACT_RATE,smoothstep(7.0,18.0,speed))

# Spatial broad phase for the local following check. Cells are wider than
# the exact 8 m test radius. Update each moved unit before the next unit
# drives so sequential simulation order and contact rules remain unchanged.
const FOLLOW_CELL:=16.0
var use_follow_index:=true
var follow_cells:Dictionary={}
var follow_keys:Array[Vector2i]=[]

static func follow_key(point:Vector2)->Vector2i:
	return Vector2i(floori(point.x/FOLLOW_CELL),floori(point.y/FOLLOW_CELL))

func build_follow_index()->void:
	follow_cells.clear()
	follow_keys.resize(cars.size())
	for i in cars.size():
		if not active[i]:continue
		var key:=follow_key(cars[i].position)
		follow_keys[i]=key
		if not follow_cells.has(key):follow_cells[key]=[]
		follow_cells[key].append(i)

func update_follow_index(i:int)->void:
	if i<0 or not active[i]:return
	var old:=follow_keys[i]
	var key:=follow_key(cars[i].position)
	if old==key:return
	if follow_cells.has(old):
		follow_cells[old].erase(i)
		if follow_cells[old].is_empty():follow_cells.erase(old)
	if not follow_cells.has(key):follow_cells[key]=[]
	follow_cells[key].append(i)
	follow_keys[i]=key

func indexed_friendly_limit(index:int)->float:
	if index==0:return INF
	var own:=cars[index]
	var key:=follow_key(own.position)
	var nose:=own.forward()
	var limit:=INF
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			var cell:Variant=follow_cells.get(Vector2i(x,y))
			if cell==null:continue
			for j in cell:
				if j==index or not active[j]:continue
				var other:=cars[j]
				var diff:=other.position-own.position
				if diff.length_squared()>64.0:continue
				var ahead:=nose.dot(diff)
				var lateral:=absf(nose.cross(diff))
				if ahead>0.0 and ahead<7.5 and lateral<2.1 and nose.dot(other.forward())>0.75:
					var ceiling:=maxf(2.5,other.velocity.dot(nose)+maxf(0.0,ahead-5.3)*1.3)
					limit=minf(limit,ceiling)
	return limit

# Units share friendly positions only for local vehicle spacing, not any
# hidden target. A trailing backup eases off if another cruiser is directly
# ahead and aligned; independent perception and road graph stay unchanged.
func friendly_limit(index: int) -> float:
	if index==0: return INF
	var own := cars[index]
	var limit := INF
	for j in cars.size():
		if j==index or not active[j]: continue
		var other := cars[j]
		var diff := other.position-own.position
		if diff.length_squared()>64.0:continue
		var ahead := own.forward().dot(diff)
		var lateral := absf(own.forward().cross(diff))
		if ahead>0.0 and ahead<7.5 and lateral<2.1 and own.forward().dot(other.forward())>0.75:
			var ceiling := maxf(2.5,other.velocity.dot(own.forward())+maxf(0.0,ahead-5.3)*1.3)
			limit=minf(limit,ceiling)
	return limit

# Resolve actual capsule contact first. The returned closing speed is
# nonzero only for a genuine impact, not line of sight or standing nearby.
func collide_player(index: int, player: Car) -> void:
	if not active[index]: return
	var closing := player.separate(cars[index])
	if player_invulnerable:
		player.damage=0.0
		player.panel_wear=Vector4.ZERO
		return
	if plain_asphalt and damage_capture:player.damage=police_damage
	if not damage_capture or police_damage>=DAMAGE_CAP or closing<=DAMAGE_MIN_CLOSING: return
	if elapsed-last_damage_at[index]<DAMAGE_COOLDOWN or damage_budget<0.004: return
	# Mild scrapes are small, hard impacts are substantial but limited.
	# The enlarged solo fleet is a tougher arcade difficulty. Only actual
	# collision energy earns this modest bonus, with the identical per-hit
	# and per-second budget caps. Historical difficulty remains unchanged.
	var intensity:=1.15 if plain_asphalt and mobile_count>MOBILE else 1.0
	var severity:=clampf((0.004+(closing-DAMAGE_MIN_CLOSING)*0.0065)*intensity,0.0,0.16)
	# Dense incoming passes can arrive in clusters. Preserve physical
	# responses but absorb repeat hits in the same burst.
	if mobile_count>CORE and elapsed-latest_damage_time<1.3:
		severity*=lerpf(0.54,0.23,smoothstep(2.0,9.0,player.velocity.length()))
	var added:=minf(minf(severity,damage_budget),DAMAGE_CAP-police_damage)
	if added<=0.0:return
	police_damage=minf(DAMAGE_CAP,police_damage+added)
	damage_budget=maxf(0.0,damage_budget-added)
	last_damage_at[index]=elapsed
	latest_damage_time=elapsed
	latest_damage_amount=added
	latest_damage_unit=index
	damaging_hits+=1
	# Body scars also reflect pursuit damage. Other impacts may scar the
	# body but never add to the police-only arrest meter.
	if plain_asphalt:
		player.score_panel(cars[index].position-player.position,added)
		player.damage=police_damage
	else:
		player.damage=maxf(player.damage,police_damage)

# Wrecks stay physical and visible until the player is safely beyond the
# render range. Reuse their identities only at a distant staging point.
func step_wreck(index:int,player:Car,dt:float)->void:
	var unit:=cars[index]
	var angular:float=crashes.spin.get(index,0.0)
	unit.heading+=angular*dt
	crashes.spin[index]=move_toward(angular,0.0,2.2*dt)
	unit.velocity=unit.velocity.move_toward(Vector2.ZERO,5.5*dt)
	unit.braking=true
	unit.advance(dt)
	if player.position.distance_squared_to(unit.position)<OVERLAP_REACH_SQ:
		collide_player(index,player)
	if elapsed-float(crashes.wrecks[index])<crashes.WRECK_MIN_TIME or unit.velocity.length()>0.2 or unit.position.distance_to(player.position)<DISPATCH_HIDDEN_RANGE+20.0:return
	# Preserve the stopped wreck at its actual world position before
	# recycling the police identity outside the visible range.
	crashes.archive_wreck(unit)
	var direction:=player.forward()
	unit.position=player.position-direction*(620.0+float(index%7)*14.0)+direction.orthogonal()*float(index%5-2)*18.0
	unit.heading=direction.angle()
	unit.velocity=direction*12.0
	unit.last_velocity=unit.velocity
	unit.damage=0.0;unit.impact=0.0;unit.panel_wear=Vector4.ZERO;unit.braking=false
	var eye:=eyes[index]
	eye.state=Pursuit.LOST
	eye.last_seen=team.last_seen
	eye.observed_velocity=Vector2.ZERO
	eye.observed_direction=Vector2.ZERO
	eye.contact_time=0.0;eye.unseen_time=0.0;eye.sweeping=false
	wave_active[index]=false;wave_join_active[index]=false
	ambient_patrol[index]=false
	sweeps[index]=0
	drivers[index].integral=0.0;drivers[index].previous_speed=12.0
	drivers[index].plan(unit.position,team.last_seen)
	dispatch_unit_at[index]=elapsed
	crashes.wrecks.erase(index)
	crashes.spin.erase(index)

func step(player: Car, dt: float) -> void:
	elapsed += dt
	if crashes_enabled and plain_asphalt and damage_capture:crashes.observe_dodge(player,cars,active,elapsed)
	if damage_capture: damage_budget=minf(DAMAGE_BURST,damage_budget+DAMAGE_REFILL*dt)
	# Actual visual reports only; never pass the player's current hidden pose.
	if pending_at > -INF and elapsed-pending_at >= RADIO_DELAY:
		radio_at = pending_at
		radio_report = pending_report
		radio_velocity = pending_velocity
		radio_turn_rate=pending_turn_rate
		pending_at = -INF
	if pressure_director:
		wave_step(player)
		pressure_step(player,dt)
	else:dispatch_forward(player)
	seen_count = 0
	var caught := false
	crossing.resolve(player,elapsed,damaging_hits)
	var contact := 0.0
	var any_sweep := false
	var indexed:=use_follow_index and mobile_count>CORE
	if indexed:build_follow_index()
	for i in cars.size():
		# The preceding unit may have crossed a cell boundary, including
		# through a formation move or a player collision.
		if indexed and i>0:update_follow_index(i-1)
		# Stagger extra entries from fixed map locations. They begin with
		# only the pickup report, not the runner's live coordinates.
		if not metro and not active[i] and elapsed >= DISPATCH_TIMES[i]:
			active[i] = true
			if indexed:build_follow_index()
		if not active[i]: continue
		if crashes.wrecks.has(i):
			step_wreck(i,player,dt)
			continue
		var eye := eyes[i]
		var unit := cars[i]
		var contact_rate:=pressure_rate(player.velocity.length())
		if endless:
			# Fast passing contact is less decisive than sustained boxing in.
			contact_rate=lerpf(1.0,0.27,smoothstep(7.0,20.0,player.velocity.length()))
		eye.observe(unit.position,unit.forward(),player.position,dt,0.0 if damage_capture else contact_rate)
		if eye.state == Pursuit.CHASING or eye.state == Pursuit.CAUGHT:
			seen_count += 1
			own_sight_at[i] = elapsed
			team.last_seen = eye.last_seen
			if i<CORE or seen_count==1:
				latest_velocity = eye.observed_velocity
				latest_turn_rate=eye.observed_turn_rate
				latest_report=eye.last_seen
		caught = caught or eye.state==Pursuit.CAUGHT
		contact = maxf(contact,eye.contact_time)
		# A unit reaching its individual blind timer must continue game search;
		# only the shared timer can end the pursuit. Its last report stays private.
		if eye.state == Pursuit.ESCAPED: eye.state = Pursuit.LOST
		radio_following[i] = false
		intercepting[i] = false
		wave_adjusting[i]=false
		approach_kind[i] = 0
		if metro and i>=mobile_count:
			# Parked cars can detect close/visible contact, but never pretend to
			# follow dispatch or sweep. The static collision is handled by Car.
			unit.velocity = Vector2.ZERO
			if player.position.distance_squared_to(unit.position)<OVERLAP_REACH_SQ: collide_player(i,player)
			continue
		if i>=CORE:
			intercepting[i]=true
			if i<CORE+Formation.STREAM and eye.state==Pursuit.CHASING and elapsed>6.0 and crossing.consider(i,unit,eye,elapsed):
				crossing.start_hits=damaging_hits
			if i==crossing.unit:
				drivers[i].drive(unit,crossing.target,dt)
				intercept_targets[i]=crossing.target
				formation.routes[i-CORE]=unit.forward()
			else:
				intercept_targets[i]=formation.drive(i-CORE,unit,dt,player.position,cars)
			if player.position.distance_squared_to(unit.position)<OVERLAP_REACH_SQ:collide_player(i,player)
			continue
		var report := eye.search_target(unit.position)
		if i>0 and eye.state==Pursuit.LOST and radio_at>own_sight_at[i] and elapsed-radio_at<=RADIO_TTL and unit.position.distance_to(radio_report)>8.0:
			report = radio_report
			radio_following[i] = true
		if metro and eye.state==Pursuit.LOST:
			# Fan out by lane on delayed team reports. Keep searching after
			# arrival instead of parking at the last observation.
			if radio_following[i]:
				var lateral := (radio_velocity.normalized().orthogonal() if radio_velocity.length()>1.0 else unit.forward().orthogonal()) if plain_asphalt else (Vector2.RIGHT if absf(fposmod(report.x,72.0)-36.0)<10.0 else Vector2.DOWN)
				report += lateral*float(i%3-1)*3.6
			elif unit.position.distance_to(report)<9.0 or sweeps[i]>0:
				if sweeps[i]==0 or unit.position.distance_to(eye.search_point)<10.0:
					sweeps[i]+=1
					var turn := Vector2.from_angle(float((i+sweeps[i]/2)%4)*PI/2)
					var cell := ((unit.position-Vector2.ONE*36)/72.0).round()
					eye.search_point = unit.position+turn.rotated(unit.heading)*100.0 if plain_asphalt else (cell*72+Vector2.ONE*36+turn*72).clampf(-4572,4572)
				report = eye.search_point
		else:
			sweeps[i]=0
		if endless:
			# A subset of cruisers anticipates a future road point; others
			# retain direct pursuit. Only a current sight or fresh delayed
			# report carries velocity; stale reports never track live motion.
			var visual := eye.state==Pursuit.CHASING
			var sample := eye.last_seen if visual else radio_report
			var motion := eye.observed_velocity if visual else radio_velocity
			if i%3==1 and (visual or radio_following[i]) and motion.length()>5.0:
				var lead := lead_point(sample,motion,i,0.0 if visual else elapsed-radio_at)
				# Do not send rear units to a distant fantasy intercept;
				# spread the forward and lateral cars among predicted roads.
				if lead.distance_to(sample)>12.0 and (unit.position-sample).dot(motion.normalized())>-35.0:
					report = lead
					intercepting[i] = true
					intercept_targets[i] = lead
			elif not visual and not radio_following[i] and eye.sweeping and eye.observed_velocity.length()>5.0 and sweeps[i]==0:
				report = lead_point(eye.last_seen,eye.observed_velocity,i)
			if damage_capture and (visual or radio_following[i]):
				var approach:=forward_approach(i,sample,motion)
				if not approach.is_empty():
					approach_kind[i]=approach.kind
					approach_target[i]=approach.goal
					report=approach.goal
					intercepting[i]=true
					intercept_targets[i]=report
		if ambient_patrol[i]:
			if eye.state==Pursuit.CHASING or radio_following[i]:
				ambient_patrol[i]=false
			else:
				# Independent city patrol: alternate a turn at a local waypoint.
				if unit.position.distance_to(ambient_goal[i])<9.0:
					var turn:=ambient_turn[i].orthogonal()
					var junction:=ambient_goal[i] if plain_asphalt else ((ambient_goal[i]-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
					var next:=junction+turn*144.0
					if next.distance_to(Block.curb(next,Car.RADIUS+Car.AXLE+0.2,true))>0.08:next=junction-turn*144.0
					ambient_goal[i]=Block.curb(next,Car.RADIUS+Car.AXLE+0.2,true)
					ambient_turn[i]=turn
				report=ambient_goal[i]
		if damage_capture and pressure_director and opposing_waves and wave_active[i]:
			if plain_asphalt and plain_front_waves and wave_join_active[i] and unit.position.distance_to(wave_join[i])<12.0:
				wave_join_active[i]=false
			if plain_asphalt and plain_front_waves and (eye.state==Pursuit.CHASING or radio_following[i]):
				var visual:=eye.state==Pursuit.CHASING
				realign_plain_wave(i,eye.last_seen if visual else radio_report,eye.observed_velocity if visual else radio_velocity,not visual)
			# Continue through the encounter even if an eye sees the car. At
			# the fixed patrol endpoint, take an ordinary onward road leg.
			if unit.position.distance_to(wave_goal[i])<12.0:
				var turn:=wave_direction[i].orthogonal()
				var junction:=wave_goal[i] if plain_asphalt else ((wave_goal[i]-Vector2.ONE*36.0)/72.0).round()*72.0+Vector2.ONE*36.0
				var next:=junction+turn*216.0
				if next.distance_to(Block.curb(next,Car.RADIUS+Car.AXLE+0.2,true))>0.08:next=junction-turn*216.0
				wave_goal[i]=Block.curb(next,Car.RADIUS+Car.AXLE+0.2,true)
				wave_direction[i]=turn
			report=wave_lane_target(i)
			intercepting[i]=true
			intercept_targets[i]=report
		# Keep some patrols on their assigned routes while nearby units
		# adapt to observed turns. Radio reports carry their original age.
		if adaptive_pursuit and plain_asphalt and damage_capture and not ambient_patrol[i] and (i<CORE or i%3==0):
			var visual:=eye.state==Pursuit.CHASING
			if visual or radio_following[i]:
				var sample:=eye.last_seen if visual else radio_report
				var motion:=eye.observed_velocity if visual else radio_velocity
				var rate:=eye.observed_turn_rate if visual else radio_turn_rate
				if motion.length()>5.0 and unit.position.distance_to(sample)<190.0:
					report=adaptive_goal(i,unit,sample,motion,rate,0.0 if visual else elapsed-radio_at)
					intercepting[i]=true
					intercept_targets[i]=report
		if line_intercepts and plain_asphalt and mobile_count>MOBILE and wave_active[i]:
			if eye.state==Pursuit.CHASING and crossing.consider(i,unit,eye,elapsed):
				crossing.start_hits=damaging_hits
				drivers[i].refresh=0.0
			if i==crossing.unit:
				report=crossing.target
				intercept_targets[i]=report
		drivers[i].team_speed_limit = indexed_friendly_limit(i) if indexed else friendly_limit(i)
		yielding[i] = drivers[i].team_speed_limit < drivers[i].cruise
		drivers[i].drive(unit,report,dt)
		any_sweep = any_sweep or eye.sweeping
		if not metro or player.position.distance_squared_to(unit.position)<OVERLAP_REACH_SQ: collide_player(i,player)
	if mobile_count>CORE:
		resolve_open_pairs(player.position)
	else:
		for i in cars.size():
			if not active[i]:continue
			for j in range(i+1,cars.size()):
				if active[j] and cars[i].position.distance_squared_to(cars[j].position)<(OVERLAP_REACH_SQ if metro else 25.0): cars[i].separate(cars[j])
	if not crashes.archived.is_empty():
		crashes.collide_archived(player)
		for i in mobile_count:
			if active[i] and not crashes.wrecks.has(i):crashes.collide_archived(cars[i])
	if mobile_count>CORE:
		formation.track(seen_count>0,team.last_seen,latest_velocity,dt)
	if plain_asphalt and mobile_count>MOBILE:
		crossing.observe(latest_velocity if seen_count>0 else Vector2.ZERO,dt)
	if seen_count>0 and pending_at == -INF:
		pending_at = elapsed
		pending_report = latest_report if adaptive_pursuit else team.last_seen
		pending_velocity = latest_velocity
		pending_turn_rate=latest_turn_rate
	team.contact_time = contact
	team.sweeping = any_sweep
	team.unseen_time = 0.0 if seen_count>0 else team.unseen_time+dt
	if not player_invulnerable and ((damage_capture and police_damage>=DAMAGE_CAP) or (not damage_capture and caught)):
		team.state = Pursuit.CAUGHT
	elif seen_count>0:
		team.state = Pursuit.CHASING
	elif not metro and team.unseen_time >= ESCAPE_SECONDS and count_active()==cars.size():
		team.state = Pursuit.ESCAPED
	else:
		team.state = Pursuit.LOST


func disengage(player: Car,dt: float) -> void:
	# After the game declares escape, units coast down, stay visible and
	# stop tracking. They remain physical obstacles, not disappearing cars.
	for i in cars.size():
		if not active[i]: continue
		var car := cars[i]
		car.velocity = car.velocity.move_toward(Vector2.ZERO,8.0*dt)
		car.braking = car.velocity.length()>0.05
		car.advance(dt)
		player.separate(car)

# Sort-and-sweep broad phase for a large fleet spread over a kilometre.
# Resolve in identity order to keep deterministic pile-up behavior.
func resolve_open_pairs(crash_player_position:Vector2=Vector2(INF,INF))->void:
	var sorted:Array[int]=[]
	for i in cars.size():
		if active[i]:sorted.append(i)
	sorted.sort_custom(func(a,b):return cars[a].position.x<cars[b].position.x)
	var pairs:Array[int]=[]
	for a in sorted.size():
		var i:=sorted[a]
		for b in range(a+1,sorted.size()):
			var j:=sorted[b]
			if cars[j].position.x-cars[i].position.x>6.0:break
			if absf(cars[j].position.y-cars[i].position.y)<6.0:
				pairs.append(mini(i,j)*256+maxi(i,j))
	pairs.sort()
	for pair in pairs:
		var i:=pair>>8
		var j:=pair&255
		if cars[i].position.distance_squared_to(cars[j].position)>=OVERLAP_REACH_SQ:continue
		var point:Vector2=(cars[i].position+cars[j].position)*0.5
		var velocity_i:=cars[i].velocity
		var velocity_j:=cars[j].velocity
		var closing:=cars[i].separate(cars[j])
		if crashes_enabled and plain_asphalt and damage_capture and crashes.credited(i,j,closing,point,crash_player_position,elapsed):
			crashes.wreck(i,j,point,elapsed,cars,velocity_i,velocity_j)
