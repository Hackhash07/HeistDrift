extends SceneTree
# Headless tests for original fictional arena rules. Fixture placement is
# confined to tests; input, loot, projectiles, damage and scoring run through
# actual authoritative step logic.
const Rules=preload("res://game/arena_rules.gd")
const Car=preload("res://game/car.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func advance(g:Rules,n:int)->void:
	for i in n:g.step(DT)
func place(p,pos:Vector2,heading:float=0.0)->void:
	p.car.position=pos
	p.car.heading=heading
	p.car.velocity=Vector2.ZERO
	p.car.last_velocity=Vector2.ZERO
	p.throttle=0.0
	p.turn=0.0
	p.fire=false
func player(g:Rules,id:String):
	return g.players[id]
func _initialize()->void:
	var g:=Rules.new()
	check(not g.configure(59,5,8) and not g.configure(180,0,8) and not g.configure(180,5,9),"invalid lobby settings rejected")
	check(g.configure(60,2,2) and g.add_player("a","Alice") and g.add_player("b","Bob") and not g.add_player("c","Extra"),"valid lobby configuration and capacity")
	check(not g.add_player("a","Duplicate") and not g.set_input("outside",1,0,false,true) and not g.set_input("a",NAN,0,false,false),"duplicate IDs and invalid/unknown input rejected")
	var a=player(g,"a")
	var b=player(g,"b")
	var start:Vector2=a.car.position
	g.set_input("a",1,1,true,true)
	g.step(0.2)
	check(g.tick==0 and a.car.position==start and not g.started,"no simulation before host start")
	check(g.start_round() and not g.configure(180,5,8) and not g.add_player("late","Late"),"host start locks lobby")
	check(a.car.position.distance_to(b.car.position)>119.0 and a.car.forward().dot(b.car.forward())< -0.99 and a.ammo==Rules.STARTER_AMMO and b.ammo==Rules.STARTER_AMMO,"two drivers start visibly opposite with equal useful starter")
	check(g.snapshot().time_left==60.0 and g.snapshot().goal==2 and g.snapshot().max_players==2,"snapshot shows configured lobby values")
	g.set_input("a",10.0,-10.0,false,false)
	check(a.throttle==1.0 and a.turn==-1.0,"host clamps throttle/steering")
	g.step(0.1)
	check(g.tick==6,"host runs exact fixed 60Hz steps")
	# Both players remain unarmed at start. First loot contest on an actual
	# pulse crate, equal distance and non-overlapping vehicle footprints.
	place(a,Vector2(50,-2.8),0.0)
	place(b,Vector2(50,2.8),0.0)
	advance(g,1)
	check(a.weapon=="pulse" and a.ammo==6 and b.weapon=="pulse" and b.ammo==Rules.STARTER_AMMO and not g.crates[0].available,"single pickup winner for simultaneous crate contention")
	var ready:int=g.crates[0].ready
	place(a,Vector2(10,0),0.0)
	place(b,Vector2(35,0),PI)
	# Respawn immunity expires while no projectiles are fired.
	advance(g,Rules.IMMUNITY_TICKS)
	check(a.immune_ticks==0 and b.immune_ticks==0,"brief spawn immunity expires")
	var recorded_hits:=0
	var shot_before:=g.projectile_serial
	# Fire actual pulse effects, host ammo decrements/cooldown. Time of
	# flight is enough for all 3 effects to strike the stationary test car.
	for i in 180:
		g.set_input("a",0,0,false,true)
		g.step(DT)
		if not b.alive:break
		recorded_hits+=1
	check(not b.alive and b.health==0 and a.score==1 and b.deaths==1,"actual three pulse effects eliminate and award one point")
	check(g.projectile_serial-shot_before==3 and a.ammo==3 and a.damage_dealt==100,"actual ammo, cooldown and limited damage credit")
	check(b.respawn_ticks==Rules.RESPAWN_TICKS and not g.round_over,"respawn timer and round continues below score goal")
	g.set_input("a",0,0,false,false)
	advance(g,Rules.RESPAWN_TICKS-1)
	check(not b.alive and b.respawn_ticks==1,"respawn occurs only at the configured tick")
	advance(g,1)
	check(b.alive and b.health==100 and b.immune_ticks==Rules.IMMUNITY_TICKS and b.weapon=="pulse" and b.ammo==Rules.STARTER_AMMO,"real respawn with full health, immunity and limited starter")
	# Crate return remains delayed; recast to another pickup type.
	while g.tick<ready-1:advance(g,1)
	if g.tick==ready-1:
		check(not g.crates[0].available,"crate unavailable until cooldown elapsed")
		advance(g,1)
	check(g.crates[0].available and g.crates[0].kind=="spread","crate returns and cycles fictional pickup")
	# One more real elimination reaches configured winning score.
	place(a,Vector2(10,0),0.0)
	place(b,Vector2(35,0),PI)
	advance(g,Rules.IMMUNITY_TICKS)
	for i in 180:
		g.set_input("a",0,0,false,true)
		g.step(DT)
		if g.round_over:break
	check(g.round_over and g.winner=="a" and a.score==2 and not b.alive,"first to configured score is declared winner")
	var frozen:=g.tick
	advance(g,90)
	check(g.tick==frozen and g.snapshot().winner=="a","finished round stops simulation")
	check(g.start_round() and a.score==0 and b.score==0 and g.tick==0 and g.winner=="","host can restart a fresh round")
	var json:=JSON.stringify(g.snapshot())
	var parsed:Variant=JSON.parse_string(json)
	check(parsed is Dictionary and parsed.players.size()==2 and parsed.crates.size()==24 and parsed.players[0].health==100 and typeof(parsed.players[0].x)==TYPE_FLOAT,"snapshot is JSON-serializable with scalar coordinates")
	# Shield pickup protects against an actual fired pulse and then expires.
	place(a,g.crates[2].pos,0.0)
	place(b,g.crates[0].pos,0.0)
	advance(g,1)
	check(a.shield_ticks==Rules.SHIELD_TICKS and b.weapon=="pulse","shield and pulse loot acquired through normal collision")
	place(a,Vector2(25,0),PI)
	place(b,Vector2(0,0),0.0)
	advance(g,Rules.IMMUNITY_TICKS)
	g.set_input("b",0,0,false,true)
	advance(g,1)
	g.set_input("b",0,0,false,false)
	advance(g,40)
	check(a.health==100 and b.ammo==5 and a.shield_ticks>0,"shield absorbs a genuine projectile")
	advance(g,a.shield_ticks)
	check(a.shield_ticks==0,"shield expires")
	g.set_input("b",0,0,false,true)
	advance(g,1)
	g.set_input("b",0,0,false,false)
	advance(g,40)
	check(a.health==66 and b.ammo==4,"same pulse damages when shield expired")
	# Reciprocal simultaneous one-shot eliminations: each gets a score even
	# though owners die in the same fixed tick. Fixture health/weapon values
	# model earlier damage and loot, not a client-supplied action.
	var duel:=Rules.new()
	duel.configure(60,5,2)
	duel.add_player("a","A");duel.add_player("b","B")
	duel.start_round()
	var x=player(duel,"a")
	var y=player(duel,"b")
	place(x,Vector2(-12,0),0.0)
	place(y,Vector2(12,0),PI)
	advance(duel,Rules.IMMUNITY_TICKS)
	x.health=34;y.health=34
	x.weapon="pulse";y.weapon="pulse";x.ammo=1;y.ammo=1
	duel.set_input("a",0,0,false,true)
	duel.set_input("b",0,0,false,true)
	advance(duel,40)
	check(not x.alive and not y.alive and x.score==1 and y.score==1,"reciprocal same-tick eliminations award both owners")
	# Multiple impacts on one victim grant exactly one elimination.
	var crowd:=Rules.new()
	crowd.add_player("a","A");crowd.add_player("b","B");crowd.add_player("c","C")
	crowd.start_round()
	var ca=player(crowd,"a")
	var cb=player(crowd,"b")
	var cc=player(crowd,"c")
	place(ca,Vector2(-12,0),0.0);place(cb,Vector2(12,0),PI);place(cc,Vector2(0,0),PI*0.5)
	advance(crowd,Rules.IMMUNITY_TICKS)
	ca.weapon="pulse";ca.ammo=1;cb.weapon="pulse";cb.ammo=1;cc.health=34
	crowd.set_input("a",0,0,false,true);crowd.set_input("b",0,0,false,true)
	advance(crowd,40)
	check(not cc.alive and cc.deaths==1 and ca.score+cb.score==1 and ca.score==1,"simultaneous victim earns exactly one stable kill credit")
	# Spread pickup creates three arcade effects per shot, one ammo consumed.
	advance(crowd,Rules.RESPAWN_TICKS)
	place(ca,crowd.crates[1].pos,0.0);advance(crowd,1)
	crowd.set_input("a",0,0,false,true);advance(crowd,1)
	check(ca.weapon=="spread" and ca.ammo==3 and crowd.projectiles.size()>=3,"spread pickup fires 3 distinct effects for one charge")
	crowd.remove_player("a")
	var ghost:=false
	for projectile in crowd.projectiles:ghost=ghost or projectile.owner=="a"
	check(not ghost and not crowd.players.has("a"),"disconnect removes owner effects and player")
	# Finite soft border, no invisible interior obstruction.
	place(cb,Vector2(148,0),0.0)
	cb.car.velocity=Vector2(28,0)
	for i in 120:
		crowd.set_input("b",1,0,false,false);advance(crowd,1)
	check(cb.car.position.length()<=Rules.ARENA_RADIUS-Car.RADIUS+0.01,"soft outer arena stays finite")
	crowd.set_input("b",1,0,false,false);advance(crowd,60)
	check(cb.input_age>Rules.INPUT_EXPIRY,"stale remote input expires")
	# Time limit winner and deterministic restart/cap in an empty-motion fixture.
	var timed:=Rules.new()
	timed.configure(60,5,2)
	timed.add_player("a","A");timed.add_player("b","B")
	timed.start_round()
	# Scores fixture simulates earlier kills; actual timer runs 3600 ticks.
	player(timed,"b").score=1
	advance(timed,3600)
	check(timed.round_over and timed.winner=="b" and timed.snapshot().time_left==0.0,"host timer finishes and highest score wins")
	check(Rules.segment_hit(Vector2(-3,0),Vector2(3,0),Vector2.ZERO,1.0)<0.34 and Rules.segment_hit(Vector2(-3,3),Vector2(3,3),Vector2.ZERO,1.0)==INF,"swept effect catches crossings without missed or off-axis hits")
	test_catalog()
	test_packet()
	print("Arena results: ",checks," checks; ",failures," failures")
	quit(1 if failures else 0)

# Each item is acquired by actual crate overlap before firing. Positions
# model a controlled arcade encounter, not live player or client damage.
func with_pickup(kind:String,target:Vector2)->Rules:
	var g:=Rules.new()
	g.add_player("a","A");g.add_player("b","B");g.start_round()
	var a=player(g,"a")
	var b=player(g,"b")
	place(a,Vector2(0,0));place(b,target,PI)
	advance(g,Rules.IMMUNITY_TICKS)
	var i:=Rules.PICKS.find(kind)
	place(a,g.crates[i].pos)
	advance(g,1)
	place(a,Vector2(0,0));place(b,target,PI)
	return g

func fire_once(g:Rules,id:String="a")->void:
	g.set_input(id,0,0,false,true);advance(g,1)
	g.set_input(id,0,0,false,false)

func test_catalog()->void:
	var g:=with_pickup("rapid",Vector2(20,0))
	var a=player(g,"a")
	var b=player(g,"b")
	check(a.weapon=="rapid" and a.ammo==12,"rapid pickup actual ammo")
	for i in 45:
		g.set_input("a",0,0,false,true);advance(g,1)
	g.set_input("a",0,0,false,false);advance(g,25)
	check(g.projectile_serial==5 and a.ammo==7 and b.health==35,"rapid stream distinct cooldown and actual hits")

	g=with_pickup("orb",Vector2(24,9));a=player(g,"a");b=player(g,"b")
	fire_once(g);advance(g,12)
	check(g.projectiles.size()==1 and absf(g.projectiles[0].direction.y)>0.15,"energy orb curves toward game opponent")
	advance(g,90)
	check(b.health==56,"curving orb actually damages off-axis opponent")

	g=with_pickup("arc",Vector2(45.1,0));b=player(g,"b")
	fire_once(g);advance(g,20)
	var arc_view:Dictionary=g.snapshot().projectiles[0]
	check(arc_view.kind=="arc" and arc_view.height>5.0 and b.health==100,"lobbed effect has visible height before ground impact")
	advance(g,34)
	check(b.health==56 and g.projectiles.is_empty() and g.effects.back().kind=="arc","lobbed effect impacts expected area")

	g=with_pickup("burst",Vector2(10,0));b=player(g,"b")
	fire_once(g)
	check(b.health<100 and g.projectiles.is_empty() and g.effects.back().kind=="burst" and g.effects.back().radius==18.0,"wide local blast distinct from a traveling projectile")

	g=with_pickup("snare",Vector2(28.1,0));b=player(g,"b")
	fire_once(g);advance(g,20)
	check(g.projectiles[0].height>5.0 and b.health==100,"delayed snare visibly lobs")
	advance(g,100)
	check(g.projectiles[0].height==0.0 and g.projectiles[0].armed and b.health==100,"landed snare telegraphs, does not detonate immediately")
	advance(g,70)
	check(b.health<100 and g.effects.back().kind=="snare","delayed field resolves on timer, not dropped-mine proximity")

	g=with_pickup("freeze",Vector2(20,0));b=player(g,"b")
	fire_once(g);advance(g,36)
	check(b.health==82 and b.frozen_ticks>0 and g.snapshot().players[1].frozen>0.0,"chilled energy hit causes temporary slow")
	b.car.velocity=Vector2(-25,0)
	for i in 60:g.set_input("b",1,0,false,false);advance(g,1)
	check(b.car.velocity.length()<20.0,"freeze slows actual car movement")
	advance(g,Rules.FREEZE_TICKS)
	check(b.frozen_ticks==0,"freeze expires")

	g=with_pickup("mine",Vector2(-5.5,0));b=player(g,"b")
	fire_once(g);advance(g,18)
	check(g.projectiles[0].kind=="mine" and not g.projectiles[0].armed and b.health==100,"rear mine telegraphs before arming")
	advance(g,24)
	check(b.health==54 and g.projectiles.is_empty() and g.effects.back().kind=="mine","armed rear energy mine triggers on contact")

	g=with_pickup("decoy",Vector2(-5.5,0));b=player(g,"b")
	fire_once(g)
	check(g.snapshot().projectiles[0].kind=="decoy" and not g.snapshot().projectiles[0].armed,"fake mystery pickup exposed as distinct trap graphic")
	advance(g,42)
	check(b.health==58 and g.effects.back().kind=="decoy","fake pickup approach triggers one real trap hit")

	g=with_pickup("orbit",Vector2(0,4.5));b=player(g,"b")
	fire_once(g)
	check(g.projectile_serial==3,"orbit creates three actual energy sparks")
	advance(g,100)
	check(b.health<100 and g.projectiles.size()<3,"orbit contact damages and consumes spark")

	g=with_pickup("invulnerability",Vector2(20,0));a=player(g,"a");b=player(g,"b")
	check(a.immune_ticks>Rules.IMMUNITY_TICKS,"power invulnerability grants distinct timed immunity")
	fire_once(g,"b");advance(g,40)
	check(a.health==100,"invulnerable pickup blocks actual opponent shot")
	advance(g,a.immune_ticks);fire_once(g,"b");advance(g,40)
	check(a.health==66,"invulnerability expires and subsequent actual shot damages")

	g=with_pickup("turbo",Vector2(80,0));a=player(g,"a")
	a.car.velocity=Vector2(20,0)
	for i in 100:g.set_input("a",1,0,false,false);advance(g,1)
	check(a.car.velocity.length()>31.0 and a.car.velocity.length()<=36.01 and a.turbo_ticks>0,"turbo actual bounded speed benefit")

	g=with_pickup("beam",Vector2(20,0));b=player(g,"b")
	fire_once(g)
	var beam:Dictionary=g.snapshot().effects.back()
	check(b.health==68 and beam.kind=="beam" and beam.end_x>beam.x and g.projectiles.is_empty(),"instant visual beam has actual bounded ray hit")

	g=Rules.new();g.random_loot=true
	for i in 8:g.add_player(str(i),"Driver "+str(i))
	g.start_round()
	var caches:=0
	for i in range(16,24):
		if g.crates[i].kind in Rules.ATTACK_PICKS:caches+=1
	check(caches==8 and g.snapshot().crates[16].kind=="mystery" and g.snapshot().players[0].ammo==Rules.STARTER_AMMO,"all eight random mystery spawn caches guaranteed useful weapons, starter visible")

func test_packet()->void:
	# Conservative worst case: escaped long client IDs/names, full players,
	# every projectile slot and every visible transient effect slot.
	var g:=Rules.new()
	for i in 8:
		g.add_player('"'.repeat(62)+str(i)+"x","🟣".repeat(24))
	g.start_round()
	var ids:=g.ordered_ids()
	for i in Rules.MAX_PROJECTILES:
		var owner:String=ids[i%ids.size()]
		var angle:=float(i)*0.36543463461
		var p:=Vector2.from_angle(angle)*169.123456789
		var d:=Vector2.from_angle(angle+1.23456789)
		var shot:=g.add_shot(owner,"invulnerability",p,d,62.12345,44,140,2.12345)
		shot.height=8.123456789
	for i in Rules.MAX_EFFECTS+9:
		g.add_effect("invulnerability",Vector2(169.123456789,-168.987654321),18.123456789,24,Vector2(-169.123456789,168.987654321))
	var snap:=g.snapshot()
	var packet:=JSON.stringify({"type":"snapshot","snapshot":snap,"sequence":99999999}).to_utf8_buffer().size()
	print("Worst-case arena wrapped snapshot: ",packet," bytes, ",snap.players.size()," players, ",snap.crates.size()," crates, ",snap.projectiles.size()," projectiles, ",snap.effects.size()," effects")
	check(snap.effects.size()==Rules.MAX_EFFECTS and snap.projectiles.size()==Rules.MAX_PROJECTILES and packet<30000,"bounded worst-case JSON snapshot with headroom below WebRTC packet limit")
