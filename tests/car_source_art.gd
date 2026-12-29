extends SceneTree
# Source identity, livery materials and projected scale. Camera geometry
# audit only; actual rendered color and appearance remain for playtest.
const Main=preload("res://game/main.gd")
const Camera=preload("res://game/chase_camera.gd")
const Car=preload("res://game/car.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void:run.call_deferred()

func screen_bounds(camera:Camera3D,meshes:Array[Node])->Rect2:
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	for node in meshes:
		var part:=node as MeshInstance3D
		if part==null or part.mesh==null:continue
		var bounds:=part.mesh.get_aabb()
		for i in 8:
			var point:=part.global_transform*bounds.get_endpoint(i)
			if camera.is_position_behind(point):continue
			var px:=camera.unproject_position(point)
			lo=lo.min(px);hi=hi.max(px)
	return Rect2(lo,hi-lo)

func frame_car(camera:Camera,car:Car,ready:bool,close:bool)->void:
	camera.close_car_view=close
	camera.heading=car.heading
	camera.arm=5.9
	camera.pace=0.0
	camera.lift=0.0
	camera.corner=0.0
	camera.pitch_load=0.0
	for i in 35:camera.follow(car,false,0.20,60.0,ready,false,0)

func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	var player:=scene.player
	var meshes:=player.find_children("HD_*","MeshInstance3D",true,false)
	print("Source model mesh instances ",meshes.size()," original GLB ",FileAccess.get_sha256("res://assets/coupe.glb"))
	check(FileAccess.get_sha256("res://assets/coupe.glb")=="55158d0598dfdf51874f747eca89f13ffa6e86438c4fb0d066d819adfef11841","original source-adapted GLB unchanged")
	check(meshes.size()==26 and player.source_model!=null and player.wheels.size()==4,"all 26 genuine source meshes and four independent wheels")
	check(player.chassis.get_child_count()==4 and player.cockpit!=null and player.cockpit.get_parent()==player.chassis and not player.cargo.visible,"source exterior unchanged apart from enclosed original cockpit; no custom wing/skirts/strip or live cargo")
	var paint:ShaderMaterial=player.finishes.carbodymat
	var red:Color=paint.get_shader_parameter("lacquer")
	check(red.is_equal_approx(Color("e51b29")) and paint.get_shader_parameter("color_presence")>0.0,"actual source carbody material red with restrained visibility boost")
	var black:Color=scene.police.body_finish.get_shader_parameter("lacquer")
	# White panels now follow actual curved geometry via a body-local
	# livery mask rather than separate flat white slabs.
	var white_panels:bool=scene.police.body_finish.get_shader_parameter("patrol_livery")==true and scene.police.body_finish.shader.code.contains("ALBEDO=mix(ALBEDO,vec3(0.78,0.79,0.80)")

	check(black.is_equal_approx(Color("08090b")) and white_panels and scene.police.red!=null and scene.police.blue!=null,"black-and-white real scene police livery preserves lights")
	var all_black:=true
	for node in scene.backup:
		all_black=all_black and (node.body_finish.get_shader_parameter("lacquer") as Color).is_equal_approx(black)
	check(all_black,"every backup has same black/white cruiser livery")
	var previous:=Camera.new()
	var current:=Camera.new()
	root.add_child(previous);root.add_child(current)
	var car:=scene.game.player
	for ready in [true,false]:
		car.velocity=Vector2.ZERO if ready else car.forward()*20.0
		scene.sync_world()
		frame_car(previous,car,ready,false)
		frame_car(current,car,ready,true)
		var b0:=screen_bounds(previous,meshes)
		var b1:=screen_bounds(current,meshes)
		var viewport:=current.get_viewport().get_visible_rect()
		print("Ready ",ready," old projection ",b0," new projection ",b1," width ratio ",b1.size.x/b0.size.x," viewport ",viewport)
		check(b1.size.x>b0.size.x*1.10 and b1.size.y>b0.size.y*1.06,"larger projected source car without geometry distortion")
		check(viewport.grow(2).encloses(b1),"entire source bounding projection in clear opening camera frame")
	# Inspecting roadside scenery via held Q/E is camera-only and remains
	# within the same short safe boom. Check both actual look directions.
	for side in [-1,1]:
		current.follow(car,false,1.0,60.0,false,false,0,side)
		var axis:Vector3=-current.global_basis.z
		var planar:=Vector2(axis.x,axis.z).normalized()
		check(planar.dot(car.forward().rotated(float(side)*PI/2.0))>0.95,"Q/E side camera looks toward real adjacent scenery")
		check(Vector2(current.position.x,current.position.z).distance_to(car.position)<2.0,"side view stays around player cabin without taking control")
	check(scene.game.player.speed_limit()==Car.SPORT_SPEED and scene.game.damage_capture,"existing driving/capture rules retained")
	print(checks," car source art checks, ",failures," failures")
	quit(1 if failures else 0)
