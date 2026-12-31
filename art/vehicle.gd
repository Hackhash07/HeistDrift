extends Node3D

const Boxes = preload("res://art/boxes.gd")
const Car = preload("res://game/car.gd")
const RoadProfile=preload("res://game/road_profile.gd")
const PAINT = preload("res://art/coachwork.gdshader")
const Detail=preload("res://art/vehicle_detail.gd")
const DARK := "0c1220"
const ORANGE := "ff8929"
const METAL := "788599"

var chassis := Node3D.new()
var wheels: Array[Node3D] = []
var stops := Node3D.new()
var cargo := Node3D.new()
var blue: OmniLight3D
var red: OmniLight3D
var previous_heading := 0.0
var previous := Vector2.ZERO
var bar_blue:StandardMaterial3D
var bar_red:StandardMaterial3D
var body_finish: ShaderMaterial
var cabin_finish:ShaderMaterial
var body_profile:Array=[]
static var loft_cache:Dictionary={}
static var seam_mesh:ArrayMesh
static var seam_paint:StandardMaterial3D
static var roof_paint:StandardMaterial3D
static var lamp_paint:StandardMaterial3D
static var tire_paint:StandardMaterial3D
static var rim_paint:StandardMaterial3D
static var dry_police_tire:ShaderMaterial
# Shared source transforms for the identical static police box components.
static var police_box_sources:Dictionary={}
var police_box_parts:Dictionary={}
var boxes_batched:=false
# Optional visual contact only; the authoritative car remains 2D.
var terrain_contact:=false
var wheel_anchors:Array[Vector2]=[]
var wheel_contact_points:Array[Vector3]=[]
var wheel_contact_normals:Array[Vector3]=[]
var wheel_contact_support:Array[float]=[]
var chassis_grade:=Vector2.ZERO


# Rounded original profile; the shared meshes are generated just once for
# the huge patrol fleet. Finer rings preserve the legal wheel arch openings.
static func cross_section(x:float,w:float,h:float,cabin:bool)->Array[Vector2]:
	if cabin:
		return [Vector2(0.88,w),Vector2(lerpf(0.88,h,0.32),w*0.98),Vector2(h-0.07,w*0.84),Vector2(h,w*0.69),Vector2(h+0.017,0)]
	var low:=0.21
	var dx:=absf(absf(x)-1.43)
	if dx<0.47:low=0.39+sqrt(0.47*0.47-dx*dx)
	low=minf(low,h-0.12)
	var mid:=maxf(low+0.015,0.40)
	var shoulder:=maxf(low+0.062,h-0.17)
	return [Vector2(low,w*0.88),Vector2(mid,w*0.976),Vector2(lerpf(mid,shoulder,0.55),w*1.009),Vector2(shoulder,w*1.025),Vector2(lerpf(shoulder,h,0.62),w*0.985),Vector2(h,w*0.86),Vector2(h+0.024,0.0)]

static func sample_station(stations:Array,x:float)->Vector3:
	for i in range(stations.size()-1):
		var a:Vector3=Vector3(stations[i][0],stations[i][1],stations[i][2])
		var b:Vector3=Vector3(stations[i+1][0],stations[i+1][1],stations[i+1][2])
		if x<=b.x:
			return a.lerp(b,clampf((x-a.x)/maxf(b.x-a.x,0.001),0.0,1.0))
	var last:Array=stations.back()
	return Vector3(last[0],last[1],last[2])

static func make_loft(stations:Array,cabin:bool)->ArrayMesh:
	var skin:=SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	skin.set_smooth_group(0)
	var samples:Array[Vector3]=[]
	for i in range(stations.size()-1):
		var a:Vector3=Vector3(stations[i][0],stations[i][1],stations[i][2])
		var b:Vector3=Vector3(stations[i+1][0],stations[i+1][1],stations[i+1][2])
		var divisions:=maxi(1,ceili((b.x-a.x)/0.18))
		for step_index in divisions:samples.append(a.lerp(b,float(step_index)/divisions))
	var last:Array=stations.back()
	samples.append(Vector3(last[0],last[1],last[2]))
	var previous_ring:PackedVector3Array=[]
	for station_index in samples.size():
		var station:=samples[station_index]
		var points:=cross_section(station.x,station.y,station.z,cabin)
		var ring:=PackedVector3Array()
		for side in [-1,1]:
			var row:=points.duplicate()
			if side==1:row.reverse()
			for point in row:
				if side==1 and point.y==0.0:continue
				ring.append(Vector3(station.x,point.x,point.y*side))
		if not previous_ring.is_empty():
			for i in ring.size():
				var j:=(i+1)%ring.size()
				for point in [previous_ring[i],ring[i],ring[j],previous_ring[i],ring[j],previous_ring[j]]:skin.add_vertex(point)
		if station_index==0 or station_index==samples.size()-1:
			for j in range(1,ring.size()-1):
				for point in [ring[0],ring[j],ring[j+1]]:skin.add_vertex(point)
		previous_ring=ring
	skin.generate_normals()
	skin.index()
	return skin.commit()

func loft(stations:Array,cabin:bool,color:String)->void:
	if not cabin:body_profile=stations
	var key:=str(stations)+str(cabin)
	if not loft_cache.has(key):loft_cache[key]=make_loft(stations,cabin)
	var mesh:=MeshInstance3D.new()
	mesh.name="RoundedGlasshouse" if cabin else "RoundedCoachwork"
	mesh.mesh=loft_cache[key]
	var coat:=ShaderMaterial.new()
	coat.shader=PAINT
	coat.set_shader_parameter("lacquer",Color(color))
	coat.set_shader_parameter("clearcoat",0.20 if cabin else 0.40)
	coat.set_shader_parameter("glazing",cabin)
	mesh.material_override=coat
	if cabin:cabin_finish=coat
	else:body_finish=coat
	chassis.add_child(mesh)

func side_surface(x:float,y:float)->float:
	var station:=sample_station(body_profile,x)
	var row:=cross_section(x,station.y,station.z,false)
	for i in range(row.size()-1):
		if y<=row[i+1].x:
			return lerpf(row[i].y,row[i+1].y,clampf((y-row[i].x)/maxf(row[i+1].x-row[i].x,0.002),0.0,1.0))
	return row.back().y

func seam_strip(tool:SurfaceTool,a:Vector2,b:Vector2,side:float)->void:
	var normal:=(b-a).normalized().orthogonal()*0.006
	for p in [a-normal,b-normal,b+normal,a-normal,b+normal,a+normal]:
		tool.add_vertex(Vector3(p.x,p.y,side*(side_surface(p.x,p.y)+0.007)))

func panel_seams()->void:
	if seam_mesh==null:
		var tool:=SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0,1.0]:
			for x in [-0.93,0.04,0.93]:
				for i in 7:
					seam_strip(tool,Vector2(x,0.49+0.057*i),Vector2(x,0.49+0.057*(i+1)),side)
			for i in 16:
				seam_strip(tool,Vector2(-0.93+1.86*i/16.0,0.49),Vector2(-0.93+1.86*(i+1)/16.0,0.49),side)
		tool.generate_normals()
		seam_mesh=tool.commit()
		seam_paint=Detail.material(Color(0.025,0.027,0.029),0.72)
	Detail.part(chassis,seam_mesh,Vector3.ZERO,seam_paint,"DoorShutLines")


func build(is_police: bool) -> void:
	add_child(chassis)
	chassis.add_child(stops)
	chassis.add_child(cargo)
	var paint := "08090b" if is_police else "09c4be"
	var roof := "f2f2ef" if is_police else "0ca9ad"
	var height := 1.52 if is_police else 1.38
	loft([[-2.41,0.89,0.89],[-2.28,1.04,1.01],[-1.92,1.085,1.08],
		[-1.88,1.09,1.09],[-1.74,1.1,1.095],[-1.43,1.1,1.09],[-1.12,1.08,1.06],
		[-0.98,1.07,1.01],[-0.94,1.05,1.0],[0.0,1.02,0.96],[0.94,1.06,0.98],
		[0.98,1.07,0.99],[1.12,1.08,1.02],[1.43,1.08,1.04],[1.74,1.07,1.0],
		[1.88,1.06,0.94],[1.92,1.045,0.92],[2.25,0.97,0.8],[2.4,0.82,0.68]],false,paint)
	loft([[-1.76,0.78,1.04],[-1.45,0.91,1.17],[-0.83,0.93,height],
		[-0.51,0.94,height+0.07],[0.28,0.91,height+0.055],[1.12,0.83,0.99]],true,"101c32")
	if is_police:body_finish.set_shader_parameter("patrol_livery",true)
	panel_seams()
	var b := Boxes.new()
	if roof_paint==null:roof_paint=Detail.material(Color("e9e9e6"),0.31,0.08)
	if is_police:
		Detail.part(chassis,Detail.rounded_box(Vector3(1.09,0.064,1.30),0.027),Vector3(-0.17,height+0.082,0),roof_paint,"CurvedRoofPanel")
	else:b.box(Vector3(-0.17,height+0.082,0),Vector3(1.07,0.044,1.30),roof)
	b.box(Vector3(-2.409,0.687,0),Vector3(0.04,0.37,1.75),DARK)
	b.box(Vector3(-2.438,0.72,0),Vector3(0.024,0.022,1.64),"ff1936",1.6)
	b.box(Vector3(-2.42,0.34,0),Vector3(0.1,0.21,1.81),DARK)
	b.box(Vector3(-2.447,0.549,0),Vector3(0.036,0.165,0.53),"dce2df",0.24)
	b.box(Vector3(2.397,0.45,0),Vector3(0.047,0.28,1.68),DARK)
	b.box(Vector3(2.38,0.22,0),Vector3(0.15,0.073,1.94),DARK)
	for i in range(-3,4):
		b.box(Vector3(-2.405,0.195,i*0.14),Vector3(0.21,0.16,0.028),DARK)
	var brakes := Boxes.new()
	for side in [-1,1]:
		b.box(Vector3(-2.441,0.755,side*0.607),Vector3(0.046,0.047,0.47),"ff1239",2.2)
		b.box(Vector3(-2.441,0.655,side*0.72),Vector3(0.046,0.034,0.25),"ff1639",1.65)
		b.box(Vector3(-2.442,0.7,side*0.838),Vector3(0.046,0.14,0.039),"ff143b",2.1)
		brakes.box(Vector3(-2.467,0.7,side*0.62),Vector3(0.02,0.049,0.36),"ff1029",4.0)
		b.box(Vector3(-2.109,0.896,side*1.061),Vector3(0.314,0.045,0.04),"ff1941",1.3)
		if lamp_paint==null:lamp_paint=Detail.material(Color("222c38"),0.22,0.32)
		Detail.part(chassis,Detail.rounded_box(Vector3(0.10,0.17,0.53),0.038),Vector3(2.365,0.724,side*0.717),lamp_paint,"HeadlightHousing")
		Detail.part(chassis,Detail.rounded_box(Vector3(0.069,0.19,0.54),0.033),Vector3(-2.414,0.709,side*0.62),lamp_paint,"TaillightHousing")
		b.box(Vector3(2.426,0.730,side*0.717),Vector3(0.029,0.059,0.42),"c4eeff",1.25)
		b.box(Vector3(2.387,0.44,side*0.71),Vector3(0.079,0.044,0.22),"6cdeff",2.0)
		b.box(Vector3(-0.24,1.159,side*0.834),Vector3(0.1,0.39,0.048),DARK)
		b.box(Vector3(0.65,1.059,side*1.028),Vector3(0.14,0.073,0.33),DARK)
		b.box(Vector3(0.629,1.114,side*1.163),Vector3(0.23,0.11,0.257),roof)
		b.box(Vector3(0,0.228,side*1.045),Vector3(1.98,0.153,0.17),DARK)
		b.box(Vector3(-0.39,0.833,side*1.059),Vector3(0.22,0.041,0.033),METAL)
		for axle in [-1.43,1.43]:
			add_wheel(axle,side)
		for j in range(2):
			var pipe := Vector3(-2.424,0.327,side*(0.64+j*0.166))
			cylinder(chassis,pipe,0.083,0.18,METAL,Vector3.FORWARD)
			cylinder(chassis,pipe-Vector3(0.013,0,0),0.064,0.18,DARK,Vector3.FORWARD)
		if is_police:
			# Black body, white door panels and roof, high-contrast
			# black lettering. Preserve actual lights and source geometry.
			# White livery now follows the actual curved paint surface.
			# Distant LOD retains its own simplified white panels.
			badge("POLICE",Vector3(0,0.70,side*1.131),side,0.005,"08090b")
		else:
			b.box(Vector3(-2.03,1.133,side*0.653),Vector3(0.091,0.274,0.055),DARK)
			b.box(Vector3(-2.046,1.273,side*1.113),Vector3(0.395,0.152,0.035),ORANGE)
			b.box(Vector3(0,0.365,side*1.068),Vector3(1.93,0.047,0.026),ORANGE)
	if is_police:
		# Original cruiser front identity: contrast grille and lower intake.
		b.box(Vector3(2.395,0.59,0),Vector3(0.056,0.20,0.93),"172334")
		for slat in [-0.35,-0.175,0.0,0.175,0.35]:
			b.box(Vector3(2.428,0.59,slat),Vector3(0.028,0.15,0.024),"7a889e")
		b.box(Vector3(2.425,0.38,0),Vector3(0.05,0.13,1.04),DARK)
		b.box(Vector3(-0.19,1.68,0),Vector3(0.369,0.11,1.52),DARK)
		b.box(Vector3(-0.19,1.787,-0.36),Vector3(0.31,0.11,0.71),"0955ff",3.1)
		b.box(Vector3(-0.19,1.787,0.36),Vector3(0.31,0.11,0.71),"ff143c",3.1)
		bar_blue=b.materials["0955ff"+str(3.1)]
		bar_red=b.materials["ff143c"+str(3.1)]
		blue = beacon(-0.65,"186cff")
		red = beacon(0.65,"ff1642")
		var hood := Label3D.new()
		hood.text = "POLICE"
		hood.position = Vector3(1.526,1.08,0)
		hood.rotation = Vector3(-PI/2,PI/2,0)
		hood.font_size = 72
		hood.pixel_size = 0.005
		hood.outline_size = 0
		hood.modulate = Color("f2f2ef")
		chassis.add_child(hood)
		badge("POLICE",Vector3(-2.424,0.94,0),0,0.0029,"f2f2ef")
	else:
		b.box(Vector3(-2.05,1.271,0),Vector3(0.304,0.061,2.24),DARK)
		build_case()
	badge("HD  077",Vector3(-2.468,0.551,0),0,0.00179,"131625")
	brakes.build(stops)
	var box_parts:=b.build(chassis)
	if is_police:
		for key in box_parts:
			# These two materials animate independently on each light bar.
			if b.materials[key]==bar_blue or b.materials[key]==bar_red:continue
			police_box_parts[key]=box_parts[key]
			if not police_box_sources.has(key):
				police_box_sources[key]={"mesh":box_parts[key].multimesh.mesh,"poses":b.batches[key]}

func enable_box_batch()->void:
	if boxes_batched:return
	boxes_batched=true
	for part in police_box_parts.values():part.visible=false


# Retain silhouette, livery, brake lamps and light bar at distance.
# Cull separate spokes, hub details, small text and exhaust meshes.
var distant:MeshInstance3D
func configure_distance_detail()->void:
	distant=MeshInstance3D.new()
	distant.mesh=preload("res://art/patrol_lod.gd").mesh_for(chassis,wheels)
	distant.visible=false
	distant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(distant)
	if dry_police_tire==null:
		dry_police_tire=ShaderMaterial.new()
		dry_police_tire.shader=preload("res://art/dry_rubber.gdshader")
		dry_police_tire.set_shader_parameter("rolling_surface",true)
	for wheel in wheels:
		var pieces:=wheel.get_child(0).get_children()
		if not pieces.is_empty():pieces[0].material_override=dry_police_tire
		for i in range(1,pieces.size()):
			pieces[i].visibility_range_end=55.0
			pieces[i].visibility_range_end_margin=4.0
	for part in chassis.get_children():
		if part is Label3D or (part is MeshInstance3D and part.mesh is CylinderMesh):
			part.visibility_range_end=65.0


func sync_patrol(car:Car,pulse:float,far_away:bool)->void:
	if distant.visible!=far_away:
		distant.visible=far_away
		chassis.visible=not far_away
		for wheel in wheels:wheel.visible=not far_away
	if not far_away:
		sync(car,pulse)
		return
	position=Vector3(car.position.x,RoadProfile.height(car.position),car.position.y)
	rotation.y=-car.heading
	distant.basis=ground_basis(RoadProfile.gradient(car.position).rotated(-car.heading))
	blue.light_energy=0
	red.light_energy=0
	previous=car.position
	previous_heading=car.heading


func build_case() -> void:
	var b := Boxes.new()
	b.box(Vector3(-0.19,1.532,0),Vector3(1.32,0.09,1.46),DARK)
	b.box(Vector3(-0.19,1.789,0),Vector3(1.19,0.422,1.238),"354865")
	b.box(Vector3(-0.19,1.797,0),Vector3(1.204,0.051,1.254),"46faff",1.9)
	b.box(Vector3(-0.19,1.994,0),Vector3(1.12,0.054,1.18),METAL)
	for side in [-1,1]:
		b.box(Vector3(-0.19,1.794,side*0.41),Vector3(1.24,0.501,0.092),ORANGE)
		b.box(Vector3(-0.19,1.79,side*0.596),Vector3(1.23,0.494,0.077),DARK)
		b.box(Vector3(-0.82,1.784,side*0.41),Vector3(0.056,0.158,0.15),DARK)
		b.box(Vector3(-0.86,1.787,side*0.41),Vector3(0.026,0.052,0.095),ORANGE,1.7)
	for x in [-0.69,0.31]:
		b.box(Vector3(x,1.779,0),Vector3(0.076,0.474,1.31),DARK)
	b.box(Vector3(-0.812,1.792,0),Vector3(0.091,0.27,0.33),DARK)
	b.box(Vector3(-0.86,1.783,0),Vector3(0.043,0.134,0.228),"22eaff",1.88)
	b.build(cargo)


func badge(text: String, at: Vector3, side: int, scale_px: float, paint: String) -> void:
	var tag := Label3D.new()
	tag.text = text
	tag.position = at
	tag.rotation.y = -PI/2 if side == 0 else (PI if side < 0 else 0.0)
	tag.pixel_size = scale_px
	tag.font_size = 64
	tag.outline_size = 0
	tag.modulate = Color(paint)
	chassis.add_child(tag)


func cylinder(parent: Node3D, at: Vector3, radius: float, depth: float, paint: String, axis: Vector3) -> void:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = depth
	shape.radial_segments = 32
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(paint)
	mat.roughness = 0.42
	shape.material = mat
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.position = at
	part.rotate(axis,PI/2)
	parent.add_child(part)


func add_wheel(axle: float, side: float) -> void:
	var wheel:=Node3D.new()
	wheel.position=Vector3(axle,0.395,side*0.984)
	add_child(wheel);wheels.append(wheel)
	var hub:=Node3D.new();wheel.add_child(hub)
	if tire_paint==null:
		tire_paint=Detail.material(Color(0.022,0.024,0.028),0.86)
		rim_paint=Detail.material(Color(0.43,0.47,0.51),0.26,0.82)
	Detail.part(hub,Detail.tire_mesh(),Vector3.ZERO,tire_paint,"RoundedPatrolTire")
	Detail.part(hub,Detail.rim_mesh(),Vector3.ZERO,rim_paint,"OpenMetalAlloy")
	Detail.brake_detail(wheel,side,false)


func beacon(z: float, tint: String) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(tint)
	lamp.omni_range = 6.5
	lamp.position = Vector3(-0.32,2.35,z)
	add_child(lamp)
	return lamp


# Tangent frame in vehicle-local coordinates: X is forward, Z is lateral.
# The normalized surface normal is orthogonal to the sampled grade.
static func ground_basis(grade:Vector2)->Basis:
	var x:=Vector3(1.0,grade.x,0.0).normalized()
	var up:=Vector3(-grade.x,1.0,-grade.y).normalized()
	var z:=x.cross(up).normalized()
	return Basis(x,up,z)

func ensure_wheel_anchors()->void:
	if wheel_anchors.size()==wheels.size():return
	wheel_anchors.clear()
	for wheel in wheels:wheel_anchors.append(Vector2(wheel.position.x,wheel.position.z))

# This projection uses the actual immutable wheel footprint, not center
# clearance or a single shared wheel height. The body follows a four-point
# support plane while individual suspension/wheel heights follow the exact
# analytic surface. No position/heading/velocity of Car is modified.
func sync_ground_pose(car:Car, animate_wheels:bool=false)->void:
	ensure_wheel_anchors()
	var travel:=(car.position-previous).dot(car.forward())
	var heading_step := wrapf(car.heading-previous_heading,-PI,PI)
	previous_heading=car.heading
	previous=car.position
	var center_h:=RoadProfile.height(car.position) if terrain_contact else 0.0
	position=Vector3(car.position.x,center_h,car.position.y)
	rotation=Vector3(0.0,-car.heading,0.0)
	var dyn_pitch:=car.body_pitch if car.sport else clampf(car.load_shift.x*0.002,-0.04,0.04)
	var dyn_roll:=car.body_roll if car.sport else -car.load_shift.y*0.0024
	var contacts:Array[Vector2]=[]
	var heights:Array[float]=[]
	var front_h:=0.0
	var rear_h:=0.0
	var front_x:=0.0
	var rear_x:=0.0
	var front_n:=0
	var rear_n:=0
	var plus_h:=0.0
	var minus_h:=0.0
	var plus_z:=0.0
	var minus_z:=0.0
	var plus_n:=0
	var minus_n:=0
	for anchor in wheel_anchors:
		var contact:=car.position+anchor.rotated(car.heading)
		var h:=RoadProfile.height(contact) if terrain_contact else 0.0
		contacts.append(contact);heights.append(h)
		if anchor.x>0.0:front_h+=h;front_x+=anchor.x;front_n+=1
		else:rear_h+=h;rear_x+=anchor.x;rear_n+=1
		if anchor.y>0.0:plus_h+=h;plus_z+=anchor.y;plus_n+=1
		else:minus_h+=h;minus_z+=anchor.y;minus_n+=1
	chassis_grade=Vector2.ZERO
	var plane_y:=center_h
	if terrain_contact and not wheel_anchors.is_empty():
		if front_n>0 and rear_n>0:
			chassis_grade.x=(front_h/front_n-rear_h/rear_n)/maxf(0.1,front_x/front_n-rear_x/rear_n)
		if plus_n>0 and minus_n>0:
			chassis_grade.y=(plus_h/plus_n-minus_h/minus_n)/maxf(0.1,plus_z/plus_n-minus_z/minus_n)
		plane_y=0.0
		for i in wheel_anchors.size():plane_y+=heights[i]-chassis_grade.dot(wheel_anchors[i])
		plane_y/=float(wheel_anchors.size())
	var heave:=car.compression
	if terrain_contact and blue==null:
		# Limit inward suspension travel at the most loaded wheel. Full
		# arcade roll used to push the tire right through the rear fender.
		var load:=absf(dyn_pitch)*1.62+absf(dyn_roll)*0.96
		var travel_scale:=minf(1.0,(0.042+minf(0.0,heave))/maxf(0.001,load))
		dyn_pitch*=travel_scale
		dyn_roll*=travel_scale
		heave+=0.029
	chassis.position.y=heave+plane_y-center_h
	if terrain_contact:
		chassis.basis=ground_basis(chassis_grade)*Basis.from_euler(Vector3(dyn_roll,0.0,dyn_pitch))
	else:
		chassis.rotation=Vector3(dyn_roll,0.0,dyn_pitch)
	stops.visible=car.braking
	# Ackermann steering and camber. Wheel centers are raised along their
	# own terrain normal by the same support-radius model as flat asphalt.
	var speed:=car.velocity.length()
	var steer:=car.steer_angle if car.realistic_dry else car.steering*lerpf(0.51,0.23,smoothstep(3.0,car.speed_limit()-1.0,speed))
	var base:=2.86 if blue!=null else 2.66
	var load_y:=clampf(car.load_shift.y/32.0,-1.0,1.0)
	wheel_contact_points.clear();wheel_contact_normals.clear();wheel_contact_support.clear()
	for i in wheels.size():
		var wheel:=wheels[i]
		var anchor:=wheel_anchors[i]
		var radius:=0.394 if blue!=null else 0.370
		var front:=anchor.x>0.0
		if animate_wheels and absf(travel)<2.0:
			var spin:=car.wheel_spin_ratio if (car.realistic_dry or car.arcade_dry_fx) and not front else 1.0
			var distance:=travel
			if terrain_contact and absf(heading_step)<0.20:
				distance-=heading_step*anchor.y
			wheel.get_child(0).rotation.z-=distance/radius*spin
		var side:=signf(anchor.y)
		var yaw:=atan2(base*tan(steer),base-anchor.y*tan(steer)) if front else 0.0
		var camber:=-side*0.016+load_y*0.021+sin(yaw)*0.085
		var support:=radius*cos(camber)+0.145*absf(sin(camber))
		var local_grade:=RoadProfile.gradient(contacts[i]).rotated(-car.heading) if terrain_contact else Vector2.ZERO
		var normal:=Vector3(-local_grade.x,1.0,-local_grade.y).normalized()
		var at:=Vector3(anchor.x,heights[i]-center_h,anchor.y)
		wheel.position=at+normal*support
		if terrain_contact:
			wheel.basis=ground_basis(local_grade)*Basis.from_euler(Vector3(camber,-yaw,0.0))
		else:
			wheel.rotation=Vector3(camber,-yaw,0.0)
		wheel_contact_points.append(Vector3(contacts[i].x,heights[i],contacts[i].y))
		wheel_contact_normals.append(RoadProfile.surface_normal(contacts[i]) if terrain_contact else Vector3.UP)
		wheel_contact_support.append(support)

func sync(car: Car, pulse: float) -> void:
	sync_ground_pose(car,true)
	if body_finish!=null:
		body_finish.set_shader_parameter("damage",car.damage)
		body_finish.set_shader_parameter("origin_xz",car.position)
		body_finish.set_shader_parameter("facing",car.forward())
		body_finish.set_shader_parameter("body_inverse",chassis.global_transform.affine_inverse())
		body_finish.set_shader_parameter("panel_wear",car.panel_wear)
	if cabin_finish!=null:
		cabin_finish.set_shader_parameter("daylight",body_finish.get_shader_parameter("daylight"))
		cabin_finish.set_shader_parameter("body_inverse",chassis.global_transform.affine_inverse())
	if blue!=null:
		if terrain_contact:
			bar_red.emission_energy_multiplier=0.12+4.0*smoothstep(0.52,0.82,pulse)
			bar_blue.emission_energy_multiplier=0.12+4.0*smoothstep(0.52,0.82,1.0-pulse)
		blue.light_energy=(1.0-pulse)*1.6
		red.light_energy=pulse*1.6
