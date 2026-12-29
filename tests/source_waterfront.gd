extends SceneTree
const Layout=preload("res://art/district_layout.gd")
const Pack=preload("res://art/environment_pack.gd")
const Far=preload("res://art/outskirts.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

func find_far_river(far:Far,cell:Vector2i)->Node3D:
	for group in far.groups.values():
		for n in group.get_children():
			if n.has_meta("river_cell") and n.get_meta("river_cell")==cell:return n
	return null

func go()->void:
	Metro.enabled=true
	var pack:=Pack.new()
	var far:=Far.new()
	pack.verify_footprints=true;far.verify_footprints=true
	root.add_child(pack);root.add_child(far)
	var start:=Vector2(12,36)
	pack.around(start);far.around(start)
	var river:Dictionary=pack.models["river"]
	var water:Dictionary={}
	for part in river.parts:
		if str(part.name).contains("Water"):water=part
	check(river.parts.size()==3 and not water.is_empty() and water.triangles==2048 and river.triangles==5022,"actual baked source Ocean and displaced bank meshes")
	var bounds:AABB=water.bounds
	check(bounds.size.x>9.45 and bounds.size.z>33.5 and bounds.size.y>0.055,"actual source Ocean water footprint and non-flat baked waves")
	check(Layout.OPENING_RIVER_CELLS==[Vector2i(0,1),Vector2i(-1,1),Vector2i(-2,1)],"three explicit westbound source river lots")
	var accepted:=true
	var count_trees:=0
	var count_grass:=0
	for cell:Vector2i in Layout.OPENING_RIVER_CELLS:
		var data:Dictionary=pack.cells[cell]
		accepted=accepted and Layout.feature(cell)==Layout.RIVER and Layout.district(cell)==Layout.WATERFRONT and data.counts.get("river",0)==1
		var pose:Transform3D=data.placements["river"][0]
		var water_world:AABB=Transform3D(Basis.IDENTITY,Vector3(cell.x*72,0,cell.y*72))*pose*water.bounds
		var q:=water_world.get_center()
		accepted=accepted and water_world.size.x>35 and water_world.size.z>14 and q.z>36 and q.z<72 and absf(q.x-cell.x*72)<0.2
		var local_trees:=0
		var local_grass:=0
		for key in data.counts:
			if str(key).begins_with("tree_"):local_trees+=int(data.counts[key])
			if str(key).begins_with("grass_"):local_grass+=int(data.counts[key])
		count_trees+=local_trees;count_grass+=local_grass
		accepted=accepted and local_trees>=2 and local_grass>=10
		var distant:=find_far_river(far,cell)
		accepted=accepted and distant!=null and not distant.visible and distant.get_child_count()==3
		print("Opening source river ",cell," world water AABB ",water_world," source trees ",local_trees," source grass ",local_grass," near tris ",data.triangles)
	check(accepted,"actual broad water runs west next to lane; source foliage at each river; no near/far duplicate")
	check(count_trees>=6 and count_grass>=80 and pack.models.has("tree_tall_near") and pack.models.has("tree_round_near"),"opening fuller source trees and many genuine grass clusters")
	check(pack.models["tree_tall_near"].triangles==15992 and pack.models["tree_round_near"].triangles==15992,"fuller original Blender source tree variants")
	var separate_leaf_materials:=true
	for key in ["tree_tall_near","tree_round_near"]:
		var mesh:Mesh=pack.models[key].parts[0].mesh
		var leaves:=0
		var bark:=0
		for i in mesh.get_surface_count():
			var material:=mesh.surface_get_material(i)
			var triangles:=int(mesh.surface_get_array_index_len(i)/3.0)
			if material is ShaderMaterial and material.shader==Pack.FOLIAGE:leaves+=triangles
			elif material is StandardMaterial3D:bark+=triangles
		separate_leaf_materials=separate_leaf_materials and leaves==12000 and bark==3992
	check(separate_leaf_materials,"source bark and leaves use distinct actual material surfaces; wind shader only on leaves")
	check(pack.bank_heights.heights.size()==3969,"source bank geometry height grid loaded")
	check(far.source_assets.models["river_lod"].triangles==2632,"far water retains baked actual Ocean LOD")
	check(Block.line_clear(start,Vector2(-180,36),2.7,true),"entire opening riverside road remains clear for vehicle")
	check(far.source_assets.models["tree_tall_lod"].triangles==840 and far.source_assets.models["tree_round_lod"].triangles==840 and far.source_assets.models["grass_tuft_lod"].triangles==204,"cheap actual source-derived far geometry")
	pack.around(Vector2(-300.0,36));far.around(Vector2(-300.0,36))
	var old:=find_far_river(far,Vector2i(0,1))
	check(old!=null and old.visible and not pack.cells.has(Vector2i(0,1)) and old.get_child_count()==3,"far river still uses original bank and water meshes outside near stream")
	check(far.source_river_triangles>0 and far.source_tree_triangles>0 and far.source_grass_triangles>0,"actual far source assets remain visible")
	check(pack.rejected==0 and pack.footprint_violations==0 and far.footprint_violations==0,"all audited render poses inside existing blocked lots")
	print("Source geometry near/outer loaded: ",pack.live_triangles," / actual river ",far.source_river_triangles," tree ",far.source_tree_triangles," grass ",far.source_grass_triangles)
	print(checks," source waterfront checks, ",failures," failures")
	quit(1 if failures else 0)
