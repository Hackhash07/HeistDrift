extends "res://art/vehicle.gd"

# Mesh adapted from zenox3d's BlendSwap model. See assets/CREDITS.md.
const MODEL = preload("res://assets/coupe.glb")
const GLASS=preload("res://art/car_glass.gdshader")
var finishes := {}
var source_model: Node3D
var cockpit:Node3D


func finish(key: String) -> Material:
	if finishes.has(key):
		return finishes[key]
	if key=="carbodymat":
		var paint:=ShaderMaterial.new()
		paint.shader=PAINT
		paint.set_shader_parameter("lacquer",Color("e51b29"))
		paint.set_shader_parameter("clearcoat",0.44)
		paint.set_shader_parameter("color_presence",0.07)
		paint.set_shader_parameter("dent_depth",0.048)
		finishes[key]=paint
		return paint
	if key=="glassmat":
		var glass:=ShaderMaterial.new()
		glass.shader=GLASS
		glass.set_shader_parameter("tint",Color(0.10,0.14,0.17))
		finishes[key]=glass
		return glass
	if key=="mirrormat":
		var mirror:=Detail.material(Color(0.63,0.68,0.72),0.075,0.94)
		finishes[key]=mirror
		return mirror
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("121828")
	match key:
		"tiremat","emptyblack","wheelwells","frontgrill","grid_panels":
			mat.albedo_color = Color("0b0e17")
			mat.roughness = 0.85
		"chrommat":
			mat.albedo_color=Color("aeb3b8")
			mat.roughness=0.23
			mat.metallic=0.84
		"exhausts":
			mat.albedo_color=Color("656c76")
			mat.roughness=0.34
			mat.metallic=0.78
		"headlightgroup":
			mat.albedo_color=Color("66717d")
			mat.roughness=0.19
			mat.metallic=0.67
		"grayplastic":
			mat.albedo_color=Color("24272b")
			mat.roughness=0.57
			mat.metallic=0.06
		"lightglass":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.80,0.87,0.92,0.20)
			mat.roughness=0.085
			mat.metallic=0.0
		"yellow_lid","redlamps","whitelamps","lens":
			var color := Color("d3faff")
			if key == "redlamps":
				color = Color("ff102a")
			if key == "yellow_lid":
				color = Color(ORANGE)
			mat.albedo_color = color
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier=0.6 if key=="lens" else (0.20 if key=="redlamps" else (0.025 if key=="whitelamps" else 0.0))
			mat.roughness=0.22 if key!="yellow_lid" else 0.40
	finishes[key] = mat
	return mat


func build(_is_police: bool) -> void:
	var model := MODEL.instantiate()
	source_model=model
	add_child(chassis)
	chassis.add_child(cargo)
	chassis.add_child(stops)
	chassis.add_child(model)
	var axles := {}
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in range(part.mesh.get_surface_count()):
			var mat: Material = part.get_active_material(i)
			var key := mat.resource_name.trim_prefix("HD_") if mat else ""
			part.set_surface_override_material(i,finish(key))
		var id := str(part.name)
		if id.begins_with("HD_rim") or id.begins_with("HD_tire"):
			var slot := id.replace("HD_rim","").replace("HD_tire","")
			if not axles.has(slot):
				var wheel := Node3D.new()
				wheel.position = part.position
				add_child(wheel)
				wheel.add_child(Node3D.new())
				axles[slot] = wheel
				wheels.append(wheel)
			part.reparent(axles[slot].get_child(0),false)
			part.position = Vector3.ZERO
	build_cockpit()
	for wheel in wheels:Detail.brake_detail(wheel,signf(wheel.position.z),true)
	build_case()
	cargo.position = Vector3(0.08,-0.285,0.0)
	# Keep the actual authored exterior. No bolt-on wing, orange side
	# skirts or invented rear-light strips; source lamps handle braking.
	# The legacy test-only case remains hidden in the real chase.


# A modest original enclosed cockpit fitted to the existing source glass
# bounds. All additions are inside the authored exterior and are NOT a
# manufacturer-accurate interior reconstruction.
func build_cockpit()->void:
	cockpit=Node3D.new()
	cockpit.name="OriginalCockpit"
	chassis.add_child(cockpit)
	var leather:=Detail.material(Color(0.085,0.087,0.091),0.69)
	var trim:=Detail.material(Color(0.035,0.038,0.042),0.55)
	var brushed:=Detail.material(Color(0.28,0.30,0.31),0.37,0.55)
	var accent:=Detail.material(Color(0.34,0.025,0.020),0.65)
	Detail.part(cockpit,Detail.rounded_box(Vector3(1.43,0.16,1.31),0.07),Vector3(0.12,0.64,0),trim,"CabinFloor")
	for side in [-1.0,1.0]:
		var z:float=side*0.34
		Detail.part(cockpit,Detail.rounded_box(Vector3(0.47,0.20,0.43),0.08),Vector3(-0.05,0.75,z),leather,"SeatCushion")
		var back:=Detail.part(cockpit,Detail.rounded_box(Vector3(0.16,0.43,0.40),0.065),Vector3(-0.28,0.92,z),leather,"SeatBack")
		back.rotation.z=0.20
		Detail.part(cockpit,Detail.rounded_box(Vector3(0.16,0.13,0.27),0.055),Vector3(-0.34,1.105,z),leather,"HeadRest")
		Detail.part(cockpit,Detail.rounded_box(Vector3(0.38,0.055,0.05),0.021),Vector3(-0.03,0.842,z+side*0.18),accent,"SeatBolster")
	Detail.part(cockpit,Detail.rounded_box(Vector3(0.34,0.19,1.29),0.062),Vector3(0.61,0.80,0),trim,"Dashboard")
	Detail.part(cockpit,Detail.rounded_box(Vector3(0.63,0.18,0.19),0.045),Vector3(0.22,0.78,0),trim,"CenterConsole")
	var wheel:=TorusMesh.new()
	wheel.inner_radius=0.105;wheel.outer_radius=0.145;wheel.rings=24;wheel.ring_segments=8
	var steering_node:=Detail.part(cockpit,wheel,Vector3(0.47,0.96,-0.34),leather,"SteeringWheel")
	steering_node.rotation.z=PI/2.0
	Detail.part(cockpit,Detail.rounded_box(Vector3(0.055,0.087,0.087),0.02),Vector3(0.47,0.96,-0.34),trim,"SteeringHub")
	for angle in [0.0,TAU/3.0,2.0*TAU/3.0]:
		var spoke:=Detail.part(cockpit,Detail.rounded_box(Vector3(0.033,0.10,0.026),0.008),Vector3(0.47,0.96+cos(angle)*0.068,-0.34+sin(angle)*0.068),brushed,"SteeringSpoke")
		spoke.rotation.x=angle
	Detail.part(cockpit,Detail.rounded_box(Vector3(0.12,0.079,0.28),0.018),Vector3(0.60,0.965,-0.34),brushed,"InstrumentBinnacle")
	# Closed rear cover beneath authored rear glazing avoids an empty hole.
	Detail.part(cockpit,Detail.rounded_box(Vector3(0.84,0.12,0.93),0.055),Vector3(-1.07,0.93,0),trim,"RearBayCover")
	for side in [-1.0,1.0]:
		Detail.part(cockpit,Detail.rounded_box(Vector3(0.62,0.04,0.24),0.015),Vector3(-1.12,1.003,side*0.24),brushed,"RearBayTrim")

func enable_dry_art()->void:
	var rubber:=ShaderMaterial.new()
	rubber.shader=preload("res://art/dry_rubber.gdshader")
	rubber.set_shader_parameter("rolling_surface",terrain_contact)
	# Wheels are reparented out of source_model by build(); retain every
	# original tire and rim mesh and change only tire surface material.
	for wheel in wheels:
		for part in wheel.find_children("*","MeshInstance3D",true,false):
			if not str(part.name).begins_with("HD_tire"):continue
			for i in part.mesh.get_surface_count():part.set_surface_override_material(i,rubber)
	finishes["tiremat"]=rubber
	if finishes.has("chrommat"):
		finishes["chrommat"].albedo_color=Color("92979e")
		finishes["chrommat"].roughness=0.24
		finishes["chrommat"].metallic=0.84


func sync(car: Car, pulse: float) -> void:
	super.sync(car,pulse)
	if finishes.has("carbodymat"):
		finishes["carbodymat"].set_shader_parameter("damage",car.damage)
		if terrain_contact:
			finishes["carbodymat"].set_shader_parameter("panel_wear",car.panel_wear)
			finishes["carbodymat"].set_shader_parameter("body_inverse",chassis.global_transform.affine_inverse())
		finishes["carbodymat"].set_shader_parameter("origin_xz",car.position)
		finishes["carbodymat"].set_shader_parameter("facing",car.forward())
	if finishes.has("glassmat"):
		finishes["glassmat"].set_shader_parameter("damage",car.damage)
		finishes["glassmat"].set_shader_parameter("panel_wear",car.panel_wear)
		finishes["glassmat"].set_shader_parameter("body_inverse",chassis.global_transform.affine_inverse())
	if finishes.has("redlamps"):
		finishes["redlamps"].emission_energy_multiplier=1.8 if car.braking else 0.20
	if finishes.has("whitelamps"):
		finishes["whitelamps"].emission_energy_multiplier=0.80 if car.velocity.dot(car.forward())< -1.0 else 0.025
