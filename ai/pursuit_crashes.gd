extends RefCounted
# A hard physical police collision near a recent player dodge earns a wreck.
const DODGE_WINDOW:=2.4
const MIN_SPEED:=6.0
const MIN_CLOSING:=6.5
const NEAR_RANGE:=70.0
const CRASH_RANGE:=55.0
const SAMPLE_INTERVAL:=0.10
const WRECK_MIN_TIME:=3.0
var near_at:Dictionary={}
var sample_at:=-INF
var dodge_time:=-INF
var wrecks:Dictionary={}
var spin:Dictionary={}
var pending:Array[Dictionary]=[]
var last_time:=-INF
var last_position:=Vector2.ZERO
var total:=0

func observe_dodge(player,cars:Array,active:Array,time:float)->void:
	# Keep a short history of nearby cars. Steering and the two cars need
	# not reach their thresholds on the same physics tick.
	if time>=sample_at:
		sample_at=time+SAMPLE_INTERVAL
		for i in cars.size():
			if not active[i] or wrecks.has(i):continue
			if cars[i].position.distance_squared_to(player.position)<=NEAR_RANGE*NEAR_RANGE:
				near_at[i]=time
	# Steering is the actual smoothed vehicle response, including touch.
	if absf(player.steering)>=0.55 and player.velocity.length()>=MIN_SPEED:
		dodge_time=time

func credited(i:int,j:int,closing:float,point:Vector2,player_position:Vector2,time:float)->bool:
	if closing<MIN_CLOSING or time-dodge_time>DODGE_WINDOW:return false
	if point.distance_squared_to(player_position)>CRASH_RANGE*CRASH_RANGE:return false
	if wrecks.has(i) or wrecks.has(j):return false
	# Both vehicles must have been near the player recently.
	return time-float(near_at.get(i,-INF))<=DODGE_WINDOW and time-float(near_at.get(j,-INF))<=DODGE_WINDOW

func wreck(i:int,j:int,point:Vector2,time:float,cars:Array,velocity_i:Vector2,velocity_j:Vector2)->void:
	if wrecks.has(i) or wrecks.has(j):return
	for index in [i,j]:
		wrecks[index]=time
		var car=cars[index]
		# Retain the collision's momentum. The impulse at an offset
		# contact also turns the wreck as it slides to a stop.
		var before:=velocity_i if index==i else velocity_j
		var lever:Vector2=point-car.position
		spin[index]=clampf(lever.cross(car.velocity-before)/1.6,-3.0,3.0)
		car.velocity*=0.72
		car.damage=1.0
		car.impact=1.0
		car.panel_wear=Vector4.ONE
	total+=1
	last_time=time
	last_position=point
	if pending.size()>=16:pending.pop_front()
	pending.append({"position":point,"time":time,"units":Vector2i(i,j)})

func take_events()->Array[Dictionary]:
	var events:=pending
	pending=[]
	return events
