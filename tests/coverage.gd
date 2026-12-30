extends SceneTree
const Run=preload("res://game/run.gd")
const Block=preload("res://game/block.gd")
const Metro=preload("res://game/metro.gd")
const DT:=1.0/60
var failures:=0
var checks:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		printerr("FAIL ",why)
		failures+=1

func _initialize()->void:
	Block.unbounded=true
	Metro.enabled=true
	Metro.build()
	for profile in 4:trial(profile)
	print(checks," coverage checks, ",failures," failures")
	quit(1 if failures else 0)

func trial(profile:int)->void:
	var g:=Run.new(true,false,true,true,true,true,true,true)
	var s:=g.squad
	# Measure the uninterrupted traffic pipeline. Earned wrecks intentionally
	# remove oncoming cars and are covered by pursuit_crashes.gd.
	s.crashes_enabled=false
	var c:=g.player
	var last:Array[Vector2]=[]
	var lower:=100
	var gap:=0
	var longest:=0
	var empty:=0
	var quiet:=0
	var covered:=0
	var frames:=0
	var in_view:=0
	var incoming_frames:=0
	var lost:=0
	var max_lost:=0
	var no_inbound:=0
	var inbound_gap:=0
	var traveled:=PackedFloat64Array()
	traveled.resize(s.mobile_count)
	var safe:=true
	for i in s.mobile_count:
		last.append(s.cars[i].position)
		for j in i:
			if last[i].distance_to(last[j])<4.75:safe=false
	var choice:=PI
	for tick in 3600:
		var turn:=0.0
		var drift:=false
		if profile==1:turn=0.32*sin(tick*0.038)
		elif profile==2:
			drift=tick%240>=176 and tick%240<209
			if drift:turn=1.0 if tick%480<240 else -1.0
		elif profile==3:
			if tick%36==0:
				var best:=-INF
				for offset in [0.0,-0.38,0.38,-0.82,0.82,-1.25,1.25]:
					var h:=c.heading+float(offset)
					var velocity:=Vector2.from_angle(h)*27
					var margin:=100.0
					for unit in s.cars:
						var d:=unit.position-c.position
						if d.length()>135:continue
						var relative:=unit.velocity-velocity
						var t:=clampf(-d.dot(relative)/maxf(relative.length_squared(),0.01),0.0,3.0)
						margin=minf(margin,(d+relative*t).length())
					var score:=margin-absf(offset)*6.0
					if score>best:choice=h;best=score
			turn=clampf(wrapf(choice-c.heading,-PI,PI)*3,-1,1)
		g.step(1.0 if profile!=3 or c.velocity.length()<28 else 0.0,turn,drift,DT)
		var front:=0
		var near:=0
		var cone:=0
		var incoming:=0
		for i in s.mobile_count:
			var unit:=s.cars[i]
			var diff:=unit.position-c.position
			var along:=diff.dot(c.forward())
			if along>12 and diff.length()<=230:
				front+=1
				if unit.velocity.dot(c.forward())< -5 and unit.velocity.dot(diff.normalized())< -4:incoming+=1
				if absf(diff.cross(c.forward()))<along*0.90:cone+=1
			if diff.length()<55:near+=1
			var move:=unit.position.distance_to(last[i])
			if move<8:traveled[i]+=move
			elif i>=Run.Squad.CORE:
				safe=safe and last[i].distance_to(c.position)>=549.9 and diff.length()>=549.0
			last[i]=unit.position
		frames+=1
		if incoming>=10:incoming_frames+=1
		no_inbound=no_inbound+1 if incoming==0 else 0
		inbound_gap=maxi(inbound_gap,no_inbound)
		lost=lost+1 if incoming<10 else 0
		max_lost=maxi(max_lost,lost)
		lower=mini(lower,front)
		if cone>=10:in_view+=1
		if front>=10:covered+=1
		gap=gap+1 if front<10 else 0
		longest=maxi(longest,gap)
		empty=empty+1 if near==0 else 0
		quiet=maxi(quiet,empty)
		if g.finished():break
	print("profile ",profile," seconds ",g.elapsed," damage ",s.police_damage," min ahead ",lower," full ",covered,"/",frames," cone ",in_view," longest <10 ",longest*DT," quiet ",quiet*DT," incoming ",incoming_frames," below ten inbound ",max_lost*DT," zero inbound ",inbound_gap*DT," min travel ",Array(traveled).min())
	check(safe and s.count_active()==Run.Squad.PLAIN_MOBILE,"physical spacing, availability and no nearby teleport")
	check(longest<120 and quiet<120,"no 2s lapse in front or close coverage")
	check(lower>=10,"ten physically ahead")
	if profile<2:check(incoming_frames>=frames-30 and max_lost<30,"ten opposing after launch on straight and weaving runs")
	check(s.formation.redeployed>0 and incoming_frames>300,"real oncoming movement with reserve turnover")
	check(Array(traveled).min()>50,"all participants travel")
