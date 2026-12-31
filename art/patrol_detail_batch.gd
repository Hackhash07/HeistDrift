extends Node3D
# Merge each original box group once in vehicle-local space. Draw the exact
# resulting meshes with one instance per close cruiser and material.
var groups:Dictionary={}
var capacity:=0

func setup(sources:Dictionary,max_cars:int)->void:
	capacity=max_cars
	for key in sources:
		var source:Dictionary=sources[key]
		var cube:Mesh=source.mesh
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pose in source.poses:surface.append_from(cube,0,pose)
		var merged:=surface.commit()
		merged.surface_set_material(0,cube.surface_get_material(0))
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=merged
		mm.instance_count=capacity
		mm.visible_instance_count=0
		var node:=MultiMeshInstance3D.new()
		node.multimesh=mm
		# The patrols can move anywhere along the road.
		node.custom_aabb=AABB(Vector3(-1000000,-1000,-1000000),Vector3(2000000,2000,2000000))
		add_child(node)
		groups[key]=mm

func sync_poses(poses:Array[Transform3D])->void:
	var count:=mini(poses.size(),capacity)
	for mm in groups.values():
		for i in count:mm.set_instance_transform(i,poses[i])
		mm.visible_instance_count=count
