extends RefCounted

const Block = preload("res://game/block.gd")
const RANGE := 45.0
const HALF_ANGLE := 1.10
const NEAR := 7.0
const CAPTURE_DISTANCE := 5.8
const HOLD_TIME := 1.25
const ESCAPE_TIME := 3.25
const CHASING := 0
const LOST := 1
const CAUGHT := 2
const ESCAPED := 3

var observed_direction := Vector2.ZERO
var observed_velocity := Vector2.ZERO
var observed_turn_rate := 0.0
var vision_range := RANGE
var search_point := Vector2.ZERO
var sweeping := false
var district := false
var open_view := false
var state := CHASING
var last_seen := Vector2.ZERO
var unseen_time := 0.0
var contact_time := 0.0


static func sees(origin: Vector2, facing: Vector2, target: Vector2, city := false, sight_range := RANGE, unobstructed := false) -> bool:
	var delta := target - origin
	var distance := delta.length()
	if distance > sight_range:
		return false
	if distance > NEAR and facing.dot(delta) < cos(HALF_ANGLE) * distance:
		return false
	return unobstructed or Block.line_clear(origin, target, 0.0, city)


func finished() -> bool:
	return state == CAUGHT or state == ESCAPED


# Only this perception step receives the player's live position.
func observe(origin: Vector2, facing: Vector2, target: Vector2, dt: float, contact_weight := 1.0) -> void:
	if finished():
		return
	if sees(origin, facing, target, district, vision_range, open_view):
		if state == CHASING and dt>0.0 and last_seen.distance_to(target)<1.0:
			var previous_velocity:=observed_velocity
			observed_velocity = observed_velocity.lerp((target-last_seen)/dt,0.20)
			if previous_velocity.length()>5.0 and observed_velocity.length()>5.0:
				var measured:=clampf(previous_velocity.angle_to(observed_velocity)/dt,-1.4,1.4)
				observed_turn_rate=lerpf(observed_turn_rate,measured,clampf(dt*5.0,0.0,1.0))
		elif state == LOST:
			observed_velocity = Vector2.ZERO
			observed_turn_rate=0.0
		if state == CHASING and dt > 0.0 and last_seen.distance_to(target) < 1.0:
			observed_direction = observed_direction.lerp((target-last_seen).normalized(),0.22)
		elif state == LOST:
			observed_direction = Vector2.ZERO
		sweeping = false
		state = CHASING
		last_seen = target
		unseen_time = 0.0
		if origin.distance_to(target) <= CAPTURE_DISTANCE:
			contact_time += dt * clampf(contact_weight,0.0,1.0)
			if contact_time >= HOLD_TIME:
				state = CAUGHT
		else:
			contact_time = 0.0
	else:
		state = LOST
		contact_time = 0.0
		unseen_time += dt
		if unseen_time >= ESCAPE_TIME:
			state = ESCAPED


# Visit the reported spot first. If still blind, sweep the nearest junction
# along the last observed direction, without reading the live vehicle.
func search_target(unit: Vector2) -> Vector2:
	if state != LOST:
		return last_seen
	if not sweeping and unit.distance_to(last_seen) <= 8.0:
		var direction := observed_direction.normalized()
		if direction == Vector2.ZERO:
			direction = (last_seen - unit).normalized()
		var projected := last_seen + direction*36.0
		var cell := ((projected - Vector2(36,36))/72.0).round()
		var edge := Block.boundary()-10.0
		search_point = projected if Block.unbounded else (cell*72.0 + Vector2(36,36)).clampf(-edge,edge)
		sweeping = true
	return search_point if sweeping else last_seen
