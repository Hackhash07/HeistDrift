extends SceneTree

const Car = preload("res://game/car.gd")
const DT := 1.0/60.0
var failed := 0


func require(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL  ",message)
		failed += 1


func _initialize() -> void:
	for initial in [9.0,16.0,23.0]:
		var car := Car.new()
		car.district = true
		car.position = Vector2(26,30)
		car.velocity = Vector2(initial,0)
		for tick in range(30):
			car.drive(1.0,1.0,true,DT)
		var speed := car.velocity.length()
		var slip := absf(rad_to_deg(car.velocity.angle_to(car.forward())))
		require(car.sliding and slip>15 and slip<45,"controlled slip")
		require(speed>initial*0.8,"retained at least 80% speed")
		for tick in range(30):
			car.drive(1.0,-1.0 if tick<6 else 0.0,false,DT)
		var error := absf(rad_to_deg(car.velocity.angle_to(car.forward())))
		require(not car.sliding and error<4.0,"recovers after countersteer")
		print("%.0f m/s start, %.2f m/s drift, %.1f deg slip, %.2f deg recovered" % [initial,speed,slip,error])
	var car := Car.new()
	car.position = Vector2(42,36)
	car.velocity = Vector2(22,4)
	for tick in range(10):
		car.drive(0,0,false,DT)
	require(car.impact>0.0 and car.velocity.x<=0 and car.velocity.y>0,"impact preserves tangential speed")
	print("10 handling checks, %d failures" % failed)
	quit(1 if failed else 0)
