extends SceneTree
const P=preload("res://game/road_profile.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func _initialize()->void:
	var lo:=INF
	var hi:=-INF
	var max_slope:=0.0
	var max_error:=0.0
	var normal_error:=0.0
	var jump:=0.0
	var rng:=RandomNumberGenerator.new()
	rng.seed=912803
	for i in 16000:
		var p:=Vector2(rng.randf_range(-5000,5000),rng.randf_range(-5000,5000))
		var h:=P.height(p)
		lo=minf(lo,h);hi=maxf(hi,h)
		var g:=P.gradient(p)
		max_slope=maxf(max_slope,g.length())
		var e:=0.025
		var numeric:=Vector2((P.height(p+Vector2(e,0))-P.height(p-Vector2(e,0)))/(2*e),(P.height(p+Vector2(0,e))-P.height(p-Vector2(0,e)))/(2*e))
		max_error=maxf(max_error,numeric.distance_to(g))
		var n:=P.surface_normal(p)
		normal_error=maxf(normal_error,maxf(absf(n.length()-1),absf(n.dot(Vector3(1,g.x,0)))))
		jump=maxf(jump,absf(P.height(p+Vector2(0.1,0))-h))
	check(hi>1.5 and lo< -1.5 and hi-lo>3.0,"real meter-scale rises and dips rather than a flat plane")
	check(lo>=-1.961 and hi<=1.961,"bounded vertical profile")
	check(max_slope<0.20,"smooth driveable slope under 12 degrees")
	check(max_error<0.006,"analytic gradient agrees with sampled actual height")
	check(normal_error<0.00002,"unit normal perpendicular to actual surface tangent")
	check(jump<0.020,"continuous surface across arbitrary positions")
	print("Road profile ",checks," checks, ",failures," failures; measured height ",lo,"..",hi," m, max slope ",max_slope," gradient error ",max_error)
	quit(1 if failures else 0)
