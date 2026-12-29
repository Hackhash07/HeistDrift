extends SceneTree
# Headless escape fixtures. Only the starting pose is synthetic; all
# subsequent motion is ordinary player controls, traffic and police AI.
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Squad=preload("res://ai/squad.gd")
const Block=preload("res://game/block.gd")
const Car=preload("res://game/car.gd")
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
	for variant in [0,1]:
		var before:=trial(variant,false)
		var after:=trial(variant,true)
		print("Variant ",variant," baseline ",before)
		print("Variant ",variant," pressure ",after)
		check(after.safe and after.events>0 and after.current==22,"safe legal dispatch with original fleet, independent patrol and actual radio")
		check(after.first_near>0 and after.first_near<25.0 and after.near_gap<30.0 and after.near_gap<before.near_gap,"substantially reduced long empty stretches")
		check(after.first_los>0 and after.first_los<30.0 and after.los_gap<before.los_gap and after.visible>before.visible,"actual visible mobile encounters improve, not merely dispatch events")
		check(after.late and after.damage<=1.0 and after.elapsed>=45.0,"late patrol presence and avoidable collision-only pressure remain")
	print(checks," pressure checks; ",failures," failed")
	quit(1 if failures else 0)

func trial(variant:int,enabled:bool)->Dictionary:
	var g:=Run.new(true,false,true,true)
	g.squad.pressure_director=enabled
	g.squad.opposing_waves=false
	g.player.position=Vector2(1450,36)
	g.player.heading=0.0
	g.player.velocity=Vector2(23,0)
	g.player.last_velocity=g.player.velocity
	g.started=true
	var pts:Array[Vector2]=[Vector2(1764,36),Vector2(1764,-180),Vector2(2124,-180),Vector2(2124,108),Vector2(2412,108),Vector2(2412,-252),Vector2(2772,-252),Vector2(2772,324),Vector2(3060,324),Vector2(3060,-396)]
	# Straight route with an eastbound opening and then a legal turn before
	# the perimeter, rather than driving indefinitely into the world wall.
	if variant==1:pts=[Vector2(3852,36),Vector2(3852,396),Vector2(2340,396)]
	var leg:=0
	var window:=0.0
	var ng:=0.0
	var lg:=0.0
	var max_ng:=0.0
	var max_lg:=0.0
	var first_near:=-1.0
	var first_los:=-1.0
	var visible:=0.0
	var near:=0.0
	var safe:=true
	var late:=false
	var events:=0
	var hidden:=0
	var min_spawn_gap:=INF
	var prior_damage:=0.0
	var previous:Array[Vector2]=[]
	var known:={}
	var last_radio:=-INF
	var event_at:=-INF
	var unique:={}
	for car in g.squad.cars:previous.append(car.position)
	for tick in 7200:
		var car:=g.player
		var traffic_before:Array[Vector2]=[]
		for civilian in g.traffic.cars:traffic_before.append(civilian.position)
		if car.position.distance_to(pts[leg])<14.0 and leg<pts.size()-1:
			leg+=1
			window=0.22
		var angle:=car.forward().angle_to(pts[leg]-car.position)
		var target:=26.0 if absf(angle)<0.3 else 14.0
		var hb:=window>0.0 and absf(angle)>0.35 and car.velocity.length()>12.0
		window=maxf(0.0,window-DT)
		g.step(1.0 if car.velocity.length()<target else (-1.0 if car.velocity.length()>target+2.0 else 0.0),clampf(angle*4,-1,1),hb,DT)
		if g.squad.seen_count>0:known[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
		if g.squad.radio_at!=last_radio:
			safe=safe and known.has(g.squad.radio_at) and known[g.squad.radio_at][0]==g.squad.radio_report and known[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
			last_radio=g.squad.radio_at
		var moved:=-1
		if g.squad.forward_dispatches.size()>events:
			var event:Dictionary=g.squad.forward_dispatches.back()
			events+=1
			moved=event.unit
			if enabled:
				var pose:=g.squad.pressure_pose(event.sector,event.sequence,event.attempt) if event.kind==4 else g.squad.dispatch_pose(event.report,event.velocity,event.sequence,event.attempt)
				safe=safe and event.pressure and event.to==pose.position and event.time-event_at>=Squad.PRESSURE_GAP and g.squad.pressure_hidden(event.player_position,event.from,Squad.PRESSURE_SOURCE_MIN) and g.squad.pressure_hidden(event.player_position,event.to,Squad.PRESSURE_DEST_MIN)
				if event.kind!=4:safe=safe and known.has(event.radio_at) and event.time-event.radio_at>=Squad.RADIO_DELAY and event.time-event.radio_at<=Squad.RADIO_TTL
				var gap:float=event.to.distance_to(event.player_position)
				min_spawn_gap=minf(min_spawn_gap,gap)
				hidden+=int(gap<Squad.DISPATCH_HIDDEN_RANGE)
				safe=safe and gap>=Squad.PRESSURE_DEST_MIN and pos_legal(event.to,pose.heading)
			event_at=event.time
			for pos in traffic_before:safe=safe and event.to.distance_to(pos)>=15.0
			for i in Squad.TOTAL:
				if i!=moved:safe=safe and event.to.distance_to(previous[i])>=15.0
		var nearest:=INF
		var seen:=false
		for i in Squad.TOTAL:
			var unit:=g.squad.cars[i]
			safe=safe and (i==moved or unit.position.distance_to(previous[i])<(8.0 if i<Squad.MOBILE else 0.0001))
			previous[i]=unit.position
			if i>=Squad.MOBILE:continue
			var gap:=unit.position.distance_to(car.position)
			nearest=minf(nearest,gap)
			if gap<140.0 and Block.line_clear(car.position,unit.position,0.0,true):
				seen=true
				unique[i]=true
				if g.elapsed>60.0:late=true
		if nearest<200.0:
			if first_near<0:first_near=g.elapsed
			ng=0.0
			near+=DT
		else:
			ng+=DT
			max_ng=maxf(max_ng,ng)
		if seen:
			if first_los<0:first_los=g.elapsed
			lg=0.0
			visible+=DT
		else:
			lg+=DT
			max_lg=maxf(max_lg,lg)
		if g.squad.police_damage>prior_damage:
			safe=safe and g.squad.latest_damage_time==g.squad.elapsed and g.squad.latest_damage_unit!=moved
		prior_damage=g.squad.police_damage
		if g.finished():break
	return {"elapsed":g.elapsed,"legs":leg,"first_near":first_near,"first_los":first_los,"near_gap":max_ng,"los_gap":max_lg,"near":near,"visible":visible,"unique":unique.size(),"damage":g.squad.police_damage,"hits":g.squad.damaging_hits,"events":events,"occluded":hidden,"min_spawn_gap":min_spawn_gap,"late":late,"safe":safe,"current":g.squad.count_active()}

func pos_legal(pos:Vector2,heading:Vector2)->bool:
	return pos.distance_to(Block.curb(pos,Car.RADIUS+Car.AXLE+0.2,true))<0.08 and Block.line_clear(pos-heading*5.0,pos+heading*22.0,Car.RADIUS+0.2,true)
