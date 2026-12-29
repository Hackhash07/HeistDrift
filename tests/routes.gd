extends SceneTree

const Graph = preload("res://ai/road_graph.gd")
const Block = preload("res://game/block.gd")
const Car = preload("res://game/car.gd")
const Chaser = preload("res://ai/chaser.gd")


func point() -> Vector2:
	var p := Vector2(randf_range(-43.0, 43.0), randf_range(-43.0, 43.0))
	return Block.outside_island(p, Block.INNER + Block.PADDING)


func clear_route(start: Vector2, goal: Vector2) -> bool:
	var path := Graph.route(start, goal)
	if path.is_empty() or path.back().distance_to(goal) > 0.1:
		return false
	var prev := start
	for waypoint in path:
		if not Block.line_clear(prev, waypoint, Block.PADDING - 0.2):
			return false
		prev = waypoint
	return true


func reaches_report(start: Vector2, goal: Vector2) -> bool:
	var car := Car.new()
	car.position = start
	car.heading = randf_range(-PI, PI)
	var driver := Chaser.new()
	for tick in range(1200):
		driver.drive(car, goal, 1.0 / 60.0)
		if car.position.distance_to(goal) < 3.0:
			return true
	return false


func _initialize() -> void:
	seed(3955)
	var failed_routes := 0
	var failed_chases := 0
	for i in range(3000):
		var start := point()
		var goal := point()
		if not clear_route(start, goal):
			failed_routes += 1
			printerr("Route failed ", start, " to ", goal)
		if i < 300 and not reaches_report(start, goal):
			failed_chases += 1
			printerr("Chaser stuck ", start, " to ", goal)
	print("3000 routes, %d failures. 300 stationary reports, %d failures." % [failed_routes, failed_chases])
	quit(1 if failed_routes + failed_chases > 0 else 0)
