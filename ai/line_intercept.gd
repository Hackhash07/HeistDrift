extends RefCounted
# One visible patrol commits to a predicted crossing. The player can
# change course after the warning. Never steer the crossing after lock.
var line:=Vector2.ZERO
var straight_time:=0.0
var unit:=-1
var until:=0.0
var ready:=0.0
var target:=Vector2.ZERO
var count:=0
var pass_time:=0.0
var start_hits:=0
var dodges:=0
var steered:=false
var origin:=Vector2.ZERO
var course:=Vector2.ZERO
var celebrate_until:=0.0

func observe(velocity:Vector2,dt:float)->void:
	if velocity.length()<12.0 or line.dot(velocity.normalized())<0.985:
		line=velocity.normalized()
		straight_time=0.0
	else:
		straight_time+=dt

func consider(index:int,car,eye,now:float)->bool:
	if unit>=0 or now<ready or straight_time<1.0:return false
	var motion:Vector2=eye.observed_velocity
	if motion.length()<23.0 or motion.normalized().dot(line)<0.98:return false
	var axis:=motion.normalized()
	var relative:Vector2=car.position-eye.last_seen
	var along:=relative.dot(axis)
	var side:=absf(relative.cross(axis))
	if along<82 or along>119 or side>14 or car.forward().dot(axis)>-0.83:return false
	var eta:float=along/(motion.length()+maxf(20.0,-car.velocity.dot(axis)))
	if eta<1.40 or eta>2.45:return false
	# Extend past the expected crossing so pursuit steering continues
	# through it. Allow for turn-in delay with a short lateral overshoot.
	var lateral:=relative-axis*along
	target=eye.last_seen+motion*eta-axis*16.0-lateral*0.56
	origin=eye.last_seen
	course=axis
	pass_time=now+eta
	steered=false
	unit=index
	until=now+eta+0.3
	ready=until+4.0
	count+=1
	return true

# Score only an actual change of line without taking a hit. The prediction
# remains frozen even if the player turns or the cruiser loses sight.
func resolve(player,now:float,hits:int)->void:
	if unit<0:return
	steered=steered or absf(player.steering)>0.20
	if now<until:return
	# A full car width is enough for a late glancing miss.
	if steered and hits==start_hits and absf((player.position-origin).cross(course))>2.0:
		dodges+=1
		celebrate_until=now+1.4
	unit=-1

func cue(now:float)->String:
	if unit>=0 and now<pass_time:return "SWERVE"
	if now<celebrate_until:return "EVADED"
	return ""
