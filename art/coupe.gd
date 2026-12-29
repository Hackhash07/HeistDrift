extends "res://art/vehicle.gd"

# Mesh adapted from zenox3d's BlendSwap model. See assets/CREDITS.md.
const MODEL = preload("res://assets/coupe.glb")
var finishes := {}
var source_model: Node3D


func finish(key: String) -> Material:
	if finishes.has(key):
		return finishes[key]
	if key in ["carbodymat","glassmat","mirrormat"]:
		var paint := ShaderMaterial.new()
		paint.shader = PAINT
		paint.set_shader_parameter("glazing",key!="carbodymat")
		paint.set_shader_parameter("lacquer",Color("e51b29" if key=="carbodymat" else "11151d"))
		paint.set_shader_parameter("clearcoat",0.36 if key=="carbodymat" else 0.13)
		if key=="carbodymat": paint.set_shader_parameter("color_presence",0.07)
		finishes[key] = paint
		return paint
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("121828")
	match key:
		"tiremat","emptyblack","wheelwells","frontgrill","grid_panels":
			mat.albedo_color = Color("0b0e17")
			mat.roughness = 0.85
		"chrommat","exhausts":
			mat.albedo_color = Color("bac9e2")
			mat.roughness = 0.34
			mat.metallic = 0.38
		"lightglass":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.37,0.68,0.84,0.22)
		"yellow_lid","redlamps","whitelamps","lens":
			var color := Color("d3faff")
			if key == "redlamps":
				color = Color("ff102a")
			if key == "yellow_lid":
				color = Color(ORANGE)
			mat.albedo_color = color
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.65 if key!="yellow_lid" else 0.43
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
	build_case()
	cargo.position = Vector3(0.08,-0.285,0.0)
	# Keep the actual authored exterior. No bolt-on wing, orange side
	# skirts or invented rear-light strips; source lamps handle braking.
	# The legacy test-only case remains hidden in the real chase.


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
		finishes["chrommat"].albedo_color=Color("74777c")
		finishes["chrommat"].roughness=0.32
		finishes["chrommat"].metallic=0.68


func sync(car: Car, pulse: float) -> void:
	super.sync(car,pulse)
	if finishes.has("carbodymat"):
		finishes["carbodymat"].set_shader_parameter("damage",car.damage)
		if terrain_contact:
			finishes["carbodymat"].set_shader_parameter("panel_wear",car.panel_wear)
			finishes["carbodymat"].set_shader_parameter("body_inverse",chassis.global_transform.affine_inverse())
		finishes["carbodymat"].set_shader_parameter("origin_xz",car.position)
		finishes["carbodymat"].set_shader_parameter("facing",car.forward())
	if finishes.has("redlamps"):
		finishes["redlamps"].emission_energy_multiplier = ((1.45 if car.braking else 0.22) if car.realistic_dry or car.arcade_dry_fx else (3.4 if car.braking else 1.1))
