extends Node3D

const Run = preload("res://game/run.gd")
const City = preload("res://art/city.gd")
const Vehicle = preload("res://art/vehicle.gd")
const DebugRoute = preload("res://art/debug_route.gd")
const TireMarks = preload("res://art/tire_marks.gd")
const Hud = preload("res://game/hud.gd")
const Pursuit = preload("res://ai/pursuit.gd")

var game := Run.new()
var city := City.new()
var player := preload("res://art/coupe.gd").new()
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



func _ready() -> void:
	get_tree().auto_accept_quit = false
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
	add_child(police)
	police.build(true)
	if road_only: police.body_finish.set_shader_parameter("daylight",true)
	for i in range(19 if plain_asphalt else (21 if expanded else 3)):
		var unit := Vehicle.new()
		add_child(unit)
		unit.build(true)
		if road_only: unit.body_finish.set_shader_parameter("daylight",true)
		unit.visible = false
		backup.append(unit)
	if expanded and not road_only:
		for i in Run.Traffic.COUNT:
			var civilian:=preload("res://art/commuter.gd").new()
			add_child(civilian)
			civilian.build(i)
			commuters.append(civilian)
	add_child(marks)
	add_child(path_view)
	camera.far = 480.0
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
	add_child(hud)
	hud.follow_camera=camera
	hud.drone_preview=not road_only and city.outside.drone_preview_enabled
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reset()


func reset(mission := false, damage_rule := true) -> void:
	if not game.mission: hud.best_survival = maxf(hud.best_survival,game.elapsed)
	marks.reset()
	if dry_fx!=null: dry_fx.reset()
	game = Run.new(true, mission,hard_mode,expanded,true,damage_rule,road_only,plain_asphalt)
	hud.game = game
	sync_world()
	path_view.visible = hud.debug_on and game.stage == Run.HUNT
	update_camera(1.0)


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
		KEY_F3:
			hud.debug_on = not hud.debug_on
			path_view.visible = hud.debug_on and game.stage == Run.HUNT
		KEY_TAB:
			hud.overview = not hud.overview
		KEY_Z:
			if hud.overview and Metro.enabled and not plain_asphalt: hud.metro_atlas=not hud.metro_atlas
		KEY_M:
			sound.muted = not sound.muted
			hud.muted = sound.muted
		KEY_ESCAPE:
			shutdown()


func held(key: Key, arrow: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) or Input.is_key_pressed(arrow) else 0.0


func _physics_process(dt: float) -> void:
	var throttle := held(KEY_W, KEY_UP) - held(KEY_S, KEY_DOWN)
	var steer := held(KEY_D, KEY_RIGHT) - held(KEY_A, KEY_LEFT)
	step_simulation(throttle,steer,Input.is_key_pressed(KEY_SPACE),dt)


func step_simulation(throttle:float,steer:float,handbrake:bool,dt:float)->void:
	if game.metro: game.squad.occluded_dispatch_allowed = not road_only and not hud.overview
	game.step(throttle, steer, handbrake, dt)
	sync_world()
	if dry_fx!=null: dry_fx.tick(game.player,dt,game.started and not game.finished())


func sync_world() -> void:
	if expanded:
		if road_only:
			if not plain_asphalt: city.open_road_scene.around(game.player.position)
		else:
			city.outside.around(game.player.position)
			city.environment_pack.around(game.player.position)
		city.surface.position=Vector3(game.player.position.x,0,game.player.position.y)
	for i in commuters.size():
		commuters[i].visible=game.metro
		if game.metro: commuters[i].sync(game.traffic.cars[i])
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018)
	if not game.finished() and not plain_asphalt:
		marks.record(game.player)
	beacon.sync(game)
	player.cargo.visible = game.mission and game.stage != Run.PICKUP
	police.visible = game.stage == Run.HUNT or (game.hard_mode and game.stage==Run.RETURN)
	player.sync(game.player, pulse)
	if not road_only: spray.emit_slip(game.player.sliding and not game.finished(),game.player.velocity.length(),game.player.wet_road,game.player.surface_grip)
	police.sync(game.police, pulse)
	if game.stage!=Run.HUNT:
		police.blue.light_energy = 0.0
		police.red.light_energy = 0.0
	for i in backup.size():
		var node = backup[i]
		var show := game.hard_mode and (game.stage==Run.HUNT or game.stage==Run.RETURN) and game.squad.active[i+1]
		var render_range := 430.0 if game.metro and not game.mission else 210.0
		node.visible = show and game.squad.cars[i+1].position.distance_squared_to(game.player.position)<render_range*render_range
		var pose := Vector4(100000,100000,1,0)
		if node.visible:
			var car = game.squad.cars[i+1]
			node.sync(car,1.0-pulse if i==0 else pulse)
			pose = Vector4(car.position.x,car.position.y,car.forward().x,car.forward().y)
			if game.stage!=Run.HUNT:
				node.blue.light_energy = 0.0
				node.red.light_energy = 0.0
		if i<3 and not game.metro and not road_only: city.road.set_shader_parameter("patrol_%d" % (i+1),pose)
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
	sound.sync(game,dt)
	city.update_atmosphere(game.player.position,dt)
	update_camera(1.0 - exp(-dt * 8.5))


func update_camera(blend: float) -> void:
	city.env.fog_enabled = not hud.overview
	rain.visible = not road_only and not hud.overview
	var distance := game.nearest_gap() if game.stage==Run.HUNT else 99.0
	camera.follow(game.player,hud.overview,blend,distance,not game.started,game.pursuit.state==Pursuit.CAUGHT)
	beacon.update_label(game,camera,hud.overview)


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
