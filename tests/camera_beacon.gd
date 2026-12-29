extends SceneTree

const Camera = preload("res://game/chase_camera.gd")
const Beacon = preload("res://art/beacon.gd")
const Car = preload("res://game/car.gd")
const Block = preload("res://game/block.gd")
const Run = preload("res://game/run.gd")
const Pursuit = preload("res://ai/pursuit.gd")
var checks := 0
var failed := 0
var poses := 0
var clipped := 0
var bad_aim := 0
var high := 0
var capture_samples := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,what: String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func safe(p: Vector3) -> bool:
	if not p.is_finite(): return false
	var planar := Vector2(p.x,p.z)
	return Block.curb(planar,0.0,true).distance_to(planar)<0.001

func inspect(camera: Camera, capture: bool) -> void:
	poses+=1
	var p := camera.global_position
	var h := tan(deg_to_rad(camera.fov*0.5))*camera.near
	var w := h*16.0/9.0
	var b := camera.global_transform.basis
	var front := p-b.z*camera.near
	var clear := safe(p)
	for side_x in [-1.0,1.0]:
		for side_y in [-1.0,1.0]:
			clear=clear and safe(front+b.x*w*side_x+b.y*h*side_y)
	if not clear: clipped+=1
	if not safe(camera.aim_at): bad_aim+=1
	if capture:
		capture_samples+=1
		if p.y>=5.1: high+=1

func run() -> void:
	var camera := Camera.new()
	root.add_child(camera)
	for x in [-116.8,-108.0,-46.8,-36.0,-27.2,0.0,27.2,36.0,46.8,108.0,116.8]:
		for z in [-116.8,-108.0,-46.8,-36.0,-27.2,0.0,27.2,36.0,46.8,108.0,116.8]:
			var point := Vector2(x,z)
			if Block.curb(point,Car.RADIUS,true).distance_to(point)>0.01: continue
			for i in range(16):
				var car := Car.new()
				car.district=true
				car.position=point
				car.heading=i*TAU/16.0
				car.velocity=car.forward()*26.0
				car.resolve_curbs()
				camera.heading=car.heading+PI/4.0
				camera.arm=5.9
				camera.lift=2.0
				camera.follow(car,false,0.13,3.0,false,false,0)
				inspect(camera,false)
				camera.follow(car,false,0.13,3.0,false,false,1)
				inspect(camera,false)
				car.velocity=Vector2.ZERO
				car.impact=1.0
				for frame in range(12):
					camera.follow(car,false,0.13,3.0,false,true,0)
					inspect(camera,true)
	check(poses>10000,"broad rear and capture transition samples")
	check(clipped==0,"camera centers and 16:9 near-plane corners avoid building and boundary footprints")
	check(bad_aim==0,"aim points remain outside blocked footprints")
	check(high==0,"capture camera stays below 5.1m rather than flying overhead")
	print("Camera poses %d and capture transition samples %d; blocked camera %d, blocked aim %d, above capture cap %d" % [poses,capture_samples,clipped,bad_aim,high])
	var beacon := Beacon.new()
	root.add_child(beacon)
	var game := Run.new(true,true,true)
	game.stage=Run.RETURN
	game.player.position=Run.SAFEHOUSE+Vector2(25.0,0)
	beacon.sync(game)
	camera.position=Vector3(game.player.position.x,3,game.player.position.y)
	beacon.update_label(game,camera,false)
	check(beacon.signboard.visible,"far safehouse label visible")
	check(beacon.signboard.top_level and beacon.signboard.global_basis.get_scale().is_equal_approx(Vector3.ONE),"label does not inherit non-uniform radius scale")
	check(beacon.signboard.pixel_size/camera.global_position.distance_to(beacon.signboard.global_position)<=0.000681,"angular scale bound")
	game.player.position=Run.SAFEHOUSE+Vector2(Run.DROP_RADIUS+1.0,0)
	beacon.sync(game)
	beacon.update_label(game,camera,false)
	check(not beacon.signboard.visible and beacon.visible,"close label hides, ring remains visible")
	game.player.position=Run.SAFEHOUSE+Vector2(30.0,0)
	beacon.sync(game)
	beacon.update_label(game,camera,true)
	check(not beacon.signboard.visible,"overview hides world label")
	game.pursuit.state=Pursuit.CAUGHT
	beacon.sync(game)
	beacon.update_label(game,camera,false)
	check(not beacon.visible and not beacon.signboard.visible,"finished mission hides marker")
	print("%d camera/beacon checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
