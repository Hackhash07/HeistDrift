extends SceneTree
# Plain mode, actual dry player controls. Count only physically approaching
# opposing cars, not newly dispatched markers or merely close rear pursuers.
const Run=preload("res://game/run.gd")
const Block=preload("res://game/block.gd")
const Metro=preload("res://game/metro.gd")
const Squad=preload("res://ai/squad.gd")
const Pursuit=preload("res://ai/pursuit.gd")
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
	Block.unbounded=true
	for variant in [0,1,2]:
		var baseline:=trial(variant,false)
		var current:=trial(variant,true)
		print("Plain front variant ",variant," baseline ",baseline)
		print("Plain front variant ",variant," updated ",current)
		check(current.safe and current.fleet==20 and current.fixed_before_input==5,"five real fixed lanes before start; intact 20 mobile fleet and far-only dispatch")
		check(current.first>=0 and current.first<5.0 and current.windows[0]>0,"moving opposing approach in visible range starts within 5s")
		if variant==2:
			check(current.elapsed>=60.0 and current.windows[1]>0 and current.windows[2]>0,"actual middle and late oncoming encounters during reactive turns")
		else:
			# These two non-reactive drivers may genuinely be caught. They
			# must have substantial opportunity to drive, and new waves after
			# the opening phase; late encounters cannot occur after capture.
			# Corrected steering permits the old policy to drive much farther.
			# A better pursuer may catch a straight driver earlier; demand a
			# fair absolute survival window and more actual front encounters.
			check(current.elapsed>=45.0 and current.windows[1]>0 and current.events>=baseline.events,"middle encounters, better front coverage, and substantial chance to drive")
		check(current.adjustments>0 and current.genuine,"realignment uses only genuine sightings/delivered delayed samples")
		# Reactive paths vary with platform floating-point order and can loop back.
		# Check true cumulative travel and recurrent contact, not displacement.
		check(current.gap<(40.0 if variant==2 else 30.0) and current.distance>500.0 and current.wave_units>=4,"bounded oncoming gap, substantial real travel, repeated mobile wave encounters")
		check(current.first_hit>3.0 and current.hits>0 and current.damage<=1.0 and current.speed_peak<36.5,"actual avoidable collision pressure; limited collision-transient speed")
	print(checks," plain-front checks; ",failures," failed")
	quit(1 if failures else 0)

func trial(variant:int,enabled:bool)->Dictionary:
	var g:=Run.new(true,false,true,true,true,true,true,true)
	# Isolate the historical 20-car opposing-wave change; default enlarged
	# fleet has its own matched regression in plain_large_fleet.gd.
	g.squad.expanded_plain_fleet=false
	g.squad.plain_front_waves=enabled
	g.squad.start_chase(g.player.position,g.player.forward(),true,true)
	var pre_fixed:=g.squad.wave_active.count(true)
	var observed:={}
	var radio_old:=-INF
	var safe:=true
	var genuine:=true
	var old_pos:Array[Vector2]=[]
	var prev_front:Array[bool]=[]
	for car in g.squad.cars:
		old_pos.append(car.position)
		prev_front.append(false)
	var windows:=[0,0,0]
	var events:=0
	var first:=-1.0
	var latest:=-1.0
	var gap:=0.0
	var max_gap:=0.0
	var front_seconds:=0.0
	var dispatches:=0
	var hits:=0
	var adjusted:=0
	var closest_front:=INF
	var first_hit:=-1.0
	var visible_units:={}
	var wave_arrivals:={}
	var chosen:=PI
	var speed_peak:=0.0
	var actual_turns:=0
	var last_heading:=PI
	var last_sighting:=0.0
	var player_travel:=0.0
	var prior_player:=g.player.position
	for tick in 7200:
		var car:=g.player
		if variant==1:
			# Deliberate gradual headings rather than forcing a position or
			# instantaneous heading; 17s/26s turns span non-cardinal angles.
			var headings:Array[float]=[PI,PI+0.52,PI-0.35,PI+0.75,PI-0.58,PI+1.05,PI]
			chosen=headings[mini(headings.size()-1,int(g.elapsed/17.0))]
		elif variant==2 and tick%36==0:
			# Reactive driver has only actual nearby car motion. It does not
			# see future spawns or artificially change position.
			var best:=-INF
			for offset in [0.0,-0.38,0.38,-0.82,0.82,-1.25,1.25]:
				var h:=car.heading+float(offset)
				var motion:=Vector2.from_angle(h)*26.0
				var min_dist:=100.0
				for i in Squad.MOBILE:
					var unit:=g.squad.cars[i]
					var d:=unit.position-car.position
					if d.length()>135.0:continue
					var rel:=unit.velocity-motion
					var t:=clampf(-d.dot(rel)/maxf(rel.length_squared(),0.01),0.0,3.0)
					min_dist=minf(min_dist,(d+rel*t).length())
				var score:=min_dist-absf(float(offset))*6.0
				if score>best:best=score;chosen=h
		var angle:=wrapf(chosen-car.heading,-PI,PI)
		g.step(1.0 if car.velocity.length()<27.0 else 0.0,clampf(angle*3.0,-1,1),false,DT)
		player_travel+=car.position.distance_to(prior_player)
		prior_player=car.position
		if absf(wrapf(car.heading-last_heading,-PI,PI))>0.20:
			actual_turns+=1
			last_heading=car.heading
		if g.squad.seen_count>0:
			observed[g.squad.elapsed]=[g.pursuit.last_seen,g.squad.latest_velocity]
			last_sighting=g.elapsed
		if radio_old!=g.squad.radio_at:
			genuine=genuine and observed.has(g.squad.radio_at) and observed[g.squad.radio_at][0]==g.squad.radio_report and observed[g.squad.radio_at][1]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY
			radio_old=g.squad.radio_at
		var moved:=-1
		if g.squad.forward_dispatches.size()>dispatches:
			dispatches+=1
			var e:Dictionary=g.squad.forward_dispatches.back()
			moved=e.unit
			safe=safe and e.from.distance_to(e.player_position)>=550.0 and e.to.distance_to(e.player_position)>=550.0 and moved<Squad.MOBILE
			for i in Squad.MOBILE:
				if i!=moved:safe=safe and old_pos[i].distance_to(e.to)>=15.0
		var front:=false
		for i in Squad.TOTAL:
			var unit:=g.squad.cars[i]
			safe=safe and (i==moved or unit.position.distance_to(old_pos[i])<(8.0 if i<Squad.MOBILE else 0.0001))
			old_pos[i]=unit.position
			if i>=Squad.MOBILE:continue
			speed_peak=maxf(speed_peak,unit.velocity.length())
			if g.squad.wave_adjusting[i]:
				adjusted+=1
				if g.squad.wave_adjust_radio[i]:
					genuine=genuine and g.squad.radio_following[i] and g.squad.wave_adjust_sample[i]==g.squad.radio_report and g.squad.wave_adjust_motion[i]==g.squad.radio_velocity and g.squad.elapsed-g.squad.radio_at>=Squad.RADIO_DELAY and g.squad.elapsed-g.squad.radio_at<=Squad.RADIO_TTL
				else:
					genuine=genuine and g.squad.eyes[i].state==Pursuit.CHASING and g.squad.wave_adjust_sample[i]==g.squad.eyes[i].last_seen and g.squad.wave_adjust_motion[i]==g.squad.eyes[i].observed_velocity
			var d:=unit.position-car.position
			var oncoming:=d.dot(car.forward())>8.0 and d.length()<150.0 and absf(d.cross(car.forward()))<22.0 and unit.forward().dot(car.forward())< -0.60 and unit.velocity.length()>4.0
			if oncoming:
				front=true
				front_seconds+=DT
				closest_front=minf(closest_front,d.length())
				visible_units[i]=true
				if not prev_front[i]:
					events+=1
					windows[mini(2,int(g.elapsed/30.0))]+=1
					if g.squad.wave_active[i]:wave_arrivals[i]=true
			prev_front[i]=oncoming
		if front:
			if first<0:first=g.elapsed
			latest=g.elapsed
			gap=0.0
		else:
			gap+=DT
			max_gap=maxf(max_gap,gap)
		if g.squad.damaging_hits>hits:
			safe=safe and g.squad.latest_damage_time==g.squad.elapsed and g.squad.latest_damage_unit!=moved
			hits=g.squad.damaging_hits
			if first_hit<0:first_hit=g.elapsed
		if g.finished():break
	return {"elapsed":g.elapsed,"first":first,"latest":latest,"windows":windows,"events":events,"gap":max_gap,"front_seconds":front_seconds,"units":visible_units.size(),"wave_units":wave_arrivals.size(),"dispatches":dispatches,"adjustments":adjusted,"turns":actual_turns,"distance":player_travel,"net_displacement":g.player.position.distance_to(Vector2(12,36)),"damage":g.squad.police_damage,"hits":hits,"first_hit":first_hit,"fleet":g.squad.count_active(),"safe":safe,"genuine":genuine,"fixed_before_input":pre_fixed,"speed_peak":speed_peak,"closest_front":closest_front,"last_sighting":last_sighting}
