extends Node3D
# Short, world-space arcade crash effects. Visual only, with no blast forces.
const Profile=preload("res://game/road_profile.gd")
const CAP:=8
const LIFE:=2.8
const FIRE:=10
const SMOKE:=18
const SPARKS:=24
var bursts:Array[Dictionary]=[]
var fire:MultiMesh
var smoke:MultiMesh
var sparks:MultiMesh
var rings:MultiMesh

func make_pool(mesh:Mesh,material:Material,capacity:int)->MultiMesh:
	mesh.material=material
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=capacity
	mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(Vector3(-1000000,-1000,-1000000),Vector3(2000000,2000,2000000))
	add_child(node)
	return mm

func tint_material(unshaded:bool)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness=1.0
	return mat

func _ready()->void:
	var ball:=SphereMesh.new()
	ball.radial_segments=12;ball.rings=6
	ball.radius=0.5;ball.height=1.0
	fire=make_pool(ball,tint_material(true),CAP*FIRE)
	var cloud:=SphereMesh.new()
	cloud.radial_segments=12;cloud.rings=6
	cloud.radius=0.5;cloud.height=1.0
	smoke=make_pool(cloud,tint_material(false),CAP*SMOKE)
	var spark:=BoxMesh.new()
	spark.size=Vector3.ONE
	sparks=make_pool(spark,tint_material(true),CAP*SPARKS)
	var ring:=TorusMesh.new()
	ring.inner_radius=0.94;ring.outer_radius=1.0
	ring.rings=32;ring.ring_segments=6
	rings=make_pool(ring,tint_material(true),CAP)

func trigger(point:Vector2)->void:
	if bursts.size()>=CAP:bursts.pop_front()
	var rng:=RandomNumberGenerator.new()
	rng.seed=absi(hash(point))+Time.get_ticks_msec()
	var particles:Array[Vector3]=[]
	for i in FIRE+SMOKE+SPARKS:
		var angle:=rng.randf_range(0.0,TAU)
		var radial:=rng.randf_range(0.5,1.0)
		particles.append(Vector3(cos(angle)*radial,rng.randf_range(0.35,1.0),sin(angle)*radial))
	bursts.append({"origin":Vector3(point.x,Profile.height(point)+0.85,point.y),"age":0.0,"vectors":particles})

func put(mm:MultiMesh,index:int,at:Vector3,scale:Vector3,color:Color,basis:Basis=Basis.IDENTITY)->void:
	mm.set_instance_transform(index,Transform3D(basis.scaled_local(scale),at))
	mm.set_instance_color(index,color)

func _process(dt:float)->void:
	if fire==null:return
	if bursts.is_empty() and fire.visible_instance_count==0 and smoke.visible_instance_count==0 and sparks.visible_instance_count==0 and rings.visible_instance_count==0:return
	for i in range(bursts.size()-1,-1,-1):
		bursts[i].age=float(bursts[i].age)+dt
		if bursts[i].age>=LIFE:bursts.remove_at(i)
	var fi:=0
	var si:=0
	var sp:=0
	var ri:=0
	for burst in bursts:
		var age:float=burst.age
		var origin:Vector3=burst.origin
		var v:Array=burst.vectors
		var fire_life:=clampf(age/0.72,0.0,1.0)
		if fire_life<1.0:
			for i in FIRE:
				var dir:Vector3=v[i]
				var size:float=(0.65+sin(fire_life*PI)*1.8)*(1.0-fire_life*0.78)
				var at:=origin+dir*(0.3+age*5.0)+Vector3.UP*age*1.2
				var color:=Color(1.0,lerpf(0.84,0.19,fire_life),0.035,1.0-fire_life)
				put(fire,fi,at,Vector3.ONE*size,color);fi+=1
		for i in SMOKE:
			var dir:Vector3=v[FIRE+i]
			var at:=origin+dir*(0.3+age*1.65)+Vector3.UP*(age*2.0+age*age*0.42)
			var size:float=(0.75+age*1.65)*(0.75+0.25*absf(dir.x))
			var alpha:=0.52*smoothstep(0.04,0.40,age)*(1.0-smoothstep(1.4,LIFE,age))
			put(smoke,si,at,Vector3(size,size*0.86,size),Color(0.16,0.14,0.12,alpha));si+=1
		if age<0.85:
			for i in SPARKS:
				var dir:Vector3=v[FIRE+SMOKE+i]
				var velocity:=dir*float(7+i%5)
				var at:=origin+velocity*age+Vector3.DOWN*4.9*age*age
				var orient:=Basis(Quaternion(Vector3.UP,velocity.normalized()))
				put(sparks,sp,at,Vector3(0.035,0.30,0.035),Color(1.0,0.58,0.10,1.0-age/0.85),orient);sp+=1
		if age<0.48:
			var r:=0.5+age*9.0
			put(rings,ri,origin-Vector3.UP*0.65,Vector3(r,0.20,r),Color(1.0,0.48,0.08,(1.0-age/0.48)*0.55));ri+=1
	fire.visible_instance_count=fi
	smoke.visible_instance_count=si
	sparks.visible_instance_count=sp
	rings.visible_instance_count=ri
