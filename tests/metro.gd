extends SceneTree
const Run=preload("res://game/run.gd")
const Lap=preload("res://tests/metro_lap.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Graph=preload("res://ai/road_graph.gd")
const Pursuit=preload("res://ai/pursuit.gd")
const DT:=1.0/60
var failed:=0
var checks:=0

func check(ok:bool, what:String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL ",what)
		failed+=1

func _initialize() -> void:
	Metro.enabled=true
	Metro.build()
	var cuts:=0
	var circles:=0
	for x in range(-63,64):
		for y in range(-63,64):
			var k:=Metro.kind(Vector2i(x,y))
			if k==Metro.CUT: cuts+=1
			if k==Metro.CIRCLE: circles+=1
	print("Nodes ",Metro.network.get_point_count()," diagonal lots ",cuts," circles ",circles)
	var start:=Vector2(-4572,-4572)
	var end:=Vector2(4572,4572)
	var cross:=Graph.route(start,end,true)
	check(cross.size()>100 and cross.back()==end,"corner-to-corner network")
	var ok:=true
	var previous:=start
	for point in cross:
		if not Block.line_clear(previous,point,2.5,true): ok=false
		previous=point
	check(ok,"cross-city route clear")
	check(Block.line_clear(Vector2(108,-36),Vector2(180,36),2.5,true),"diagonal road")
	var ring:=Graph.route(Vector2(195,0),Vector2(237,0),true)
	check(ring.size()>2 and not Block.line_clear(Vector2(195,0),Vector2(237,0),0,true),"circle detour")
	var game:=Run.new(true,true,true,true)
	var lap:=Lap.new()
	var yielded:=false
	var passed:=false
	var lost:=0.0
	var bump:=0.0
	var motion:=PackedFloat32Array()
	motion.resize(20)
	for i in range(2800):
		var u:=lap.input_for(game)
		game.step(u.x,u.y,false,DT)
		bump=maxf(bump,absf(game.player.compression))
		yielded=yielded or game.traffic.yielding>0
		if game.stage==Run.HUNT:
			if game.player.position.x< -77 and game.player.position.y>34: passed=true
			lost=maxf(lost,game.pursuit.unseen_time)
			for j in 20: motion[j]+=game.squad.cars[j].velocity.length()*DT
		if game.finished(): break
	print("West detour stage ",game.stage," time ",game.elapsed," blind ",lost," minimum travel ",Array(motion).min())
	check(game.stage==Run.DELIVERED,"delivery through active pursuit")
	check(game.squad.count_active()==22 and Array(motion).min()>50,"20 mobile and 2 blockers")
	check(passed,"westbound pass on open side")
	check(yielded and bump>0.002,"traffic yields and springs move")
	game=Run.new(true,true,true,true)
	for i in 900:
		game.step(1 if game.stage==Run.PICKUP else -1,0,false,DT)
		if game.finished(): break
	check(game.pursuit.state==Pursuit.CAUGHT and game.player.velocity==Vector2.ZERO,"capture and freeze")
	game=Run.new(true,true,true,true)
	for i in 1500: game.step(1,0,false,DT)
	print("Straight run ",game.stage," unseen ",game.pursuit.unseen_time)
	check(game.stage==Run.HUNT and game.pursuit.unseen_time>4.0 and game.pursuit.state==Pursuit.LOST,"search beyond previous timeout")
	var car:=game.player
	car.position=Vector2(0,29)
	car.velocity=Vector2(0,-21)
	for tick in 12: car.advance(DT)
	check(car.damage>0.0 and car.position.y>26,"impact damage and curb")
	print(checks," metro checks, ",failed," failures")
	quit(1 if failed else 0)
