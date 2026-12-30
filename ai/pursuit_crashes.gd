extends RefCounted
# Credit only a nearby front/rear collision following a sharp player dodge.
const DODGE_WINDOW:=1.5
const MIN_SPEED:=10.0
const MIN_CLOSING:=10.0
const REAR_RANGE:=32.0
const FRONT_RANGE:=55.0
const CRASH_RANGE:=42.0
const WRECK_MIN_TIME:=3.0
var rear:Dictionary={}
var front:Dictionary={}
var dodge_time:=-INF
var steer_latched:=false
var wrecks:Dictionary={}
var pending:Array[Dictionary]=[]
var last_time:=-INF
var total:=0

func observe_dodge(player,cars:Array,active:Array,time:float)->void:
	var steering:=absf(player.steering)
	if steering<0.35:steer_latched=false
	if steering<0.70 or steer_latched:return
	steer_latched=true
	if player.velocity.length()<MIN_SPEED:return
	var forward:Vector2=player.forward()
	rear.clear();front.clear()
	for i in cars.size():
		if not active[i] or wrecks.has(i):continue
		var delta:Vector2=cars[i].position-player.position
		var along:=delta.dot(forward)
		var facing:float=cars[i].forward().dot(forward)
		if along<0.0 and delta.length()<=REAR_RANGE and facing>0.25:rear[i]=true
		elif along>0.0 and delta.length()<=FRONT_RANGE and facing<0.35:front[i]=true
	dodge_time=time if not rear.is_empty() and not front.is_empty() else -INF

func credited(i:int,j:int,closing:float,point:Vector2,player_position:Vector2,time:float)->bool:
	if closing<MIN_CLOSING or time-dodge_time>DODGE_WINDOW: return false
	if point.distance_squared_to(player_position)>CRASH_RANGE*CRASH_RANGE:return false
	if wrecks.has(i) or wrecks.has(j):return false
	return (rear.has(i) and front.has(j)) or (rear.has(j) and front.has(i))

func wreck(i:int,j:int,point:Vector2,time:float,cars:Array)->void:
	if wrecks.has(i) or wrecks.has(j):return
	for index in [i,j]:
		wrecks[index]=time
		var car=cars[index]
		car.velocity*=0.18
		car.damage=1.0
		car.impact=1.0
		car.panel_wear=Vector4.ONE
	total+=1
	last_time=time
	if pending.size()>=16:pending.pop_front()
	pending.append({"position":point,"time":time,"units":Vector2i(i,j)})

func take_events()->Array[Dictionary]:
	var events:=pending
	pending=[]
	return events
