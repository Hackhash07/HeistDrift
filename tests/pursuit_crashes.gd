extends SceneTree
const Run=preload("res://game/run.gd")
const Crashes=preload("res://ai/pursuit_crashes.gd")
const Car=preload("res://game/car.gd")
const Fx=preload("res://art/patrol_crash_fx.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
	var game:=Run.new(true,false,true,true,true,true,true,true)
	var squad:=game.squad
	var player:=game.player
	player.position=Vector2.ZERO;player.heading=0.0
	player.velocity=Vector2(25,0);player.steering=0.9
	squad.active.fill(false);squad.active[0]=true;squad.active[1]=true
	var rear:=squad.cars[0]
	var front:=squad.cars[1]
	rear.position=Vector2(-8,0);rear.heading=0.0;rear.velocity=Vector2(25,0)
	front.position=Vector2(12,0);front.heading=PI;front.velocity=Vector2(-25,0)
	squad.crashes.observe_dodge(player,squad.cars,squad.active,1.0)
	check(squad.crashes.credited(0,1,20.0,Vector2.ZERO,Vector2.ZERO,1.5),"nearby police collision credited after sharp dodge")
	check(not squad.crashes.credited(0,1,3.0,Vector2.ZERO,Vector2.ZERO,1.5),"low-speed contact cannot blast")
	check(not squad.crashes.credited(0,1,20.0,Vector2(100,0),Vector2.ZERO,1.5),"distant crash cannot be credited")
	check(not squad.crashes.credited(0,1,20.0,Vector2.ZERO,Vector2.ZERO,4.0),"dodge credit expires")
	check(not squad.crashes.credited(0,2,20.0,Vector2.ZERO,Vector2.ZERO,1.5),"unrelated police pair cannot be credited")
	check(squad.crashes.credited(1,0,8.0,Vector2.ZERO,Vector2.ZERO,2.8),"side contact and delayed collision can qualify")
	rear.position=Vector2(-1,0);front.position=Vector2(1,0)
	squad.elapsed=1.5
	squad.resolve_open_pairs(player.position)
	check(squad.crashes.wrecks.size()==2 and squad.crashes.total==1,"real capsule collision wrecks both police")
	check(rear.damage==1.0 and front.damage==1.0 and rear.velocity.length()<12.0,"wrecked cars lose propulsion and show damage")
	var events:=squad.crashes.take_events()
	check(events.size()==1 and events[0].units==Vector2i(0,1) and squad.crashes.take_events().is_empty(),"one event per crash")
	squad.resolve_open_pairs(player.position)
	check(squad.crashes.total==1,"no duplicate blasts from a wreck")
	var fx:=Fx.new()
	root.add_child(fx)
	fx.trigger(events[0].position)
	fx._process(0.1)
	check(fx.fire.visible_instance_count>0 and fx.smoke.visible_instance_count>0 and fx.sparks.visible_instance_count>0,"blast has fire smoke and sparks")
	fx._process(Fx.LIFE+0.1)
	check(fx.bursts.is_empty() and fx.fire.visible_instance_count==0 and fx.smoke.visible_instance_count==0,"blast expires")
	squad.elapsed=6.0
	squad.step_wreck(0,player,1.0/60.0)
	check(squad.crashes.wrecks.has(0),"wreck remains visible near player")
	player.position=Vector2(2000,0)
	squad.step_wreck(0,player,1.0/60.0)
	check(not squad.crashes.wrecks.has(0) and rear.position.distance_to(player.position)>SquadHiddenRange() and rear.damage==0.0 and squad.crashes.archived.size()==1,"wreck persists when police identity restages beyond view")
	# Exercise ordinary driving and the complete AI collision path.
	var drive:=Run.new(true,false,true,true,true,true,true,true)
	for tick in 3600:
		if drive.finished() or drive.squad.crashes.total>0:break
		var turn:=0.0
		if tick%180>=130 and tick%180<157:turn=1.0 if tick%360<180 else -1.0
		drive.step(1.0 if drive.player.velocity.length()<28.0 else 0.0,turn,false,1.0/60.0)
	check(drive.squad.crashes.total>0 and not drive.squad.crashes.take_events().is_empty(),"normal driving can produce a credited crash")

	fx.queue_free()
	await process_frame
	print(checks," pursuit crash checks, ",failures," failures")
	quit(1 if failures else 0)

func SquadHiddenRange()->float:return 550.0
