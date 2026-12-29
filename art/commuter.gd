extends Node3D
const Boxes=preload("res://art/boxes.gd")
const Car=preload("res://game/car.gd")
var brakes:=Node3D.new()
var chassis:=Node3D.new()
var wheels:Array[Node3D]=[]
var body_material:=StandardMaterial3D.new()
var base_paint:=Color.WHITE
var previous:=Vector2.ZERO
var prior_valid:=false
var last_damage:=-1.0

# Original low-poly commuter silhouette. Longitudinal profiles taper hood,
# trunk, shoulder and roof instead of the old rectangular body/cabin boxes.
func skin(stations:Array,cabin:bool,material:Material)->void:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous_ring:=PackedVector3Array()
	for index in stations.size():
		var q:Array=stations[index]
		var x:float=q[0];var w:float=q[1];var low:float=q[2];var h:float=q[3]
		var ring:=PackedVector3Array([
			Vector3(x,low,-w*0.84),Vector3(x,low,w*0.84),Vector3(x,low+0.18,w),
			Vector3(x,h-0.11,w*(0.88 if cabin else 0.97)),Vector3(x,h,w*0.73),
			Vector3(x,h,-w*0.73),Vector3(x,h-0.11,-w*(0.88 if cabin else 0.97)),Vector3(x,low+0.18,-w)])
		if not previous_ring.is_empty():
			for j in ring.size():
				var k:=(j+1)%ring.size()
				for v in [previous_ring[j],ring[k],ring[j],previous_ring[j],previous_ring[k],ring[k]]: surface.add_vertex(v)
		if index==0 or index==stations.size()-1:
			for j in range(1,ring.size()-1):
				for v in ([ring[0],ring[j],ring[j+1]] if index==0 else [ring[0],ring[j+1],ring[j]]):surface.add_vertex(v)
		previous_ring=ring
	surface.generate_normals()
	var node:=MeshInstance3D.new()
	node.mesh=surface.commit()
	node.material_override=material
	chassis.add_child(node)

func build(i:int)->void:
	var paint:String=["526982","983e38","beaa84","41635c","8d8894"][i%5]
	base_paint=Color(paint)
	body_material.albedo_color=base_paint
	body_material.roughness=0.43
	body_material.metallic=0.18
	body_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	var glazing:=StandardMaterial3D.new()
	glazing.albedo_color=Color("15263a")
	glazing.roughness=0.26
	glazing.metallic=0.27
	glazing.cull_mode=BaseMaterial3D.CULL_DISABLED
	var b:=Boxes.new()
	var lamps:=Boxes.new()
	var high:=0.19 if i%2==0 else 0.0
	add_child(chassis)
	chassis.add_child(brakes)
	skin([[-2.18,0.82,0.27,0.69],[-1.96,0.95,0.27,0.84],[-1.48,1.0,0.31,0.91],[-0.92,0.97,0.30,0.88],[0.94,0.98,0.29,0.88],[1.42,0.99,0.29,0.85],[1.98,0.93,0.25,0.72],[2.18,0.79,0.24,0.61]],false,body_material)
	skin([[-1.48,0.72,0.87,0.98],[-0.96,0.87,0.88,1.35+high],[-0.52,0.89,0.88,1.48+high],[0.38,0.86,0.88,1.47+high],[1.04,0.73,0.87,1.03]],true,glazing)
	b.box(Vector3(-0.1,1.49+high,0),Vector3(1.04,0.075,1.31),paint)
	b.box(Vector3(2.18,0.48,0),Vector3(0.07,0.18,0.97),"202837")
	b.box(Vector3(-2.19,0.45,0),Vector3(0.07,0.15,1.00),"202837")
	for side in [-1,1]:
		b.box(Vector3(2.17,0.65,0.59*side),Vector3(0.08,0.10,0.43),"e8f5ff",1.8)
		b.box(Vector3(-2.17,0.70,0.60*side),Vector3(0.08,0.10,0.46),"ec2740",0.8)
		lamps.box(Vector3(-2.23,0.70,0.60*side),Vector3(0.045,0.12,0.48),"ff1629",3.0)
		b.box(Vector3(0.56,1.06,side*0.95),Vector3(0.23,0.10,0.23),paint)
		b.box(Vector3(-0.18,0.74,side*0.99),Vector3(0.16,0.038,0.028),"9fadb6")
		for axle in [-1.39,1.39]:
			var tire:=CylinderMesh.new()
			tire.top_radius=0.36;tire.bottom_radius=0.36;tire.height=0.29;tire.radial_segments=12
			var mat:=StandardMaterial3D.new();mat.albedo_color=Color("101529");mat.roughness=0.87;tire.material=mat
			var pivot:=Node3D.new();pivot.position=Vector3(axle,0.36,side*0.92);add_child(pivot)
			var hub:=Node3D.new();pivot.add_child(hub);wheels.append(pivot)
			var wheel:=MeshInstance3D.new();wheel.mesh=tire;wheel.rotation.x=PI/2;hub.add_child(wheel)
			var rim:=CylinderMesh.new();rim.top_radius=0.23;rim.bottom_radius=0.23;rim.height=0.306;rim.radial_segments=12
			var alloy:=StandardMaterial3D.new();alloy.albedo_color=Color("818b99");alloy.roughness=0.43;alloy.metallic=0.32;rim.material=alloy
			var rim_node:=MeshInstance3D.new();rim_node.mesh=rim;rim_node.rotation.x=PI/2;hub.add_child(rim_node)
	b.build(chassis)
	lamps.build(brakes)

func sync(car:Car)->void:
	var travel:=(car.position-previous).dot(car.forward()) if prior_valid else 0.0
	previous=car.position;prior_valid=true
	position=Vector3(car.position.x,0,car.position.y)
	rotation.y=-car.heading
	chassis.position.y=car.compression
	chassis.rotation.z=clampf(car.load_shift.x*0.0014,-0.045,0.045)
	chassis.rotation.x=-clampf(car.load_shift.y*0.0018,-0.065,0.065)
	brakes.visible=car.braking
	for wheel in wheels:
		if absf(travel)<2.0: wheel.get_child(0).rotation.z-=travel/0.36
		wheel.rotation.y=-car.steering*0.32 if wheel.position.x>0 else 0.0
		wheel.rotation.x=-signf(wheel.position.z)*0.013+clampf(car.load_shift.y*0.001,-0.04,0.04)
	if absf(last_damage-car.damage)>0.001:
		body_material.albedo_color=base_paint.lerp(Color("32303a"),car.damage*0.48)
		body_material.roughness=0.43+car.damage*0.31
		last_damage=car.damage
