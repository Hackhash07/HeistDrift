extends SceneTree
const Run=preload("res://game/run.gd")
const Squad=preload("res://ai/squad.gd")
const DT:=1.0/60.0
var failures:=0
var checks:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
	var a:=Run.new(true,false,true,true,true,true,true,true)
	var b:=Run.new(true,false,true,true,true,true,true,true)
	a.enable_rival();b.enable_rival()
	b.squad.use_follow_index=false
	var indexed_usec:=0
	var baseline_usec:=0
	var identical:=true
	var limits_match:=true
	for tick in 480:
		var turn:=sin(float(tick)*0.035)*0.65
		var start:=Time.get_ticks_usec()
		a.step(1.0,turn,false,DT)
		indexed_usec+=Time.get_ticks_usec()-start
		start=Time.get_ticks_usec()
		b.step(1.0,turn,false,DT)
		baseline_usec+=Time.get_ticks_usec()-start
		identical=identical and a.player.position.distance_to(b.player.position)<0.0001
		identical=identical and a.squad.police_damage==b.squad.police_damage
		a.squad.build_follow_index()
		for i in a.squad.mobile_count:
			var ca=a.squad.cars[i]
			var cb=b.squad.cars[i]
			identical=identical and ca.position.distance_to(cb.position)<0.0001 and ca.velocity.distance_to(cb.velocity)<0.0001
			limits_match=limits_match and a.squad.indexed_friendly_limit(i)==a.squad.friendly_limit(i)
	check(identical,"indexed and original simulation produce identical vehicle motion and damage")
	check(limits_match,"indexed and original following limits agree")
	print("Simulation 480 ticks indexed ",indexed_usec/1000.0," ms; original ",baseline_usec/1000.0," ms")
	var scene=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false);scene.set_physics_process(false)
	var initial:Vector2=scene.game.player.position
	for i in 3:scene.step_simulation(1.0,0.0,false,DT,true)
	check(scene.world_sync_pending and scene.player.position.x==initial.x,"physics defers visual synchronization")
	scene._process(DT)
	check(not scene.world_sync_pending and absf(scene.player.position.x-scene.game.player.position.x)<0.0001,"render frame synchronizes latest physics pose")
	# The web batch uses the very same mesh and transforms as the individual
	# far nodes, while close nodes and simulation remain independent.
	scene.setup_patrol_batch()
	scene.sync_world()
	var batch:MultiMesh=scene.patrol_batch.multimesh
	var expected:Array[Transform3D]=[]
	if scene.police.visible and scene.police.distant.visible:expected.append(scene.police.distant.global_transform)
	for node in scene.backup:
		if node.visible and node.distant.visible:expected.append(node.distant.global_transform)
	var matching:bool=batch.mesh==scene.police.distant.mesh and batch.visible_instance_count==expected.size() and expected.size()>0
	for i in expected.size():
		matching=matching and scene.batch_poses[i].is_equal_approx(expected[i])
		# The headless dummy renderer does not retain MultiMesh transforms.
		if DisplayServer.get_name()!="headless":
			matching=matching and batch.get_instance_transform(i).is_equal_approx(expected[i])
	check(matching,"batched patrols preserve mesh and world transforms")
	check(scene.police.distant.layers==0 and scene.patrol_batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"only duplicate far draws are suppressed")
	# Force a near/far transition and verify the batch follows existing LOD.
	var unit=scene.game.squad.cars[1]
	unit.position=scene.game.player.position+Vector2(12,0)
	scene.sync_world()
	check(scene.backup[0].visible and scene.backup[0].chassis.visible and not scene.backup[0].distant.visible,"close patrol retains its detailed model")

	scene.queue_free()
	await process_frame
	print(checks," phone performance checks, ",failures," failures")
	quit(1 if failures else 0)
