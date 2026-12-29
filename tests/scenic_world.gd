extends SceneTree
const Layout=preload("res://art/district_layout.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Pack=preload("res://art/environment_pack.gd")
const Outskirts=preload("res://art/outskirts.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

# The production placement checks use source transforms rather than querying
# dummy RenderingServer MultiMesh state (which can return identity).
func go()->void:
	Metro.enabled=true
	var themes:=[0,0,0,0,0]
	var features:=[0,0,0,0]
	var coherent:=0
	var adjacency:=0
	var good_lots:=true
	var core_count:=0
	var reserved:=true
	var route_checks:=0
	for x in range(-Metro.R,Metro.R+1):
		for y in range(-Metro.R,Metro.R+1):
			var cell:=Vector2i(x,y)
			var theme:=Layout.district(cell)
			var feature:=Layout.feature(cell)
			themes[theme]+=1;features[feature]+=1
			if x<Metro.R:
				adjacency+=1
				if theme==Layout.district(cell+Vector2i.RIGHT):coherent+=1
			if y<Metro.R:
				adjacency+=1
				if theme==Layout.district(cell+Vector2i.DOWN):coherent+=1
			if Layout.reserve(cell) and not Layout.RIVER_CELLS.has(cell):reserved=reserved and feature==Layout.BUILDING
			if Layout.opaque_core(cell)>0:
				core_count+=1
				good_lots=good_lots and feature==Layout.BUILDING and theme==Layout.CITY and Layout.variant(cell)!=3
			if feature==Layout.BUILDING:continue
			var center:=Vector2(cell)*72.0
			good_lots=good_lots and Metro.half_width(cell)>=20.0 and Block.curb(center,1.19,true)!=center
			if absi(x)<Metro.R and absi(y)<Metro.R:
				route_checks+=1
				good_lots=good_lots and Block.line_clear(center+Vector2(-36,-36),center+Vector2(36,-36),2.7,true)
	check(good_lots,"all landscape lots maintain occupied footprints and neighboring roads")
	check(reserved and core_count>700,"core/Broadway/preview preserved; conservative visual spawn cores available")
	check(themes.min()>1000 and features[Layout.RIVER]>500 and features[Layout.PARK]>750 and features[Layout.PLAZA]>200,"all five districts and three scenic features populated")
	check(float(coherent)/adjacency>0.65,"neighboring district themes form coherent neighborhoods")
	var continuous:=true
	for b in range(-4,5):
		for y in range(-62,63):
			continuous=continuous and absi(Layout.river_center(y,b)-Layout.river_center(y-1,b))<=1
	check(continuous,"canal meanders smoothly; roads remain independent breaks")
	print("Map themes city/garden/industrial/terrace/waterfront ",themes," features building/river/park/plaza ",features," coherent neighbors ",float(coherent)/adjacency," safe visual building cores ",core_count," scenic adjacent streets checked ",route_checks)

	var pack:=Pack.new()
	var far:=Outskirts.new()
	pack.verify_footprints=true;far.verify_footprints=true
	root.add_child(pack);root.add_child(far)
	var random:=RandomNumberGenerator.new()
	random.seed=170951
	var all_near:=true
	var all_far:=true
	var max_nodes:=0
	var max_far_nodes:=0
	var max_far_triangles:=0
	var timings:=PackedFloat64Array()
	var discovered:={}
	var seen_themes:={}
	var seen_feature_counts:={}
	var all_budgets:=true
	for j in range(56):
		var tile:=Vector2i(random.randi_range(-60,60),random.randi_range(-60,60))
		if j<5:tile=Vector2i(j*5-10,j*4-8)
		var at:=Vector2(tile)*72.0
		var t:=Time.get_ticks_usec()
		pack.around(at);far.around(at)
		timings.append((Time.get_ticks_usec()-t)/1000.0)
		all_near=all_near and pack.footprint_violations==0
		all_far=all_far and far.footprint_violations==0
		for data in pack.cells.values():
			seen_themes[data.theme]=true
			seen_feature_counts[data.feature]=int(seen_feature_counts.get(data.feature,0))+1
		var nodes:=0
		for data in pack.cells.values(): nodes+=data.node.get_child_count()
		max_nodes=maxi(max_nodes,nodes)
		var far_nodes:=0
		var far_triangles:=0
		for group in far.groups.values():
			for n in group.get_children():
				if n is MultiMeshInstance3D:
					far_nodes+=1
					var mm:MultiMesh=n.multimesh
					far_triangles+=int(mm.mesh.get_faces().size()/3.0)*mm.instance_count
				elif n.has_meta("river_cell") and n.visible:
					far_nodes+=n.get_child_count()
					far_triangles+=int(n.get_meta("source_triangles"))
		max_far_nodes=maxi(max_far_nodes,far_nodes)
		max_far_triangles=maxi(max_far_triangles,far_triangles)
		for key in pack.totals:discovered[key]=true
		all_budgets=all_budgets and pack.cells.size()<=25 and pack.live_triangles<=380000 and far.groups.size()<=16
		await process_frame
	check(all_near and pack.rejected==0 and pack.missing.is_empty(),"all seeded near asset and garden bed placements fit")
	check(all_far,"far scenery bounds legal across sampled districts")
	check(far.source_assets.missing.is_empty() and far.source_assets.models.has("tree_round_lod") and far.source_assets.models.has("tree_tall_lod") and far.source_assets.models.has("grass_tuft_lod") and far.source_assets.models.has("river_lod"),"actual source-derived far tree, grass and river assets loaded")
	check(all_budgets and max_nodes<230,"bounded imported triangle, near node, outer chunk counts")
	check(seen_themes.size()==5 and seen_feature_counts.size()==4 and discovered.size()>=Pack.FILES.size(),"streamed samples include all features/themes/assets")
	timings.sort()
	print("Source footprint audit near/far instances ",pack.footprint_instances,"/",far.footprint_instances," violations ",pack.footprint_violations,"/",far.footprint_violations)
	print("56 far teleports: peak imported tris ",pack.peak_triangles," max near nodes ",max_nodes," max far chunks ",far.peak_live," max far nodes ",max_far_nodes," max far indexed tris ",max_far_triangles," rebuild CPU p95 ",timings[ceili(timings.size()*0.95)-1]," ms, max ",timings[-1]," ms; rejected ",pack.rejected," sampled features ",seen_feature_counts)
	var tile:=Vector2i(19,12)
	pack.around(Vector2(tile)*72.0)
	var original:Dictionary=pack.cells[tile].counts.duplicate()
	var feature:int=pack.cells[tile].feature
	pack.around(Vector2(-2100,-1600))
	await process_frame
	pack.around(Vector2(tile)*72.0)
	check(pack.cells[tile].counts==original and pack.cells[tile].feature==feature,"scenery deterministic on return to same tile")
	print(checks," scenic world checks, ",failures," failures")
	quit(1 if failures else 0)
