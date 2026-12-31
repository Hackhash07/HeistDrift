extends RefCounted

# Batch repeated box parts by paint within each independently moving model.
var frame := Transform3D.IDENTITY
var batches := {}
var materials := {}


func box(pos: Vector3, size: Vector3, paint: String, glow := 0.0, yaw := 0.0) -> void:
	var key := paint + str(glow)
	if not batches.has(key):
		batches[key] = []
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(paint)
		mat.roughness = 0.52
		if glow > 0.0:
			mat.emission_enabled = true
			mat.emission = Color(paint)
			mat.emission_energy_multiplier = glow
		materials[key] = mat
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	batches[key].append(frame * Transform3D(basis, pos))


func build(parent: Node3D, override: Material = null) -> Dictionary:
	var parts:Dictionary={}
	for key in batches:
		var cube := BoxMesh.new()
		cube.material = override if override != null else materials[key]
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.mesh = cube
		group.instance_count = batches[key].size()
		for i in range(group.instance_count):
			group.set_instance_transform(i, batches[key][i])
		var part := MultiMeshInstance3D.new()
		part.multimesh = group
		parent.add_child(part)
		parts[key]=part
	return parts
