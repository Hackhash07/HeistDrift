extends RefCounted
# Deterministic, game-only controller for regression and future rendering.
const Run = preload("res://game/run.gd")
const PATH := [Vector2(-36,36),Vector2(-108,36),Vector2(-108,-108),Vector2(108,-108),Vector2(108,-36),Vector2(36,-36),Vector2(36,-86)]
var leg := 0

func input_for(game: Run) -> Vector2:
	var c := game.player
	if c.position.distance_to(PATH[leg])<12.0 and leg<PATH.size()-1:
		leg += 1
	var delta: Vector2 = PATH[leg]-c.position
	var err := c.forward().angle_to(delta)
	var speed := c.velocity.length()
	var target := 26.0 if absf(err)<0.30 else 13.0
	if game.stage==Run.RETURN: target = minf(target,18.0)
	if leg<PATH.size()-1 and delta.length()<23.0: target=minf(target,18.0)
	var throttle := 1.0 if speed<target else (-1.0 if speed>target+2.0 else 0.0)
	return Vector2(throttle,clampf(err*4.0,-1,1))
