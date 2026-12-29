extends SceneTree

const Run = preload("res://game/run.gd")
const Car = preload("res://game/car.gd")
const Block = preload("res://game/block.gd")
const Camera = preload("res://game/chase_camera.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",why)

func run() -> void:
	var g := Run.new(true,true)
	g.started = true
	g.player.position = Vector2(36,0)
	g.player.heading = PI/2
	g.player.velocity = g.player.forward()*16.0
	for i in range(30):
		g.step(1.0,0.8,true,1.0/60.0)
	check(g.drift_chain > 0.0 and g.drift_points == 0.0,"controlled slip starts unbanked chain")
	var earned := g.drift_chain
	g.player.velocity = Vector2.ZERO
	for i in range(40):
		g.step(0.0,0.0,false,1.0/60.0)
	check(g.drift_points >= earned and g.best_chain >= earned and g.drift_chain == 0.0,"clear release banks chain once")
	var banked := g.drift_points
	for i in range(30):
		g.step(0.0,0.0,false,1.0/60.0)
	check(g.drift_points == banked,"idle does not farm points")
	g.drift_chain = 17.0
	g.chain_grace = 0.55
	g.player.impact = 1.0
	g.step(0.0,0.0,false,1.0/60.0)
	check(g.drift_chain==0.0 and g.drift_points==banked,"impact forfeits unbanked chain only")
	var fresh := Run.new(true,true)
	check(fresh.drift_points==0.0 and fresh.best_chain==0.0,"restart clears session score")

	var camera := Camera.new()
	root.add_child(camera)
	var samples := 0
	var obstructed := 0
	var outside := 0
	var roof_conflicts := 0
	# Test numerous actual curb-constrained poses, not only the scripted lap.
	for x in [-116.0,-108.0,-46.5,-36.0,-27.3,0.0,27.3,36.0,46.5,108.0,116.0]:
		for z in [-116.0,-108.0,-46.5,-36.0,-27.3,0.0,27.3,36.0,46.5,108.0,116.0]:
			var point := Vector2(x,z)
			if Block.curb(point,Car.RADIUS,true).distance_to(point)>0.01:
				continue
			for a in range(16):
				var car := Car.new()
				car.district = true
				car.position = point
				car.heading = a*TAU/16.0
				car.velocity = car.forward()*26.0
				car.resolve_curbs()
				camera.heading = car.heading
				camera.arm = 5.9
				camera.lift = 2.0
				camera.follow(car,false,1.0,3.0,false)
				var p := Vector2(camera.position.x,camera.position.z)
				samples += 1
				if not Block.line_clear(car.position,p,0.0,true): obstructed += 1
				if absf(p.x)>117.301 or absf(p.y)>117.301: outside += 1
				if camera.position.y>=10.6: roof_conflicts += 1
	check(samples>1000,"broad perimeter and junction poses sampled")
	check(obstructed==0,"no building footprint camera intersections")
	check(outside==0,"camera stays within perimeter")
	check(roof_conflicts==0,"camera height stays below elevated deck beams")
	camera.queue_free()
	print("%d continuation checks, %d failures; %d sampled poses, %d obstructed, %d outside, %d overhead conflicts" % [checks,failures,samples,obstructed,outside,roof_conflicts])
	quit(1 if failures else 0)
