extends RefCounted

# Drive through three junctions using the same throttle/steering inputs as play.
var leg := 0


func steer(position: Vector2, heading: float) -> float:
	var angle: float = [PI,PI*1.5,TAU,PI*1.5][leg]
	var distance: float = [position.x+36,position.y+36,36-position.x,100.0][leg]
	if leg < 3 and distance < 18:
		leg += 1
	return clampf(wrapf(angle-heading,-PI,PI)*5,-1.0,1.0)
