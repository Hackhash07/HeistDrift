extends RefCounted

const Car = preload("res://game/car.gd")
const Chaser = preload("res://ai/chaser.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const Graph = preload("res://ai/road_graph.gd")
const Squad = preload("res://ai/squad.gd")
const Rival = preload("res://ai/rival.gd")
var rival:Rival
const CARGO := Vector2(-16,36)
const SAFEHOUSE := Vector2(36,-86)
const PICKUP_RADIUS := 5.0
const DROP_RADIUS := 8.0
const PICKUP := 0
const HUNT := 1
const RETURN := 2
const DELIVERED := 3

var player := Car.new()
var police := Car.new()
var driver := Chaser.new()
var pursuit := Pursuit.new()
var started := false
var mission := false
var stage := HUNT
var elapsed := 0.0
const Traffic=preload("res://game/traffic.gd")
var traffic: Traffic
var metro := false
var road_only := false
var plain_asphalt := false
var hard_mode := false
var damage_capture := false
var player_invulnerable := false
var squad: Squad
var route: Array[Vector2] = []
var nav_refresh := 0.0
var drift_points := 0.0
var drift_chain := 0.0
var best_chain := 0.0
var chain_grace := 0.0
var escape_notice := 0.0
var capture_speed := 0.0


func _init(district := false, heist := false, hard := false, expanded := false, sport_dynamics := true, damage_rule := true, dry_open_road := false, uninterrupted := false,containment:=true, immortal:=false) -> void:
	metro = expanded and hard and district
	road_only = dry_open_road and metro and not heist
	plain_asphalt=uninterrupted and road_only
	if metro and not plain_asphalt: traffic=Traffic.new()
	mission = heist
	damage_capture = metro and not heist and damage_rule
	player_invulnerable=immortal
	hard_mode = hard and district
	player.wet_road = hard_mode and not road_only
	player.sport = metro and not heist and sport_dynamics
	player.realistic_dry=false
	player.arcade_dry_fx=plain_asphalt
	player.rolling_dry=plain_asphalt
	player.district = district
	police.district = district
	driver.district = district
	pursuit.district = district
	player.position = Vector2(12, 36)
	if player.wet_road: player.surface_grip = player.wet_grip(0.0)
	police.position = Vector2(35, 36)
	player.heading = PI
	police.heading = PI
	if hard_mode:
		squad = Squad.new(police,driver,pursuit,metro)
		squad.player_invulnerable=player_invulnerable
		if metro and not road_only: squad.traffic_cars=traffic.cars
		if road_only:
			squad.contain=containment
			squad.open_road=true
			squad.plain_asphalt=plain_asphalt
			squad.occluded_dispatch_allowed=false
			pursuit.open_view=true
			for eye in squad.eyes: eye.open_view=true
	if mission:
		stage = PICKUP
		police.position = Vector2(14,36)
		navigate()
	else:
		pursuit.observe(police.position, police.forward(), player.position, 0.0)
		driver.plan(police.position, pursuit.last_seen)
		if hard_mode:
			if metro: squad.start_chase(pursuit.last_seen,player.forward(),player.sport,damage_capture)
			else: squad.start(pursuit.last_seen)


func enable_rival()->void:
	if plain_asphalt and not mission:rival=Rival.new(player,squad.cars)

func won_rival()->bool:
	return rival!=null and rival.caught and pursuit.state!=Pursuit.CAUGHT

func finished() -> bool:
	return won_rival() or stage == DELIVERED or pursuit.state == Pursuit.CAUGHT or (not mission and pursuit.finished())


func objective() -> Vector2:
	return CARGO if stage == PICKUP else SAFEHOUSE


func navigate() -> void:
	nav_refresh = 0.24
	route = Graph.route(player.position, objective(), true)


func step(throttle: float, turn: float, brake: bool, dt: float) -> void:
	if finished():
		return
	if not started:
		if throttle == 0.0:
			return
		started = true
	elapsed += dt
	player.drive(throttle, turn, brake, dt)
	# Score only controlled slip. No reward from a wall hit or reverse spin.
	if player.impact > 0.15:
		drift_chain = 0.0
		chain_grace = 0.0
	elif player.sliding and player.velocity.dot(player.forward()) > 5.0:
		var slip := absf(player.velocity.angle_to(player.forward()))
		drift_chain += player.velocity.length()*slip*dt*12.0
		chain_grace = 0.55
	else:
		chain_grace = maxf(0.0,chain_grace-dt)
		if chain_grace == 0.0 and drift_chain > 0.0:
			drift_points += drift_chain
			best_chain = maxf(best_chain,drift_chain)
			drift_chain = 0.0
	if stage == PICKUP and player.position.distance_to(CARGO) <= PICKUP_RADIUS:
		stage = HUNT
		# A pickup alarm reports its fixed location even on a blind approach.
		pursuit.last_seen = CARGO
		police.velocity = police.forward()*14.0
		driver.plan(police.position, CARGO)
		if hard_mode: squad.start(CARGO)
		nav_refresh = 0.0
	if stage == HUNT:
		if hard_mode:
			squad.step(player,dt)
		else:
			pursuit.observe(police.position, police.forward(), player.position, dt)
			var report := pursuit.search_target(police.position) if mission else pursuit.last_seen
			driver.drive(police, report, dt)
			player.separate(police)
		if pursuit.state == Pursuit.CAUGHT:
			capture_speed = player.velocity.length()*3.6
			player.velocity = Vector2.ZERO
		if mission and pursuit.state == Pursuit.ESCAPED:
			stage = RETURN
			escape_notice = 3.5
			nav_refresh = 0.0
	if rival!=null and not finished():
		rival.step(player,squad.cars,dt)
	if stage == RETURN:
		escape_notice = maxf(0.0,escape_notice-dt)
		if hard_mode: squad.disengage(player,dt)
	if metro and not road_only and not finished(): traffic.step(player,squad.cars if stage==HUNT else [],dt)
	# In Metro the drop is live throughout the pursuit. Losing sight gives
	# room to maneuver, never immunity or an automatic win.
	if (stage==RETURN or (metro and mission and stage==HUNT and pursuit.state!=Pursuit.CAUGHT)) and player.position.distance_to(SAFEHOUSE) <= DROP_RADIUS:
		stage = DELIVERED
	if mission:
		nav_refresh -= dt
		if nav_refresh <= 0.0:
			navigate()
	if player_invulnerable:
		player.damage=0.0
		player.panel_wear=Vector4.ZERO


func escape_seconds() -> float:
	return Squad.ESCAPE_SECONDS if hard_mode else Pursuit.ESCAPE_TIME

func nearest_gap() -> float:
	return squad.nearest_gap(player.position) if hard_mode else player.position.distance_to(police.position)
