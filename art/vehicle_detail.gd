extends RefCounted
# Original shared close-range car components. No external model, texture or
# manufacturer's geometry is copied. Wheel footprints/radii remain unchanged.
static var rounded_cache:Dictionary={}
static var tire:ArrayMesh
static var rim:ArrayMesh

static func rounded_box(size:Vector3,bevel:float,steps:int=4)->ArrayMesh:
	var key:=str(size)+":"+str(bevel)+":"+str(steps)
	if rounded_cache.has(key):return rounded_cache[key]
	var half:=size*0.5
	var r:=minf(bevel,minf(half.x,minf(half.y,half.z))*0.95)
	var core:=half-Vector3.ONE*r
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for axis in 3:
		var u:=(axis+1)%3
		var v:=(axis+2)%3
		for sign_value in [-1.0,1.0]:
			for x in steps:
				for y in steps:
					var coords:=[Vector2(x,y),Vector2(x+1,y),Vector2(x+1,y+1),Vector2(x,y+1)]
					var points:Array[Vector3]=[]
					var normals:Array[Vector3]=[]
					for uv in coords:
						var p:=Vector3.ZERO
						p[axis]=half[axis]*sign_value
						p[u]=lerpf(-half[u],half[u],uv.x/steps)
						p[v]=lerpf(-half[v],half[v],uv.y/steps)
						var inner:=p.clamp(-core,core)
						var normal:=(p-inner).normalized()
						points.append(inner+normal*r)
						normals.append(normal)
					var order:=[0,2,1,0,3,2] if sign_value>0.0 else [0,1,2,0,2,3]
					for index in order:
						tool.set_normal(normals[index])
						tool.add_vertex(points[index])
	tool.index()
	var mesh:=tool.commit()
	rounded_cache[key]=mesh
	return mesh

static func material(color:Color,roughness:float=0.45,metallic:float=0.0)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=roughness
	mat.metallic=metallic
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return mat

static func part(parent:Node3D,mesh:Mesh,at:Vector3,mat:Material,label:String)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=label
	node.mesh=mesh
	node.material_override=mat
	node.position=at
	parent.add_child(node)
	return node

# Annular rounded tire sidewall/crown, axis is the wheel's local Z. The
# original contact radius (0.394 m) is preserved for police cars.
static func tire_mesh()->ArrayMesh:
	if tire!=null:return tire
	var profile:=[Vector2(0.276,-0.142),Vector2(0.330,-0.153),Vector2(0.375,-0.155),Vector2(0.390,-0.122),Vector2(0.394,-0.075),Vector2(0.394,0.075),Vector2(0.390,0.122),Vector2(0.375,0.155),Vector2(0.330,0.153),Vector2(0.276,0.142)]
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	const SEGMENTS:=28
	for j in profile.size()-1:
		for k in SEGMENTS:
			var a:=TAU*float(k)/SEGMENTS
			var b:=TAU*float(k+1)/SEGMENTS
			var p:Vector2=profile[j]
			var q:Vector2=profile[j+1]
			var points:=[Vector3(cos(a)*p.x,sin(a)*p.x,p.y),Vector3(cos(b)*p.x,sin(b)*p.x,p.y),Vector3(cos(b)*q.x,sin(b)*q.x,q.y),Vector3(cos(a)*q.x,sin(a)*q.x,q.y)]
			for i in [0,2,1,0,3,2]:tool.add_vertex(points[i])
	tool.generate_normals()
	tool.index()
	tire=tool.commit()
	return tire

static func append_mesh(tool:SurfaceTool,source:Mesh,transform:Transform3D)->void:
	# Rebuild an inexpensive shared alloy component from original primitives.
	var faces:=source.get_faces()
	for v in faces:tool.add_vertex(transform*v)

static func rim_mesh()->ArrayMesh:
	if rim!=null:return rim
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	# Thin barrel and outer rim lip, deliberately open between spokes.
	for side in [-1.0,1.0]:
		for k in 28:
			var a:=TAU*float(k)/28.0
			var b:=TAU*float(k+1)/28.0
			var outer:=0.298
			var inner:=0.269
			var p:=[Vector3(cos(a)*outer,sin(a)*outer,side*0.156),Vector3(cos(b)*outer,sin(b)*outer,side*0.156),Vector3(cos(b)*inner,sin(b)*inner,side*0.157),Vector3(cos(a)*inner,sin(a)*inner,side*0.157)]
			for index in ([0,2,1,0,3,2] if side>0 else [0,1,2,0,2,3]):tool.add_vertex(p[index])
		for k in 5:
			var a:=TAU*float(k)/5.0
			var spoke:=BoxMesh.new()
			spoke.size=Vector3(0.235,0.047,0.038)
			append_mesh(tool,spoke,Transform3D(Basis(Vector3.BACK,a),Vector3(cos(a)*0.167,sin(a)*0.167,side*0.125)))
		var hub:=CylinderMesh.new()
		hub.top_radius=0.083;hub.bottom_radius=0.083;hub.height=0.037;hub.radial_segments=16
		append_mesh(tool,hub,Transform3D(Basis(Vector3.RIGHT,PI/2),Vector3(0,0,side*0.139)))
	tool.generate_normals()
	tool.index()
	rim=tool.commit()
	return rim

static var disc:CylinderMesh
static var disc_mat:StandardMaterial3D
static var caliper_mesh:ArrayMesh
static var caliper_paint:StandardMaterial3D
static var patrol_caliper_paint:StandardMaterial3D

static func brake_detail(wheel:Node3D,side:float,sports:bool)->void:
	if disc==null:
		disc=CylinderMesh.new()
		disc.top_radius=0.241;disc.bottom_radius=0.241;disc.height=0.025
		disc.radial_segments=24
		disc_mat=material(Color(0.30,0.31,0.33),0.38,0.76)
		caliper_mesh=rounded_box(Vector3(0.155,0.092,0.063),0.018)
		caliper_paint=material(Color(0.48,0.035,0.028),0.37,0.12)
		patrol_caliper_paint=material(Color(0.15,0.16,0.17),0.48,0.12)
	# Rotor rotates with axle; the caliper stays fixed to the wheel upright.
	var rotor:=part(wheel.get_child(0),disc,Vector3(0,0,side*0.070),disc_mat,"BrakeRotor")
	rotor.rotation.x=PI/2.0
	var paint:=caliper_paint if sports else patrol_caliper_paint
	part(wheel,caliper_mesh,Vector3(-0.10,0.178,side*0.082),paint,"BrakeCaliper")
