extends SceneTree
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Graph=preload("res://ai/road_graph.gd")
const Car=preload("res://game/car.gd")
var checks:=0
var failed:=0
var bad_examples:=0
func check(ok:bool,what:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func route_audit(a:Vector2,b:Vector2) -> bool:
	var route := Graph.route(a,b,true)
	if route.is_empty() or route.back().distance_to(b)>0.001: return false
	var prev:=a
	for point in route:
		if not Block.line_clear(prev,point,2.7,true):
			if bad_examples<12: print("Bad segment ",prev," -> ",point," from ",a," to ",b)
			bad_examples+=1
			return false
		prev=point
	return true

func _initialize() -> void:
	Metro.enabled=true
	Metro.build()
	var bad_edges:=0
	var edges:=0
	for id in Metro.network.get_point_ids():
		var p := Metro.network.get_point_position(id)
		for next in Metro.network.get_point_connections(id):
			if next<=id: continue
			edges+=1
			if not Block.line_clear(p,Metro.network.get_point_position(next),2.7,true): bad_edges+=1
	print("Graph edges ",edges," blocked ",bad_edges)
	check(bad_edges==0,"all network edges pass padded collision tracing")
	var diagonal_count:=0
	var circle_count:=0
	var wrong_diagonals:=0
	var wrong_circles:=0
	for cx in range(-Metro.R,Metro.R+1):
		for cy in range(-Metro.R,Metro.R+1):
			var cell:=Vector2i(cx,cy)
			var type:=Metro.kind(cell)
			var id: int=(cy+64)*Metro.N+cx+64
			if type==Metro.CUT:
				diagonal_count+=1
				if not Metro.network.are_points_connected(id-Metro.N-1,id): wrong_diagonals+=1
			if type!=Metro.CIRCLE: continue
			circle_count+=1
			var base:=Metro.N*Metro.N+id*8
			var center:=Vector2(cell)*Block.PITCH
			for j in range(8):
				if not Metro.network.has_point(base+j) or not Metro.network.are_points_connected(base+j,base+(j+1)%8): wrong_circles+=1
				elif absf(Metro.network.get_point_position(base+j).distance_to(center)-21.0)>0.001: wrong_circles+=1
				if j%2==1 and not Metro.network.are_points_connected(base+j,[id,id-1,id-Metro.N-1,id-Metro.N][j>>1]): wrong_circles+=1
	print("Diagonal lots ",diagonal_count,", circle lots ",circle_count,", bad diagonal/circle links ",wrong_diagonals,"/",wrong_circles)
	check(wrong_diagonals==0 and diagonal_count>2000,"all diagonal lot links exist")
	check(wrong_circles==0 and circle_count>1000,"all circle links and ring point positions exist")
	check(Metro.network.get_point_count()==Metro.N*Metro.N+circle_count*8,"logical node count matches independent topology")
	check(edges==2*Metro.N*(Metro.N-1)+diagonal_count+circle_count*12,"logical edge count matches independent topology")
	var rng:=RandomNumberGenerator.new()
	rng.seed=318999
	var misses:=0
	var far_misses:=0
	var t:=Time.get_ticks_usec()
	for i in range(2000):
		var a:=Block.curb(Vector2(rng.randf_range(-4582,4582),rng.randf_range(-4582,4582)),3.1,true)
		var b:=Block.curb(a+Vector2(rng.randf_range(-230,230),rng.randf_range(-230,230)),3.1,true)
		if not route_audit(a,b): misses+=1
	print("Near routes 2000, bad ",misses," elapsed ms ",float(Time.get_ticks_usec()-t)/1000.0)
	check(misses==0,"all near routes clear")
	t=Time.get_ticks_usec()
	for i in range(120):
		var a:=Block.curb(Vector2(rng.randf_range(-4582,4582),rng.randf_range(-4582,4582)),3.1,true)
		var b:=Block.curb(Vector2(rng.randf_range(-4582,4582),rng.randf_range(-4582,4582)),3.1,true)
		if not route_audit(a,b): far_misses+=1
	print("Far routes 120, bad ",far_misses," elapsed ms ",float(Time.get_ticks_usec()-t)/1000.0)
	check(far_misses==0,"all cross-city routes clear")
	var recovery_misses:=0
	for i in range(300):
		var from:=Block.curb(Vector2(rng.randf_range(-4582,4582),rng.randf_range(-4582,4582)),Car.RADIUS,true)
		var goal:=Block.curb(from+Vector2(rng.randf_range(-250,250),rng.randf_range(-250,250)),Car.RADIUS,true)
		var route:=Graph.route(from,goal,true)
		var padded_goal:=Block.curb(goal,Block.PADDING,true)
		if route.is_empty() or route.back().distance_to(padded_goal)>0.001:
			recovery_misses+=1
			continue
		var prev:=from
		for j in route.size():
			# The planner may first move from a physical-width cusp to
			# the 3m planning clearance; later segments are fully padded.
			if not Block.line_clear(prev,route[j],Car.RADIUS-0.025 if j==0 else 2.7,true):
				recovery_misses+=1
				break
			prev=route[j]
	print("Near-curb route recovery 300, bad ",recovery_misses)
	check(recovery_misses==0,"planner recovers valid car-width origin and goal to padded route")
	var boundary_ok:=true
	for side: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var origin:=side*4572.0
		# Orthogonal coordinate 36 is a road centerline, no island obstruction.
		origin+=side.orthogonal()*36.0
		boundary_ok=boundary_ok and is_equal_approx(Block.trace(origin,side,100.0,0.0,true),10.0)
		boundary_ok=boundary_ok and is_equal_approx(Block.trace(origin,side,100.0,3.0,true),7.0)
		boundary_ok=boundary_ok and not Block.line_clear(origin,origin+side*80.0,0.0,true)
		boundary_ok=boundary_ok and Block.line_clear(origin,origin+side*10.0,0.0,true)
		boundary_ok=boundary_ok and Block.trace(origin+side*100.0,-side,100.0,0.0,true)==0.0
	check(boundary_ok,"four perimeter faces clip rays including padding, allow exact edge, reject outside origin")
	check(absf(Block.trace(Vector2(4572,4572),Vector2(1,1).normalized(),100.0,0.0,true)-sqrt(200.0))<0.01,"diagonal corner ray clips at perimeter")
	check(Block.curb(Vector2(9000,9000),3.0,true).distance_to(Vector2(4579,4579))<0.001,"outlying car projects inside perimeter")
	Metro.enabled=false
	check(Block.boundary()==Block.LIMIT and Block.view_distance(Vector2(-36,0),Vector2.LEFT,45.0)==10.0,"classic boundary and single-island ray unchanged")
	print(checks," metro navigation checks, ",failed," failures")
	quit(1 if failed else 0)
