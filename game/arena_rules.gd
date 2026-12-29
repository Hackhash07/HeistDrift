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
const MAX_PROJECTILES := 64
const MAX_EFFECTS := 24
const INPUT_EXPIRY := 0.75
const STARTER_AMMO := 3
const SHIELD_HP := 60
const TURBO_TICKS := 240
const FREEZE_TICKS := 120
const POWER_IMMUNITY_TICKS := 180
const PICKS := ["pulse","spread","shield","rapid","orb","arc","burst","snare","freeze","mine","orbit","invulnerability","decoy","turbo","beam"]
const ATTACK_PICKS := ["pulse","spread","rapid","orb","arc","burst","snare","freeze","mine","orbit","decoy","beam"]
const AMMO := {"pulse":6,"spread":4,"rapid":12,"orb":3,"arc":3,"burst":2,"snare":3,"freeze":4,"mine":3,"orbit":2,"decoy":3,"beam":4}
const COOLDOWN := {"pulse":24,"spread":48,"rapid":9,"orb":48,"arc":54,"burst":60,"snare":60,"freeze":42,"mine":45,"orbit":90,"decoy":48,"beam":42}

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
	var shield_hp:=0
	var turbo_ticks:=0
	var frozen_ticks:=0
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
var effects:Array[Dictionary]=[]
var pending_damage:Dictionary={}
var pending_freeze:Dictionary={}
var effect_serial:=0
var started := false
var round_over := false
var winner := ""
var tick := 0
var accumulator := 0.0
var projectile_serial := 0

func _init() -> void:
	# Separate, staggered rings give every spawn two possible pickups;
	# no random seed or secret host advantage affects the opening layout.
	for ring in 3:
		for i in 8:
			var index:=ring*8+i
			var heading:=TAU*float(i)/8.0+(PI/8.0 if ring==1 else 0.0)
			var radius:=50.0 if ring==0 else (110.0 if ring==1 else 68.0)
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
	if id.is_empty() or id.to_utf8_buffer().size()>64 or players.has(id) or players.size()>=player_limit:return false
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
	p.shield_hp=0
	p.turbo_ticks=0
	p.frozen_ticks=0
	p.fire_ticks=0
	# A small visible starter charge means a new or respawned driver is
	# never unarmed merely because a mystery pickup was missed.
	p.weapon="pulse"
	p.ammo=STARTER_AMMO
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
	effect_serial=0
	projectiles.clear()
	effects.clear()
	pending_damage.clear()
	pending_freeze.clear()
	if random_loot:loot_rng.randomize()
	for i in crates.size():
		crates[i].generation=0
		crates[i].ready=0
		crates[i].available=true
		# The eight forward spawn caches guarantee a useful weapon even
		# with random mystery loot enabled.
		var pool:=ATTACK_PICKS if i>=16 else PICKS
		crates[i].kind=pool[loot_rng.randi_range(0,pool.size()-1)] if random_loot else pool[(i if i<16 else i-16)%pool.size()]
	var ids:=ordered_ids()
	var radius:=60.0 if ids.size()<=2 else (68.0 if ids.size()<=4 else 78.0)
	for index in ids.size():
		var p:ArenaPlayer=players[ids[index]]
		p.score=0
		p.deaths=0
		p.damage_dealt=0
		place_player(p,p.slot)
		# Small lobbies face a common meeting space, while full rooms keep
		# the original roomy ring. Opposite two-player starts are 120m apart.
		p.car.position=Vector2.from_angle(TAU*float(index)/maxf(1.0,float(ids.size())))*radius
		p.car.heading=(-p.car.position).angle()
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
		if p.shield_ticks==0:p.shield_hp=0
		p.turbo_ticks=maxi(0,p.turbo_ticks-1)
		p.frozen_ticks=maxi(0,p.frozen_ticks-1)
		p.fire_ticks=maxi(0,p.fire_ticks-1)
		var valid_input:=p.input_age<=INPUT_EXPIRY
		var throttle:=p.throttle if valid_input else 0.0
		var steer:=p.turn if valid_input else 0.0
		if p.frozen_ticks>0:
			throttle*=0.55
			steer*=0.65
		p.car.drive(throttle,steer,p.drift and valid_input,DT)
		if p.frozen_ticks>0 and p.car.velocity.length()>15.0:
			p.car.velocity=p.car.velocity.move_toward(p.car.velocity.normalized()*15.0,18.0*DT)
		elif p.turbo_ticks>0 and throttle>0.2 and p.car.velocity.dot(p.car.forward())>2.0:
			p.car.velocity=(p.car.velocity+p.car.forward()*15.0*DT).limit_length(36.0)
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
	pending_damage.clear()
	pending_freeze.clear()
	for i in range(effects.size()-1,-1,-1):
		effects[i].remaining=int(effects[i].remaining)-1
		if effects[i].remaining<=0:effects.remove_at(i)
	for id in ids:
		var p:ArenaPlayer=players[id]
		if p.alive and p.fire and p.input_age<=INPUT_EXPIRY and p.fire_ticks==0 and p.ammo>0:
			_shoot(p,ids)
	_projectile_tick(ids)
	_apply_damage(ids)
	_finish_if_needed(ids)

func _pickups(ids:Array) -> void:
	for i in crates.size():
		var c:Dictionary=crates[i]
		if not c.available:
			if tick<c.ready:continue
			c.available=true
			var pool:=ATTACK_PICKS if i>=16 else PICKS
			c.kind=pool[loot_rng.randi_range(0,pool.size()-1)] if random_loot else pool[((i if i<16 else i-16)+int(c.generation))%pool.size()]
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
			"shield":
				p.shield_ticks=SHIELD_TICKS
				p.shield_hp=SHIELD_HP
			"turbo":
				p.turbo_ticks=TURBO_TICKS
			"invulnerability":
				p.immune_ticks=maxi(p.immune_ticks,POWER_IMMUNITY_TICKS)
			_:
				if AMMO.has(c.kind):
					p.weapon=c.kind
					p.ammo=AMMO[c.kind]
		c.available=false
		c.generation=int(c.generation)+1
		c.ready=tick+CRATE_COOLDOWN_TICKS

# Every effect originates on the authoritative host; the client provides
# input only. These are abstract original energy-game mechanics.
func add_effect(kind:String,pos:Vector2,extent:float,duration:int,end:Vector2=Vector2.ZERO) -> void:
	effect_serial+=1
	if effects.size()>=MAX_EFFECTS:effects.pop_front()
	effects.append({"id":effect_serial,"kind":kind,"pos":pos,"end":end,"radius":extent,"remaining":duration})

func add_shot(owner:String,kind:String,pos:Vector2,direction:Vector2,speed:float,damage:int,life:int,radius:float=1.0) -> Dictionary:
	projectile_serial+=1
	var shot:Dictionary={"id":projectile_serial,"owner":owner,"kind":kind,"pos":pos,"direction":direction,"speed":speed,"damage":damage,"remaining":life,"radius":radius,"age":0,"height":0.0,"armed":true}
	projectiles.append(shot)
	return shot

func queue_hit(owner:String,victim:String,amount:int,freeze:bool=false) -> void:
	if owner==victim or not players.has(owner) or not players.has(victim):return
	var target:ArenaPlayer=players[victim]
	if not target.alive or target.immune_ticks>0 or amount<=0:return
	if not pending_damage.has(victim):pending_damage[victim]={}
	var contributions:Dictionary=pending_damage[victim]
	contributions[owner]=int(contributions.get(owner,0))+amount
	if freeze:pending_freeze[victim]=true

func area_hit(owner:String,pos:Vector2,radius:float,damage:int,ids:Array,kind:String) -> void:
	add_effect(kind,pos,radius,24)
	for id in ids:
		if id==owner:continue
		var p:ArenaPlayer=players[id]
		if not p.alive:continue
		var distance:=p.car.position.distance_to(pos)
		if distance<radius:
			queue_hit(owner,id,roundi(lerpf(float(damage),float(damage)*0.45,distance/radius)))

func first_victim(owner:String,start:Vector2,end:Vector2,ids:Array,radius:float=2.1) -> Dictionary:
	var first:=INF
	var victim:=""
	for id in ids:
		if id==owner:continue
		var p:ArenaPlayer=players[id]
		if not p.alive or p.immune_ticks>0:continue
		var at:=segment_hit(start,end,p.car.position,radius)
		if at<first:
			first=at
			victim=id
	return {"id":victim,"at":first}

func _shoot(p:ArenaPlayer,ids:Array) -> void:
	var kind:=p.weapon
	if not AMMO.has(kind):return
	var count:=3 if kind in ["spread","orbit"] else (0 if kind in ["beam","burst"] else 1)
	if projectiles.size()+count>MAX_PROJECTILES:return
	var nose:=p.car.forward()
	var pos:=p.car.position+nose*3.1
	match kind:
		"pulse":add_shot(p.id,kind,pos,nose,54.0,34,96)
		"rapid":add_shot(p.id,kind,pos,nose,62.0,13,75,0.65)
		"spread":
			for j in 3:add_shot(p.id,kind,pos,Vector2.from_angle(p.car.heading+float(j-1)*0.19),47.0,15,75,0.85)
		"orb":add_shot(p.id,kind,pos,nose,34.0,44,162,1.4)
		"freeze":add_shot(p.id,kind,pos,nose,46.0,18,105,1.25)
		"arc","snare":
			# Scripted game animation: smooth horizontal travel with a
			# decorative arc height, no physical weapon ballistics.
			var duration:=54 if kind=="arc" else 42
			var target:=(pos+nose*(42.0 if kind=="arc" else 25.0)).limit_length(ARENA_RADIUS-3.0)
			var shot:=add_shot(p.id,kind,pos,nose,0.0,44 if kind=="arc" else 35,duration if kind=="arc" else 330,1.4)
			shot.start=pos;shot.target=target;shot.flight=duration;shot.armed=false
		"burst":area_hit(p.id,p.car.position,18.0,40,ids,"burst")
		"beam":
			var end:=pos+nose*64.0
			var hit:=first_victim(p.id,pos,end,ids)
			if not String(hit.id).is_empty():
				end=pos.lerp(end,float(hit.at))
				queue_hit(p.id,hit.id,32)
			add_effect("beam",pos,1.0,10,end)
		"mine","decoy":
			var drop:=(p.car.position-nose*5.5).limit_length(ARENA_RADIUS-3.0)
			var shot:=add_shot(p.id,kind,drop,-nose,0.0,46 if kind=="mine" else 42,540,2.0)
			shot.armed=false
		"orbit":
			# Three protective energy sparks circle the owner's vehicle and
			# each dissipates on its first opponent contact.
			for j in 3:
				var angle:=p.car.heading+TAU*float(j)/3.0
				var shot:=add_shot(p.id,kind,p.car.position+Vector2.from_angle(angle)*4.5,Vector2.from_angle(angle),0.0,22,300,1.1)
				shot.orbit_angle=angle
	p.ammo-=1
	p.fire_ticks=COOLDOWN[kind]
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
	# All damage accumulates first so reciprocal eliminations and area
	# effects resolve simultaneously, without iteration-order scoring.
	var remaining:Array[Dictionary]=[]
	for shot in projectiles:
		shot.age=int(shot.age)+1
		shot.remaining=int(shot.remaining)-1
		var kind:String=shot.kind
		var owner:String=shot.owner
		if not players.has(owner):continue
		var pos:Vector2=shot.pos
		var direction:Vector2=shot.direction
		if kind=="arc" or kind=="snare":
			if int(shot.age)<=int(shot.flight):
				var phase:=clampf(float(shot.age)/float(shot.flight),0.0,1.0)
				var origin:Vector2=shot.start
				var destination:Vector2=shot.target
				shot.pos=origin.lerp(destination,phase)
				shot.height=sin(phase*PI)*10.0
				if int(shot.age)==int(shot.flight) and kind=="arc":
					area_hit(owner,shot.pos,11.0,int(shot.damage),ids,"arc")
					continue
				remaining.append(shot)
				continue
			# Snare lands, telegraphs a delayed field and bursts after
			# an obvious delay. It is distinct from a rear-drop trap.
			shot.height=0.0
			shot.armed=int(shot.age)>int(shot.flight)+48
			if int(shot.age)>=int(shot.flight)+144:
				area_hit(owner,pos,13.0,int(shot.damage),ids,"snare")
				continue
			remaining.append(shot)
			continue
		if kind=="mine" or kind=="decoy":
			shot.armed=int(shot.age)>=42
			if shot.remaining<=0:continue
			var trigger:=false
			if shot.armed:
				for id in ids:
					if id==owner:continue
					var p:ArenaPlayer=players[id]
					if p.alive and p.immune_ticks==0 and p.car.position.distance_to(pos)<(3.9 if kind=="mine" else 3.2):
						trigger=true
						break
			if trigger:
				area_hit(owner,pos,8.0 if kind=="mine" else 7.0,int(shot.damage),ids,kind)
				continue
			remaining.append(shot)
			continue
		if kind=="orbit":
			var home:ArenaPlayer=players[owner]
			if not home.alive or shot.remaining<=0:continue
			shot.orbit_angle=float(shot.orbit_angle)+3.0*DT
			direction=Vector2.from_angle(shot.orbit_angle)
			var end:=home.car.position+direction*4.5
			var hit:=first_victim(owner,pos,end,ids,2.2)
			if not String(hit.id).is_empty():
				queue_hit(owner,hit.id,int(shot.damage))
				add_effect("orbit",end,1.5,10)
				continue
			shot.pos=end
			shot.direction=direction
			remaining.append(shot)
			continue
		if kind=="orb":
			var nearest:=INF
			var toward:=direction
			for id in ids:
				if id==owner:continue
				var target:ArenaPlayer=players[id]
				if not target.alive or target.immune_ticks>0:continue
				var delta:=target.car.position-pos
				if delta.length()<nearest and delta.length()<95.0:
					nearest=delta.length()
					toward=delta.normalized()
			direction=Vector2.from_angle(rotate_toward(direction.angle(),toward.angle(),1.75*DT))
			shot.direction=direction
		var endpoint:=pos+direction*float(shot.speed)*DT
		var hit:=first_victim(owner,pos,endpoint,ids,2.1)
		if not String(hit.id).is_empty():
			queue_hit(owner,hit.id,int(shot.damage),kind=="freeze")
			add_effect(kind,pos.lerp(endpoint,float(hit.at)),1.8,8)
			continue
		shot.pos=endpoint
		if shot.remaining>0 and endpoint.length()<ARENA_RADIUS+3.0:remaining.append(shot)
	projectiles=remaining

func _apply_damage(ids:Array) -> void:
	for id in ids:
		if not pending_damage.has(id):continue
		var p:ArenaPlayer=players[id]
		if not p.alive:continue
		var amounts:Dictionary=pending_damage[id]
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
		var raw_total:=total
		if p.shield_ticks>0 and p.shield_hp>0:
			var blocked:=mini(total,p.shield_hp)
			total-=blocked
			p.shield_hp-=blocked
			add_effect("shield",p.car.position,3.1,12)
			if p.shield_hp==0:p.shield_ticks=0
		if total<=0:continue
		if pending_freeze.has(id):p.frozen_ticks=maxi(p.frozen_ticks,FREEZE_TICKS)
		var applied:=mini(total,p.health)
		for shooter in owners:
			if players.has(shooter):
				var owner:ArenaPlayer=players[shooter]
				owner.damage_dealt+=roundi(float(amounts[shooter])*float(applied)/float(maxi(raw_total,1)))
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

# Centimetre snapshot precision is far below the visual vehicle scale;
# avoid sending unnecessary floating digits in bounded realtime packets.
static func q(value:float, precision:float=100.0) -> float:
	return roundf(value*precision)/precision

func snapshot() -> Dictionary:
	var public_players:Array[Dictionary]=[]
	var public_crates:Array[Dictionary]=[]
	var public_projectiles:Array[Dictionary]=[]
	var public_effects:Array[Dictionary]=[]
	for id in ordered_ids():
		var p:ArenaPlayer=players[id]
		var car:=p.car
		public_players.append({
			"id":p.id,"name":p.name,"x":q(car.position.x),"z":q(car.position.y),
			"heading":q(car.heading,1000.0),"vx":q(car.velocity.x),"vz":q(car.velocity.y),
			"health":p.health,"score":p.score,"alive":p.alive,"weapon":p.weapon,
			"ammo":p.ammo,"respawn":q(float(p.respawn_ticks)*DT),
			"steering":q(car.steering,1000.0),"slip":q(car.rear_slip_energy,1000.0),"braking":car.braking,
			"shield":q(float(p.shield_ticks)*DT),"shield_hp":p.shield_hp,"invulnerable":q(float(p.immune_ticks)*DT),"frozen":q(float(p.frozen_ticks)*DT),"turbo":q(float(p.turbo_ticks)*DT),
			"deaths":p.deaths,"damage_dealt":p.damage_dealt})
	for c in crates:
		var pos:Vector2=c.pos
		public_crates.append({"id":c.id,"x":q(pos.x),"z":q(pos.y),"available":c.available,"kind":"mystery" if random_loot else c.kind})
	for shot in projectiles:
		var pos:Vector2=shot.pos
		var direction:Vector2=shot.direction
		public_projectiles.append({"id":shot.id,"x":q(pos.x),"z":q(pos.y),"heading":q(direction.angle(),1000.0),"kind":shot.kind,
			"height":q(float(shot.height)),"armed":shot.armed,"radius":q(float(shot.radius)),"owner":shot.owner,"vx":q(direction.x*float(shot.speed)),"vz":q(direction.y*float(shot.speed))})
	for effect in effects:
		var pos:Vector2=effect.pos
		var end:Vector2=effect.end
		public_effects.append({"id":effect.id,"kind":effect.kind,"x":q(pos.x),"z":q(pos.y),"end_x":q(end.x),"end_z":q(end.y),"radius":q(float(effect.radius)),"remaining":q(float(effect.remaining)*DT)})
	return {"players":public_players,"crates":public_crates,"projectiles":public_projectiles,"effects":public_effects,
		"time_left":q(maxf(0.0,float(round_duration*TICK_RATE-tick)*DT)),"winner":winner,"started":started,
		"round_over":round_over,"tick":tick,"radius":ARENA_RADIUS,"goal":score_limit,"max_players":player_limit,"round_seconds":round_duration}
