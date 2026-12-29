extends SceneTree

# godot --headless --path . --script res://tests/run.gd
const Run = preload("res://game/run.gd")
const Block = preload("res://game/block.gd")
const Car = preload("res://game/car.gd")
const Graph = preload("res://ai/road_graph.gd")
const Chaser = preload("res://ai/chaser.gd")
const Pursuit = preload("res://ai/pursuit.gd")

var checked := 0
var failures := 0


func check(ok: bool, description: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		printerr("FAIL  ", description)


func _initialize() -> void:
	test_sight()
	test_states()
	test_routes()
	test_chaser()
	test_vehicle()
	test_run()
	print("%d checks, %d failures" % [checked, failures])
	quit(1 if failures > 0 else 0)


func test_sight() -> void:
	var eye := Vector2(-36, 0)
	check(Pursuit.sees(eye, Vector2.UP, Vector2(-36, -33)), "straight road")
	check(not Pursuit.sees(eye, Vector2.UP, Vector2(-36, 15)), "behind cone")
	check(Pursuit.sees(eye, Vector2.UP, Vector2(-36, 5)), "close rear contact")
	check(not Pursuit.sees(eye, Vector2.RIGHT, Vector2(-15, 32)), "corner occlusion")
	check(not Pursuit.sees(Vector2(-36, 35), Vector2.UP, Vector2(-36, -35)), "range")
	check(not Block.line_clear(eye, Vector2(36, 0)), "island blocks cross street")
	check(Block.line_clear(Vector2(-40, 26), Vector2(40, 26)), "parallel to curb")
	check(Block.view_distance(eye, Vector2.RIGHT, 45.0) == 10.0, "cone clips at island")
	check(Block.view_distance(eye, Vector2.LEFT, 45.0) == 10.0, "cone clips at barrier")


func test_states() -> void:
	var p := Pursuit.new()
	var eye := Vector2(36, 20)
	var near := Vector2(36, 15)
	var hidden := Vector2(-36, -20)
	p.observe(eye, Vector2.UP, near, 1.0)
	check(p.state == Pursuit.CHASING, "brief contact is survivable")
	p.observe(eye, Vector2.UP, hidden, 2.5)
	check(p.last_seen == near and p.state == Pursuit.LOST, "no hidden tracking")
	check(p.contact_time == 0.0, "losing sight interrupts capture")
	p.observe(eye, Vector2.UP, near, 0.5)
	check(p.unseen_time == 0.0 and p.state == Pursuit.CHASING, "reacquire")
	p.observe(eye, Vector2.UP, Vector2(36, 0), 0.7)
	check(p.contact_time == 0.0, "opening a gap interrupts capture")
	p.observe(eye, Vector2.UP, near, Pursuit.HOLD_TIME)
	check(p.state == Pursuit.CAUGHT, "continuous contact captures")
	p.observe(eye, Vector2.UP, hidden, 10.0)
	check(p.state == Pursuit.CAUGHT, "caught is terminal")
	p = Pursuit.new()
	p.observe(eye, Vector2.UP, near, 0.0)
	p.observe(eye, Vector2.UP, hidden, Pursuit.ESCAPE_TIME - 0.25)
	check(not p.finished(), "escape grace period")
	p.observe(eye, Vector2.UP, hidden, 0.25)
	check(p.state == Pursuit.ESCAPED, "continuous sight loss escapes")
	p.observe(eye, Vector2.UP, near, 5.0)
	check(p.state == Pursuit.ESCAPED, "escape is terminal")


func test_routes() -> void:
	var start := Vector2(-36, 10)
	var end := Vector2(36, 10)
	var path := Graph.route(start, end)
	check(path.size() == 3 and path.back() == end, "route through two turns")
	check(path[0].y > 0.0, "A* chooses shorter side")
	var cursor := start
	for waypoint in path:
		check(Block.line_clear(cursor, waypoint, Block.PADDING), "route clears curb")
		cursor = waypoint
	check(Graph.route(start, Vector2(-36, -15)).size() == 1, "direct road")
	var edge := Graph.route(Vector2(27.3, 0), Vector2(0, 27.3))
	check(edge[0].x >= 29.0 and edge.back().y >= 29.0, "recover curb clearance")


func test_chaser() -> void:
	var driver := Chaser.new()
	check(driver.speed_control(40.0, 0.0, 0.1) == 11.0, "acceleration bound")
	check(driver.speed_control(0.0, 40.0, 0.1) == -24.0, "braking bound")
	for target in [Vector2(12, 36), Vector2(12, -36), Vector2(-34, 5)]:
		var unit := Car.new()
		unit.position = Vector2(35, 36)
		unit.heading = PI
		driver = Chaser.new()
		var clear := true
		for tick in range(1200):
			driver.drive(unit, target, 1.0 / 60.0)
			if maxf(absf(unit.position.x), absf(unit.position.y)) < Block.INNER:
				clear = false
			if unit.position.distance_to(target) < 3.0:
				break
		check(clear and unit.position.distance_to(target) < 3.0, "reach reported location")


func test_vehicle() -> void:
	var runner := Car.new()
	runner.position = Vector2(0, 36)
	runner.velocity = Vector2(20, 0)
	runner.drive(1.0, 1.0, true, 0.1)
	check(runner.sliding and absf(runner.forward().cross(runner.velocity)) > 2.0, "handbrake slip")
	var slip := absf(runner.forward().cross(runner.velocity))
	runner.drive(0.0, 0.0, false, 1.0 / 60.0)
	check(runner.grip < 1.0, "handbrake release leaves time to correct")
	for tick in range(24):
		runner.drive(0.0, 0.0, false, 1.0 / 60.0)
	check(runner.grip == 1.0 and absf(runner.forward().cross(runner.velocity)) < slip, "grip recovers")
	runner.drive(-1.0, 0.0, false, 1.0 / 60.0)
	check(runner.braking and runner.load_shift.x < 0.0, "braking transfers load forward")
	for tick in range(300):
		runner.drive(1.0, 0.0, false, 1.0 / 60.0)
	check(runner.position.x < Block.OUTER, "outer curb holds")
	var unit := Car.new()
	unit.position = runner.position - Vector2(3.5, 0)
	runner.separate(unit)
	check(unit.position.distance_to(runner.position) > 3.5, "car contact separates")


func test_run() -> void:
	var game := Run.new()
	var dt := 1.0 / 60.0
	game.step(0.0, 0.0, false, dt)
	check(not game.started, "wait for throttle")
	for tick in range(360):
		game.step(1.0 if tick == 0 else 0.0, 0.0, false, dt)
	check(game.pursuit.state == Pursuit.CAUGHT, "stationary player caught")
	game = Run.new()
	for tick in range(900):
		# Scripted clockwise lap, turning 15 m ahead of each junction.
		var car := game.player
		var angle := PI + PI / 2.0 * floorf((car.heading - PI + PI / 4.0) / (PI / 2.0))
		if car.position.dot(Vector2.from_angle(angle)) > 21.0:
			angle += PI / 2.0
		game.step(1.0, clampf((angle - car.heading) * 4.0, -1.0, 1.0), false, dt)
	check(game.pursuit.state == Pursuit.ESCAPED, "clean lap escapes")
