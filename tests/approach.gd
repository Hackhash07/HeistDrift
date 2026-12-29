extends SceneTree
const Run=preload("res://game/run.gd")
const Hud=preload("res://game/hud.gd")
const Block=preload("res://game/block.gd")
const Sound=preload("res://game/sound.gd")
var checks:=0
var failures:=0

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func _initialize()->void:
	Block.unbounded=true
	var g:=Run.new(true,false,true,true,true,true,true,true)
	g.started=true
	g.squad.active.fill(false)
	g.squad.active[35]=true
	var unit=g.squad.cars[35]
	for angle in [0.0,1.2,PI]:
		g.player.heading=angle
		g.player.velocity=g.player.forward()*18.0
		for label in ["FRONT","RIGHT","REAR","LEFT"]:
			var offset:=g.player.forward()*25.0
			offset=offset.rotated(["FRONT","RIGHT","REAR","LEFT"].find(label)*PI*0.5)
			unit.position=g.player.position+offset
			unit.velocity=g.player.velocity-offset
			check(Hud.incoming(g)==label,"car-relative threat "+label)
			unit.velocity=g.player.velocity+offset
			check(Hud.incoming(g)=="","receding unit")
	unit.position=g.player.position+Vector2(24,6)
	unit.velocity=g.player.velocity-Vector2(20,0)
	check(Hud.incoming(g)=="","safe near miss")
	g.player.position=Vector2.ZERO
	g.player.heading=0.0
	g.player.velocity=Vector2.ZERO
	unit.position=Vector2(0,-2.2)
	unit.velocity=Vector2(0,14)
	unit.heading=0
	g.squad.collide_player(35,g.player)
	var wear:=g.player.panel_wear
	check(wear.z>0 and wear.x+wear.y+wear.w==0 and g.squad.police_damage==g.player.damage,"left collision wears only the struck side")
	var sound:=Sound.new()
	sound.build_spatial_sirens()
	check(sound.siren_tones.size()==3 and sound.siren_tones[1].data!=sound.siren_tones[2].data,"separate siren voices")
	sound.shutdown()
	sound.free()
	var opening:=g.squad.wave_interval()
	g.squad.elapsed=95.0
	check(g.squad.wave_interval()<opening,"late pressure")
	g.squad.police_damage=0.85
	check(g.squad.wave_interval()==opening,"critical damage relief")
	for delay in [-1,32,75]:opening(delay)
	print(checks," approach checks, ",failures," failures")
	quit(1 if failures else 0)

func opening(delay:int)->void:
	var g:=Run.new(true,false,true,true,true,true,true,true)
	var alert:=-1
	var locked:=Vector2.ZERO
	var stable:=true
	var first:=-1.0
	for tick in 3600:
		var age:=tick-alert-delay
		var steer:=0.0
		if alert>=0 and delay>=0 and age>=0 and age<32:steer=1.0 if age<16 else -1.0
		g.step(1.0,steer,false,1.0/60.0)
		var cross:=g.squad.crossing
		if alert<0 and cross.cue(g.elapsed)=="SWERVE":
			alert=tick
			locked=cross.target
		if cross.unit>=0 and cross.count==1:
			stable=stable and cross.target==locked and g.squad.intercept_targets[cross.unit]==locked
		if first<0 and g.squad.police_damage>0:first=g.elapsed
		if g.finished() or (delay>=0 and tick>=360):break
	print("Full throttle delay ",delay," warning ",alert/60.0," first contact ",first," dodges ",g.squad.crossing.dodges," damage ",g.squad.police_damage," elapsed ",g.elapsed)
	check(alert>0 and stable,"advance warning and fixed aim")
	if delay<0:
		check(first-alert/60.0>1.3 and first<6.0,"time to react before impact")
		check(g.finished() and g.squad.police_damage==1.0 and g.elapsed>12 and g.elapsed<55,"holding W punished by actual impacts")
	else:
		check(g.squad.crossing.dodges>=1 and g.squad.police_damage==0,"early or late successful dodge")
