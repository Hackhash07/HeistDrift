extends RefCounted

const Block = preload("res://game/block.gd")
const Metro = preload("res://game/metro.gd")
const TURN := Block.CENTERLINE

# A* over visible intersections and two temporary endpoint nodes. A linear
# open list is sufficient for the district's 16 intersections.
static func route(origin: Vector2, goal: Vector2, district := false) -> Array[Vector2]:
	if Block.unbounded:return [goal]
	var start := Block.curb(origin, Block.PADDING, district)
	var end := Block.curb(goal, Block.PADDING, district)
	if district and Metro.enabled:
		return city_route(origin,start,end)
	var nodes: Array[Vector2] = [start, end]
	var extent := 3 if district else 1
	for x in range(-extent, extent + 1, 2):
		for z in range(-extent, extent + 1, 2):
			nodes.append(Vector2(x, z)*TURN)
	var frontier := [0]
	var cost: Array[float] = []
	var parent: Array[int] = []
	cost.resize(nodes.size())
	cost.fill(INF)
	cost[0] = 0.0
	parent.resize(nodes.size())
	parent.fill(-1)
	var path: Array[Vector2] = []
	while not frontier.is_empty():
		var current: int = frontier[0]
		var best := INF
		for index in frontier:
			var score: float = cost[index] + nodes[index].distance_to(end)
			if score < best:
				best = score
				current = index
		if current == 1:
			while current != 0:
				path.push_front(nodes[current])
				current = parent[current]
			if start != origin:
				path.push_front(start)
			return path
		frontier.erase(current)
		for next in range(nodes.size()):
			var candidate: float = cost[current] + nodes[current].distance_to(nodes[next])
			if candidate >= cost[next]:
				continue
			if Block.line_clear(nodes[current], nodes[next], Block.PADDING, district):
				cost[next] = candidate
				parent[next] = current
				if not frontier.has(next):
					frontier.append(next)
	return path


static func city_route(origin: Vector2, start: Vector2, end: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if start.distance_to(origin)>0.1: result.append(start)
	if start.distance_to(end)<160.0 and Block.line_clear(start,end,2.7,true):
		result.append(end)
		return result
	Metro.build()
	var g := Metro.network
	var path := g.get_point_path(g.get_closest_point(start),g.get_closest_point(end))
	for i in path.size():
		if i==0 and path.size()>1 and Block.line_clear(start,path[1],2.7,true): continue
		var previous := start if result.is_empty() else result.back() as Vector2
		if i==path.size()-1 and Block.line_clear(previous,end,2.7,true): break
		if previous.distance_to(path[i])>0.15: result.append(path[i])
	result.append(end)
	return result
