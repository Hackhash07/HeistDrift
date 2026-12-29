extends SceneTree
# Actual default 36-car solo chase, matched against prior 20-car policy.
# No synthetic player positions, no foreground, no scripted damage.
const Run=preload("res://game/run.gd")
const Squad=preload("res://ai/squad.gd")
const Block=preload("res://game/block.gd")
const Metro=preload("res://game/metro.gd")
const Car=preload("res://game/car.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",why)

func _initialize()->void:
	Metro.enabled=true;Metro.build();Block.unbounded=true
	var peak_concurrent_front:=0
	for variant in [0,1,2]:
		var old:=trial(variant,false)
		var current:=trial(variant,true)
		# Preserve the original 60+ second wave checks on the prior
		# policy. A locked crossing can now end a straight run sooner.
		var live:=trial(variant,true,true)
		print("Live line intercept ",variant," ",live)
		check(live.moving==36 and live.safe and live.genuine and live.first_hit>3.0,"live physical participants and bounded contacts")
		check(live.near_max>=25 and live.front_max>=2 and live.front_units>old.front_units and live.flank_units>=6 and live.rear_units>=6,"live pressure from several directions")
		check(live.front_events/live.elapsed>old.front_events/old.elapsed and live.front_gap<40.0,"live encounter rate per second of survival")
		for j in 3:
			if live.elapsed>=30.0*j+8.0:check(live.windows[j]>0,"live recurring fronts in occupied interval")
		if variant==0:check(live.captured and live.elapsed>20 and live.elapsed<current.elapsed,"straight driving now punished sooner")
		elif variant==1:check(live.elapsed>=60 and live.player_travel>1200,"turns extend survival")
		else:check(live.elapsed>119 and live.damage<1.0,"reactive survival")
		print("Large fleet variant ",variant," old ",old)
		print("Large fleet variant ",variant," new ",current)
		check(current.safe and current.fleet==Squad.PLAIN_MOBILE and current.total==Squad.PLAIN_MOBILE and current.fixed==11,"actual 36 mobile identities, no parked, eleven initial forward assignments, safe physical transitions")
		check(current.moving==Squad.PLAIN_MOBILE and current.min_travel>100.0,"all 36 actually travel over 100m excluding distant redeployment")
		check(current.first_front>=0 and current.first_front<5.0 and current.front_events>old.front_events and current.front_units>old.front_units,"more actual opposing cars, moving early rather than only a HUD count")
		check(current.windows[0]>0 and current.windows[1]>0 and current.windows[2]>0 and current.front_gap<40.0,"actual recurring frontal encounters in opening, middle and late portions")
		peak_concurrent_front=maxi(peak_concurrent_front,int(current.front_max))
		check(current.near_max>=25 and current.front_max>=2 and current.flank_units>=6 and current.rear_units>=6,"simultaneous physical front, flank and rear pressure")
		check(current.first_hit>3.0 and current.hits>0 and current.damage<=1.0 and current.dispatches>0 and current.genuine,"collision-only bounded damage and legitimate observation/dispatch behavior")
		if variant==0:check(current.captured and current.elapsed>30.0 and current.elapsed<120.0,"eventual straight capture with meaningful reaction time")
		elif variant==1:check(current.elapsed>=60.0 and current.player_travel>1200.0,"multiple actual non-cardinal turns remain survivable for substantial travel")
		else:check(current.elapsed>=60.0 and current.player_travel>600.0 and current.damage<1.0,"reactive skilled player can evade a greatly larger fleet")
	# A reactive driver may avoid one incoming lane entirely; still require
	# at least two simultaneous strict fronts in every route and three in
	# at least one route, rather than punishing that successful evasion.
	check(peak_concurrent_front>=3,"at least one actual multi-front encounter of three physical cars")
	print(checks," large fleet checks; ",failures," failed")
	quit(1 if failures else 0)

func trial(variant:int,enlarged:bool,locked:=false)->Dictionary:
	var g:=Run.new(true,false,true,true,true,true,true,true)
	g.squad.line_intercepts=locked
	if not enlarged:
		g.squad.expanded_plain_fleet=false
		g.squad.start_chase(g.player.position,g.player.forward(),true,true)
	var events:=0
	var seen:={}
	var flank:={}
	var rear:={}
	var gap:=0.0
	var maxgap:=0.0
	var first:=-1.0
	var first_hit:=-1.0
	var near_max:=0
	var front_max:=0
	var prev:Array[bool]=[]
	var travel:Array[float]=[]
	var positions:Array[Vector2]=[]
	var safe:=true
	var genuine:=true
	var fixed:=g.squad.wave_active.count(true)
	for i in g.squad.cars.size():
		var unit:=g.squad.cars[i]
		prev.append(false);travel.append(0.0);positions.append(unit.position)
		if i<g.squad.mobile_count:
			safe=safe and not unit.parked and g.squad.active[i]
			for j in i:safe=safe and positions[j].distance_to(unit.position)>2.0*(Car.RADIUS+Car.AXLE)
	var chosen:=PI
	var times:Array[float]=[]
	var windows:=[0,0,0]
	var actual_dispatch:=0
	var last_damage:=0.0
	var last_hits:=0
	var known:={}
	var last_radio:=-INF
	var player_travel:=0.0
	var last_player:=g.player.position
	for tick in 7200:
		var c:=g.player
		if variant==1:
			var headings:Array[float]=[PI,PI+0.50,PI-0.35,PI+0.62,PI-0.4,PI+0.8,PI]
			chosen=headings[mini(headings.size()-1,int(g.elapsed/17.0))]
		elif variant==2 and tick%36==0:
			# Ordinary steer/throttle using nearby actual car motion only.
			var best:=-INF
			for offset in [0.0,-0.38,0.38,-0.82,0.82,-1.25,1.25]:
				var h:=c.heading+float(offset)
				var motion:=Vector2.from_angle(h)*26.0
				var mindist:=100.0
				for i in g.squad.mobile_count:
					var unit:=g.squad.cars[i]
					var d:=unit.position-c.position
					if d.length()>135.0:continue
					var rel:=unit.velocity-motion
					var t:=clampf(-d.dot(rel)/maxf(rel.length_squared(),0.01),0.0,3.0)
					mindist=minf(mindist,(d+rel*t).length())
				var metric:=mindist-absf(float(offset))*6.0
				if metric>best:best=metric;chosen=h
		var angle:=wrapf(chosen-c.heading,-PI,PI)
		var start:=Time.get_ticks_usec()
		g.step(1.0 if c.velocity.length()<27.0 else 0.0,clampf(angle*3,-1,1),false,DT)
		times.append((Time.get_ticks_usec()-start)/1000.0)
		player_travel+=c.position.distance_to(last_player)
		last_player=c.position
		if g.squad.seen_count>0:known[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
		if g.squad.radio_at!=last_radio:
			genuine=genuine and known.has(g.squad.radio_at) and known[g.squad.radio_at][0]==g.squad.radio_report and known[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
			last_radio=g.squad.radio_at
		var moved:=-1
		if g.squad.forward_dispatches.size()>actual_dispatch:
			actual_dispatch+=1
			var event:Dictionary=g.squad.forward_dispatches.back()
			moved=event.unit
			safe=safe and event.from.distance_to(event.player_position)>=550.0 and event.to.distance_to(event.player_position)>=550.0 and moved<g.squad.mobile_count
			for i in g.squad.mobile_count:
				if i!=moved:safe=safe and event.to.distance_to(positions[i])>=15.0
		var near:=0
		var fronts:=0
		for i in g.squad.mobile_count:
			var unit:=g.squad.cars[i]
			var d:=unit.position-c.position
			var dist:=d.length()
			var shift:=unit.position.distance_to(positions[i])
			safe=safe and (i==moved or shift<8.0)
			if i!=moved and shift<8.0:travel[i]+=shift
			positions[i]=unit.position
			if g.squad.wave_adjusting[i]:
				if g.squad.wave_adjust_radio[i]:
					genuine=genuine and g.squad.radio_following[i] and g.squad.wave_adjust_sample[i]==g.squad.radio_report and g.squad.wave_adjust_motion[i]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at<=Squad.RADIO_TTL
				else:
					genuine=genuine and g.squad.eyes[i].state==Pursuit.CHASING and g.squad.wave_adjust_sample[i]==g.squad.eyes[i].last_seen and g.squad.wave_adjust_motion[i]==g.squad.eyes[i].observed_velocity
			if dist<150.0:near+=1
			var along:=d.dot(c.forward())
			var lateral:=absf(d.cross(c.forward()))
			if dist<150.0 and unit.velocity.length()>4.0 and unit.forward().dot(-d.normalized())>0.3:
				if along< -8.0:rear[i]=true
				elif absf(along)<80.0 and lateral>22.0:flank[i]=true
			var oncoming:=along>8.0 and dist<150.0 and lateral<22.0 and unit.forward().dot(c.forward())< -0.60 and unit.velocity.length()>4.0
			if oncoming:
				fronts+=1;seen[i]=true
				if not prev[i]:
					events+=1
					windows[mini(2,int(g.elapsed/30.0))]+=1
			prev[i]=oncoming
		if fronts>0:
			gap=0.0
			if first<0:first=g.elapsed
		else:
			gap+=DT;maxgap=maxf(maxgap,gap)
		near_max=maxi(near_max,near)
		front_max=maxi(front_max,fronts)
		var damage:=g.squad.police_damage
		safe=safe and damage>=last_damage and damage-last_damage<=Squad.DAMAGE_BURST+0.001
		if damage>last_damage:
			safe=safe and g.squad.damaging_hits>last_hits and g.squad.latest_damage_time==g.squad.elapsed and g.squad.latest_damage_unit!=moved
			if first_hit<0:first_hit=g.elapsed
		last_damage=damage
		last_hits=g.squad.damaging_hits
		if g.finished():break
	times.sort()
	var moving:=0
	var min_travel:=INF
	for i in g.squad.mobile_count:
		if travel[i]>100.0:moving+=1
		min_travel=minf(min_travel,travel[i])
	return {"fleet":g.squad.count_active(),"total":g.squad.cars.size(),"elapsed":g.elapsed,"damage":g.squad.police_damage,"captured":g.finished() and g.squad.police_damage>=1.0,"hits":g.squad.damaging_hits,"first_hit":first_hit,"player_travel":player_travel,"front_events":events,"front_units":seen.size(),"windows":windows,"first_front":first,"front_gap":maxgap,"near_max":near_max,"front_max":front_max,"flank_units":flank.size(),"rear_units":rear.size(),"dispatches":actual_dispatch,"moving":moving,"min_travel":min_travel,"fixed":fixed,"p95_ms":times[int(times.size()*0.95)],"safe":safe,"genuine":genuine}
