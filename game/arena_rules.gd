extends RefCounted
# Original fictional arcade arena. This is an authoritative fixed-tick game
# simulation, not a network peer or a client damage API.
const Car = preload("res://game/car.gd")
const Block = preload("res://game/block.gd")
const MAX_PLAYERS := 8
const ARENA_RADIUS := 180.0
const SOFT_RADIUS := 150.0
const ROUND_SECONDS := 180.0
const WIN_SCORE := 5
const TICK_RATE := 60
const DT := 1.0 / float(TICK_RATE)
const ROUND_TICKS := int(ROUND_SECONDS * TICK_RATE)
const RESPAWN_TICKS := 150
const IMMUNITY_TICKS := 120
const SHIELD_TICKS := 240
const CRATE_COOLDOWN_TICKS := 360
const PICKUP_RADIUS := 3.5
const MAX_PROJECTILES := 128
const INPUT_EXPIRY := 0.75
const PICKS := ["pulse", "spread", "shield"]

class ArenaPlayer:
	var id: String
	var name: String
	var car := Car.new()
	var slot := 0
	var health := 100
	var score := 0
	var deaths := 0
	var damage_dealt := 0
	var alive := true
	var weapon := "none"
	var ammo := 0
	var respawn_ticks := 0
	var immune_ticks := 0
	var shield_ticks := 0
	var fire_ticks := 0
	var throttle := 0.0
	var turn := 0.0
	var drift := false
	var fire := false
	var input_age := INF
	func _init(key:String, label:String, start_slot:int) -> void:
		id=key
		name=label
		slot=start_slot
		car.district=true
		car.sport=true
		car.wet_road=false
		car.arcade_dry_fx=true

var random_loot:=false
var loot_rng:=RandomNumberGenerator.new()
var round_duration:=int(ROUND_SECONDS)
var score_limit:=WIN_SCORE
var player_limit:=MAX_PLAYERS
var players: Dictionary = {}
var crates: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var started := false
var round_over := false
var winner := ""
var tick := 0
var accumulator := 0.0
var projectile_serial := 0

func _init() -> void:
	# Separate, staggered rings give every spawn two possible pickups;
	# no random seed or secret host advantage affects the opening layout.
	for ring in 2:
		for i in 8:
			var index:=ring*8+i
			var heading:=TAU*float(i)/8.0+float(ring)*PI/8.0
			var radius:=50.0 if ring==0 else 110.0
			crates.append({"id":"crate-"+str(index),"pos":Vector2.from_angle(heading)*radius,"generation":0,"ready":0,"available":true,"kind":PICKS[index%PICKS.size()]})

func clean_name(value:String) -> String:
	var label:=""
	for i in mini(value.length(),48):
		var code:=value.unicode_at(i)
		if code>=32 and code!=127:
			label+=value[i]
		if label.length()>=24:break
	label=label.strip_edges()
	return label if not label.is_empty() else "Driver"

func add_player(id:String, name:String) -> bool:
	if id.is_empty() or id.length()>64 or players.has(id) or players.size()>=player_limit:return false
	if started and not round_over:return false
	for i in id.length():
		if id.unicode_at(i)<32 or id.unicode_at(i)==127:return false
	var used:Array[int]=[]
	for key in players:
		var existing:ArenaPlayer=players[key]
		used.append(existing.slot)
	var slot:=0
	for i in MAX_PLAYERS:
		if not i in used:
			slot=i
			break
	var p:=ArenaPlayer.new(id,clean_name(name),slot)
	players[id]=p
	place_player(p,slot)
	return true

func remove_player(id:String) -> void:
	if not players.has(id):return
	players.erase(id)
	# A disconnected owner cannot leave armed ghost projectiles or earn points.
	for i in range(projectiles.size()-1,-1,-1):
		if projectiles[i].owner==id:projectiles.remove_at(i)
	if players.is_empty() and started and not round_over:
		round_over=true
		winner=""

func configure(round_seconds:int=180, score_limit:int=5, max_players:int=8) -> bool:
	if started and not round_over:return false
	if round_seconds<60 or round_seconds>300 or score_limit<1 or score_limit>20 or max_players<2 or max_players>MAX_PLAYERS or players.size()>max_players:return false
	round_duration=round_seconds
	self.score_limit=score_limit
	player_limit=max_players
	return true

func set_input(id:String, throttle:float, turn:float, drift:bool, fire:bool) -> bool:
	if not players.has(id) or not is_finite(throttle) or not is_finite(turn):return false
	if round_over:return false
	var p:ArenaPlayer=players[id]
	p.throttle=clampf(throttle,-1.0,1.0)
	p.turn=clampf(turn,-1.0,1.0)
	p.drift=drift
	p.fire=fire
	p.input_age=0.0
	return true

func ordered_ids() -> Array:
	var ids:=players.keys()
	ids.sort()
	return ids

func spawn_pose(slot:int) -> Vector2:
	return Vector2.from_angle(TAU*float(slot)/float(MAX_PLAYERS))*78.0

func place_player(p:ArenaPlayer, slot:int) -> void:
	var pos:=spawn_pose(slot)
	p.car=Car.new()
	p.car.district=true
	p.car.sport=true
	p.car.arcade_dry_fx=true
	p.car.wet_road=false
	p.car.position=pos
	p.car.heading=(-pos).angle()
	p.health=100
	p.alive=true
	p.respawn_ticks=0
	p.immune_ticks=IMMUNITY_TICKS
	p.shield_ticks=0
	p.fire_ticks=0
	p.weapon="none"
	p.ammo=0
	p.throttle=0.0
	p.turn=0.0
	p.drift=false
	p.fire=false
	p.input_age=INF

func safest_spawn(p:ArenaPlayer) -> int:
	var best:=p.slot
	var best_gap:=-1.0
	for offset in MAX_PLAYERS:
		var slot:=(p.slot+offset)%MAX_PLAYERS
		var pos:=spawn_pose(slot)
		var gap:=INF
		for key in players:
			var other:ArenaPlayer=players[key]
			if other==p or not other.alive:continue
			gap=minf(gap,pos.distance_squared_to(other.car.position))
		if gap>best_gap:
			best_gap=gap
			best=slot
	return best

func start_round() -> bool:
	if players.is_empty() or (started and not round_over):return false
	Block.unbounded=true
	started=true
	round_over=false
	winner=""
	tick=0
	accumulator=0.0
	projectile_serial=0
	projectiles.clear()
	if random_loot:loot_rng.randomize()
	for i in crates.size():
		crates[i].generation=0
		crates[i].ready=0
		crates[i].available=true
		crates[i].kind=PICKS[loot_rng.randi_range(0,PICKS.size()-1)] if random_loot else PICKS[i%PICKS.size()]
	for id in ordered_ids():
		var p:ArenaPlayer=players[id]
		p.score=0
		p.deaths=0
		p.damage_dealt=0
		place_player(p,p.slot)
	return true

func step(dt:float) -> void:
	# Accept host elapsed time only. A paused or stalled frame can't rush
	# the round clock or generate an unbounded number of simulation ticks.
	if not started or round_over or not is_finite(dt) or dt<=0.0:return
	accumulator=minf(accumulator+minf(dt,0.25),0.25)
	while accumulator+0.0000001>=DT and not round_over:
		accumulator=maxf(0.0,accumulator-DT)
		_fixed_step()

func apply_boundary(car:Car) -> void:
	var radius:=car.position.length()
	if radius<=SOFT_RADIUS:return
	var outward:=car.position/maxf(radius,0.01)
	var factor:=smoothstep(SOFT_RADIUS,ARENA_RADIUS,radius)
	var speed_out:=maxf(0.0,car.velocity.dot(outward))
	car.velocity-=outward*(8.0+speed_out*1.1)*factor*DT
	var limit:=ARENA_RADIUS-Car.RADIUS
	if radius>limit:
		car.position=outward*limit
		var outward_speed:=maxf(0.0,car.velocity.dot(outward))
		car.velocity-=outward*outward_speed*1.15

func _fixed_step() -> void:
	Block.unbounded=true
	tick+=1
	var ids:=ordered_ids()
	for id in ids:
		var p:ArenaPlayer=players[id]
		if not p.alive:
			p.respawn_ticks=maxi(0,p.respawn_ticks-1)
			if p.respawn_ticks==0:place_player(p,safest_spawn(p))
			continue
		p.input_age+=DT
		p.immune_ticks=maxi(0,p.immune_ticks-1)
		p.shield_ticks=maxi(0,p.shield_ticks-1)
		p.fire_ticks=maxi(0,p.fire_ticks-1)
		var valid_input:=p.input_age<=INPUT_EXPIRY
		p.car.drive(p.throttle if valid_input else 0.0,p.turn if valid_input else 0.0,p.drift and valid_input,DT)
		apply_boundary(p.car)
	# Deterministic mutual car contact; cosmetic collision dents do not
	# count as shooting health or awarded eliminations.
	for i in ids.size():
		var a:ArenaPlayer=players[ids[i]]
		if not a.alive:continue
		for j in range(i+1,ids.size()):
			var b:ArenaPlayer=players[ids[j]]
			if b.alive and a.car.position.distance_squared_to(b.car.position)<25.0:
				a.car.separate(b.car)
				apply_boundary(a.car)
				apply_boundary(b.car)
	_pickups(ids)
	for id in ids:
		var p:ArenaPlayer=players[id]
		if p.alive and p.fire and p.input_age<=INPUT_EXPIRY and p.fire_ticks==0 and p.ammo>0:
			_shoot(p)
	_projectile_tick(ids)
	_finish_if_needed(ids)

func _pickups(ids:Array) -> void:
	for i in crates.size():
		var c:Dictionary=crates[i]
		if not c.available:
			if tick<c.ready:continue
			c.available=true
			c.kind=PICKS[loot_rng.randi_range(0,PICKS.size()-1)] if random_loot else PICKS[(i+int(c.generation))%PICKS.size()]
		var chosen:String=""
		var best:=PICKUP_RADIUS*PICKUP_RADIUS
		for id in ids:
			var p:ArenaPlayer=players[id]
			if not p.alive:continue
			var d:=p.car.position.distance_squared_to(c.pos)
			# Equal-distance cases use sorted IDs; exactly one winner even
			# if two bodies overlap the crate in a single host tick.
			if d<best:
				chosen=id
				best=d
		if chosen.is_empty():continue
		var p:ArenaPlayer=players[chosen]
		match c.kind:
			"pulse":
				p.weapon="pulse"
				p.ammo=6
			"spread":
				p.weapon="spread"
				p.ammo=4
			"shield":
				# Defensive pickup is automatic and preserves held shots.
				p.shield_ticks=SHIELD_TICKS
		c.available=false
		c.generation=int(c.generation)+1
		c.ready=tick+CRATE_COOLDOWN_TICKS

func _shoot(p:ArenaPlayer) -> void:
	if p.weapon!="pulse" and p.weapon!="spread":return
	var count:=3 if p.weapon=="spread" else 1
	if projectiles.size()+count>MAX_PROJECTILES:return
	var speed:=54.0 if p.weapon=="pulse" else 47.0
	var damage:=34 if p.weapon=="pulse" else 15
	var life:=96 if p.weapon=="pulse" else 75
	for j in count:
		var angle:=p.car.heading+(float(j-1)*0.19 if count==3 else 0.0)
		var direction:=Vector2.from_angle(angle)
		projectile_serial+=1
		projectiles.append({"id":projectile_serial,"owner":p.id,"pos":p.car.position+p.car.forward()*3.1,"direction":direction,"speed":speed,"damage":damage,"remaining":life,"kind":p.weapon})
	p.ammo-=1
	p.fire_ticks=24 if p.weapon=="pulse" else 48
	if p.ammo==0:p.weapon="none"

# Swept collision against the games' abstract car-radius targets. A moving
# effect intersects at most one target per tick, not every overlapping car.
# Compute first intersection parameter of a short segment with a circle.
static func segment_hit(start:Vector2,end:Vector2,center:Vector2,radius:float) -> float:
	var ray:=end-start
	var offset:=start-center
	var c:=offset.length_squared()-radius*radius
	if c<=0.0:return 0.0
	var a:=ray.length_squared()
	if a<0.000001:return INF
	var b:=offset.dot(ray)
	var disc:=b*b-a*c
	if disc<0.0:return INF
	var t:=(-b-sqrt(disc))/a
	return t if t>=0.0 and t<=1.0 else INF

func _projectile_tick(ids:Array) -> void:
	# Aggregate hits first so reciprocal eliminations resolve simultaneously
	# and a victim can award only one score, regardless of iteration order.
	var pending:Dictionary={}
	var remaining:Array[Dictionary]=[]
	for shot in projectiles:
		var start:Vector2=shot.pos
		var direction:Vector2=shot.direction
		var end:=start+direction*float(shot.speed)*DT
		var first:=INF
		var victim:String=""
		for id in ids:
			if id==shot.owner:continue
			var p:ArenaPlayer=players[id]
			if not p.alive or p.immune_ticks>0:continue
			var at:=segment_hit(start,end,p.car.position,2.1)
			if at<first:
				first=at
				victim=id
		if not victim.is_empty():
			var target:ArenaPlayer=players[victim]
			if target.shield_ticks<=0:
				if not pending.has(victim):pending[victim]={}
				var amounts:Dictionary=pending[victim]
				amounts[shot.owner]=int(amounts.get(shot.owner,0))+int(shot.damage)
			continue
		shot.pos=end
		shot.remaining=int(shot.remaining)-1
		if shot.remaining>0 and end.length()<ARENA_RADIUS+3.0:remaining.append(shot)
	projectiles=remaining
	for id in ids:
		if not pending.has(id):continue
		var p:ArenaPlayer=players[id]
		if not p.alive:continue
		var amounts:Dictionary=pending[id]
		var owners:=amounts.keys()
		owners.sort()
		var total:=0
		var best:=-1
		var killer:String=""
		for shooter in owners:
			var amount:int=amounts[shooter]
			total+=amount
			if amount>best:
				best=amount
				killer=shooter
		# Damage credit is capped by remaining health; proportional rounding
		# is only a deterministic timer tie-break, never part of score.
		var applied:=mini(total,p.health)
		for shooter in owners:
			if players.has(shooter):
				var owner:ArenaPlayer=players[shooter]
				owner.damage_dealt+=roundi(float(amounts[shooter])*float(applied)/float(maxi(total,1)))
		p.health=maxi(0,p.health-total)
		if p.health==0:
			p.alive=false
			p.deaths+=1
			p.respawn_ticks=RESPAWN_TICKS
			p.car.velocity=Vector2.ZERO
			p.weapon="none"
			p.ammo=0
			p.fire=false
			if players.has(killer):
				var owner:ArenaPlayer=players[killer]
				owner.score+=1

func _finish_if_needed(ids:Array) -> void:
	var over:=tick>=round_duration*TICK_RATE
	for id in ids:
		var p:ArenaPlayer=players[id]
		over=over or p.score>=score_limit
	if not over:return
	round_over=true
	# Ties break by fewer deaths, then credited damage, then stable ID.
	# This guarantees one winner even on simultaneous final eliminations.
	var first:ArenaPlayer
	for id in ids:
		var p:ArenaPlayer=players[id]
		if first==null or p.score>first.score or (p.score==first.score and (p.deaths<first.deaths or (p.deaths==first.deaths and p.damage_dealt>first.damage_dealt))):
			first=p
	winner=first.id if first!=null else ""

func snapshot() -> Dictionary:
	var public_players:Array[Dictionary]=[]
	var public_crates:Array[Dictionary]=[]
	var public_projectiles:Array[Dictionary]=[]
	for id in ordered_ids():
		var p:ArenaPlayer=players[id]
		var car:=p.car
		public_players.append({
			"id":p.id,"name":p.name,"x":car.position.x,"z":car.position.y,
			"heading":car.heading,"vx":car.velocity.x,"vz":car.velocity.y,
			"health":p.health,"score":p.score,"alive":p.alive,"weapon":p.weapon,
			"ammo":p.ammo,"respawn":float(p.respawn_ticks)*DT,
			"steering":car.steering,"slip":car.rear_slip_energy,"braking":car.braking,
			"shield":float(p.shield_ticks)*DT,"invulnerable":float(p.immune_ticks)*DT,
			"deaths":p.deaths,"damage_dealt":p.damage_dealt})
	for c in crates:
		var pos:Vector2=c.pos
		public_crates.append({"id":c.id,"x":pos.x,"z":pos.y,"available":c.available,"kind":"mystery" if random_loot else c.kind})
	for shot in projectiles:
		var pos:Vector2=shot.pos
		var direction:Vector2=shot.direction
		public_projectiles.append({"id":shot.id,"x":pos.x,"z":pos.y,"heading":direction.angle(),"kind":shot.kind})
	return {"players":public_players,"crates":public_crates,"projectiles":public_projectiles,
		"time_left":maxf(0.0,float(round_duration*TICK_RATE-tick)*DT),"winner":winner,"started":started,
		"round_over":round_over,"tick":tick,"radius":ARENA_RADIUS,"goal":score_limit,"max_players":player_limit,"round_seconds":round_duration}
