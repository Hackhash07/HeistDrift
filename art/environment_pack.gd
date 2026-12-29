extends Node3D
# Actual downloaded geometry, reduced and instanced in small streamed cells.
# The logical road/collision graph is unchanged: every ground-level prop is
# wholly within an already blocked lot. No barricades are placed on roads.
const Layout=preload("res://art/district_layout.gd")
const Metro=preload("res://game/metro.gd")
const Boxes=preload("res://art/boxes.gd")
const FOLIAGE=preload("res://art/foliage_city.gdshader")
const WATER=preload("res://art/river_city.gdshader")
const BANK=preload("res://art/river_bank.gdshader")
const ROOT:="res://assets/environment/"
const FILES:={
	"tree_tall":"tree_tall.glb","tree_round":"tree_round.glb","bush":"bush.glb",
	"grass_tuft":"grass_tuft.glb","river":"muddy_river_segment.glb",
	"broadway":"broadway_storefront.glb","lamp":"street_lamp.glb",
	"shutter":"roller_shutter.glb",
	"fence":"chainlink_fence.glb","grass_medium":"grass_medium_cluster.glb",
	"barrier":"concrete_road_barrier.glb","apartments":"urban_apartment_facade.glb",
	"hydrant":"fire_hydrant.glb"
}
# Dedicated landscaped basins only on occupied logical lots. The adjoining
# roads remain level, continuous and usable; no invisible river obstacles.
const RIVER_CELLS:=Layout.RIVER_CELLS
const BROADWAY_CELLS:=Layout.BROADWAY_CELLS
const SOURCE_LODS:={"tree_tall_near":"tree_tall_near.glb","tree_round_near":"tree_round_near.glb",
	"tree_tall_lod":"tree_tall_lod.glb","tree_round_lod":"tree_round_lod.glb","grass_tuft_lod":"grass_tuft_lod.glb","river_lod":"muddy_river_segment_lod.glb"}
const DETAIL_RADIUS:=2
const DETAILED_TRIANGLE_BUDGET:=28000
const OUTER_TRIANGLE_BUDGET:=8000
const OPENING_TRIANGLE_BUDGET:=46000
const OPENING_OUTER_TRIANGLE_BUDGET:=11000
var cells:Dictionary={}
var models:Dictionary={}
var last:=Vector2i(999999,999999)
var last_built:=0
var peak_cells:=0
var peak_triangles:=0
var missing:Dictionary={}
var rejected:=0
var totals:Dictionary={}
var live_triangles:=0
var cell_budget:=0
var cell_used:=0
var verify_footprints:=false
var footprint_instances:=0
var footprint_violations:=0
var foliage:=ShaderMaterial.new()
var foliage_tall:=ShaderMaterial.new()
var bush_finish:=ShaderMaterial.new()
var water_finish:=ShaderMaterial.new()
var bank_finish:=ShaderMaterial.new()
var bank_heights:Dictionary={}

static func river_cell(cell:Vector2i)->bool:
	return Layout.feature(cell)==Layout.RIVER

func _ready()->void:
	foliage.shader=FOLIAGE
	foliage.set_shader_parameter("leaf_color",Color("548b34"))
	foliage.resource_name="HD_Source_Leaf_Round"
	foliage_tall.shader=FOLIAGE
	foliage_tall.set_shader_parameter("leaf_color",Color("789b3c"))
	foliage_tall.resource_name="HD_Source_Leaf_Tall"
	bush_finish.shader=FOLIAGE
	bush_finish.set_shader_parameter("shrub",true)
	water_finish.shader=WATER
	bank_finish.shader=BANK
	var samples:Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"muddy_river_bank_heights.json"))
	if samples is Dictionary:bank_heights=samples

func collect(node:Node,from:Transform3D,parts:Array[Dictionary])->void:
	var pose:=from
	if node is Node3D: pose=from*node.transform
	if node is MeshInstance3D and node.mesh!=null:
		var triangle_count:=0
		for s in node.mesh.get_surface_count():
			var idx:int=node.mesh.surface_get_array_index_len(s)
			triangle_count+=int((idx if idx>0 else node.mesh.surface_get_array_len(s))/3.0)
		parts.append({"mesh":node.mesh,"pose":pose,"bounds":pose*node.mesh.get_aabb(),"name":str(node.name),"triangles":triangle_count})
	for child in node.get_children(): collect(child,pose,parts)

func load_model(key:String)->Dictionary:
	if models.has(key):return models[key]
	var path:String=ROOT+(FILES[key] if FILES.has(key) else SOURCE_LODS[key])
	if not ResourceLoader.exists(path):
		missing[key]=true
		return {}
	var source:=load(path) as PackedScene
	if source==null:
		missing[key]=true
		return {}
	var root:=source.instantiate()
	var parts:Array[Dictionary]=[]
	collect(root,Transform3D.IDENTITY,parts)
	# Preserve separate source bark and leaf surface material indices.
	# Only actual leaf faces receive the adapted wind/lighting shader.
	if key.begins_with("tree_"):
		for part in parts:
			var mesh:Mesh=part.mesh
			for surface in mesh.get_surface_count():
				var material:=mesh.surface_get_material(surface)
				if material!=null and str(material.resource_name).contains("Leaf"):
					mesh.surface_set_material(surface,foliage_tall if key.contains("tall") else foliage)
	root.free()
	if parts.is_empty():
		missing[key]=true
		return {}
	var aabb:AABB=parts[0].bounds
	var total:=0
	for part in parts:
		aabb=aabb.merge(part.bounds)
		total+=int(part.triangles)
	var model:Dictionary={"parts":parts,"bounds":aabb,"triangles":total}
	models[key]=model
	return model

func fit_model(key:String,max_width:float,max_height:float,max_depth:float,max_scale:=2.0)->float:
	var model:=load_model(key)
	if model.is_empty():return 0.0
	var b:AABB=model.bounds
	return minf(max_scale,minf(max_width/maxf(b.size.x,0.001),minf(max_height/maxf(b.size.y,0.001),max_depth/maxf(b.size.z,0.001))))

# Actual source-bank-and-water mesh, not a generated water plane. Broad
# non-uniform fit keeps source topology and opens its long axis west/east
# on the first road. Other river lots run north/south.
static func river_pose(cell:Vector2i,w:float,b:AABB)->Transform3D:
	var opening:=Layout.OPENING_RIVER_CELLS.has(cell)
	var scale_value:=Vector3((w*2.0-(9.0 if opening else 5.5))/b.size.x,1.18,(w*2.0-3.5)/b.size.z)
	var rotation:=Basis(Vector3.UP,PI/2.0 if opening else 0.0)
	var offset:=Vector3(0,0.16,-2.5 if opening else 0.0)
	return Transform3D(rotation*Basis.from_scale(scale_value),offset)


# Ground actual foliage on the baked source banks, using a bounded
# height lookup derived from their triangles, not a flat plane assumption.
func opening_ground(pose:Transform3D,x:float,z:float)->float:
	if bank_heights.is_empty():return 0.40
	var q:=pose.affine_inverse()*Vector3(x,0,z)
	var ix:=roundi((q.x-float(bank_heights.min_x))/float(bank_heights.step_x))
	var iz:=roundi((q.z-float(bank_heights.min_z))/float(bank_heights.step_z))
	var nx:int=bank_heights.nx
	var nz:int=bank_heights.nz
	var height_value:Variant=null
	for radius in range(2):
		for i in range(maxi(0,ix-radius),mini(nx,ix+radius+1)):
			for j in range(maxi(0,iz-radius),mini(nz,iz+radius+1)):
				var value:Variant=bank_heights.heights[j*nx+i]
				if value!=null:
					if height_value==null or float(value)>float(height_value):height_value=value
		if height_value!=null:break
	if height_value==null:return 0.22
	return (pose*Vector3(q.x,float(height_value),q.z)).y+0.02


func place_pose(batch:Dictionary,key:String,pose:Transform3D,w:float)->bool:
	var model:=load_model(key)
	if model.is_empty():return false
	var b:AABB=pose*model.bounds
	if b.position.x<-w-0.001 or b.end.x>w+0.001 or b.position.z<-w-0.001 or b.end.z>w+0.001:
		rejected+=1
		return false
	if cell_used+int(model.triangles)>cell_budget:return false
	cell_used+=int(model.triangles)
	if not batch.has(key):batch[key]=[]
	batch[key].append(pose)
	return true


# All positions are cell-local; rotate the road-facing pose around the lot.
func place(batch:Dictionary,key:String,offset:Vector3,scale_value:float,side:int,w:float,yaw:=0.0)->bool:
	if scale_value<=0.0:return false
	var model:=load_model(key)
	if model.is_empty():return false
	var rotation:=Basis(Vector3.UP,float(side)*PI/2.0)
	var basis:Basis=rotation*Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3.ONE*scale_value)
	var pose:=Transform3D(basis,rotation*offset)
	return place_pose(batch,key,pose,w)

func around(point:Vector2)->void:
	var center:=Vector2i((point/72.0).round())
	if last==center:return
	last=center;last_built=0
	var wanted:Dictionary={}
	for x in range(center.x-DETAIL_RADIUS,center.x+DETAIL_RADIUS+1):
		for y in range(center.y-DETAIL_RADIUS,center.y+DETAIL_RADIUS+1):
			var cell:=Vector2i(x,y)
			if maxi(absi(x),absi(y))<=Metro.R:wanted[cell]=maxi(absi(x-center.x),absi(y-center.y))<=1
	for cell in cells.keys():
		if wanted.has(cell) and cells[cell].detail==wanted[cell]:continue
		var data:Dictionary=cells[cell]
		var node:Node3D=data.node
		remove_child(node);node.queue_free()
		cells.erase(cell)
	for cell in wanted:
		if cells.has(cell):continue
		cells[cell]=build_cell(cell,wanted[cell])
		last_built+=1
	totals.clear();live_triangles=0
	for data in cells.values():
		for key in data.counts:totals[key]=int(totals.get(key,0))+int(data.counts[key])
		live_triangles+=int(data.triangles)
	peak_cells=maxi(peak_cells,cells.size())
	peak_triangles=maxi(peak_triangles,live_triangles)

func build_cell(cell:Vector2i,detailed:bool)->Dictionary:
	var group:=Node3D.new()
	group.name="StreetAssets_%d_%d"%[cell.x,cell.y]
	group.position=Vector3(cell.x*72,0,cell.y*72)
	add_child(group)
	var batch:Dictionary={}
	var beds:=Boxes.new()
	var w:=Metro.half_width(cell)
	var seed_value:=posmod(cell.x*17+cell.y*31,97)
	var theme:=Layout.district(cell)
	var feature:=Layout.feature(cell)
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(Layout.sample(cell,103)*2147483646.0)+1
	cell_budget=(OPENING_TRIANGLE_BUDGET if Layout.OPENING_RIVER_CELLS.has(cell) else DETAILED_TRIANGLE_BUDGET) if detailed else (OPENING_OUTER_TRIANGLE_BUDGET if Layout.OPENING_RIVER_CELLS.has(cell) else OUTER_TRIANGLE_BUDGET)
	cell_used=0
	if w>=20.0:
		if feature==Layout.RIVER:
			var river_key:="river" if detailed or Layout.OPENING_RIVER_CELLS.has(cell) else "river_lod"
			var river:=load_model(river_key)
			var source_pose:=Transform3D.IDENTITY
			if not river.is_empty():
				source_pose=river_pose(cell,w,river.bounds)
				place_pose(batch,river_key,source_pose,w)
			var opening:=Layout.OPENING_RIVER_CELLS.has(cell)
			# Reserve the high-density actual source tree for the two
			# opening riverfronts; remaining trees use bounded source LODs.
			if opening:
				var front_key:=("tree_round_near" if cell.x%2==0 else "tree_tall_near") if detailed else ("tree_round_lod" if cell.x%2==0 else "tree_tall_lod")
				place(batch,front_key,Vector3(-w+5.0,opening_ground(source_pose,-w+5.0,-w+5.5),-w+5.5),1.12,0,w,0.3)
				var back_key:=("tree_tall" if cell.x%2==0 else "tree_round") if detailed else ("tree_tall_lod" if cell.x%2==0 else "tree_round_lod")
				place(batch,back_key,Vector3(w-5.2,opening_ground(source_pose,w-5.2,-w+6.2),-w+6.2),0.80,0,w,1.25)
				if detailed:place(batch,"lamp",Vector3(0,0.35,-w+1.0),1.35,0,w)
				# Keep a small authentic safety fence/barrier on the back shore,
				# prioritizing foliage on the road-facing side.
				if detailed and cell.x==-1:
					place(batch,"fence",Vector3(-7.0,0.4,w-1.4),fit_model("fence",8.5,2.2,0.8,1.4),0,w)
					place(batch,"barrier",Vector3(-4.8,0.30,w-2.5),fit_model("barrier",2.0,1.3,1.0,1.0),0,w)
				# Dense, irregular patches of actual Blender and Poly Haven
				# grass blade clusters on the road-facing bank. The cheaper
				# source LOD makes a convincing mass without flat filler.
				var patches:=8 if detailed else 5
				var per_patch:=8 if detailed else 4
				for patch in patches:
					var center_x:=-w+4.0+float(patch)*(w*2.0-8.0)/float(patches-1)
					var center_z:=-w+rng.randf_range(3.3,5.2)
					for n in per_patch:
						var gx:=center_x+rng.randf_range(-1.2,1.2)
						var gz:=center_z+rng.randf_range(-1.25,1.25)
						var key:="grass_tuft_lod"
						if detailed:
							if n==0:key="grass_tuft"
							elif n%3==0:key="grass_medium"
						var gy:=opening_ground(source_pose,gx,gz)
						place(batch,key,Vector3(gx,gy,gz),rng.randf_range(1.9,2.7),0,w,rng.randf_range(-PI,PI))

			else:
				for side in [1,3]:
					if detailed:
						var x:=rng.randf_range(-w+5.0,-w+9.0)
						place(batch,"tree_round",Vector3(x,0.38,w-4.2),0.78,side,w,rng.randf_range(-PI,PI))
						place(batch,"tree_tall",Vector3(w-6.0,0.38,w-4.4),0.63,side,w)
						place(batch,"fence",Vector3(-7.0,0.38,w-1.4),fit_model("fence",8.5,2.2,0.8,1.4),side,w)
						place(batch,"barrier",Vector3(-4.8,0.18,w-2.5),fit_model("barrier",2.0,1.3,1.0,1.0),side,w)
						for n in 12:
							place(batch,"grass_tuft" if n%4==0 else "grass_medium",Vector3(rng.randf_range(-w+3.0,w-3.0),0.40,w-rng.randf_range(1.9,3.3)),rng.randf_range(1.4,2.2),side,w,rng.randf_range(-PI,PI))
					elif side==1:
						place(batch,"tree_round",Vector3(-w+6.5,0.38,w-4.2),0.7,side,w)

		elif feature in [Layout.PARK,Layout.PLAZA]:
			# A garden or plaza gets clustered real trees rather than
			# the same storefront props. Keep a central promenade open.
			var count:=3 if detailed else 1
			for j in count:
				var face:=posmod(Layout.street_face(cell)+j,4)
				var x:=rng.randf_range(-w+5.5,-w+10.0)
				var z:=w-rng.randf_range(4.0,7.0)
				place(batch,"tree_round" if j%2==0 else "tree_tall",Vector3(x,0.36,z),rng.randf_range(0.65,0.92),face,w,rng.randf_range(-PI,PI))
			if detailed:
				for j in 2:
					var face:=posmod(Layout.street_face(cell)+j*2,4)
					place(batch,"lamp",Vector3(w-7.0,0.35,w-0.9),1.42,face,w)
					var cluster:=Vector2(rng.randf_range(-w+5.0,w-7.0),w-4.7)
					for n in 16:
						var gx:=cluster.x+rng.randf_range(-2.3,2.3)
						var gz:=cluster.y+rng.randf_range(-1.9,1.9)
						place(batch,"grass_medium",Vector3(gx,0.34,gz),rng.randf_range(1.2,2.35),face,w,rng.randf_range(-PI,PI))
					place(batch,"bush",Vector3(cluster.x,0.34,cluster.y),0.72,face,w)

		else:
			# Select real shop geometry on a few street faces; the other
			# original architecture stays in place. Set it slightly in
			# front of the old wall, still inside the same curb footprint.
			var side:=Layout.street_face(cell)
			if BROADWAY_CELLS.has(cell):
				place(batch,"broadway",Vector3(0,0.20,w-2.45),0.50,side,w)
			elif seed_value%3==0 and theme!=Layout.INDUSTRIAL:
				var facade_scale:=fit_model("apartments",4.6,10.0,1.4,1.4)
				beds.frame=Transform3D(Basis(Vector3.UP,float(side)*PI/2.0),Vector3.ZERO)
				beds.box(Vector3(0,5.0,w-2.0),Vector3(8.8,10.0,0.52),"626569")
				for facade_x in [-2.15,2.15]:
					place(batch,"apartments",Vector3(facade_x,0.20,w-1.55),facade_scale,side,w)
			for j in [0,2]:
				var face:=posmod(side+j,4)
				var tree_key:="tree_tall" if rng.randf()<0.52 else "tree_round"
				if j==0 or (detailed and (theme in [Layout.GARDEN,Layout.WATERFRONT] or seed_value%3==0)):
					place(batch,tree_key,Vector3(-w+rng.randf_range(5.8,9.2),0.20,w-rng.randf_range(3.2,4.8)),rng.randf_range(0.65,0.83),face,w,rng.randf_range(-PI,PI))
				if j==0 or (detailed and maxi(absi(cell.x),absi(cell.y))<=1): place(batch,"lamp",Vector3(w-7.0,0.20,w-0.72),1.42,face,w)
				if detailed and j==0 and seed_value%2==0: place(batch,"hydrant",Vector3(-w+9.0,0.20,w-0.9),fit_model("hydrant",0.68,1.05,0.68,1.0),face,w)
				if detailed and j==0:
					beds.frame=Transform3D(Basis(Vector3.UP,float(face)*PI/2.0),Vector3.ZERO)
					beds.box(Vector3(w-11.0,0.27,w-1.7),Vector3(4.1,0.22,2.4),"354737")
					place(batch,"bush",Vector3(w-11.2,0.39,w-1.7),0.7,face,w)
					for n in (22 if theme in [Layout.GARDEN,Layout.WATERFRONT] else 12):
						var gx:=w-11.0+rng.randf_range(-1.7,1.7)
						var gz:=w-1.7+rng.randf_range(-0.85,0.85)
						var original:=n%5==0
						place(batch,"grass_tuft" if original else "grass_medium",Vector3(gx,0.39,gz),rng.randf_range(0.7,1.0) if original else rng.randf_range(1.1,2.25),face,w,rng.randf_range(-PI,PI))
				if seed_value%3==1 and j==2:
					beds.frame=Transform3D(Basis(Vector3.UP,float(face)*PI/2.0),Vector3.ZERO)
					beds.box(Vector3(0,1.92,w-1.42),Vector3(3.6,3.42,0.48),"4a4c52")
					place(batch,"shutter",Vector3(0,0.20,w-1.05),1.56,face,w)
				if detailed and seed_value%5==2 and j==2:
					place(batch,"fence",Vector3(-6,0.2,w-1.25),fit_model("fence",7.0,2.2,0.8,1.0),face,w)
					place(batch,"barrier",Vector3(6,0.2,w-1.55),fit_model("barrier",2.0,1.2,1.0,1.0),face,w)
	var counts:Dictionary={}
	var triangles:=0
	for key in batch:
		var model:=load_model(key)
		if model.is_empty():continue
		var poses:Array=batch[key]
		counts[key]=poses.size()
		triangles+=int(model.triangles)*poses.size()
		for part in model.parts:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=part.mesh
			mm.instance_count=poses.size()
			for i in poses.size():
				var pose:Transform3D=poses[i]*part.pose
				mm.set_instance_transform(i,pose)
				if verify_footprints:audit_bounds(pose*part.mesh.get_aabb(),w)
			var instance:=MultiMeshInstance3D.new()
			instance.name="Env_"+key+"_"+str(part.name)
			instance.multimesh=mm
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_end=175.0 if key in ["apartments","broadway","river","river_lod"] or key.begins_with("tree_") else 125.0
			if key=="bush":instance.material_override=bush_finish
			if key.begins_with("river"):
				instance.material_override=water_finish if str(part.name).contains("Water") else bank_finish
			group.add_child(instance)
	if verify_footprints:
		for key in beds.batches:
			for pose in beds.batches[key]:audit_bounds(pose*AABB(-Vector3.ONE*0.5,Vector3.ONE),w)
	beds.build(group)
	return {"node":group,"counts":counts,"triangles":triangles,"detail":detailed,"theme":theme,"feature":feature,"placements":batch}


func audit_bounds(b:AABB,w:float)->void:
	footprint_instances+=1
	if b.position.x<-w-0.003 or b.end.x>w+0.003 or b.position.z<-w-0.003 or b.end.z>w+0.003:footprint_violations+=1
