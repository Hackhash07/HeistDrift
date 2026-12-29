extends SceneTree
const City=preload("res://art/city.gd")
var checks:=0
var failed:=0

func check(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",reason)

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var city:=City.new()
	root.add_child(city)
	await process_frame
	var a:=city.streets
	var count:=0
	for key in a.parts.batches: count+=a.parts.batches[key].size()
	print("Architecture lots ",a.facade_count," entries ",a.entry_count," physical apertures ",a.windows," boxes ",a.measured_boxes," batches ",a.parts.batches.size()," plants ",a.planter_transforms.size()," signs ",a.signs," outside ",a.outside_footprint)
	check(city.architecture_counts.size()==6 and city.architecture_counts.min()>0,"six architectural recipes present across the district")
	check(a.facade_count>=85 and a.entry_count==a.facade_count,"distinct individual street lots and recessed entrances")
	check(a.windows>850,"physical window, frame and sill modules")
	check(a.outside_footprint==0,"new local geometry remains inside blocked city footprint")
	check(count==a.measured_boxes and count<=18000,"bounded batched box geometry")
	check(a.parts.batches.size()<=85,"bounded static material draw batches")
	check(a.planter_transforms.size()>40 and a.signs>=36,"street frontage details and differentiated signs")
	check(a.sign_nodes.size()==a.signs,"all sign nodes attached")
	print("%d architecture checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
