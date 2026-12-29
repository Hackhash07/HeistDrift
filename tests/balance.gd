extends SceneTree

const Car=preload("res://game/car.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const Squad=preload("res://ai/squad.gd")
const Run=preload("res://game/run.gd")
const HardLap=preload("res://tests/hard_lap.gd")
const DT:=1.0/60.0
var checks:=0
var failed:=0

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func capture_ticks(speed:float)->int:
	var eye:=Pursuit.new()
	var tick:=0
	while not eye.finished() and tick<360:
		eye.observe(Vector2(36,0),Vector2.DOWN,Vector2(36,4),DT,Squad.pressure_rate(speed))
		tick+=1
	return tick if eye.state==Pursuit.CAUGHT else -1

func run_profile(mode:String)->Dictionary:
	var g:=Run.new(true,true,true)
	var lap:=HardLap.new()
	var peak:=0
	var pickup:=-1
	var escape:=-1
	var finish:=-1
	var yields:=0
	for tick in range(3600):
		var old:=g.stage
		var input:=lap.input_for(g)
		# These scenarios deliberately use the same fixed controller and
		# route, varying just modest execution error rather than resetting
		# poses or optimising the path against the result.
		if mode=="brief-lift" and tick>=440 and tick<455: input.x=0.0
		if mode=="small-steering-error": input.y=clampf(input.y+0.035*sin(tick*0.23),-1,1)
		if mode=="straight-only": input=Vector2(1.0,0.0)
		if mode=="stop-at-pickup" and g.stage==Run.HUNT: input=Vector2(-1.0 if g.player.velocity.dot(g.player.forward())>0.2 else 0.0,0.0)
		g.step(input.x,input.y,false,DT)
		if old==Run.PICKUP and g.stage==Run.HUNT: pickup=tick
		if old==Run.HUNT and g.stage==Run.RETURN: escape=tick
		peak=maxi(peak,g.squad.seen_count)
		if g.stage==Run.HUNT: yields+=g.squad.yielding.count(true)
		if g.finished():
			finish=tick
			break
	return {"mode":mode,"stage":g.stage,"state":g.pursuit.state,"pickup":pickup,"escape":escape,"finish":finish,"time":g.elapsed,"peak_tracking":peak,"yield_frames":yields,"at_capture_kmh":g.capture_speed}

func drift_sample(recover:bool)->Dictionary:
	var c:=Car.new()
	c.district=true
	c.wet_road=true
	c.position=Vector2(36,36)
	c.heading=0.0
	c.velocity=Vector2(16,0)
	for i in range(30): c.drive(1.0,1.0,true,DT)
	for i in range(30):
		if recover: c.drive(0.0,-0.2 if i<6 else 0.0,false,DT)
		else: c.drive(1.0,1.0,true,DT)
	return {"speed":c.velocity.length(),"slip":rad_to_deg(absf(c.velocity.angle_to(c.forward()))),"grip":c.grip,"impact":c.impact}

func _initialize()->void:
	# Exactly the same sustained visible 4 m contact, varying only runner speed.
	var slow:=capture_ticks(0.0)
	var rolling:=capture_ticks(12.0)
	var fast:=capture_ticks(20.0)
	print("Capture time fixed 4 m visible contact: %.3fs slow, %.3fs rolling, %.3fs fast" % [slow*DT,rolling*DT,fast*DT])
	check(slow>0 and slow*DT>=Pursuit.HOLD_TIME and slow*DT<=Pursuit.HOLD_TIME+DT,"stationary capture timing remains original")
	check(slow<rolling and rolling<fast and fast*DT<3.6,"moving contact provides graded but bounded counterplay")
	# Separation or lost line of sight wipes pressure; different officers
	# cannot add their individually short contacts together.
	var a:=Pursuit.new();var b:=Pursuit.new()
	for i in range(60): a.observe(Vector2(36,0),Vector2.DOWN,Vector2(36,4),DT)
	a.observe(Vector2(36,0),Vector2.DOWN,Vector2(36,10),DT)
	for i in range(60): b.observe(Vector2(36,0),Vector2.DOWN,Vector2(36,4),DT)
	check(a.contact_time==0.0 and not a.finished() and not b.finished(),"breaking close gap resets individual capture, not summed between units")
	var blocked:=Pursuit.new();blocked.district=true
	blocked.observe(Vector2(26.2,0),Vector2.LEFT,Vector2(20.6,0),DT)
	check(blocked.contact_time==0.0,"blocked close sight cannot add pressure")
	# Local friendly spacing only, independent of runner position or hidden info.
	var g:=Run.new(true,true,true)
	g.squad.active[1]=true
	g.squad.cars[1].position=Vector2(36,0);g.squad.cars[1].heading=PI/2.0
	g.squad.cars[0].position=Vector2(36,4.8);g.squad.cars[0].heading=PI/2.0
	g.squad.cars[0].velocity=Vector2(0,4.0)
	var limit:=g.squad.friendly_limit(1)
	check(limit<g.squad.drivers[1].cruise and is_equal_approx(limit,4.0),"trailing aligned backup yields to nearby moving cruiser")
	g.squad.cars[0].position=Vector2(42,4.8)
	check(is_inf(g.squad.friendly_limit(1)),"separate lane does not trigger yield")
	g.squad.cars[0].position=Vector2(36,4.8);g.squad.cars[0].heading=PI
	check(is_inf(g.squad.friendly_limit(1)),"crossing or opposite direction does not trigger following limit")
	# Matched wet initial state: timely release/recovery should distinguish
	# skill from holding handbrake and full steer continuously.
	var recovered:=drift_sample(true)
	var held:=drift_sample(false)
	print("Wet release recovery ",recovered," prolonged handbrake ",held)
	check(recovered.slip<3.0 and recovered.grip>0.95 and recovered.speed>held.speed,"timely wet skid recovery retains useful speed and grip")
	check(held.slip>recovered.slip and held.grip<0.5,"prolonged wet skidding remains meaningful, not automatic grip")
	# Old hard route, two ordinary imperfect replays and two poor-control cases.
	var clean:=run_profile("clean")
	var lift:=run_profile("brief-lift")
	var wobble:=run_profile("small-steering-error")
	var straight:=run_profile("straight-only")
	var stop:=run_profile("stop-at-pickup")
	for result in [clean,lift,wobble,straight,stop]: print("Balance profile ",result)
	check(clean.stage==Run.DELIVERED and clean.escape>clean.pickup,"complete clean delivery remains achievable")
	check(lift.stage==Run.DELIVERED or wobble.stage==Run.DELIVERED,"at least one mild execution error survives")
	check(straight.state==Pursuit.CAUGHT and stop.state==Pursuit.CAUGHT,"poor control can still lose")
	print("%d balance checks, %d failures" % [checks,failed]);quit(1 if failed else 0)
