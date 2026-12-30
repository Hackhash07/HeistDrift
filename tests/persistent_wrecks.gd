extends SceneTree
const Main=preload("res://game/main.gd")
const Car=preload("res://game/car.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false);scene.set_physics_process(false)
	var squad=scene.game.squad
	var crashes=squad.crashes
	var player=scene.game.player
	var original:=Car.new()
	original.position=Vector2(100,20);original.heading=0.7
	crashes.archive_wreck(original)
	check(crashes.archived.size()==1 and crashes.archived[0].position==original.position and crashes.archived[0].heading==original.heading,"archive preserves world pose")
	player.position=original.position
	scene.sync_wreck_visuals()
	check(scene.wreck_near_pool.size()==1 and scene.wreck_near_pool[0].visible,"near wreck has detailed geometry")
	player.position=Vector2(-1000,0)
	scene.sync_wreck_visuals()
	check(not scene.wreck_near_pool[0].visible and crashes.archived.size()==1,"out-of-range wreck is retained")
	player.position=Vector2.ZERO
	scene.sync_wreck_visuals()
	check(scene.wreck_batch!=null and scene.wreck_batch.multimesh.visible_instance_count==1 and scene.wreck_material.get_shader_parameter("wrecked"),"distant wreck uses unlit damaged appearance")
	squad.elapsed=100000.0
	player.position=original.position
	scene.sync_wreck_visuals()
	check(scene.wreck_near_pool[0].visible and crashes.archived.size()==1,"wreck reappears on return after a long time")
	player.position=original.position+Vector2(1,0)
	player.velocity=Vector2(-15,0)
	var before:Vector2=player.position
	crashes.collide_archived(player)
	check(player.position!=before and crashes.archived[0].position==original.position,"persistent wreck remains a physical obstacle")
	# A wreck on a cell edge still collides from the neighboring cell.
	var edge:=Car.new()
	edge.position=Vector2(63.5,0)
	crashes.archive_wreck(edge)
	player.position=Vector2(64.5,0);player.heading=PI;player.velocity=Vector2(-12,0)
	before=player.position
	crashes.collide_archived(player)
	check(player.position!=before,"collision works across a spatial cell boundary")
	# Moving wrecks use the same damaged visual pool before archiving.
	squad.cars[1].position=Vector2(10,10)
	crashes.wrecks[1]=0.0
	player.position=Vector2.ZERO
	scene.sync_world()
	check(not scene.backup[0].visible and scene.wreck_near_pool[0].visible,"moving wreck replaces the live patrol visual")
	crashes.wrecks.erase(1)

	for i in 40:
		var extra:=Car.new()
		extra.position=Vector2(100+float(i),30)
		crashes.archive_wreck(extra)
	player.position=Vector2.ZERO
	scene.sync_wreck_visuals()
	check(scene.wreck_batch.multimesh.visible_instance_count==42 and scene.wreck_batch.multimesh.instance_count>=42,"wreck rendering grows beyond the initial pool")
	scene.reset()
	check(scene.game.squad.crashes.archived.is_empty() and scene.wreck_batch.multimesh.visible_instance_count==0,"restart clears all persistent wrecks")
	scene.queue_free()
	await process_frame
	print(checks," persistent wreck checks, ",failures," failures")
	quit(1 if failures else 0)
