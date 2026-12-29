extends Node3D

const Layout=preload("res://art/district_layout.gd")
const Metro = preload("res://game/metro.gd")
const EnvironmentPack=preload("res://art/environment_pack.gd")
const Boxes = preload("res://art/boxes.gd")
const SIDE := 3
const RADIUS := 4
const TOWER = preload("res://art/tower.gdshader")
const WATER=preload("res://art/river_city.gdshader")
const BANK=preload("res://art/river_bank.gdshader")
var last := Vector2i(99999,99999)
var groups := {}
var built := 0
var retired := 0
var last_built := 0
var peak_live := 0
var tower := ShaderMaterial.new()
var river_finish:=ShaderMaterial.new()
var bank_finish:=ShaderMaterial.new()
var source_assets:=EnvironmentPack.new()
var source_river_triangles:=0
var source_tree_triangles:=0
var source_grass_triangles:=0

func _ready()->void:
	add_child(source_assets)
	bank_finish.shader=BANK
	river_finish.shader=WATER
var mesh_cache := {}
var drone_preview_enabled := false
# Optional native audit uses source transforms, because the dummy headless
# RenderingServer may read MultiMesh transforms back as identity.
var verify_footprints:=false
var footprint_instances:=0
var footprint_violations:=0
var drone_shells: Array[Dictionary] = []
var drone_placements := 0
var drone_violations := 0
const DRONE_CELLS := [Vector2i(-2,0),Vector2i(-3,1),Vector2i(-4,0),Vector2i(2,1),Vector2i(0,-4)]
const DRONE_NAMES := ["HD_Skyline_corner_block","HD_Skyline_clinic","HD_Skyline_large_terraced","HD_Skyline_office_slab","HD_Skyline_small_block"]

func chunk_of(cell:Vector2i)->Vector2i:
	return Vector2i(floori(float(cell.x)/SIDE),floori(float(cell.y)/SIDE))

func around(point: Vector2) -> void:
	var tile := Vector2i((point/72.0).round())
	if tile==last: return
	last = tile
	last_built=0
	var lo:=chunk_of(tile-Vector2i.ONE*RADIUS)
	var hi:=chunk_of(tile+Vector2i.ONE*RADIUS)
	var desired:Dictionary={}
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1): desired[Vector2i(x,y)]=true
	for key in groups.keys():
		if desired.has(key): continue
		var old:Node3D=groups[key]
		remove_child(old)
		old.queue_free()
		groups.erase(key)
		retired+=1
	for key in desired:
		if groups.has(key): continue
		groups[key]=build_chunk(key)
		last_built+=1
		built+=1
	peak_live=maxi(peak_live,groups.size())
	update_source_visibility(tile)

# The original imported river is streamed in both rings. Disable the far
# duplicate whenever the near pack owns that lot; geometry/pose is identical.
func update_source_visibility(tile:Vector2i)->void:
	source_river_triangles=0;source_tree_triangles=0;source_grass_triangles=0
	for group:Node3D in groups.values():
		for child in group.get_children():
			if child.has_meta("river_cell"):
				var cell:Vector2i=child.get_meta("river_cell")
				child.visible=maxi(absi(cell.x-tile.x),absi(cell.y-tile.y))>EnvironmentPack.DETAIL_RADIUS
				if child.visible:source_river_triangles+=int(child.get_meta("source_triangles"))
			elif child.has_meta("source_tree_triangles"):
				source_tree_triangles+=int(child.get_meta("source_tree_triangles"))
			elif child.has_meta("source_grass_triangles"):
				source_grass_triangles+=int(child.get_meta("source_grass_triangles"))


func source_river(parent:Node3D,cell:Vector2i,p:Vector3,w:float)->void:
	var model:=source_assets.load_model("river_lod")
	if model.is_empty():return
	var group:=Node3D.new()
	group.name="SourceRiver_%d_%d"%[cell.x,cell.y]
	group.position=p
	group.set_meta("river_cell",cell)
	group.set_meta("source_triangles",model.triangles)
	parent.add_child(group)
	var pose:=EnvironmentPack.river_pose(cell,w,model.bounds)
	for part in model.parts:
		var node:=MeshInstance3D.new()
		node.mesh=part.mesh
		node.transform=pose*part.pose
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=415.0
		node.material_override=river_finish if str(part.name).contains("Water") else bank_finish
		group.add_child(node)
		if verify_footprints:
			var b:AABB=node.transform*node.mesh.get_aabb()
			footprint_instances+=1
			if b.position.x<-w-0.003 or b.end.x>w+0.003 or b.position.z<-w-0.003 or b.end.z>w+0.003:footprint_violations+=1


func source_scatter(batch:Dictionary,key:String,p:Vector3,scale_value:float,yaw:float)->void:
	if not batch.has(key):batch[key]=[]
	batch[key].append(Transform3D(Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3.ONE*scale_value),p))


func build_source_scatter(parent:Node3D,batch:Dictionary)->void:
	for key in batch:
		var model:=source_assets.load_model(key)
		if model.is_empty():continue
		var poses:Array=batch[key]
		for part in model.parts:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=part.mesh;mm.instance_count=poses.size()
			for i in poses.size():
				var pose:Transform3D=poses[i]*part.pose
				mm.set_instance_transform(i,pose)
				if verify_footprints:audit_source_bounds(parent.transform*pose*part.mesh.get_aabb())
			var node:=MultiMeshInstance3D.new()
			node.name="FarSource_"+key
			node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end=300.0 if key.begins_with("tree_") else 165.0
			if key.begins_with("tree_"):
				node.set_meta("source_tree_triangles",int(part.triangles)*poses.size())
			else:node.set_meta("source_grass_triangles",int(part.triangles)*poses.size())
			parent.add_child(node)


func audit_source_bounds(b:AABB)->void:
	var center:=b.get_center()
	var cell:=Vector2i((Vector2(center.x,center.z)/72.0).round())
	var w:=Metro.half_width(cell) if maxi(absi(cell.x),absi(cell.y))<=Metro.R else 26.0
	var x:=float(cell.x)*72.0
	var z:=float(cell.y)*72.0
	footprint_instances+=1
	if w<=0.0 or b.position.x<x-w-0.003 or b.end.x>x+w+0.003 or b.position.z<z-w-0.003 or b.end.z>z+w+0.003:
		footprint_violations+=1
		if footprint_violations<=5:printerr("Source scenery lot violation ",cell," ",b)


func build_chunk(key:Vector2i)->Node3D:
	var group:=Node3D.new()
	group.name="District_%d_%d" % [key.x,key.y]
	var anchor:=Vector3((key.x*SIDE+1)*72,0,(key.y*SIDE+1)*72)
	group.position=anchor
	add_child(group)
	var blocks:=Boxes.new()
	var detail:=Boxes.new()
	var water:=Boxes.new()
	var source_batch:Dictionary={}
	for x in range(key.x*SIDE,key.x*SIDE+SIDE):
		for y in range(key.y*SIDE,key.y*SIDE+SIDE):
			var cell:=Vector2i(x,y)
			if maxi(absi(x),absi(y))<=1 and not Layout.OPENING_RIVER_CELLS.has(cell): continue # Other permanent core lots.
			var w:=Metro.half_width(cell)
			if maxi(absi(x),absi(y))>Metro.R: w=26
			var p:=Vector3(x*72,0,y*72)-anchor
			if w==0: continue # Clear diagonal/open plaza: no invisible collision geometry.
			blocks.frame=Transform3D.IDENTITY
			detail.frame=Transform3D.IDENTITY
			var theme:=Layout.district(cell)
			var feature:=Layout.feature(cell)
			var rng:=RandomNumberGenerator.new()
			rng.seed=int(Layout.sample(cell,127)*2147483646.0)+1
			if feature==Layout.RIVER:
				# Actual imported source bank and expanded source water faces,
				# never a generated rectangular replacement canal surface.
				detail.box(p,Vector3(w*2,0.18,w*2),"3d4540")
				lot_border(detail,p,w,"62777b",0.62)
				source_river(group,cell,p,w)
				if Layout.OPENING_RIVER_CELLS.has(cell):
					# Road-facing bank stays low so the opening camera sees
					# the water. South shore planted with actual source LODs.
					for j in 3:
						var q:=p+Vector3(-w*0.58+j*w*0.57,0.35,w*0.69)
						low_tree(source_batch,q,rng.randf_range(4.5,6.8),j%2==0,rng.randf_range(-PI,PI))
					for j in 10:
						var q:=p+Vector3(-w+3.0+j*(w*2-6)/9.0,0.38,-w+2.9)
						source_scatter(source_batch,"grass_tuft_lod",q,1.6,rng.randf_range(-PI,PI))
				else:
					for edge in [-1.0,1.0]:
						for j in 2:
							var q:=p+Vector3(edge*w*0.75,0.33,-w*0.61+float(j)*w*1.12+rng.randf_range(-1.8,1.8))
							low_tree(source_batch,q,rng.randf_range(4.2,6.3),j%2==0,rng.randf_range(-PI,PI))
				continue

			if feature in [Layout.PARK,Layout.PLAZA]:
				# The entire blocked square has an obvious planted retaining
				# edge, not an apparently driveable field with invisible walls.
				var plaza:=feature==Layout.PLAZA
				detail.box(p,Vector3(w*2,0.34,w*2),"656b69" if plaza else "354d39")
				lot_border(detail,p,w,"807d70" if plaza else "526955")
				# Broad path and angled branch to a distinctive gathering place.
				detail.box(p+Vector3(0,0.19,0),Vector3(3.8,0.10,w*2-2.8),"9b9380")
				detail.box(p+Vector3(0,0.20,0),Vector3(w*1.43,0.10,3.4),"88877b",0.0,PI/5.0 if Layout.variant(cell)%2==0 else -PI/5.0)
				var monument:=Layout.variant(cell)%3
				if plaza:
					# Small reflecting pool, raised sculpture island, seating.
					detail.box(p+Vector3(0,0.38,0),Vector3(8.4,0.36,8.4),"525d5c",0.0,PI/4)
					water.box(p+Vector3(0,0.58,0),Vector3(7.3,0.04,7.3),"1d454d",0.0,PI/4)
					detail.box(p+Vector3(0,1.85,0),Vector3(1.6,2.7,1.6),"b8b49c",0.0,PI/4)
					if monument==1:detail.box(p+Vector3(0,3.7,0),Vector3(3.4,1.1,1.1),"84a5ab",0.4,PI/4)
				else:
					# Layered planted lawn, circular-view pavilion with no
					# drivable entrances into the occupied collision square.
					var q:=p+Vector3(-w*0.28,0.3,w*0.27)
					detail.box(q,Vector3(9.0,0.45,6.8),"55684b",0.0,PI/8)
					for ix in [-1.0,1.0]:
						for iz in [-1.0,1.0]:
							detail.box(q+Vector3(ix*3.3,1.7,iz*2.5),Vector3(0.35,2.9,0.35),"a2a798")
					detail.box(q+Vector3(0,3.25,0),Vector3(7.8,0.24,6.1),"7c9091")
					for j in 4:detail.box(q+Vector3(0,3.52,-2.4+j*1.6),Vector3(8.0,0.20,0.28),"b0b4a5")
				# Distant trees form loose copses, not rigid rows. Leave outer
				# strip for imported near-camera trees and grass clusters.
				for j in (3 if plaza else 5):
					var quadrant:=j%4
					var sx:=1.0 if quadrant%2==0 else -1.0
					var sz:=1.0 if quadrant<2 else -1.0
					var q:=p+Vector3(sx*rng.randf_range(w*0.30,w*0.67),0.22,sz*rng.randf_range(w*0.30,w*0.67))
					low_tree(source_batch,q,rng.randf_range(3.5,7.0),j%3==0,rng.randf_range(-PI,PI))
					if j%2==0:source_scatter(source_batch,"grass_tuft_lod",q+Vector3(1.2,0,-0.8),1.65,rng.randf_range(-PI,PI))
				for edge in [-1.0,1.0]:
					detail.box(p+Vector3(edge*w*0.50,0.48,w*0.12),Vector3(4.8,0.43,1.1),"9b8977")
				continue

			detail.box(p,Vector3(w*2,0.32,w*2),"596476")
			if w==9:
				detail.box(p+Vector3.UP,Vector3(16,2,16),"233551")
				detail.box(p+Vector3.UP*2,Vector3(15,0.23,15),"4eecff",1.6)
				blocks.box(p+Vector3.UP*6,Vector3(5,12,5),"263448")
				continue
			# Cheap but distinct skyline silhouettes. Street-facing lower wings
			# differ in setback, height and material, while collision footprint
			# remains exactly the logical Metro lot.
			var typ:=Layout.variant(cell)
			var h:=rng.randf_range(14.0,62.0)
			match theme:
				Layout.CITY:h=rng.randf_range(38.0,92.0)
				Layout.GARDEN:h=rng.randf_range(12.0,28.0)
				Layout.INDUSTRIAL:h=rng.randf_range(7.0,18.0)
				Layout.TERRACE:h=rng.randf_range(20.0,48.0)
				Layout.WATERFRONT:h=rng.randf_range(17.0,46.0)
			if typ==2: h*=0.68
			# Opt-in aerial asset trial: change only the inner skyline shell
			# on five explicitly designated occupied lots; keep road frontage,
			# collision footprint, routing, and gameplay identical.
			var preview_index:=DRONE_CELLS.find(cell) if drone_preview_enabled else -1
			var substituted:=preview_index>=0 and place_drone_shell(group,preview_index,p,w)
			if substituted:
				pass
			elif theme==Layout.INDUSTRIAL:
				# Wide sawtooth-like warehouses, skylights and raised ducts.
				blocks.box(p+Vector3.UP*h*0.5,Vector3(w*1.52,h,w*1.24),"293044")
				for j in 3:
					var z:=(-1+j)*w*0.40
					blocks.box(p+Vector3(0,h+1.15,z),Vector3(w*1.46,2.3,w*0.29),"293044")
					detail.box(p+Vector3(0,h+2.4,z),Vector3(w*1.33,0.35,w*0.14),"748993")
				detail.box(p+Vector3(w*0.43,h+3.0,w*0.35),Vector3(1.3,5.1,1.3),"637674")
			elif theme==Layout.GARDEN:
				# Open courtyard between slender garden apartments.
				for side in [-1.0,1.0]:
					var rise:=h*rng.randf_range(0.75,1.15)
					blocks.box(p+Vector3(side*w*0.45,rise*0.5,0),Vector3(w*0.65,rise,w*1.24),"293044")
					detail.box(p+Vector3(side*w*0.45,rise+0.25,0),Vector3(w*0.70,0.5,w*1.29),"76836d")
				low_tree(source_batch,p+Vector3(0,0.35,0),5.6,true,0.6)
			elif theme in [Layout.TERRACE,Layout.WATERFRONT]:
				# Stepped hillside/waterside terrace; asymmetric upper floors.
				for j in 3:
					var dim:=w*(1.48-float(j)*0.34)
					var center:=p+Vector3(float(j)*w*0.075,h*(float(j)+0.5)/3.0,-float(j)*w*0.08)
					blocks.box(center,Vector3(dim,h/3.0,dim*0.92),"293044")
					detail.box(center+Vector3.UP*(h/6.0+0.15),Vector3(dim+0.30,0.32,dim*0.92+0.3),"778c84")
			elif typ==0:
				blocks.box(p+Vector3.UP*h*0.34,Vector3(w*1.35,h*0.68,w*1.35),"293044")
				blocks.box(p+Vector3(2.4,h*0.84,-1.3),Vector3(w*0.9,h*0.32,w*0.94),"293044")
				detail.box(p+Vector3(2.4,h+0.2,-1.3),Vector3(w*0.95,0.44,w*0.99),"51637c")
			elif typ==3:
				blocks.box(p+Vector3(-w*0.32,h*0.5,0),Vector3(w*0.65,h,w*1.1),"293044")
				blocks.box(p+Vector3(w*0.34,h*0.35,2),Vector3(w*0.58,h*0.70,w*1.0),"293044")
			elif typ>=5:
				# High-rise tower above a wide podium, distinct skyline crown.
				blocks.box(p+Vector3.UP*h*0.17,Vector3(w*1.48,h*0.34,w*1.40),"293044")
				blocks.box(p+Vector3(w*0.15,h*0.66,-w*0.11),Vector3(w*0.74,h*0.66,w*0.78),"293044")
				detail.box(p+Vector3(w*0.15,h+0.55,-w*0.11),Vector3(w*0.8,1.1,w*0.84),"8792a6")
				if typ==6:
					detail.box(p+Vector3(w*0.15,h+4.2,-w*0.11),Vector3(0.45,7.2,0.45),"788a9d")
					detail.box(p+Vector3(w*0.15,h+8.0,-w*0.11),Vector3(0.8,0.7,0.8),"e99460",1.1)
			else:
				blocks.box(p+Vector3.UP*h/2,Vector3(w*1.35,h,w*1.35),"293044")
				var roof_w:=w*0.56 if typ==1 else w*0.9
				detail.box(p+Vector3.UP*(h+0.7),Vector3(roof_w,1.4,roof_w*0.75),"51637c")
			for j in 4:
				var basis:=Basis(Vector3.UP,j*PI/2)
				blocks.frame=Transform3D(basis,p)
				detail.frame=blocks.frame
				for side in [-1,1]:
					var rise:=8.0+float(posmod(x*13+y*5+j*9+side*6,26))
					if typ==2 or theme==Layout.GARDEN: rise=minf(rise,14.0)
					if theme==Layout.INDUSTRIAL:rise=minf(rise,9.5)
					if theme in [Layout.TERRACE,Layout.WATERFRONT]:rise=minf(rise,h*0.55)
					var setback:=1.2+float(posmod(x+y+j+side,3))*0.75
					var q:=Vector3(side*(w-6)*0.5,rise/2,w-5.5-setback)
					blocks.box(q,Vector3(w-6,rise,7.6),"293044")
					detail.box(q+Vector3.UP*rise/2,Vector3(w-5.8,0.33,7.85),"51637c")
					# Projecting entrance surround, weathered storefront depth,
					# and occasional marquee; never outside the blocked square.
					var face:=q.z+3.8
					var pal:String=["4b5865","71645d","58443c","62635d","4b5168","6b747a","465b63"][typ]
					detail.box(Vector3(q.x,2.0,face+0.22),Vector3(minf(4.4,w*0.25),3.6,0.28),"172d3b")
					for v in [-1.0,1.0]:
						detail.box(Vector3(q.x+v*1.9,2.2,face+0.33),Vector3(0.28,4.2,0.65),pal)
					detail.box(Vector3(q.x,4.25,face+0.35),Vector3(4.9,0.26,0.95),pal)
					if posmod(x*3+y+j+side,4)==0:
						detail.box(Vector3(q.x,5.6,face+0.48),Vector3(4.0,0.86,0.20),["90d5e8","d3bd91","9bbab4","a5a0d6","9fcbe5","eab78f","b4e5b7"][typ],0.65)
					if rise>13.0:
						detail.box(Vector3(q.x,8.5,face+0.43),Vector3(w-7.0,0.25,0.55),pal)
				# One fixture per face, no expensive local lights out here.
				detail.box(Vector3(-w+5,3,w-0.9),Vector3(0.16,6,0.16),"596476")
				detail.box(Vector3(-w+5,6,w-0.55),Vector3(0.29,0.18,1.1),"ffc184",2.0)
	if tower.shader==null: tower.shader=TOWER
	build_batches(group,blocks,tower)
	build_batches(group,detail)
	if river_finish.shader==null:river_finish.shader=WATER
	build_batches(group,water,river_finish)
	build_source_scatter(group,source_batch)
	# Per-chunk batched geometry can be culled independently around the car.
	for node in group.get_children():
		if node is GeometryInstance3D and not str(node.name).begins_with("FarSource_"): node.visibility_range_end=415.0
	return group


func lot_border(detail:Boxes,p:Vector3,w:float,paint:String,height:=0.96)->void:
	for edge in [-1.0,1.0]:
		detail.box(p+Vector3(edge*(w-0.35),height*0.5,0),Vector3(0.65,height,w*2),paint)
		detail.box(p+Vector3(0,height*0.5,edge*(w-0.35)),Vector3(w*2-1.30,height,0.65),paint)


func low_tree(batch:Dictionary,p:Vector3,height:float,tall:bool,yaw:float)->void:
	# Actual CC BY source tree mesh LOD, not a procedural sphere/crown.
	var key:="tree_tall_lod" if tall else "tree_round_lod"
	source_scatter(batch,key,p,height/(7.0 if tall else 6.1),yaw)


func build_batches(parent:Node3D,source:Boxes,override:Material=null)->void:
	for key in source.batches:
		var cache_key:String=("water:" if override==river_finish else "tower:")+key if override!=null else "detail:"+key
		if not mesh_cache.has(cache_key):
			var mesh:=BoxMesh.new()
			mesh.material=override if override!=null else source.materials[key]
			mesh_cache[cache_key]=mesh
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.mesh=mesh_cache[cache_key]
		instances.instance_count=source.batches[key].size()
		for i in instances.instance_count:
			var pose:Transform3D=source.batches[key][i]
			instances.set_instance_transform(i,pose)
			if verify_footprints:
				var b:AABB=parent.transform*pose*instances.mesh.get_aabb()
				var center:=b.get_center()
				var cell:=Vector2i((Vector2(center.x,center.z)/72.0).round())
				var w:=Metro.half_width(cell) if maxi(absi(cell.x),absi(cell.y))<=Metro.R else 26.0
				var x:=float(cell.x)*72.0
				var z:=float(cell.y)*72.0
				footprint_instances+=1
				if w<=0.0 or b.position.x<x-w-0.003 or b.end.x>x+w+0.003 or b.position.z<z-w-0.003 or b.end.z>z+w+0.003:
					footprint_violations+=1
					if footprint_violations<=5:printerr("Scenery lot violation ",cell," ",b," ",key)
		var node:=MultiMeshInstance3D.new()
		node.multimesh=instances
		if override==river_finish:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)


func load_drone_shells()->bool:
	if not drone_shells.is_empty(): return drone_shells.size()==DRONE_NAMES.size()
	var scene:=load("res://assets/drone_city_preview.glb") as PackedScene
	if scene==null: return false
	var root:=scene.instantiate()
	for name_in in DRONE_NAMES:
		var item:=root.find_child(name_in,true,false) as MeshInstance3D
		if item==null or item.mesh==null:
			root.free()
			drone_shells.clear()
			return false
		# Exported nodes contain only geometry; keep mesh/material resources,
		# not an instantiated hierarchy. GLB transform is included in bounds.
		var transform:=item.transform
		var aabb:=transform*item.mesh.get_aabb()
		drone_shells.append({"name":name_in,"mesh":item.mesh,"transform":transform,"bounds":aabb})
	root.free()
	return drone_shells.size()==DRONE_NAMES.size()

func place_drone_shell(parent:Node3D,index:int,p:Vector3,w:float)->bool:
	if not load_drone_shells(): return false
	var source:=drone_shells[index]
	var bounds:AABB=source.bounds
	var transform:Transform3D=source.transform
	var factor:=minf(2.0,w*1.20/maxf(bounds.size.x,bounds.size.z))
	var center:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var node:=MeshInstance3D.new()
	node.name="DroneCity_"+str(source.name)
	node.mesh=source.mesh
	node.transform=Transform3D(transform.basis.scaled(Vector3.ONE*factor),transform.origin*factor+p-center*factor)
	node.visibility_range_end=410.0
	parent.add_child(node)
	var placed:=node.transform*node.mesh.get_aabb()
	var end:=placed.end
	if placed.position.x<p.x-w or end.x>p.x+w or placed.position.z<p.z-w or end.z>p.z+w: drone_violations+=1
	drone_placements+=1
	return true


func set_drone_preview(enabled:bool)->void:
	if drone_preview_enabled==enabled: return
	drone_preview_enabled=enabled
	# Rebuild only loaded chunks which contain one of the five trial lots.
	var changed:Dictionary={}
	for cell in DRONE_CELLS: changed[chunk_of(cell)]=true
	for key in changed:
		if not groups.has(key): continue
		var old:Node3D=groups[key]
		remove_child(old)
		old.queue_free()
		groups[key]=build_chunk(key)
		built+=1
		retired+=1
	update_source_visibility(last)
