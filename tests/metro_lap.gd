extends RefCounted
const Run=preload("res://game/run.gd")
var points := [Vector2(-252,36),Vector2(-252,-108),Vector2(36,-108),Run.SAFEHOUSE]
var speed := 22.0
var leg := 0

func input_for(game: Run) -> Vector2:
	var car := game.player
	if car.position.distance_to(points[leg])<14 and leg<points.size()-1: leg+=1
	var angle := car.forward().angle_to(points[leg]-car.position)
	var target := speed if absf(angle)<0.35 else 15.0
	var v := car.velocity.length()
	return Vector2(1 if v<target else (-1 if v>target+2 else 0),clampf(angle*4,-1,1))
