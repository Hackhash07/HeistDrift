extends SceneTree
const Car = preload("res://game/car.gd")
var checks := 0
var failed := 0
const DT := 1.0/60.0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",what)

func sample(wet: bool) -> Dictionary:
	var c := Car.new()
	c.district=true
	c.wet_road=wet
	c.position=Vector2(-108,-10)
	c.heading=PI/2
	c.velocity=c.forward()*18.0
	var start := c.position
	var tick := 0
	while c.velocity.dot(c.forward())>0.05 and tick<180:
		c.drive(-1,0,false,DT)
		tick+=1
	var distance := start.distance_to(c.position)
	c=Car.new();c.district=true;c.wet_road=wet;c.position=Vector2(36,36);c.heading=0;c.velocity=c.forward()*16.0
	for i in range(30): c.drive(1,1,true,DT)
	var speed := c.velocity.length()
	var slip := rad_to_deg(absf(c.velocity.angle_to(c.forward())))
	for i in range(30): c.drive(0,-0.2 if i<6 else 0.0,false,DT)
	var recovery := rad_to_deg(absf(c.velocity.angle_to(c.forward())))
	return {"distance":distance,"ticks":tick,"speed":speed,"slip":slip,"recovery":recovery,"grip":c.grip}

func _initialize() -> void:
	var dry := sample(false)
	var wet := sample(true)
	print("Classic: ",dry)
	print("Wet: ",wet)
	check(wet.distance>dry.distance*1.10 and wet.distance<dry.distance*1.5,"wet braking distance longer but bounded")
	check(wet.slip>dry.slip and wet.slip<48.0,"greater but limited wet sideslip")
	check(wet.speed<dry.speed and wet.speed>10.0,"wet drift scrubs speed without stopping")
	check(wet.recovery>dry.recovery and wet.recovery<3.0 and wet.grip==1.0,"slower recovery, controllable within half second")
	print("%d wet handling checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
