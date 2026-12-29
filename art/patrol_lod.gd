extends RefCounted

# Shared single-surface cruiser silhouette. The source chassis, livery
# and wheel positions come from our existing procedural patrol geometry.
static var shared:ArrayMesh

static func append(tool:SurfaceTool,mesh:Mesh,pose:Transform3D,tint:Color)->void:
	var vertices:=mesh.get_faces()
	for i in vertices.size():
		tool.set_color(tint)
		tool.add_vertex(pose*vertices[i])

static func mesh_for(chassis:Node3D,wheels:Array)->ArrayMesh:
	if shared!=null:return shared
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for child in chassis.get_children():
		if child is MeshInstance3D and child.mesh is ArrayMesh:
			var paint:Color=child.material_override.get_shader_parameter("lacquer")
			append(tool,child.mesh,child.transform,paint)
		if child is MultiMeshInstance3D:
			var group:MultiMesh=child.multimesh
			var paint:Color=group.mesh.material.albedo_color
			for i in group.instance_count:
				var pose:=group.get_instance_transform(i)
				if pose.basis.get_scale().length()<0.4:continue
				append(tool,group.mesh,pose,paint)
	var tire:=CylinderMesh.new()
	tire.radial_segments=10
	tire.rings=0
	tire.top_radius=0.394
	tire.bottom_radius=0.394
	tire.height=0.311
	for wheel in wheels:
		append(tool,tire,Transform3D(Basis(Vector3.RIGHT,PI/2),wheel.position),Color("0a0d16"))
	tool.generate_normals()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=0.36
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	tool.set_material(mat)
	shared=tool.commit()
	return shared
