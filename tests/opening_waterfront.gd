extends SceneTree
# Camera/geometry audit, not rendered proof. Use actual imported source
# mesh parts and their recorded placement transforms; dummy MultiMesh
# getter cannot reliably return headless transforms.
const Main=preload("res://game/main.gd")
const Layout=preload("res://art/district_layout.gd")
const Pack=preload("res://art/environment_pack.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Hud=preload("res://game/hud.gd")
const OPENING:=[Vector2i(0,1),Vector2i(-1,1),Vector2i(-2,1)]
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()

# Geometry check only. A building-class lot in the way disqualifies the
# view; water/plaza cells are explicitly represented by their low borders.
func clear_to_water(origin:Vector3,target:Vector3)->bool:
	var planar:=Vector2(target.x-origin.x,target.z-origin.z)
	var steps:=maxi(1,ceili(planar.length()/0.75))
	for i in range(1,steps):
		var p:=origin.lerp(target,float(i)/steps)
		var pos:=Vector2(p.x,p.z)
		var cell:=Vector2i((pos/72.0).round())
		var w:=Metro.half_width(cell)
		var local:=pos-Vector2(cell)*72.0
		if absf(local.x)>=w or absf(local.y)>=w:continue
		var f:=Layout.feature(cell)
		if f==Layout.BUILDING:return false
		# Conservative visibility of low waterside retaining edge, not
		# a hole through an opaque city block.
		if f==Layout.RIVER and maxf(absf(local.x),absf(local.y))>w-0.8 and p.y<0.75:return false
	return true

# Sample the actual geometric water surface, not the middle of its AABB.
# Works with the original flat face or a safely baked displaced Ocean mesh.
func surface_at(part:Dictionary,x:float,z:float)->Vector3:
	var bounds:AABB=part.bounds
	var transform:Transform3D=part.transform
	var inverse:=transform.affine_inverse()
	var a:=inverse*Vector3(x,bounds.end.y+1.0,z)
	var b:=inverse*Vector3(x,bounds.position.y-1.0,z)
	var faces:PackedVector3Array=part.mesh.get_faces()
	var highest:=-INF
	for i in range(0,faces.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
		if hit!=null:highest=maxf(highest,(transform*Vector3(hit)).y)
	return Vector3(x,highest,z)

func ray_blocked_by_mesh(origin:Vector3,target:Vector3,part:Dictionary)->bool:
	var bounds:AABB=part.bounds
	if bounds.intersects_segment(origin,target)==null:return false
	var transform:Transform3D=part.transform
	var inverse:=transform.affine_inverse()
	var a:=inverse*origin
	var b:=inverse*target
	var faces:PackedVector3Array=part.mesh.get_faces()
	for i in range(0,faces.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
		if hit!=null and (transform*Vector3(hit)).distance_to(target)>0.2:return true
	return false

func collect(pack:Pack)->Dictionary:
	var water:Array[Dictionary]=[]
	var banks:Array[Dictionary]=[]
	var source_trees:=0
	var source_grass:=0
	var near_trees:=0
	var plants:Array[Dictionary]=[]
	var both:=true
	for cell in OPENING:
		if not pack.cells.has(cell):both=false;continue
		var data:Dictionary=pack.cells[cell]
		if not data.has("placements"):both=false;continue
		var placements:Dictionary=data.placements
		var has_water:=false
		var anchor:=Transform3D(Basis.IDENTITY,Vector3(cell.x*72,0,cell.y*72))
		for key in placements:
			var poses:Array=placements[key]
			if str(key).begins_with("tree"):source_trees+=poses.size()
			if str(key).begins_with("grass"):source_grass+=poses.size()
			if str(key).begins_with("tree") and str(key).contains("near"):near_trees+=poses.size()
			if str(key).begins_with("tree") or str(key).begins_with("grass"):
				var plant:Dictionary=pack.models[key]
				for pose in poses:
					plants.append({"kind":str(key),"bounds":anchor*pose*plant.bounds})
			if key!="river":continue
			var model:Dictionary=pack.models[key]
			for pose in poses:
				for part in model.parts:
					var transform:Transform3D=anchor*pose*part.pose
					var entry:Dictionary={"transform":transform,"mesh":part.mesh,"bounds":transform*part.mesh.get_aabb()}
					if str(part.name).contains("Water"):
						water.append(entry);has_water=true
					else:banks.append(entry)
		both=both and has_water
	return {"water":water,"banks":banks,"trees":source_trees,"grass":source_grass,"near_trees":near_trees,"plants":plants,"both":both}

func run()->void:
	Metro.enabled=true
	Metro.build()
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_physics_process(false);scene.set_process(false)
	var pack:Pack=scene.city.environment_pack
	check(scene.game.damage_capture and not scene.game.mission,"opening remains playable pure damage chase")
	check(OPENING.all(func(cell):return Layout.feature(cell)==Layout.RIVER),"three actual waterfront lots directly alongside opening road")
	check(Hud.feature_tint(Layout.RIVER)!=Hud.feature_tint(Layout.BUILDING) and Hud.feature_tint(Layout.PARK)!=Hud.feature_tint(Layout.RIVER),"map distinguishes real river lots and parks")
	check(Hud.capture_damage_caption(27)=="100% POLICE DAMAGE  ·  27 DAMAGING HITS","capture caption formats literal percent correctly")
	var actual:=collect(pack)
	print("Opening actual water parts ",actual.water.size()," bank parts ",actual.banks.size()," actual source trees ",actual.trees," grass ",actual.grass)
	check(actual.both and actual.water.size()>=3 and actual.banks.size()>=6,"opening lot water and banks are actual imported model parts")
	check(actual.trees>0 and actual.grass>0 and actual.near_trees>0,"source-derived fuller near trees and grass instances are present on opening frontage")
	check(scene.city.architecture_counts.reduce(func(a,b):return a+b,0)==7,"two core towers removed, no buildings hiding river")
	var samples:=0
	var visible_at:Array[int]=[]
	var water_width:=0.0
	var visible_trees:=0
	var visible_grass:=0
	var view_side:Array[Vector2i]=[]
	for entry in actual.water:
		var bounds:AABB=entry.bounds
		water_width=maxf(water_width,maxf(bounds.size.x,bounds.size.z))
	for i in range(4):
		var car:=scene.game.player
		if i>0:
			car.position=Vector2(12.0-float(i)*36.0,36)
			car.heading=PI
			car.velocity=Vector2(-16,0)
			scene.game.started=true
		scene.sync_world()
		scene.update_camera(1.0)
		var view_count:=0
		var side_count:=Vector2i.ZERO
		for entry in actual.water:
			var b:AABB=entry.bounds
			for x in [0.15,0.35,0.55,0.75,0.9]:
				for z in [0.2,0.5,0.8]:
					var point:=surface_at(entry,b.position.x+b.size.x*float(x),b.position.z+b.size.z*float(z))
					if not point.is_finite():continue
					if not scene.camera.is_position_in_frustum(point) or not clear_to_water(scene.camera.global_position,point):continue
					var blocked:=false
					for bank in actual.banks:
						if ray_blocked_by_mesh(scene.camera.global_position,point,bank):blocked=true;break
					if not blocked:
						view_count+=1
						samples+=1
						var px:=scene.camera.unproject_position(point)
						var mid:=scene.camera.get_viewport().get_visible_rect().size.x*0.5
						if px.x<mid:side_count.x+=1
						else:side_count.y+=1
		for plant in actual.plants:
			var b:AABB=plant.bounds
			var point:=b.get_center()
			if scene.camera.is_position_in_frustum(point) and clear_to_water(scene.camera.global_position,point):
				if str(plant.kind).begins_with("tree"):visible_trees+=1
				else:visible_grass+=1
		visible_at.append(view_count)
		view_side.append(side_count)
	print("Actual river source length ",water_width,"m, unobstructed-in-frustum water sample counts at ready / westbound position 1/2/3: ",visible_at)
	check(water_width>=30.0 and visible_at[0]>0 and samples>=8 and visible_at.filter(func(n):return n>0).size()>=3,"actual broad river surface projects into opening and multiple following camera views, bank rays clear")
	print("Water projected left/right counts by opening view ",view_side)
	print("Camera-projected source plants tree ",visible_trees," grass ",visible_grass)
	check(visible_trees>0 and visible_grass>0,"actual source tree/grass bounds project into at least one opening view")
	# The new optional side-look is also an unobstructed source-geometry view.
	var look_car:=scene.game.player
	look_car.heading=PI
	look_car.position=Vector2(-24,36)
	look_car.velocity=Vector2.ZERO
	scene.camera.follow(look_car,false,1.0,60.0,false,false,0,-1)
	var side_samples:=0
	for entry in actual.water:
		var b:AABB=entry.bounds
		for x in [0.15,0.35,0.55,0.75,0.9]:
			for z in [0.2,0.5,0.8]:
				var point:=surface_at(entry,b.position.x+b.size.x*float(x),b.position.z+b.size.z*float(z))
				if not point.is_finite() or not scene.camera.is_position_in_frustum(point) or not clear_to_water(scene.camera.global_position,point):continue
				var blocked:=false
				for bank in actual.banks:
					if ray_blocked_by_mesh(scene.camera.global_position,point,bank):blocked=true;break
				if not blocked:side_samples+=1
	print("Q left-side view: unobstructed water samples ",side_samples)
	check(side_samples>0,"Q side camera sees actual water mesh rather than a flat proxy")
	check(Block.line_clear(Vector2(12,36),Vector2(-180,36),2.7,true),"opening road remains routable alongside real river")
	check(pack.rejected==0 and pack.missing.is_empty(),"actual model placement clear and assets loaded")
	print(checks," opening waterfront checks, ",failures," failures")
	quit(1 if failures else 0)
