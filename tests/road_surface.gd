extends SceneTree
const City=preload("res://art/city.gd")
const Terrain=preload("res://art/dry_road_terrain.gd")
const Profile=preload("res://game/road_profile.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

func mesh_audit(mesh:Mesh,anchor:Vector2)->Dictionary:
	var a:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var t:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var height_error:=0.0
	var normal_error:=0.0
	var tangent_error:=0.0
	var area:=0.0
	var degenerate:=0
	for i in v.size():
		var world:=anchor+Vector2(v[i].x,v[i].z)
		height_error=maxf(height_error,absf(v[i].y-Profile.height(world)))
		normal_error=maxf(normal_error,1.0-n[i].dot(Profile.surface_normal(world)))
		var tangent:=Vector3(t[i*4],t[i*4+1],t[i*4+2])
		tangent_error=maxf(tangent_error,absf(tangent.dot(n[i])))
	for i in range(0,ix.size(),3):
		var b:=v[ix[i+1]]-v[ix[i]]
		var c:=v[ix[i+2]]-v[ix[i]]
		var q:=absf(b.x*c.z-b.z*c.x)*0.5
		area+=q
		if q<0.00001:degenerate+=1
	return {"height":height_error,"normal":normal_error,"tangent":tangent_error,"area":area,"degenerate":degenerate,"vertices":v.size(),"triangles":int(ix.size()/3.0)}

func seam_samples(mesh:Mesh,anchor:Vector2,axis:int,coord:float,min_along:float,max_along:float)->Dictionary:
	var result:Dictionary={}
	var a:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	for i in v.size():
		var world:=anchor+Vector2(v[i].x,v[i].z)
		if absf(world[axis]-coord)>0.001 or world[1-axis]<min_along-0.001 or world[1-axis]>max_along+0.001:continue
		result[roundi(world[1-axis]/Terrain.EDGE)]={"height":v[i].y,"normal":n[i]}
	return result

func seam_match(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=b.size() or a.size()!=49:return false
	for key in a:
		if not b.has(key) or absf(a[key].height-b[key].height)>0.00001 or a[key].normal.dot(b[key].normal)<0.99999:return false
	return true

func go()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(390,844)
	await process_frame
	var city:=City.new();city.road_only=true;city.plain_asphalt=true
	var start:=Time.get_ticks_usec();root.add_child(city)
	var road:Terrain=city.dry_terrain
	print("Initial road setup CPU ",(Time.get_ticks_usec()-start)/1000.0," ms")
	check(city.open_road_scene==null and city.outside==null and city.environment_pack==null and city.surface.mesh is ArrayMesh,"actual open asphalt terrain, no terrain barriers or city")
	check(city.road.get_shader_parameter("asphalt_color") is Texture2D and city.road.get_shader_parameter("asphalt_pbr") is Texture2D and city.road.shader.code.contains("fissure"),"actual source asphalt textures with sparse fractured finish")
	check(road.cells.size()==25 and road.far_triangles>10000 and road.live_triangles<75000 and road.live_debris==9*Terrain.NEAR_DEBRIS+16*Terrain.OUTER_DEBRIS,"bounded twenty-five terrain chunks, far ring and actual chip instances")
	var good:=true
	var max_height:=0.0;var max_normal:=0.0;var max_tangent:=0.0
	var total_verts:=0
	for key in road.cells:
		var data:Dictionary=road.cells[key]
		var audit:=mesh_audit(data.ground.mesh,Vector2(key)*Terrain.CELL)
		max_height=maxf(max_height,audit.height);max_normal=maxf(max_normal,audit.normal);max_tangent=maxf(max_tangent,audit.tangent)
		total_verts+=audit.vertices
		good=good and audit.degenerate==0 and absf(audit.area-Terrain.CELL*Terrain.CELL)<0.001 and audit.triangles==data.triangles
	var far_audit:=mesh_audit(city.surface.mesh,Vector2(road.last)*Terrain.CELL)
	var area_expected:=road.far_bounds.size.x*road.far_bounds.size.y-pow(Terrain.CELL*5.0,2)
	good=good and far_audit.degenerate==0 and absf(far_audit.area-area_expected)<0.1 and far_audit.triangles==road.far_triangles
	max_height=maxf(max_height,far_audit.height);max_normal=maxf(max_normal,far_audit.normal);max_tangent=maxf(max_tangent,far_audit.tangent)
	total_verts+=far_audit.vertices
	print("Geometry samples ",total_verts," height error ",max_height," normal 1-dot ",max_normal," tangent dot ",max_tangent," far area ",far_audit.area)
	check(good,"actual indexed terrain covers the exact near/far areas without degenerate triangles")
	check(max_height<0.00001 and max_normal<0.00001 and max_tangent<0.00015,"every mesh vertex and normal follows the exact shared RoadProfile; valid tangent orientation")
	var seams:=0
	var seams_ok:=true
	for key in road.cells:
		var data:Dictionary=road.cells[key]
		var anchor:=Vector2(key)*Terrain.CELL
		for axis in 2:
			var neighbor:Vector2i=key+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)
			if road.cells.has(neighbor):
				var other:Dictionary=road.cells[neighbor]
				var coord:=anchor[axis]+Terrain.CELL
				var a:=seam_samples(data.ground.mesh,anchor,axis,coord,anchor[1-axis],anchor[1-axis]+Terrain.CELL)
				var b:=seam_samples(other.ground.mesh,Vector2(neighbor)*Terrain.CELL,axis,coord,anchor[1-axis],anchor[1-axis]+Terrain.CELL)
				seams_ok=seams_ok and seam_match(a,b);seams+=1
			for direction in [-1,1]:
				var adjacent:Vector2i=key+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)*direction
				if road.cells.has(adjacent):continue
				var coord:=anchor[axis]+(Terrain.CELL if direction>0 else 0.0)
				var a:=seam_samples(data.ground.mesh,anchor,axis,coord,anchor[1-axis],anchor[1-axis]+Terrain.CELL)
				var b:=seam_samples(city.surface.mesh,Vector2(road.last)*Terrain.CELL,axis,coord,anchor[1-axis],anchor[1-axis]+Terrain.CELL)
				seams_ok=seams_ok and seam_match(a,b);seams+=1
	check(seams_ok and seams==60,"all sixty near/mid/far boundaries share identical 49 world-space samples and normals")
	var center:Dictionary=road.cells[Vector2i.ZERO]
	var arr:Array=center.ground.mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var max_interp:=0.0
	for i in range(0,indices.size(),3):
		var p:Vector3=(verts[indices[i]]+verts[indices[i+1]]+verts[indices[i+2]])/3.0
		max_interp=maxf(max_interp,absf(p.y-Profile.height(Vector2(p.x,p.z))))
	print("Near profile triangle-centroid max interpolation error ",max_interp,"m (",max_interp*100.0,"cm)")
	check(max_interp<0.012,"actual near terrain contact interpolation remains within 1.2cm")
	var stability:=true
	var chip_count:=0
	for key in road.cells:
		var data:Dictionary=road.cells[key]
		for r in data.debris:
			var point:Vector2=r.world
			var anchor:=Vector2(key)*Terrain.CELL
			stability=stability and Rect2(anchor,Vector2.ONE*Terrain.CELL).has_point(point) and absf(r.pose.origin.y-(Profile.height(point)-0.006))<0.00001
			stability=stability and r.extent>=0.044 and r.extent<=0.221 and r.height<0.10
			chip_count+=1
		var low:=road.scatter_debris(key,false)
		var high:=road.scatter_debris(key,true)
		for i in low.size():
			stability=stability and low[i].world==high[i].world and low[i].pose.is_equal_approx(high[i].pose)
	check(stability and chip_count==road.live_debris and road.chip_meshes.size()==2,"real bounded irregular chip meshes ground-anchored and identical on LOD promotion")
	check(city.find_children("*","CollisionObject3D",true,false).is_empty(),"no collision objects, raised barriers or road obstruction")
	var camera:=Camera3D.new();camera.keep_aspect=Camera3D.KEEP_WIDTH;camera.fov=49.0
	root.add_child(camera);camera.make_current()
	for x in [12.0,0.0,-18.0]:
		var point:=Vector2(x,36)
		road.around(point)
		camera.position=Vector3(x+5.2,Profile.height(point)+3.65,36)
		camera.look_at(Vector3(x-2.1,Profile.height(Vector2(x-2.1,36))+0.38,36),Vector3.UP)
		var sector:=0;var projected:=0;var substantial:=0
		for data in road.cells.values():
			for item in data.debris:
				var d:Vector2=item.world-point
				if d.x>0 or d.x< -32.0 or absf(d.y)>8.0:continue
				sector+=1
				var world:=Vector3(item.world.x,Profile.height(item.world)+item.height*0.5,item.world.y)
				if camera.is_position_behind(world):continue
				var screen:=camera.unproject_position(world)
				if not Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(screen):continue
				projected+=1
				var a:=camera.unproject_position(world+Vector3(0,0,item.extent*0.5))
				var b:=camera.unproject_position(world-Vector3(0,0,item.extent*0.5))
				if a.distance_to(b)>2.0:substantial+=1
		print("Opening grit x=",x," forward sector ",sector,", projected ",projected,", >2px estimate ",substantial)
		check(sector>=8 and projected>=4 and substantial>=2,"real world-fixed grit visible in opening/first 30m geometry projection")
	var before:=road.prefetch_commits
	road.around(Vector2(12,36))
	var samples:=PackedFloat64Array()
	var crosses:=PackedFloat64Array()
	var all_live:=true
	for i in 550:
		var previous:=road.last
		var t:=Time.get_ticks_usec()
		city.update_road_surface(Vector2(12.0-i*0.5,36))
		var ms:=(Time.get_ticks_usec()-t)/1000.0
		samples.append(ms)
		if previous!=road.last:crosses.append(ms)
		all_live=all_live and road.cells.size()==25 and road.pending_cells.size()<=11
		for data in road.cells.values():all_live=all_live and data.node.visible
		for data in road.pending_cells.values():all_live=all_live and not data.node.visible
		if i%20==0:await process_frame
	samples.sort()
	print("550 road-tracking calls: CPU p95 ",samples[ceili(samples.size()*0.95)-1],"ms, max ",samples[-1],"ms, crossings ",crosses,", prefetched ",road.prefetch_commits-before,", hidden peak ",road.peak_pending)
	check(all_live and road.prefetch_commits-before>=4 and crosses.size()==4 and road.peak_pending<=11,"bounded hidden prefetch, four seamless actual driving tile transitions")
	check(road.peak_cells==25 and road.peak_triangles<75000 and road.peak_debris==2608,"bounded final landscape geometry/debris across streaming")
	print(checks," actual road geometry/debris checks, ",failures," failures")
	quit(1 if failures else 0)
