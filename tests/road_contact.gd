extends SceneTree
# The shared continuous profile is visual terrain only. Validate actual
# imported player + every live police model, cameras, skid marks and debris,
# and prove that the original 2D arcade simulation remains identical.
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Car=preload("res://game/car.gd")
const Profile=preload("res://game/road_profile.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
var max_support_error:=0.0
var min_camera_clearance:=INF
var min_mark_clearance:=INF
var max_mark_clearance:=-INF
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",why)
func _initialize()->void:run.call_deferred()

func check_vehicle(node,car:Car)->bool:
	if not node.terrain_contact or node.wheels.size()!=4 or node.wheel_contact_points.size()!=4:return false
	var valid:=absf(node.global_position.y-Profile.height(car.position))<0.0002
	valid=valid and Vector2(node.global_position.x,node.global_position.z).distance_to(car.position)<0.0002
	for i in node.wheels.size():
		var contact:Vector3=node.wheel_contact_points[i]
		var projected:Vector2=car.position+node.wheel_anchors[i].rotated(car.heading)
		var expected:=Vector3(projected.x,Profile.height(projected),projected.y)
		var wheel:Node3D=node.wheels[i]
		var support:float=node.wheel_contact_support[i]
		var normal:Vector3=node.wheel_contact_normals[i]
		var touch:=wheel.global_position-normal*support
		var error:=touch.distance_to(expected)
		max_support_error=maxf(max_support_error,error)
		valid=valid and contact.distance_to(expected)<0.0002 and normal.dot(Profile.surface_normal(projected))>0.9999 and error<0.001
	return valid

func check_camera(camera)->bool:
	var valid:=true
	# Conservative near-plane sample wider than the actual near rectangle.
	for x in [-0.16,0.0,0.16]:
		for y in [-0.16,0.0,0.16]:
			var corner:Vector3=camera.global_position+camera.global_basis.x*float(x)+camera.global_basis.y*float(y)-camera.global_basis.z*camera.near
			var clearance:=corner.y-Profile.height(Vector2(corner.x,corner.z))
			min_camera_clearance=minf(min_camera_clearance,clearance)
			valid=valid and clearance>0.45
	for i in range(1,32):
		var point:Vector3=camera.global_position.lerp(camera.aim_at,float(i)/32.0)
		# The aim endpoint itself may intentionally lie on the terrain in map view.
		valid=valid and point.y-Profile.height(Vector2(point.x,point.z))>=-0.01
	return valid

func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	# Historical matched-trajectory survival fixture; new rival has its own test.
	scene.rival_enabled=false
	root.add_child(scene)
	scene.set_process(false);scene.set_physics_process(false)
	var g:=scene.game
	check(scene.plain_asphalt and g.player.arcade_dry_fx and not g.player.realistic_dry,"actual default preserves exact arcade steering selection")
	var tire:ShaderMaterial=scene.player.finishes["tiremat"]
	check(tire.get_shader_parameter("rolling_surface")==true and tire.shader.code.contains("rolling_height(world.xz)"),"actual tire contact shader uses terrain rather than clipping all vertices to world y=0")
	var all_models:=check_vehicle(scene.player,g.player) and check_vehicle(scene.police,g.police)
	for i in scene.backup.size():all_models=all_models and check_vehicle(scene.backup[i],g.squad.cars[i+1])
	check(all_models and scene.backup.size()==Run.Squad.PLAIN_MOBILE-1,"all mobile police and real player have actual projected contacts, including culled models")
	var poses:=0
	var wheel_valid:=true
	var body_valid:=true
	var max_grade:=0.0
	var max_suspension_delta:=0.0
	var sample:=Car.new()
	sample.sport=true
	for x in range(-128,129,32):
		for z in range(-128,129,32):
			for angle in [0.0,0.73,1.8,2.7]:
				sample.position=Vector2(x,z)
				sample.heading=float(angle)
				sample.velocity=sample.forward()*23.0
				sample.body_pitch=0.0;sample.body_roll=0.0;sample.compression=0.0
				for node in [scene.player,scene.police]:
					node.sync_ground_pose(sample)
					wheel_valid=wheel_valid and check_vehicle(node,sample)
					max_grade=maxf(max_grade,node.chassis_grade.length())
					var highest:=-INF
					var lowest:=INF
					for point in node.wheel_contact_points:
						highest=maxf(highest,point.y);lowest=minf(lowest,point.y)
					max_suspension_delta=maxf(max_suspension_delta,highest-lowest)
					var expected:=Vector3(-node.chassis_grade.x,1,-node.chassis_grade.y).normalized()
					body_valid=body_valid and node.chassis.basis.y.dot(expected)>0.9999
					poses+=1
	check(wheel_valid and max_support_error<0.001 and poses>=600,"independent wheel supports accurately follow analytic grade in hundreds of poses")
	check(body_valid and max_grade>0.05 and max_suspension_delta>0.20,"real variable wheel support height and chassis grade, not decorative camera tilt")
	var cam_valid:=true
	var camera_poses:=0
	for x in range(-140,141,40):
		for z in range(-140,141,40):
			for angle in [0.0,0.7,1.5,2.6,3.7]:
				sample.position=Vector2(x,z);sample.heading=float(angle)
				sample.velocity=sample.forward()*24.0
				for view in [0,1,-1,2,3]:
					# Chase, rear, left, right, capture.
					scene.camera.follow(sample,false,1.0,15.0,false,view==3,1 if view==1 else 0,-1 if view==-1 else (1 if view==2 else 0))
					cam_valid=cam_valid and check_camera(scene.camera)
					camera_poses+=1
				scene.camera.follow(sample,true,1.0,15.0,false,false,0,0)
				cam_valid=cam_valid and check_camera(scene.camera)
				camera_poses+=1
	scene.sync_world()
	scene.portrait_follow(1.0)
	cam_valid=cam_valid and check_camera(scene.camera)
	check(cam_valid and camera_poses>=1000,"chase/rear/side/capture/map and portrait cameras clear terrain and sampled look rays")
	# The same inputs drive an independent unrendered game. Neither road
	# contact nor camera/particle projection can alter the arcade result.
	scene.reset()
	g=scene.game
	var reference:=Run.new(true,false,true,true,true,true,true,true,true,true)
	reference.squad.adaptive_pursuit=true
	var same:=true
	var travel:=0.0
	var previous:=g.player.position
	for tick in 480:
		var throttle:=1.0 if tick<420 else 0.0
		var turn:=0.0 if tick<210 else (0.85 if tick<265 else -0.5 if tick<330 else 0.0)
		var drift:=tick>=210 and tick<265
		scene.step_simulation(throttle,turn,drift,DT)
		reference.step(throttle,turn,drift,DT)
		same=same and g.player.position==reference.player.position and g.player.velocity==reference.player.velocity and g.player.heading==reference.player.heading and g.squad.police_damage==reference.squad.police_damage and g.elapsed==reference.elapsed
		for i in g.squad.mobile_count:
			same=same and g.squad.cars[i].position==reference.squad.cars[i].position and g.squad.cars[i].velocity==reference.squad.cars[i].velocity
		travel+=g.player.position.distance_to(previous);previous=g.player.position
		if g.finished():break
	check(same and travel>60.0,"bit-for-bit unchanged horizontal steering, movement and police simulation with visual terrain")
	var fx=scene.dry_fx
	fx.reset()
	var particles_safe:=true
	var puffs:=0
	var chips:=0
	for i in 180:
		var p:=Vector2(-70.0+float(i)*0.30,46.0+float(i)*0.17)
		fx.tick_sample(p,0.52,Vector2(19,10),0.9,DT,true)
		puffs=maxi(puffs,fx.smoke.size());chips=maxi(chips,fx.debris.size())
		for puff in fx.smoke:
			particles_safe=particles_safe and puff.position.y>=Profile.height(Vector2(puff.position.x,puff.position.z))+fx.CONTACT_HEIGHT-0.0002
		for chip in fx.debris:
			particles_safe=particles_safe and chip.position.y>=Profile.height(Vector2(chip.position.x,chip.position.z))+chip.radius-0.0002 and chip.radius>=0.025 and chip.radius<=0.051
	check(particles_safe and puffs>5 and chips>0,"slip smoke and clearer bounded tire chips spawn/bounce at actual terrain")
	var marks_valid:=true
	for record in fx.mark_records:
		var pose:Transform3D=record.pose
		for x in [-0.5,0.0,0.5]:
			for z in [-0.5,0.0,0.5]:
				var point:=pose*Vector3(x,0,z)
				var above:=point.y-Profile.height(Vector2(point.x,point.z))
				min_mark_clearance=minf(min_mark_clearance,above)
				max_mark_clearance=maxf(max_mark_clearance,above)
				marks_valid=marks_valid and above>0.005 and above<0.035
	check(marks_valid and fx.mark_count>120,"short persistent tire marks follow terrain, clear both corners without floating")
	scene.player.terrain_contact=false
	scene.player.sync_ground_pose(sample)
	check(scene.player.position.y==0.0 and scene.player.chassis_grade==Vector2.ZERO,"legacy opt-out retains flat pose; no accidental terrain applied in city")
	print("Road contact: ",poses," body poses, maximum wheel error ",max_support_error,"m, max contact height difference ",max_suspension_delta,"m, max body slope ",max_grade)
	print(camera_poses," camera samples, minimum near-plane clearance ",min_camera_clearance,"m; marks ",fx.mark_count," min/max offset ",min_mark_clearance," / ",max_mark_clearance,"m; puffs ",puffs," chips ",chips," matched driving ",travel,"m")
	print(checks," road contact checks, ",failures," failures")
	quit(1 if failures else 0)
