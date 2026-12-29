extends RefCounted

# Deterministic driving inputs for native replay/benchmark, not a player bot.
# The normal player controls are unchanged; no teleports or assistance.
const Run=preload("res://game/run.gd")
var points: Array[Vector2]=[Vector2(-252,40),Vector2(-252,-108),Vector2(36,-108),Vector2(36,-252),Vector2(324,-252),Vector2(324,36),Vector2(36,36)]
var leg:=0
var completed:=0

func input_for(game:Run)->Vector2:
	var car:=game.player
	if car.position.distance_to(points[leg])<14.0:
		leg=(leg+1)%points.size()
		completed+=1
	var angle:=car.forward().angle_to(points[leg]-car.position)
	var target:=26.0 if absf(angle)<0.3 else 14.0
	return Vector2(1.0 if car.velocity.length()<target else (-1.0 if car.velocity.length()>target+2.0 else 0.0),clampf(angle*4.0,-1.0,1.0))
