extends SceneTree
# Current damage-mode chase: all approach vehicles remain physical. Information
# provenance and encounters are measured independently of a graphical run.
const Run=preload("res://game/run.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Squad=preload("res://ai/squad.gd")
const Car=preload("res://game/car.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const Lap=preload("res://tests/chase_lap.gd")
const DT:=1.0/60.0
var tests:=0
var bad:=0
func check(ok:bool,why:String)->void:
	tests+=1
	if not ok:
		bad+=1
		printerr("FAIL ",why)
func _initialize()->void:
	Metro.enabled=true;Metro.build()
	for variant in [0,1,2,3]:
		var g:=Run.new(true,false,true,true)
		g.squad.pressure_director=false # Matched earlier dispatch replay; current director tested separately.
		var lap:=Lap.new()
		if variant==1: lap.points=[Vector2(-180,36),Vector2(-180,252),Vector2(108,252),Vector2(108,36),Vector2(-180,36)]
		if variant==2: lap.points=[Vector2(-108,36),Vector2(-108,-180),Vector2(-396,-180),Vector2(-396,108),Vector2(-108,108)]
		var seeds:Array[Vector2]=[]
		var prev:Array[Vector2]=[]
		var first_ahead:=0
		var same_road:=0
		var geometry:=true
		for i in Squad.TOTAL:
			var car:=g.squad.cars[i]
			seeds.append(car.position)
			prev.append(car.position)
			var d:=car.position-g.player.position
			if i<Squad.MOBILE and d.dot(g.player.forward())>35.0:
				first_ahead+=1
				if absf(d.cross(g.player.forward()))<8.0 and car.forward().dot(g.player.forward())< -0.8:same_road+=1
			for axle in [-Car.AXLE,Car.AXLE]:
				var pos:=car.position+car.forward()*float(axle)
				geometry=geometry and pos.distance_to(Block.curb(pos,Car.RADIUS,true))<0.03
			for j in i:
				var other:=g.squad.cars[j]
				for a in [-Car.AXLE,Car.AXLE]:
					for b in [-Car.AXLE,Car.AXLE]:
						geometry=geometry and (car.position+car.forward()*float(a)).distance_to(other.position+other.forward()*float(b))>=2*Car.RADIUS-0.02
		check(geometry and first_ahead>=15 and same_road>=3,"ahead legal distinct initial poses")
		var oncoming:={}
		var crossing:={}
		var oncoming_time:=0.0
		var crossing_time:=0.0
		var provenance:=true
		var continuous:=true
		var reported_same:=0
		var reported_side:=0
		var genuine:={}
		var last_radio:=-INF
		var dispatch_count:=0
		var dispatch_arrivals:={}
		var dispatch_safe:=true
		var ambient_count:=0
		var ambient_arrivals:={}
		var ambient_units:={}
		var last_dispatch_time:=-INF
		for tick in (10800 if variant==3 else 4500):
			var input:=Vector2(1,0) if variant==3 else lap.input_for(g)
			var prior_traffic:Array[Vector2]=[]
			for civilian in g.traffic.cars:prior_traffic.append(civilian.position)
			var prior_blind:=g.pursuit.unseen_time
			g.step(input.x,input.y,false,DT)
			if g.squad.seen_count>0:genuine[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
			if g.squad.radio_at!=last_radio:
				provenance=provenance and genuine.has(g.squad.radio_at) and genuine[g.squad.radio_at][0]==g.squad.radio_report and genuine[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
				last_radio=g.squad.radio_at
			var moved:=-1
			if g.squad.forward_dispatches.size()>dispatch_count:
				var event:Dictionary=g.squad.forward_dispatches.back()
				dispatch_count+=1
				moved=event.unit
				if event.kind==3:
					ambient_count+=1
					ambient_units[moved]=true
					dispatch_safe=dispatch_safe and prior_blind>8.0
				dispatch_safe=dispatch_safe and event.time-last_dispatch_time>=Squad.FORWARD_DISPATCH_GAP
				last_dispatch_time=event.time
				for pos in prior_traffic:dispatch_safe=dispatch_safe and pos.distance_to(event.to)>=15.0
				for j in Squad.TOTAL:
					if j!=moved:dispatch_safe=dispatch_safe and prev[j].distance_to(event.to)>=15.0
				var pose:=g.squad.ambient_pose(event.sector,event.sequence,event.attempt) if event.kind==3 else g.squad.dispatch_pose(event.report,event.velocity,event.sequence,event.attempt)
				dispatch_safe=dispatch_safe and event.from.distance_to(event.player_position)>=Squad.DISPATCH_HIDDEN_RANGE and event.to.distance_to(event.player_position)>=Squad.DISPATCH_HIDDEN_RANGE and event.to==pose.position and (event.kind==3 or (event.time-event.radio_at>=Squad.RADIO_DELAY and event.time-event.radio_at<=Squad.RADIO_TTL and genuine.has(event.radio_at)))
				print("Dispatch ",dispatch_count," unit ",moved," at ",event.time," report age ",event.time-event.radio_at," kind ",event.kind," gap ",event.from.distance_to(event.player_position),"/",event.to.distance_to(event.player_position))
			for i in Squad.TOTAL:
				var car:=g.squad.cars[i]
				continuous=continuous and (i==moved or car.position.distance_to(prev[i])<(8.0 if i<Squad.MOBILE else 0.0001))
				prev[i]=car.position
				if i>=Squad.MOBILE:continue
				var k:=g.squad.approach_kind[i]
				if k>0:
					var eye:=g.squad.eyes[i]
					var fresh:=eye.state==Pursuit.CHASING or (g.squad.radio_following[i] and g.squad.elapsed-g.squad.radio_at<=Squad.RADIO_TTL)
					var goal:=g.squad.approach_target[i]
					provenance=provenance and fresh and goal==g.squad.intercept_targets[i] and goal.distance_to(Block.curb(goal,Car.RADIUS+Car.AXLE+0.2,true))<0.08
					if k==1:reported_same+=1
					else:reported_side+=1
				var diff:=car.position-g.player.position
				if diff.dot(g.player.forward())<8.0 or diff.length()>62.0 or car.velocity.length()<4.0 or not Block.line_clear(car.position,g.player.position,0,true):continue
				var facing:=car.forward().dot(g.player.forward())
				if facing< -0.65 and absf(diff.cross(g.player.forward()))<11.0:
					oncoming[i]=true
					if g.squad.dispatch_unit_at[i]>-INF:dispatch_arrivals[i]=true
					if ambient_units.has(i):ambient_arrivals[i]=g.elapsed
					oncoming_time+=DT
				elif absf(facing)<0.65 and absf(diff.cross(g.player.forward()))>5.0:
					crossing[i]=true
					if g.squad.dispatch_unit_at[i]>-INF:dispatch_arrivals[i]=true
					if ambient_units.has(i):ambient_arrivals[i]=g.elapsed
					crossing_time+=DT
			if g.finished():break
		print("Route ",variant," seconds ",g.elapsed," legs ",lap.completed," damage ",g.squad.police_damage," initial ahead ",first_ahead," same street ",same_road," oncoming ",oncoming.keys()," / ",oncoming_time," unit-seconds; crossing ",crossing.keys()," / ",crossing_time," unit-seconds; direct/side target frames ",reported_same," / ",reported_side)
		print("Dispatches ",dispatch_count," actual front/side arrivals ",dispatch_arrivals.keys(),"; ambient events ",ambient_count," arrivals ",ambient_arrivals)
		check(provenance and continuous and dispatch_safe and g.squad.count_active()==22,"reports legitimate; continuous actual cars and fixed blocks")
		check(reported_same>0 and reported_side>0 and not oncoming.is_empty() and not crossing.is_empty(),"actual oncoming and side arrivals on route "+str(variant))
		if variant==3:
			check(dispatch_count>=2 and not dispatch_arrivals.is_empty() and ambient_count>0,"dynamic long-road dispatch, ambient patrol and actual encounters")
			check(ambient_arrivals.values().any(func(t):return t>60.0),"late actual front/side encounter from independent ambient patrol")
	print(tests," dispatch checks; ",bad," failed")
	quit(1 if bad else 0)
