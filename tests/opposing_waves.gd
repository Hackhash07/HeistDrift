extends SceneTree
# Actual opposing encounters, not dispatch events or generic police proximity.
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
	Metro.enabled=true;Metro.build()
	for variant in [0,1,2]:
		var base:=trial(variant,false)
		var current:=trial(variant,true)
		print("Variant ",variant," baseline ",base)
		print("Variant ",variant," wave ",current)
		check(current.safe and current.current==22 and current.waves>0,"safe actual fleet redispatch")
		if variant==1:
			# This intentionally difficult initial-turn route is captured in
			# both policies. Ensure the wave layer does not shorten survival.
			check(current.elapsed>=45.0 and current.elapsed>=base.elapsed-0.1 and current.damage>=1.0,"challenging turn route remains equally survivable; collision-only capture")
		else:
			check(current.elapsed>=60 and current.windows[0]>0 and current.windows[1]>0 and current.windows[2]>0,"ongoing actual opposing front encounters early/middle/late")
			check(current.wave_runs>current.actual_wave_units.size(),"recycled wave identities physically approach again after passing")
		check(current.gap<base.gap and current.gap<35.0 and current.events>base.events,"substantially smaller longest oncoming gap")
	print(checks," opposing wave checks; ",failures," failed")
	quit(1 if failures else 0)

func trial(variant:int,enabled:bool)->Dictionary:
	var g:=Run.new(true,false,true,true)
	g.squad.opposing_waves=enabled
	var pts:Array[Vector2]=[Vector2(-3200,36),Vector2(-3200,324)]
	if variant==1:
		pts=[Vector2(-396,36),Vector2(-396,-396),Vector2(-828,-396),Vector2(-828,108),Vector2(-1260,108),Vector2(-1260,-396),Vector2(-1692,-396),Vector2(-1692,324)]
	if variant==2:
		g.player.position=Vector2(1450,36)
		g.player.heading=0
		g.player.velocity=Vector2(23,0)
		g.player.last_velocity=g.player.velocity
		g.started=true
		pts=[Vector2(1764,36),Vector2(1764,-180),Vector2(2124,-180),Vector2(2124,108),Vector2(2412,108),Vector2(2412,-252),Vector2(2772,-252),Vector2(2772,324),Vector2(3060,324)]
	var leg:=0
	var gap:=0.0
	var max_gap:=0.0
	var windows:=[0,0,0]
	var oncoming_time:=0.0
	var events:=0
	var wave_count:=0
	var total_dispatch:=0
	var safe:=true
	var min_spawn:=INF
	var last_wave:=-INF
	var previous:Array[Vector2]=[]
	var last_front:Array[bool]=[]
	var hit_units:={}
	var prior_hits:=0
	var actual_wave_hits:={}
	var wave_runs:={}
	var unit_wave_at:={}
	var wave_stamp:={}
	var unique:={}
	for unit in g.squad.cars:
		previous.append(unit.position)
		last_front.append(false)
	for tick in 7200:
		var player:=g.player
		var traffic_before:Array[Vector2]=[]
		for civilian in g.traffic.cars:traffic_before.append(civilian.position)
		if player.position.distance_to(pts[leg])<14 and leg<pts.size()-1:leg+=1
		var angle:=player.forward().angle_to(pts[leg]-player.position)
		var target:=26.0 if absf(angle)<0.3 else 14.0
		g.step(1.0 if player.velocity.length()<target else (-1.0 if player.velocity.length()>target+2 else 0.0),clampf(angle*4,-1,1),false,DT)
		var moved:=-1
		if g.squad.forward_dispatches.size()>total_dispatch:
			total_dispatch+=1
			var e:Dictionary=g.squad.forward_dispatches.back()
			moved=e.unit
			if enabled and e.get("wave",false):
				wave_count+=1
				var prior_time:float=unit_wave_at.get(moved,-INF)
				safe=safe and e.time-prior_time>=15.0
				unit_wave_at[moved]=e.time
				wave_stamp[moved]=wave_count
				var pose:=g.squad.wave_pose(e.sector,e.direction,e.sequence,e.attempt)
				safe=safe and moved in Squad.WAVE_ROLES and e.to==pose.position and e.time-last_wave>=Squad.WAVE_GAP and g.squad.pressure_hidden(e.player_position,e.from,Squad.WAVE_SOURCE_MIN) and g.squad.pressure_hidden(e.player_position,e.to,Squad.DISPATCH_HIDDEN_RANGE if e.kind==5 else Squad.WAVE_DEST_MIN)
				last_wave=e.time
				min_spawn=minf(min_spawn,e.player_position.distance_to(e.to))
				safe=safe and e.to.distance_to(Block.curb(e.to,Car.RADIUS+Car.AXLE+0.2,true))<0.08 and Block.line_clear(e.to-pose.heading*5.0,e.to+pose.heading*25.0,Car.RADIUS+0.2,true)
			for pos in traffic_before:safe=safe and pos.distance_to(e.to)>=15.0
			for i in Squad.TOTAL:
				if i!=moved:safe=safe and previous[i].distance_to(e.to)>=15.0
		var seen:=false
		for i in Squad.TOTAL:
			var unit:=g.squad.cars[i]
			safe=safe and (i==moved or unit.position.distance_to(previous[i])<(8.0 if i<Squad.MOBILE else 0.0001))
			previous[i]=unit.position
			if i>=Squad.MOBILE:continue
			if enabled and g.squad.wave_active[i]:
				safe=safe and absf((g.squad.intercept_targets[i]-g.squad.wave_goal[i]).cross(g.squad.wave_direction[i]))<0.02
			var delta:=unit.position-player.position
			var front:=delta.dot(player.forward())>8.0 and delta.length()<140.0 and absf(delta.cross(player.forward()))<13.0 and unit.forward().dot(player.forward())< -0.65 and unit.velocity.length()>4.0 and Block.line_clear(player.position,unit.position,0.0,true)
			if front:
				seen=true
				unique[i]=true
				oncoming_time+=DT
				if not last_front[i]:
					events+=1
					windows[mini(2,int(g.elapsed/30.0))]+=1
					if enabled and g.squad.wave_active[i]:
						actual_wave_hits[i]=true
						wave_runs[str(i)+":"+str(wave_stamp.get(i,0))]=true
			last_front[i]=front
		if seen:gap=0
		else:
			gap+=DT
			max_gap=maxf(gap,max_gap)
		if g.squad.damaging_hits!=prior_hits:
			var i:=g.squad.latest_damage_unit
			hit_units[i]=int(hit_units.get(i,0))+1
			safe=safe and i!=moved and g.squad.latest_damage_time==g.squad.elapsed
			prior_hits=g.squad.damaging_hits
		if g.finished():break
	return {"elapsed":g.elapsed,"legs":leg,"gap":max_gap,"events":events,"windows":windows,"oncoming_time":oncoming_time,"waves":wave_count,"unique":unique.size(),"actual_wave_units":actual_wave_hits.keys(),"wave_runs":wave_runs.size(),"min_spawn":min_spawn,"damage":g.squad.police_damage,"hits":hit_units,"safe":safe,"current":g.squad.count_active()}
