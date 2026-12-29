extends RefCounted
## Shared deterministic continuous dry-asphalt elevation, in meters.
## Original 2D arcade simulation stays in X/Z; render contact heights and
## normals follow this exact analytic profile. No invisible walls or jumps.
static func height(p:Vector2)->float:
	return 0.88*sin(p.x*0.071+p.y*0.027)+0.60*sin(p.y*0.084-p.x*0.023+0.7)+0.34*sin(p.x*0.143+p.y*0.061+1.3)+0.14*sin(p.x*0.242-p.y*0.137+2.0)

static func gradient(p:Vector2)->Vector2:
	var a:=0.88*cos(p.x*0.071+p.y*0.027)
	var b:=0.60*cos(p.y*0.084-p.x*0.023+0.7)
	var c:=0.34*cos(p.x*0.143+p.y*0.061+1.3)
	var d:=0.14*cos(p.x*0.242-p.y*0.137+2.0)
	return Vector2(a*0.071-b*0.023+c*0.143+d*0.242,a*0.027+b*0.084+c*0.061-d*0.137)

static func surface_normal(p:Vector2)->Vector3:
	var g:=gradient(p)
	return Vector3(-g.x,1.0,-g.y).normalized()
