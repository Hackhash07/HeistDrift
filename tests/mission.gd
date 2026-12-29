extends SceneTree

const Run = preload("res://game/run.gd")
const Block = preload("res://game/block.gd")
const Graph = preload("res://ai/road_graph.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const Lap = preload("res://tests/lap.gd")
const DT := 1.0/60.0
var failed := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL  ",message)
		failed += 1


func _initialize() -> void:
	var game := Run.new(true,true)
	check(game.stage==Run.PICKUP and not game.started,"start in free drive")
	var lap := Lap.new()
	var lost := false
	var reacquired := false
	var search := false
	var tick := 0
	while not game.finished() and tick < 1200:
		var car := game.player
		var old := game.stage
		game.step(1.0,lap.steer(car.position,car.heading),false,DT)
		if old != game.stage:
			print("tick %d   %s" % [tick,["PICKUP","HUNT","ESCAPED","DELIVERED"][game.stage]])
		if game.pursuit.state==Pursuit.LOST:
			lost = true
		if lost and game.pursuit.state==Pursuit.CHASING:
			reacquired = true
		search = search or game.pursuit.sweeping
		tick += 1
	check(game.stage==Run.DELIVERED and game.pursuit.state==Pursuit.ESCAPED,"delivery after escape")
	check(lost and reacquired and search,"lost, reacquired, swept last report")
	var end := game.player.position
	game.step(1.0,0.0,false,DT)
	check(end==game.player.position,"delivery is terminal")
	game = Run.new(true,true)
	for i in range(720):
		game.step(1.0 if game.stage==Run.PICKUP else -1.0,0.0,false,DT)
		if game.finished(): break
	check(game.pursuit.state==Pursuit.CAUGHT,"braking near cruiser results in arrest")
	game = Run.new(true,true)
	game.player.position=Run.SAFEHOUSE
	game.step(1.0,0.0,false,DT)
	check(game.stage==Run.PICKUP,"empty car cannot deliver")
	game.stage=Run.HUNT
	game.step(1.0,0.0,false,DT)
	check(game.stage==Run.HUNT,"delivery gated by escape")
	var p := Pursuit.new()
	p.district=true
	var eye := Vector2(36,-70)
	var around := Vector2(55,-102)
	check(not Pursuit.sees(eye,(around-eye).normalized(),around,true),"neighbor building occlusion")
	p.observe(eye,Vector2.UP,Vector2(36,-90),DT)
	p.observe(eye,Vector2.UP,around,DT)
	var a := p.search_target(Vector2(36,-89))
	p.observe(eye,Vector2.UP,Vector2(-100,70),DT)
	check(p.last_seen==Vector2(36,-90) and a==p.search_target(eye),"hidden target cannot redirect search")
	seed(722)
	var paths_ok := true
	var stuck := 0
	for i in range(300):
		var start := Block.curb(Vector2(randf_range(-115,115),randf_range(-115,115)),3.1,true)
		var goal := Block.curb(Vector2(randf_range(-115,115),randf_range(-115,115)),3.1,true)
		var path := Graph.route(start,goal,true)
		paths_ok = paths_ok and not path.is_empty() and path.back().distance_to(goal)<0.1
		var cursor := start
		for point in path:
			paths_ok = paths_ok and Block.line_clear(cursor,point,2.8,true)
			cursor=point
		if i<40:
			var unit := Run.new(true)
			unit.police.position=start
			unit.police.heading=randf_range(-PI,PI)
			unit.driver.refresh=0
			for step in range(1500):
				unit.driver.drive(unit.police,goal,DT)
				if unit.police.position.distance_to(goal)<3.0:
					break
			if unit.police.position.distance_to(goal)>=3.0:
				print("stuck ",start,goal,unit.police.position)
				stuck += 1
	check(paths_ok,"300 district routes")
	check(stuck==0,"40 district pursuits")
	print("%d mission checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
