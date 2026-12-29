extends SceneTree
# Runtime scene/geometry checks: no renderer, user input or external download.
const Main=preload("res://game/main.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const Pack=preload("res://art/environment_pack.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: go.call_deferred()

func audit(pack:Pack)->bool:
	for cell in pack.cells:
		var data:Dictionary=pack.cells[cell]
		var w:=Metro.half_width(cell)
		for node in data.node.get_children():
			if not node is MultiMeshInstance3D or not str(node.name).begins_with("Env_"):continue
			var mm:MultiMesh=node.multimesh
			for i in mm.instance_count:
				var aabb:AABB=mm.get_instance_transform(i)*mm.mesh.get_aabb()
				if aabb.position.x<-w-0.002 or aabb.end.x>w+0.002 or aabb.position.z<-w-0.002 or aabb.end.z>w+0.002:
					print("Out of lot ",cell," ",node.name," ",aabb)
					return false
	return true

func go()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	var pack:Pack=scene.city.environment_pack
	check(scene.game.metro and not scene.game.mission and scene.game.player.sport,"actual entry still current sport chase")
	var all_base_loaded:=true
	for key in Pack.FILES:all_base_loaded=all_base_loaded and pack.models.has(key)
	check(all_base_loaded and pack.missing.is_empty(),"all 13 original imported geometry resources loaded from actual game")
	var all_live:=true
	for key in Pack.FILES:
		all_live=all_live and pack.totals.get(key,0)>0
		print("Asset ",key," tris ",pack.models[key].triangles," live ",pack.totals.get(key,0))
	check(all_live,"every selected model family actually instanced at initial district")
	check(pack.rejected==0 and audit(pack),"all initial meshes fit pre-existing blocked lot footprints")
	check(scene.city.road.get_shader_parameter("asphalt_asset")==true and scene.city.road.get_shader_parameter("source_asphalt") is Texture2D and scene.city.road.get_shader_parameter("source_normal") is Texture2D,"actual asphalt diffuse/normal are bound to current wet road")
	check(scene.city.env.sky!=null and scene.city.env.sky.sky_material is PanoramaSkyMaterial and scene.city.env.sky.sky_material.panorama is Texture2D and scene.city.env.background_mode==Environment.BG_SKY and scene.city.env.reflected_light_source==Environment.REFLECTION_SOURCE_SKY,"actual photographed sky visible and used for reflections")
	var water:=false
	for data in pack.cells.values():
		for node in data.node.get_children():
			if node is MultiMeshInstance3D and str(node.name).contains("RiverWater"):
				water=water or node.material_override==pack.water_finish
	check(water,"actual imported river water mesh uses original lightweight animated shader")
	var safe_rivers:=true
	for cell in Pack.RIVER_CELLS:
		var center:=Vector2(cell)*72.0
		safe_rivers=safe_rivers and Metro.half_width(cell)>=20.0 and Block.curb(center,1.19,true)!=center
		safe_rivers=safe_rivers and Block.line_clear(center+Vector2(-36,-36),center+Vector2(36,-36),2.7,true)
	check(safe_rivers,"river basins only replace occupied lots and adjacent street remains routable")
	var first:Node3D=pack.cells[Vector2i(0,0)].node
	pack.around(scene.game.player.position+Vector2(2,0))
	check(first==pack.cells[Vector2i(0,0)].node,"same tile retains instances and mesh resources")
	var max_builds:=0
	var all_bounds:=true
	var times:=PackedFloat64Array()
	var max_nodes:=0
	for i in range(1,21):
		var t:=Time.get_ticks_usec()
		pack.around(Vector2(i*72.0,36))
		times.append((Time.get_ticks_usec()-t)/1000.0)
		max_builds=maxi(max_builds,pack.last_built)
		all_bounds=all_bounds and audit(pack)
		var count:=0
		for data in pack.cells.values():count+=data.node.get_child_count()
		max_nodes=maxi(max_nodes,count)
		await process_frame
	times.sort()
	print("Environment streaming: peak cells ",pack.peak_cells," peak tris ",pack.peak_triangles," max nodes ",max_nodes," max new/retier ",max_builds," CPU p95 ",times[ceili(times.size()*0.95)-1],"ms max ",times[-1],"ms rejected ",pack.rejected)
	check(pack.peak_cells<=25 and max_builds<=12 and pack.peak_triangles<410000,"bounded 5x5 asset streaming and triangle budget")
	check(all_bounds and pack.rejected==0 and pack.missing.is_empty(),"all sampled streamed placements remain legal")
	check(max_nodes<230,"bounded mesh-batch/node count")
	var shader:Shader=scene.rain.material.shader
	check(shader!=null and shader.code.contains("streak"),"current rain shader contains falling streak implementation")
	check(scene.game.squad.count_active()==22,"asset scenery does not change fleet or roadblocks")
	print(checks," environment pack checks, ",failures," failures")
	quit(1 if failures else 0)
