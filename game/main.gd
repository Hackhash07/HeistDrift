extends Node3D

const Run = preload("res://game/run.gd")
const City = preload("res://art/city.gd")
const Vehicle = preload("res://art/vehicle.gd")
const DebugRoute = preload("res://art/debug_route.gd")
const TireMarks = preload("res://art/tire_marks.gd")
const Hud = preload("res://game/hud.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const Touch = preload("res://game/chase_touch.gd")

var game := Run.new()
var city := City.new()
var player := preload("res://art/coupe.gd").new()
var rival_visual:Node3D
var rival_enabled:=not OS.get_cmdline_user_args().has("--survival")
var police := Vehicle.new()
var backup: Array[Node3D] = []
var commuters: Array[Node3D]=[]
var expanded := true
var road_only := not OS.get_cmdline_user_args().has("--legacy-city")
const Metro = preload("res://game/metro.gd")
const Block = preload("res://game/block.gd")
var plain_asphalt := road_only and not OS.get_cmdline_user_args().has("--golden-highway")
var hard_mode := true
var path_view := DebugRoute.new()
var camera := preload("res://game/chase_camera.gd").new()
var beacon := preload("res://art/beacon.gd").new()
var spray := preload("res://art/spray.gd").new()
var marks := TireMarks.new()
var sound := preload("res://game/sound.gd").new()
var hud := Hud.new()
var rain := ColorRect.new()
var dry_fx:Node3D
var crash_fx:Node3D
var touch:Touch
var portrait_camera_active:=false
# Optional optical effect only on desktop, off by default in WebGL.
# Clear centre/HUD and bounded 3-sample screen pass, no physics changes.
var lens_effect:ColorRect
var lens_requested:=OS.get_cmdline_user_args().has("--cinematic") and not OS.has_feature("web")

var web_resize_left:=0.0
var world_sync_pending:=false
var patrol_batch:MultiMeshInstance3D
var patrol_detail_batch:Node3D
var close_patrol_poses:Array[Transform3D]=[]
var batch_count:=0
var batch_poses:Array[Transform3D]=[]
var wreck_near_pool:Array[Node3D]=[]
var wreck_batch:MultiMeshInstance3D
var wreck_material:ShaderMaterial
const PLAIN_RENDER_RANGE:=340.0 # rival only
const Profile=preload("res://game/road_profile.gd")
const PatrolLOD=preload("res://art/patrol_lod.gd")
const POLICE_RENDER_RANGE:=PatrolLOD.CULL_RANGE
var initialize_supports:=false



func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("web"):
		get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		get_window().content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
		scale_web_window()
	city.expanded=expanded
	city.road_only=road_only
	city.plain_asphalt=plain_asphalt
	Block.unbounded=plain_asphalt
	city.outside.drone_preview_enabled=not road_only and expanded and OS.get_cmdline_user_args().has("--drone-city-preview")
	Metro.enabled=expanded
	add_child(city)
	add_child(beacon)
	add_child(player)
	player.build(false)
	player.terrain_contact=plain_asphalt
	if not road_only: player.add_child(spray)
	if road_only:
		spray.free()
		spray=null
		for finish in player.finishes.values():
			if finish is ShaderMaterial: finish.set_shader_parameter("daylight",true)
		if plain_asphalt:
			player.enable_dry_art()
			dry_fx=preload("res://art/dry_tire_effects.gd").new()
			add_child(dry_fx)
			dry_fx.configure_from_wheels(player.wheels)
			dry_fx.terrain_contact=true
			crash_fx=preload("res://art/patrol_crash_fx.gd").new()
			add_child(crash_fx)
	if plain_asphalt and rival_enabled:
		rival_visual=preload("res://art/coupe.gd").new()
		add_child(rival_visual)
		rival_visual.name="BlueFerrari"
		rival_visual.build(false)
		rival_visual.terrain_contact=true
		rival_visual.enable_dry_art()
		for finish in rival_visual.finishes.values():
			if finish is ShaderMaterial and finish.shader!=preload("res://art/dry_rubber.gdshader"):finish.set_shader_parameter("daylight",true)
		rival_visual.finishes["carbodymat"].set_shader_parameter("lacquer",Color("135ce5"))
		rival_visual.cargo.hide()
	add_child(police)
	police.build(true)
	police.terrain_contact=plain_asphalt
	if plain_asphalt:police.configure_distance_detail()
	if road_only: police.body_finish.set_shader_parameter("daylight",true)

	if expanded and not road_only:
		for i in Run.Traffic.COUNT:
			var civilian:=preload("res://art/commuter.gd").new()
			add_child(civilian)
			civilian.build(i)
			commuters.append(civilian)
	add_child(marks)
	add_child(path_view)
	camera.far = 480.0
	camera.terrain_contact=plain_asphalt
	add_child(camera)
	camera.make_current()
	add_child(sound)
	add_child(rain)
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not road_only:
		var rain_mat := ShaderMaterial.new()
		rain_mat.shader = preload("res://art/rain.gdshader")
		rain.material = rain_mat
	else:
		rain.hide()
	if plain_asphalt:
		lens_effect=ColorRect.new()
		lens_effect.name="CinematicLens"
		lens_effect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		lens_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var lens_material:=ShaderMaterial.new()
		lens_material.shader=preload("res://art/cinematic_lens.gdshader")
		lens_effect.material=lens_material
		lens_effect.hide()
		add_child(lens_effect)
		lens_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hud)
	hud.follow_camera=camera
	hud.drone_preview=not road_only and city.outside.drone_preview_enabled
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	touch=Touch.new()
	add_child(touch)
	touch.restart_requested.connect(func():reset(game.mission,game.damage_capture))
	touch.mode_changed.connect(apply_touch_layout)
	get_viewport().size_changed.connect(refresh_touch_layout)
	refresh_touch_layout()
	if OS.has_feature("web") and plain_asphalt:setup_patrol_batch()
	reset()


func reset(mission := false, damage_rule := true) -> void:
	if not game.mission: hud.best_survival = maxf(hud.best_survival,game.elapsed)
	marks.reset()
	hud.reset_performance()
	if dry_fx!=null: dry_fx.reset()
	if crash_fx!=null:
		crash_fx.bursts.clear()
	if touch!=null:
		touch.clear_holds()
		touch.set_round_finished(false)
	portrait_camera_active=false
	camera.reset_cinematic_motion()
	if lens_effect!=null:lens_effect.hide()
	game = Run.new(true, mission,hard_mode,expanded,true,damage_rule,road_only,plain_asphalt,true,true)
	if game.squad!=null:game.squad.adaptive_pursuit=true
	if plain_asphalt and rival_enabled:game.enable_rival()
	hud.game = game
	ensure_police_pool()
	initialize_supports=true
	sync_world()
	world_sync_pending=false
	path_view.visible = hud.debug_on and game.stage == Run.HUNT
	update_camera(1.0)


func ensure_police_pool()->void:
	# Render actors match the actual simulation fleet, not a historical
	# hard-coded 19 backups. Legacy city and compact modes remain exact.
	var wanted:=game.squad.cars.size()-1 if game.squad!=null else 0
	while backup.size()<wanted:
		var unit:=Vehicle.new()
		add_child(unit)
		unit.build(true)
		unit.terrain_contact=plain_asphalt
		if plain_asphalt:unit.configure_distance_detail()
		if road_only:unit.body_finish.set_shader_parameter("daylight",true)
		unit.visible=false
		backup.append(unit)
	while backup.size()>wanted:
		var old:Node3D=backup.pop_back()
		remove_child(old);old.queue_free()


func scale_web_window()->void:
	if not OS.has_feature("web"):return
	var value:Variant=JavaScriptBridge.eval("JSON.stringify([window.innerWidth,window.innerHeight])",true)
	if not value is String:return
	var css:Variant=JSON.parse_string(value)
	if not css is Array or css.size()!=2:return
	var logical:=Vector2i(maxi(280,int(css[0])),maxi(260,int(css[1])))
	if get_window().content_scale_size!=logical:get_window().content_scale_size=logical


func refresh_touch_layout()->void:
	if touch==null:return
	if OS.has_feature("web"):scale_web_window()
	touch.configure(get_viewport().get_visible_rect().size)
	apply_touch_layout()


func apply_touch_layout()->void:
	if touch==null:return
	var view:=get_viewport().get_visible_rect().size
	if view.x<1 or view.y<1:return
	hud.mobile_mode=touch.touch_mode
	if plain_asphalt:
		city.configure_daylight_quality(hud.mobile_mode)
	hud.position=Vector2.ZERO
	if hud.mobile_mode:
		hud.scale=Vector2.ONE
		hud.size=view
	else:
		# Keep every original desktop HUD coordinate and control in its
		# 1920×1080 design space, regardless of CSS canvas dimensions.
		hud.size=Vector2(1920,1080)
		hud.scale=view/Vector2(1920,1080)
	camera.keep_aspect=Camera3D.KEEP_WIDTH if hud.mobile_mode and view.y>view.x else Camera3D.KEEP_HEIGHT
	portrait_camera_active=false
	hud.queue_redraw()


func toggle_sound()->void:
	sound.muted=not sound.muted
	hud.muted=sound.muted


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_R:
			reset(game.mission,game.damage_capture)
		KEY_4:
			if expanded and not road_only:
				city.outside.set_drone_preview(not city.outside.drone_preview_enabled)
				hud.drone_preview=city.outside.drone_preview_enabled
		KEY_F6, KEY_V:
			lens_requested=not lens_requested
			update_lens()
		KEY_F7, KEY_P:
			hud.perf_overlay=not hud.perf_overlay
			hud.reset_performance()
		KEY_F3:
			hud.debug_on = not hud.debug_on
			path_view.visible = hud.debug_on and game.stage == Run.HUNT
		KEY_TAB:
			hud.overview = not hud.overview
		KEY_Z:
			if hud.overview and Metro.enabled and not plain_asphalt: hud.metro_atlas=not hud.metro_atlas
		KEY_M:
			toggle_sound()
		KEY_ESCAPE:
			shutdown()


func held(key: Key, arrow: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) or Input.is_key_pressed(arrow) else 0.0


func _physics_process(dt: float) -> void:
	var throttle := held(KEY_W, KEY_UP) - held(KEY_S, KEY_DOWN)
	var steer := held(KEY_D, KEY_RIGHT) - held(KEY_A, KEY_LEFT)
	var handbrake:=Input.is_key_pressed(KEY_SPACE)
	if touch!=null and touch.touch_mode:
		var state:=touch.state()
		# The phone brake stops the car without selecting reverse.
		var touch_throttle:=float(state.throttle)
		if touch_throttle<0.0 and game.player.velocity.dot(game.player.forward())<=0.15:
			touch_throttle=0.0
		throttle=clampf(throttle+touch_throttle,-1.0,1.0)
		steer=clampf(steer+float(state.turn),-1.0,1.0)
		touch.set_round_finished(game.finished(),Hud.mobile_result_rect(get_viewport().get_visible_rect().size) if game.finished() else Rect2())
	step_simulation(throttle,steer,handbrake,dt,OS.has_feature("web"))


func step_simulation(throttle:float,steer:float,handbrake:bool,dt:float,defer_visuals:bool=false)->void:
	if game.metro: game.squad.occluded_dispatch_allowed = not road_only and not hud.overview
	game.step(throttle, steer, handbrake, dt)
	if crash_fx!=null and game.squad!=null:
		for event in game.squad.crashes.take_events():crash_fx.trigger(event.position)
	# Physics may run several times before a browser can draw a frame.
	# Synchronize the scene once with the latest state when rendering.
	if defer_visuals:world_sync_pending=true
	else:sync_world()
	if dry_fx!=null: dry_fx.tick(game.player,dt,game.started and not game.finished())


# Draw the existing distant cruiser mesh with the same material and world
# transforms in one instanced draw. Close models and all simulation stay
# independent. Individual nodes retain their poses for LOD transitions.
func setup_patrol_batch()->void:
	if patrol_batch!=null or police.distant==null:return
	patrol_batch=MultiMeshInstance3D.new()
	patrol_batch.name="DistantPatrolBatch"
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.mesh=police.distant.mesh
	instances.instance_count=Run.Squad.PLAIN_MOBILE
	instances.visible_instance_count=0
	patrol_batch.multimesh=instances
	patrol_batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances are world-space and may be anywhere on the open road.
	patrol_batch.custom_aabb=AABB(Vector3(-1000000,-1000,-1000000),Vector3(2000000,2000,2000000))
	add_child(patrol_batch)
	setup_patrol_detail_batch()

func setup_patrol_detail_batch()->void:
	if patrol_detail_batch!=null:return
	patrol_detail_batch=preload("res://art/patrol_detail_batch.gd").new()
	add_child(patrol_detail_batch)
	patrol_detail_batch.setup(Vehicle.police_box_sources,Run.Squad.PLAIN_MOBILE)

func sync_patrol_detail_batch()->void:
	if patrol_detail_batch==null:return
	close_patrol_poses.clear()
	if police.visible and police.chassis.visible:
		police.enable_box_batch()
		close_patrol_poses.append(police.chassis.global_transform)
	for node in backup:
		if node.visible and node.chassis.visible:
			node.enable_box_batch()
			close_patrol_poses.append(node.chassis.global_transform)
	patrol_detail_batch.sync_poses(close_patrol_poses)

func sync_patrol_batch()->void:
	if patrol_batch==null:return
	var instances:=patrol_batch.multimesh
	var count:=0
	batch_poses.clear()
	# Nodes keep their visible flags for the existing LOD hysteresis.
	if police.distant!=null:
		if police.distant.layers!=0:police.distant.layers=0
		if police.visible and police.distant.visible:
			var pose:=distant_patrol_pose(game.police)
			batch_poses.append(pose)
			instances.set_instance_transform(count,pose)
			count+=1
	for i in backup.size():
		var node=backup[i]
		if node.distant==null:continue
		if node.distant.layers!=0:node.distant.layers=0
		if node.visible and node.distant.visible and count<instances.instance_count:
			var pose:=distant_patrol_pose(game.squad.cars[i+1])
			batch_poses.append(pose)
			instances.set_instance_transform(count,pose)
			count+=1
	instances.visible_instance_count=count
	batch_count=count

# The batched mesh lives in world space. Calculate the same transform as
# Vehicle.sync_patrol without updating a hidden scene-tree hierarchy.
func distant_patrol_pose(car)->Transform3D:
	var p:Vector2=car.position
	var heading:float=car.heading
	var basis:=Basis(Vector3.UP,-heading)*Vehicle.ground_basis(Profile.gradient(p).rotated(-heading))
	return Transform3D(basis,Vector3(p.x,Profile.height(p),p.y))

# Persistent wrecks have their own visual pool. Close wrecks retain the
# detailed cruiser geometry and damage; distant wrecks share one draw.
func setup_wreck_batch()->void:
	if wreck_batch!=null:return
	wreck_material=ShaderMaterial.new()
	wreck_material.shader=preload("res://art/patrol_distance.gdshader")
	wreck_material.set_shader_parameter("wrecked",true)
	wreck_batch=MultiMeshInstance3D.new()
	wreck_batch.name="PersistentDistantWrecks"
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=police.distant.mesh
	mm.instance_count=32
	mm.visible_instance_count=0
	wreck_batch.multimesh=mm
	wreck_batch.material_override=wreck_material
	wreck_batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wreck_batch.custom_aabb=AABB(Vector3(-1000000,-1000,-1000000),Vector3(2000000,2000,2000000))
	add_child(wreck_batch)

func new_wreck_visual()->Node3D:
	var node:=Vehicle.new()
	add_child(node)
	node.build(true)
	node.terrain_contact=true
	node.body_finish.set_shader_parameter("daylight",true)
	node.body_finish.set_shader_parameter("wrecked",true)
	node.bar_blue.albedo_color=Color("28282a")
	node.bar_red.albedo_color=Color("28282a")
	node.visible=false
	wreck_near_pool.append(node)
	return node

func sync_wreck_visuals()->void:
	var units:Array=[]
	if plain_asphalt and game.squad!=null:
		var crashes=game.squad.crashes
		for index in crashes.wrecks:
			var unit=game.squad.cars[index]
			if unit.position.distance_squared_to(game.player.position)<POLICE_RENDER_RANGE*POLICE_RENDER_RANGE:
				units.append(unit)
		units.append_array(crashes.nearby_wrecks(game.player.position,POLICE_RENDER_RANGE))
	var near_count:=0
	var far_poses:Array[Transform3D]=[]
	for unit in units:
		var distance:float=unit.position.distance_to(game.player.position)
		if distance<47.0:
			var node= wreck_near_pool[near_count] if near_count<wreck_near_pool.size() else new_wreck_visual()
			node.visible=true
			node.sync(unit,0.0)
			node.blue.light_energy=0.0;node.red.light_energy=0.0
			node.bar_blue.emission_energy_multiplier=0.0
			node.bar_red.emission_energy_multiplier=0.0
			near_count+=1
		else:
			var p:Vector2=unit.position
			var basis:=Basis(Vector3.UP,-unit.heading)*Vehicle.ground_basis(Profile.gradient(p).rotated(-unit.heading))
			far_poses.append(Transform3D(basis,Vector3(p.x,Profile.height(p),p.y)))
	for i in range(near_count,wreck_near_pool.size()):wreck_near_pool[i].visible=false
	if far_poses.is_empty():
		if wreck_batch!=null:wreck_batch.multimesh.visible_instance_count=0
		return
	setup_wreck_batch()
	var mm:=wreck_batch.multimesh
	if far_poses.size()>mm.instance_count:
		var capacity:=mm.instance_count
		while capacity<far_poses.size():capacity*=2
		mm.instance_count=capacity
	for i in far_poses.size():mm.set_instance_transform(i,far_poses[i])
	mm.visible_instance_count=far_poses.size()

# Only rendering state is changed; no driving/dispatch changes.
func sync_plain_patrol(node:Node3D,car,pulse:float,cutoff:float)->void:
	var threshold:=cutoff-5.0 if node.distant.visible else cutoff+5.0
	var far_away:bool=car.position.distance_squared_to(game.player.position)>threshold*threshold
	if far_away and patrol_batch!=null:
		# The batch supplies the world transform for distant cars. Keep the
		# original nodes ready for the next close transition.
		if not node.distant.visible:
			node.distant.visible=true
			node.chassis.visible=false
			for wheel in node.wheels:wheel.visible=false
			node.blue.light_energy=0.0
			node.red.light_energy=0.0
		node.previous=car.position
		node.previous_heading=car.heading
		return
	if initialize_supports and far_away:node.sync_ground_pose(car)
	node.sync_patrol(car,pulse,far_away)

func sync_world() -> void:
	if expanded:
		if road_only:
			if not plain_asphalt: city.open_road_scene.around(game.player.position)
		else:
			city.outside.around(game.player.position)
			city.environment_pack.around(game.player.position)
		city.update_road_surface(game.player.position)
		if plain_asphalt:
			var car:=game.player
			city.road.set_shader_parameter("chassis",Vector4(car.position.x,car.position.y,car.forward().x,car.forward().y))
	for i in commuters.size():
		commuters[i].visible=game.metro
		if game.metro: commuters[i].sync(game.traffic.cars[i])
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018)
	if not game.finished() and not plain_asphalt:
		marks.record(game.player)
	beacon.sync(game)
	player.cargo.visible = game.mission and game.stage != Run.PICKUP
	police.visible = game.stage == Run.HUNT or (game.hard_mode and game.stage==Run.RETURN)
	if plain_asphalt:police.visible=police.visible and not game.squad.crashes.wrecks.has(0) and game.police.position.distance_squared_to(game.player.position)<POLICE_RENDER_RANGE*POLICE_RENDER_RANGE
	player.sync(game.player, pulse)
	if rival_visual!=null:
		rival_visual.visible=game.rival!=null and game.rival.gap(game.player)<PLAIN_RENDER_RANGE
		if rival_visual.visible:rival_visual.sync(game.rival.car,pulse)
	if not road_only: spray.emit_slip(game.player.sliding and not game.finished(),game.player.velocity.length(),game.player.wet_road,game.player.surface_grip)
	var web_budget:=OS.has_feature("web") or RenderingServer.get_current_rendering_method()=="gl_compatibility"
	var cutoff:=42.0 if hud.mobile_mode else (52.0 if web_budget else 70.0)
	# Primary cruiser uses the same near/far geometry as all backups.
	if plain_asphalt:
		if police.visible:
			sync_plain_patrol(police,game.police,pulse,cutoff)
		elif initialize_supports:police.sync_ground_pose(game.police)
	else:police.sync(game.police,pulse)
	if game.stage!=Run.HUNT or (plain_asphalt and game.police.position.distance_squared_to(game.player.position)>55.0*55.0):
		police.blue.light_energy = 0.0
		police.red.light_energy = 0.0
	for i in backup.size():
		var node = backup[i]
		var show := game.hard_mode and (game.stage==Run.HUNT or game.stage==Run.RETURN) and game.squad.active[i+1]
		var render_range := POLICE_RENDER_RANGE if plain_asphalt else (430.0 if game.metro and not game.mission else 210.0)
		node.visible = show and (not plain_asphalt or not game.squad.crashes.wrecks.has(i+1)) and game.squad.cars[i+1].position.distance_squared_to(game.player.position)<render_range*render_range
		var pose := Vector4(100000,100000,1,0)
		if node.visible:
			var car = game.squad.cars[i+1]
			var phase:=0.5+0.49*sin(game.elapsed*18.0+i*2.4) if plain_asphalt else (1.0-pulse if i==0 else pulse)
			if plain_asphalt:
				sync_plain_patrol(node,car,phase,cutoff)
			else:node.sync(car,phase)
			pose = Vector4(car.position.x,car.position.y,car.forward().x,car.forward().y)
			if game.stage!=Run.HUNT or (plain_asphalt and car.position.distance_squared_to(game.player.position)>55.0*55.0):
				node.blue.light_energy = 0.0
				node.red.light_energy = 0.0
		elif plain_asphalt and initialize_supports:
			# Establish every support pose on reset. Hidden units still
			# simulate but only rebuild a visual pose on re-entry.
			node.sync_ground_pose(game.squad.cars[i+1])
		if i<3 and not game.metro and not road_only: city.road.set_shader_parameter("patrol_%d" % (i+1),pose)
	initialize_supports=false
	if patrol_batch!=null:
		sync_patrol_batch()
		sync_patrol_detail_batch()
	if plain_asphalt:sync_wreck_visuals()
	if not road_only:
		for car in [game.player, game.police]:
			var param := "runner" if car == game.player else "patrol"
			var p: Vector2 = car.position
			if car == game.police and not police.visible:
				p = Vector2(100000,100000)
			city.road.set_shader_parameter(param, Vector4(p.x, p.y, car.forward().x, car.forward().y))
		if game.metro:
			# Four closest active police feed the wet-road light/shadow shader;
			# no illusion of a distant or inactive unit at an in-map sentinel.
			var closest:Array[Dictionary]=[]
			if game.stage==Run.HUNT or game.stage==Run.RETURN:
				for i in game.squad.cars.size():
					if game.squad.active[i]:
						var unit=game.squad.cars[i]
						closest.append({"car":unit,"distance":unit.position.distance_squared_to(game.player.position)})
			closest.sort_custom(func(a,b):return a.distance<b.distance)
			for n in 4:
				var at:=Vector4(100000,100000,1,0)
				if n<closest.size() and closest[n].distance<3600.0:
					var c=closest[n].car
					at=Vector4(c.position.x,c.position.y,c.forward().x,c.forward().y)
				city.road.set_shader_parameter("patrol" if n==0 else "patrol_%d" % n,at)
		city.road.set_shader_parameter("pulse", pulse)
		city.road.set_shader_parameter("alert",game.stage==Run.HUNT)
		rain.material.set_shader_parameter("pace",clampf(game.player.velocity.length()/game.player.speed_limit(),0,1))
	path_view.visible = hud.debug_on and game.stage == Run.HUNT
	if path_view.visible:
		path_view.update_path(game)


func _process(dt: float) -> void:
	if world_sync_pending:
		world_sync_pending=false
		sync_world()
	if OS.has_feature("web"):
		web_resize_left-=dt
		if web_resize_left<=0.0:
			web_resize_left=0.40
			scale_web_window()
	sound.sync(game,dt)
	city.update_atmosphere(game.player.position,dt)
	update_camera(1.0 - exp(-dt * 8.5))
	update_lens()


func update_lens()->void:
	if lens_effect==null:return
	var car:=game.player
	var speed:=car.velocity.length()
	var enabled:=lens_requested and not hud.mobile_mode and game.started and not game.finished() and not hud.overview and not Input.is_key_pressed(KEY_SHIFT) and not Input.is_physical_key_pressed(KEY_Q) and not Input.is_physical_key_pressed(KEY_E) and speed>18.0
	lens_effect.visible=enabled
	if enabled:
		lens_effect.material.set_shader_parameter("pace",smoothstep(18.0,37.0,speed))
		var ahead:=Vector2.from_angle(camera.heading)
		var distance:=camera.unproject_position(camera.ground_point(car.position+ahead*320.0)).y
		var horizon:=clampf(distance/maxf(1.0,get_viewport().get_visible_rect().size.y),0.05,0.58)
		lens_effect.material.set_shader_parameter("focus_y",horizon)


func update_camera(blend: float) -> void:
	city.env.fog_enabled = not hud.overview
	rain.visible = not road_only and not hud.overview
	var distance := game.nearest_gap() if game.stage==Run.HUNT else 99.0
	var view:=get_viewport().get_visible_rect().size
	var rear:=Input.is_key_pressed(KEY_SHIFT)
	var side_key:=Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_E)
	var portrait:=plain_asphalt and hud.mobile_mode and view.y>view.x and not hud.overview and not rear and not side_key
	if portrait:
		portrait_follow(blend)
	else:
		portrait_camera_active=false
		camera.follow(game.player,hud.overview,blend,distance,not game.started,game.pursuit.state==Pursuit.CAUGHT,-1)
	beacon.update_label(game,camera,hud.overview)


# Dedicated portrait composition only on the continuous dry asphalt;
# the original desktop chase camera remains untouched. Directly project
# the actual source car above thumb controls, with a low road-heavy horizon.
func portrait_follow(blend:float)->void:
	var car:=game.player
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.near=0.08
	var pace:=smoothstep(1.0,car.speed_limit(),car.velocity.length())
	var direction:=car.forward()
	if car.velocity.dot(direction)>3.0:direction=direction.lerp(car.velocity.normalized(),0.32).normalized()
	if not portrait_camera_active:
		camera.heading=direction.angle()
		portrait_camera_active=true
	elif not game.finished():camera.heading=lerp_angle(camera.heading,direction.angle(),blend)
	camera.update_cinematic_motion(car,blend,game.started and not game.finished())
	var ahead:=Vector2.from_angle(camera.heading)
	var axis:=Vector3(ahead.x,0.0,ahead.y)
	var anchor:=camera.ground_point(car.position)
	var short_screen:=1.0-smoothstep(1.78,2.0,get_viewport().get_visible_rect().size.aspect() ** -1.0)
	camera.fov=49.0+pace*4.0+short_screen*lerpf(7.0,2.0,pace)
	camera.arm=5.20+pace*0.48
	camera.position=anchor-axis*camera.arm+Vector3.UP*(3.65+pace*0.28+camera.camera_heave*0.35+camera.camera_recoil*0.20)
	var view:=get_viewport().get_visible_rect().size
	var compact_height:=clampf(2.16-view.y/maxf(1.0,view.x),0.0,0.45)
	var look_ahead:=maxf(0.45,1.75+pace*1.12-compact_height*7.1)
	camera.safe_look(camera.ground_point(car.position+ahead*look_ahead,0.17),axis)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		shutdown()


func shutdown(status := 0) -> void:
	set_physics_process(false)
	set_process(false)
	sound.shutdown()
	# Allow the mixer to release the final audio buffers before SceneTree exits.
	await get_tree().create_timer(0.15).timeout
	get_tree().quit(status)
