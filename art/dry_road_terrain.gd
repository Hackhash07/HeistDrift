extends Node3D
# Actual continuous, world-fixed asphalt geometry. All elevations and
# normals derive from the same RoadProfile used by tire/camera contacts.
# No physics bodies, barriers, road markings or city scenery.
const Profile=preload("res://game/road_profile.gd")
const CELL:=72.0
const EDGE:=1.5
const NEAR_STEP:=1.5
const OUTER_STEP:=6.0
const FAR_STEP:=24.0
const RADIUS:=2
const FAR_RADIUS:=11
const NEAR_DEBRIS:=240
const OUTER_DEBRIS:=28

class MeshBuilder:
	const Road=preload("res://game/road_profile.gd")
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var tangents:=PackedFloat32Array()
	var indices:=PackedInt32Array()

	func vert(world:Vector2,anchor:Vector2)->int:
		var i:=vertices.size()
		var h:=Road.height(world)
		var gradient:=Road.gradient(world)
		var local:=world-anchor
		vertices.append(Vector3(local.x,h,local.y))
		normals.append(Vector3(-gradient.x,1.0,-gradient.y).normalized())
		uvs.append(world/2.1)
		var tangent:=Vector3(1.0,gradient.x,0.0).normalized()
		tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,-1.0]))
		return i

	func face(a:int,b:int,c:int)->void:
		var u:=vertices[b]-vertices[a]
		var v:=vertices[c]-vertices[a]
		if u.x*v.z-u.z*v.x>=0.0:indices.append_array(PackedInt32Array([a,b,c]))
		else:indices.append_array(PackedInt32Array([a,c,b]))

	func full_grid(origin:Vector2,width:float,depth:float,step:float,anchor:Vector2)->void:
		var nx:=roundi(width/step)
		var nz:=roundi(depth/step)
		var first:=vertices.size()
		for z in nz+1:
			for x in nx+1:vert(origin+Vector2(x*step,z*step),anchor)
		var row:=nx+1
		for z in nz:
			for x in nx:
				var a:=first+z*row+x
				face(a,a+1,a+row+1);face(a,a+row+1,a+row)

	func border_at(side:int,t:float,inset:float,width:float,depth:float)->Vector2:
		match side:
			0:return Vector2(t,inset)
			1:return Vector2(width-inset,t)
			2:return Vector2(t,depth-inset)
			_:return Vector2(inset,t)

	# Match every outer edge at EDGE spacing, even where the interior is
	# coarse. A monotone triangular zipper stitches the refined border
	# to the first inner row without a skirt or visible raised seam.
	func stitched_patch(origin:Vector2,width:float,depth:float,step:float,edge_step:float,anchor:Vector2)->void:
		if is_equal_approx(step,edge_step):
			full_grid(origin,width,depth,step,anchor);return
		var nx:=roundi(width/step)
		var nz:=roundi(depth/step)
		var first:=vertices.size()
		for z in range(1,nz):
			for x in range(1,nx):vert(origin+Vector2(x*step,z*step),anchor)
		var row:=nx-1
		for z in range(nz-2):
			for x in range(nx-2):
				var a:=first+z*row+x
				face(a,a+1,a+row+1);face(a,a+row+1,a+row)
		for side in 4:
			var length_in:=width if side%2==0 else depth
			var outer_n:=roundi(length_in/edge_step)
			var inner_n:=roundi(length_in/step)-2
			var outer:=PackedInt32Array()
			for i in outer_n+1:outer.append(vert(origin+border_at(side,i*edge_step,0.0,width,depth),anchor))
			var inner:=PackedInt32Array()
			for j in inner_n+1:inner.append(vert(origin+border_at(side,(j+1)*step,step,width,depth),anchor))
			var oi:=0
			var ii:=0
			while oi<outer.size()-1 or ii<inner.size()-1:
				var take_outer:=ii==inner.size()-1 or (oi<outer.size()-1 and (oi+1)*edge_step<=(ii+2)*step)
				if take_outer:
					face(outer[oi],outer[oi+1],inner[ii]);oi+=1
				else:
					face(outer[oi],inner[ii+1],inner[ii]);ii+=1

	func commit_mesh()->ArrayMesh:
		var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TANGENT]=tangents
		arrays[Mesh.ARRAY_TEX_UV]=uvs
		arrays[Mesh.ARRAY_INDEX]=indices
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

var material:Material
var far_surface:MeshInstance3D
var cells:Dictionary={}
var last:=Vector2i(999999,999999)
var peak_cells:=0
var live_triangles:=0
var far_triangles:=0
var live_debris:=0
var last_built:=0
var peak_triangles:=0
var peak_debris:=0
var chip_meshes:Array[Mesh]=[]
var far_bounds:=Rect2()
var near_template:Dictionary={}
var outer_template:Dictionary={}
var far_template:Dictionary={}
var previous_point:=Vector2.ZERO
var pending_center:=Vector2i(999999,999999)
var pending_cells:Dictionary={}
var pending_tasks:Array[Vector2i]=[]
var pending_wanted:Dictionary={}
var pending_far:ArrayMesh
var prefetch_commits:=0
var peak_pending:=0
var last_prefetch_ms:=0.0

func _ready()->void:
	var chip_material:=ShaderMaterial.new()
	chip_material.shader=preload("res://art/asphalt_chip.gdshader")
	chip_material.set_shader_parameter("asphalt_color",preload("res://assets/environment/plain_asphalt_diffuse_2k.jpg"))
	for i in 2:chip_meshes.append(make_chip(i,chip_material))
	near_template=make_cell_template(NEAR_STEP)
	outer_template=make_cell_template(OUTER_STEP)
	far_template=make_far_template()

func key_for(point:Vector2)->Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func wanted_cells(center:Vector2i)->Dictionary:
	var result:Dictionary={}
	for x in range(center.x-RADIUS,center.x+RADIUS+1):
		for z in range(center.y-RADIUS,center.y+RADIUS+1):
			var key:=Vector2i(x,z)
			result[key]=maxi(absi(x-center.x),absi(z-center.y))<=1
	return result

func around(point:Vector2)->void:
	var center:=key_for(point)
	var motion:=point-previous_point
	previous_point=point
	if center==last:
		prefetch(point,motion)
		return
	last=center;last_built=0
	var wanted:=wanted_cells(center)
	var prepared:=pending_center==center
	if not prepared:clear_pending()
	for key in cells.keys():
		if wanted.has(key) and cells[key].detail==wanted[key]:continue
		var old:Node3D=cells[key].node
		remove_child(old);old.queue_free();cells.erase(key)
	for key in wanted:
		if cells.has(key):continue
		if prepared and pending_cells.has(key):
			var data:Dictionary=pending_cells[key]
			data.node.visible=true
			cells[key]=data
			pending_cells.erase(key)
		else:cells[key]=build_cell(key,wanted[key])
		last_built+=1
	if prepared and pending_far!=null:
		rebuild_far(center,pending_far)
		prefetch_commits+=1
	else:rebuild_far(center)
	clear_pending()
	live_triangles=far_triangles;live_debris=0
	for data in cells.values():
		live_triangles+=int(data.triangles)
		live_debris+=data.debris.size()
	peak_cells=maxi(peak_cells,cells.size())
	peak_triangles=maxi(peak_triangles,live_triangles)
	peak_debris=maxi(peak_debris,live_debris)

# Build one hidden neighboring tile per frame before the player reaches
# the seam. This amortizes the expensive native mesh creation. Distant
# teleports still rebuild synchronously, but ordinary driving does not.
func prefetch(point:Vector2,motion:Vector2)->void:
	last_prefetch_ms=0.0
	if motion.length_squared()>0.00001:
		var d:=motion.normalized()
		var local:=point-Vector2(last)*CELL
		var distance:=INF
		var next:=last
		for axis in 2:
			if absf(d[axis])<0.001:continue
			var travel:=(CELL-local[axis])/d[axis] if d[axis]>0.0 else -local[axis]/d[axis]
			if travel<distance:
				distance=travel
				next=last
				next[axis]+=1 if d[axis]>0.0 else -1
		if next!=last and distance<25.0 and next!=pending_center:
			# Keep an already-prepared alternate until the new direction
			# is compelling: prevents churn during a tiny steering wiggle.
			if pending_tasks.is_empty() and pending_far==null or distance<9.0:
				start_prefetch(next)
	if pending_center==Vector2i(999999,999999):return
	var t:=Time.get_ticks_usec()
	if pending_far==null:
		pending_far=place_template(far_template,Vector2(pending_center)*CELL)
	elif not pending_tasks.is_empty():
		var key:Vector2i=pending_tasks.pop_front()
		pending_cells[key]=build_cell(key,pending_wanted[key],false)
		peak_pending=maxi(peak_pending,pending_cells.size())
	last_prefetch_ms=(Time.get_ticks_usec()-t)/1000.0

func start_prefetch(center:Vector2i)->void:
	clear_pending()
	pending_center=center
	pending_wanted=wanted_cells(center)
	for key in pending_wanted:
		if not cells.has(key) or cells[key].detail!=pending_wanted[key]:
			pending_tasks.append(key)

func clear_pending()->void:
	for data in pending_cells.values():
		var node:Node3D=data.node
		remove_child(node);node.queue_free()
	pending_cells.clear();pending_tasks.clear();pending_wanted.clear()
	pending_far=null
	pending_center=Vector2i(999999,999999)


# Topology and seam indices are immutable across the whole world;
# cache once instead of recomputing thousands of triangles on each turn.
func make_cell_template(step:float)->Dictionary:
	var builder:=MeshBuilder.new()
	builder.stitched_patch(Vector2.ZERO,CELL,CELL,step,EDGE,Vector2.ZERO)
	return {"points":builder.vertices,"indices":builder.indices}

func make_far_template()->Dictionary:
	var inner_lo:=Vector2.ONE*(-RADIUS*CELL)
	var inner_hi:=Vector2.ONE*((RADIUS+1)*CELL)
	var outer_lo:=Vector2.ONE*(-FAR_RADIUS*CELL)
	var outer_hi:=Vector2.ONE*((FAR_RADIUS+1)*CELL)
	var builder:=MeshBuilder.new()
	builder.stitched_patch(outer_lo,outer_hi.x-outer_lo.x,inner_lo.y-outer_lo.y,FAR_STEP,EDGE,Vector2.ZERO)
	builder.stitched_patch(Vector2(outer_lo.x,inner_hi.y),outer_hi.x-outer_lo.x,outer_hi.y-inner_hi.y,FAR_STEP,EDGE,Vector2.ZERO)
	builder.stitched_patch(Vector2(outer_lo.x,inner_lo.y),inner_lo.x-outer_lo.x,inner_hi.y-inner_lo.y,FAR_STEP,EDGE,Vector2.ZERO)
	builder.stitched_patch(Vector2(inner_hi.x,inner_lo.y),outer_hi.x-inner_hi.x,inner_hi.y-inner_lo.y,FAR_STEP,EDGE,Vector2.ZERO)
	return {"points":builder.vertices,"indices":builder.indices}

func place_template(template:Dictionary,anchor:Vector2)->ArrayMesh:
	var vertices:PackedVector3Array=template.points.duplicate()
	var count:=vertices.size()
	var normals:=PackedVector3Array();normals.resize(count)
	var uv:=PackedVector2Array();uv.resize(count)
	var tangent:=PackedFloat32Array();tangent.resize(count*4)
	for i in count:
		var local:=vertices[i]
		var world:=anchor+Vector2(local.x,local.z)
		local.y=Profile.height(world)
		vertices[i]=local
		var g:=Profile.gradient(world)
		normals[i]=Vector3(-g.x,1.0,-g.y).normalized()
		uv[i]=world/2.1
		var t:=Vector3(1.0,g.x,0.0).normalized()
		var k:=i*4
		tangent[k]=t.x;tangent[k+1]=t.y;tangent[k+2]=t.z;tangent[k+3]=-1.0
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TANGENT]=tangent;arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=template.indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func build_cell(key:Vector2i,detail:bool,shown:=true)->Dictionary:
	var anchor:=Vector2(key)*CELL
	var group:=Node3D.new()
	group.name="DryRoad_%d_%d"%[key.x,key.y]
	group.position=Vector3(anchor.x,0,anchor.y)
	group.visible=shown
	add_child(group)
	var step:=NEAR_STEP if detail else OUTER_STEP
	var template:=near_template if detail else outer_template
	var ground:=MeshInstance3D.new()
	ground.name="AsphaltGeometry"
	ground.mesh=place_template(template,anchor)
	ground.material_override=material
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(ground)
	var debris_records:=scatter_debris(key,detail)
	for variant in 2:
		var records:Array[Dictionary]=[]
		for item in debris_records:
			if item.variant==variant:records.append(item)
		if records.is_empty():continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=chip_meshes[variant]
		mm.instance_count=records.size()
		for i in records.size():
			mm.set_instance_transform(i,records[i].pose)
			mm.set_instance_color(i,records[i].color)
		var inst:=MultiMeshInstance3D.new()
		inst.name="RoadDebris_%d"%variant
		inst.multimesh=mm
		# Only near-detail cells contribute actual shadow geometry.
		# The same immutable instances use the textured AO at all distances.
		inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if detail else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end=115.0
		group.add_child(inst)
	return {"node":group,"ground":ground,"step":step,"detail":detail,"triangles":int(template.indices.size()/3.0),"debris":debris_records}

func rebuild_far(center:Vector2i,prepared:ArrayMesh=null)->void:
	if not is_instance_valid(far_surface):return
	var outer_lo:=Vector2(center-Vector2i.ONE*FAR_RADIUS)*CELL
	var outer_hi:=Vector2(center+Vector2i.ONE*(FAR_RADIUS+1))*CELL
	var anchor:=Vector2(center)*CELL
	far_surface.position=Vector3(anchor.x,0,anchor.y)
	far_surface.mesh=prepared if prepared!=null else place_template(far_template,anchor)
	far_surface.material_override=material
	far_surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_triangles=int(far_template.indices.size()/3.0)
	far_bounds=Rect2(outer_lo,outer_hi-outer_lo)

func scatter_debris(key:Vector2i,detail:bool)->Array[Dictionary]:
	var rng:=RandomNumberGenerator.new()
	rng.seed=posmod(key.x*73856093+key.y*19349663+983051,2147483647)
	var anchor:=Vector2(key)*CELL
	var count:=NEAR_DEBRIS if detail else OUTER_DEBRIS
	var clusters:Array[Vector2]=[]
	for i in 5:clusters.append(Vector2(rng.randf_range(4.0,CELL-4.0),rng.randf_range(4.0,CELL-4.0)))
	var items:Array[Dictionary]=[]
	for i in count:
		var point:=Vector2(rng.randf_range(0.6,CELL-0.6),rng.randf_range(0.6,CELL-0.6))
		if i>=OUTER_DEBRIS and i%3!=0:
			point=clusters[i%clusters.size()]+Vector2(rng.randf_range(-2.4,2.4),rng.randf_range(-2.4,2.4))
		# Two seeded opening-road grit patches, permanently world-anchored
		# rather than attached to the camera. Small scattered pieces only.
		if key==Vector2i(0,0) and i<10:
			point=Vector2(rng.randf_range(2.0,15.0),rng.randf_range(29.0,43.0))
		elif key==Vector2i(-1,0) and i<12:
			point=Vector2(rng.randf_range(46.0,69.0),rng.randf_range(29.0,43.0))
		var world:=anchor+point
		var extent:=rng.randf_range(0.09,0.22) if i<OUTER_DEBRIS else rng.randf_range(0.045,0.15)
		var width:=extent*rng.randf_range(0.54,0.91)
		var height:=extent*rng.randf_range(0.22,0.43)
		var yaw:=rng.randf()*TAU
		var n:=Profile.surface_normal(world)
		var axis:=Vector3(cos(yaw),0,sin(yaw))
		axis=(axis-n*axis.dot(n)).normalized()
		var cross:=axis.cross(n).normalized()
		var basis:=Basis(axis,n,cross)*Basis.from_scale(Vector3(extent,height,width))
		# Slightly sink the angular bottom into the road; nothing floats,
		# and these small visual chips don't affect arcade collision.
		var pose:=Transform3D(basis,Vector3(point.x,Profile.height(world)-0.006,point.y))
		var tint:=rng.randf_range(0.033,0.19)
		var color:=Color(tint,tint*rng.randf_range(0.94,1.06),tint*rng.randf_range(0.92,1.08),1.0)
		items.append({"world":world,"pose":pose,"extent":extent,"height":height,"color":color,"variant":i%2})
	return items

func make_chip(variant:int,mat:Material)->ArrayMesh:
	# Original angular flattened asphalt fragments, not billboard dots.
	var ring:Array[Vector3]=[]
	var upper:Array[Vector3]=[]
	var count:=6
	for i in count:
		var angle:=TAU*float(i)/count
		var radius:=0.42+0.09*sin(float(i)*2.1+variant*1.3)
		ring.append(Vector3(cos(angle)*radius,0,sin(angle)*radius))
		upper.append(Vector3(cos(angle)*radius*0.79,0.49+0.30*sin(float(i)*1.5+variant),sin(angle)*radius*0.82))
	var apex:=Vector3(0.06 if variant==0 else -0.13,0.95,-0.09)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	for i in count:
		var j:=(i+1)%count
		for p in [ring[i],ring[j],upper[j],ring[i],upper[j],upper[i],upper[i],upper[j],apex]:
			surface.add_vertex(p)
	surface.generate_normals()
	return surface.commit()
