extends RefCounted

# Independent original low-poly silhouette. It deliberately does NOT copy
# the close cruiser meshes, spokes, seam strips, brake details or cabin
# components. One cached vertex-colored surface for the very large fleet.
static var shared:ArrayMesh
# CPU culling stays beyond the shader's camera-distance fade. The police
# dispatcher already recycles units outside 550m, never inside this range.
const FADE_START:=335.0
const FADE_END:=415.0
const CULL_RANGE:=430.0

static func visibility_at(camera_range:float)->float:
	return 1.0-smoothstep(FADE_START,FADE_END,camera_range)

static func append(tool:SurfaceTool,mesh:Mesh,pose:Transform3D,tint:Color)->void:
	for vertex in mesh.get_faces():
		tool.set_color(tint)
		tool.add_vertex(pose*vertex)

static func box(tool:SurfaceTool,pos:Vector3,size:Vector3,color:String)->void:
	var mesh:=BoxMesh.new()
	mesh.size=size
	append(tool,mesh,Transform3D(Basis.IDENTITY,pos),Color(color))

static func silhouette(tool:SurfaceTool,stations:Array,cabin:bool)->void:
	var previous:PackedVector3Array=[]
	for i in stations.size():
		var s:Array=stations[i]
		var x:float=s[0]
		var w:float=s[1]
		var h:float=s[2]
		var dx:=absf(absf(x)-1.43)
		var low:=0.22
		if dx<0.47:low=minf(h-0.14,0.39+sqrt(0.47*0.47-dx*dx))
		var ring:=PackedVector3Array()
		var profile:Array
		if cabin:profile=[Vector2(0.89,w),Vector2(h-0.10,w*0.88),Vector2(h,w*0.68),Vector2(h+0.014,0)]
		else:profile=[Vector2(low,w*0.87),Vector2(maxf(low+0.02,h-0.25),w),Vector2(h-0.07,w*0.98),Vector2(h,w*0.76),Vector2(h+0.024,0)]
		for side in [-1,1]:
			var row:=profile.duplicate()
			if side==1:row.reverse()
			for point in row:
				if side==1 and point.y==0.0:continue
				ring.append(Vector3(x,point.x,point.y*side))
		if not previous.is_empty():
			for j in ring.size():
				var k:=(j+1)%ring.size()
				for v in [previous[j],ring[j],ring[k],previous[j],ring[k],previous[k]]:
					tool.set_color(Color("162436" if cabin else "111417"))
					tool.add_vertex(v)
		if i==0 or i==stations.size()-1:
			for j in range(1,ring.size()-1):
				for v in [ring[0],ring[j],ring[j+1]]:
					tool.set_color(Color("162436" if cabin else "111417"))
					tool.add_vertex(v)
		previous=ring

func _init()->void:pass

static func mesh_for(_chassis:Node3D,wheels:Array)->ArrayMesh:
	if shared!=null:return shared
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	silhouette(tool,[[-2.41,0.89,0.89],[-2.28,1.04,1.01],[-1.88,1.09,1.09],[-1.43,1.10,1.09],[-0.92,1.05,1.0],[0.0,1.02,0.96],[0.98,1.07,0.99],[1.43,1.08,1.04],[1.88,1.06,0.94],[2.4,0.82,0.68]],false)
	silhouette(tool,[[-1.76,0.78,1.04],[-1.45,0.91,1.17],[-0.83,0.93,1.52],[-0.51,0.94,1.59],[0.28,0.91,1.575],[1.12,0.83,0.99]],true)
	box(tool,Vector3(-0.17,1.602,0),Vector3(1.08,0.044,1.30),"e9e9e6")
	for side in [-1,1]:
		box(tool,Vector3(0,0.68,side*1.095),Vector3(1.97,0.43,0.025),"e8e9e9")
		box(tool,Vector3(2.402,0.68,side*0.66),Vector3(0.035,0.12,0.43),"dde6ef")
		box(tool,Vector3(-2.43,0.72,side*0.62),Vector3(0.035,0.09,0.42),"eb2238")
	box(tool,Vector3(2.414,0.48,0),Vector3(0.042,0.18,0.85),"16202b")
	box(tool,Vector3(-0.19,1.69,0),Vector3(0.37,0.11,1.50),"15171c")
	box(tool,Vector3(-0.19,1.79,-0.36),Vector3(0.31,0.10,0.70),"2058ef")
	box(tool,Vector3(-0.19,1.79,0.36),Vector3(0.31,0.10,0.70),"f02b40")
	var tire:=CylinderMesh.new()
	tire.radial_segments=10;tire.rings=0
	tire.top_radius=0.394;tire.bottom_radius=0.394;tire.height=0.311
	var rim:=CylinderMesh.new()
	rim.radial_segments=8;rim.rings=0
	rim.top_radius=0.255;rim.bottom_radius=0.255;rim.height=0.322
	for wheel in wheels:
		append(tool,tire,Transform3D(Basis(Vector3.RIGHT,PI/2),wheel.position),Color("15171a"))
		append(tool,rim,Transform3D(Basis(Vector3.RIGHT,PI/2),wheel.position),Color("777e85"))
	tool.generate_normals()
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://art/patrol_distance.gdshader")
	mat.set_shader_parameter("fade_start",FADE_START)
	mat.set_shader_parameter("fade_end",FADE_END)
	tool.set_material(mat)
	shared=tool.commit()
	return shared
