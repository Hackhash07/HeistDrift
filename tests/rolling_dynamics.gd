extends SceneTree
const Car=preload("res://game/car.gd")
const Block=preload("res://game/block.gd")
const DT:=1.0/60.0
var failures:=0
var checks:=0

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func profile(target:float,rolling:bool)->Dictionary:
	var car:=Car.new()
	car.sport=true
	car.arcade_dry_fx=true
	car.rolling_dry=rolling
	car.position=Vector2(0,36)
	var frames:=0
	while car.velocity.length()<target and frames<200:
		car.drive(1,0,false,DT)
		frames+=1
	var p:=car.position
	var scrub:=0.0
	for tick in 180:
		if car.velocity.x<=0:break
		car.drive(-1,0,false,DT)
		scrub=maxf(scrub,car.brake_scrub)
	var distance:=car.position.distance_to(p)
	car.velocity=Vector2(target,0)
	for tick in 30:car.drive(1,1,true,DT)
	var angle:=absf(rad_to_deg(car.velocity.angle_to(car.forward())))
	var speed:=car.velocity.length()
	for tick in 30:car.drive(1,0,false,DT)
	return {"frames":frames,"stop":distance,"slip":angle,"retained":speed,"recovered":absf(rad_to_deg(car.velocity.angle_to(car.forward()))),"scrub":scrub}

func _initialize()->void:
	Block.unbounded=true
	for target in [10,20,28]:
		var old:=profile(target,false)
		var next:=profile(target,true)
		print(target," m/s original ",old," rolling ",next)
		check(next.frames==old.frames,"unchanged acceleration")
		check(next.stop>old.stop*1.2 and next.stop<old.stop*1.5 and next.scrub>0.0,"controlled braking")
		check(absf(next.slip-old.slip)<4 and next.retained>old.retained*0.96 and next.recovered<2.0,"drift and recovery")
	var a:=Car.new()
	a.sport=true
	a.rolling_dry=true
	var low:=0.0
	var high:=0.0
	for tick in 1200:
		a.drive(1,0,false,DT)
		low=minf(low,a.compression)
		high=maxf(high,a.compression)
	print("Spring extent ",low," to ",high)
	check(low< -0.01 and high>0.01 and low>=-0.04 and high<=0.045,"dip and crest travel")
	for offset in [0.0,0.75,1.5]:
		var b:=Car.new()
		b.position=Vector2(8,offset)
		b.heading=PI
		a.position=Vector2.ZERO
		a.velocity=Vector2(30,0)
		b.velocity=Vector2(-40,0)
		var peak:=0.0
		for tick in 8:
			a.advance(DT)
			b.advance(DT)
			peak=maxf(peak,a.separate(b))
		check(peak>20 and a.position.x<b.position.x and a.velocity.length()+b.velocity.length()<=70.01,"closing collision without pass-through or added energy")
	print(checks," rolling dynamics checks, ",failures," failures")
	quit(1 if failures else 0)
