extends Node3D
# World-space combustion, smoke and ballistic fragments from a real impact.
const Profile=preload("res://game/road_profile.gd")
const COMBUSTION=preload("res://art/patrol_combustion.gdshader")
const CAP:=6
const LIFE:=4.8
const FIRE:=5
const SMOKE:=36
const SPARKS:=16
var bursts:Array[Dictionary]=[]
var fire:MultiMesh
var smoke:MultiMesh
var sparks:MultiMesh
var flash_lights:Array[OmniLight3D]=[]

func noise_texture()->ImageTexture:
	var n:=96
	var image:=Image.create(n,n,false,Image.FORMAT_RGB8)
	var noises:Array[FastNoiseLite]=[]
	for k in 3:
		var noise:=FastNoiseLite.new()
		noise.seed=7821+k*173
		noise.frequency=0.025+float(k)*0.024
		noise.fractal_type=FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves=3
		noises.append(noise)
	for y in n:
		for x in n:
			var channels:=Vector3.ZERO
			var u:=float(x)/n
			var v:=float(y)/n
			for k in 3:
				var noise:=noises[k]
				var top:=lerpf(noise.get_noise_2d(x,y),noise.get_noise_2d(x-n,y),u)
				var bottom:=lerpf(noise.get_noise_2d(x,y-n),noise.get_noise_2d(x-n,y-n),u)
				channels[k]=lerpf(top,bottom,v)*0.5+0.5
			image.set_pixel(x,y,Color(channels.x,channels.y,channels.z))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func make_pool(mesh:Mesh,material:Material,capacity:int,custom:bool)->MultiMesh:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=custom
	mm.use_colors=not custom
	mesh.material=material
	mm.mesh=mesh
	mm.instance_count=capacity
	mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(Vector3(-1000000,-1000,-1000000),Vector3(2000000,2000,2000000))
	add_child(node)
	return mm

func _ready()->void:
	var texture:=noise_texture()
	for kind in 2:
		var material:=ShaderMaterial.new()
		material.shader=COMBUSTION
		material.set_shader_parameter("turbulence",texture)
		material.set_shader_parameter("flame",kind==0)
		var quad:=QuadMesh.new()
		quad.size=Vector2.ONE
		if kind==0:fire=make_pool(quad,material,CAP*FIRE,true)
		else:smoke=make_pool(quad,material,CAP*SMOKE,true)
	var spark:=BoxMesh.new()
	spark.size=Vector3.ONE
	var spark_mat:=StandardMaterial3D.new()
	spark_mat.vertex_color_use_as_albedo=true
	spark_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	sparks=make_pool(spark,spark_mat,CAP*SPARKS,false)
	for i in 2:
		var light:=OmniLight3D.new()
		light.light_color=Color("ff9a43")
		light.omni_range=9.0
		light.shadow_enabled=false
		light.light_energy=0.0
		add_child(light)
		flash_lights.append(light)

func trigger(point:Vector2)->void:
	if bursts.size()>=CAP:bursts.pop_front()
	var rng:=RandomNumberGenerator.new()
	rng.seed=absi(hash(point))+Time.get_ticks_msec()
	var particles:Array[Dictionary]=[]
	for i in FIRE+SMOKE+SPARKS:
		var angle:=rng.randf_range(0.0,TAU)
		var radial:=rng.randf_range(0.25,1.0)
		particles.append({"dir":Vector3(cos(angle)*radial,rng.randf_range(0.45,1.0),sin(angle)*radial),
			"seed":rng.randf_range(0.0,30.0),"angle":rng.randf_range(-PI,PI),
			"life":rng.randf_range(0.8,1.2)})
	bursts.append({"origin":Vector3(point.x,Profile.height(point)+0.85,point.y),"age":0.0,"particles":particles})

func puff(mm:MultiMesh,index:int,at:Vector3,scale:float,age:float,seed:float,alpha:float,angle:float)->void:
	mm.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale),at))
	mm.set_instance_custom_data(index,Color(age,seed,alpha,angle))

func _process(dt:float)->void:
	if fire==null:return
	if bursts.is_empty() and fire.visible_instance_count==0 and smoke.visible_instance_count==0 and sparks.visible_instance_count==0:return
	for light in flash_lights:light.light_energy=0.0
	for i in range(bursts.size()-1,-1,-1):
		bursts[i].age=float(bursts[i].age)+dt
		if bursts[i].age>=LIFE:bursts.remove_at(i)
	var fi:=0
	var si:=0
	var sp:=0
	for b in bursts.size():
		var burst:=bursts[b]
		var age:float=burst.age
		var origin:Vector3=burst.origin
		var particles:Array=burst.particles
		if b<flash_lights.size() and age<0.65:
			flash_lights[b].position=origin+Vector3.UP*0.7
			flash_lights[b].light_energy=3.5*pow(1.0-age/0.65,2.0)
		for i in FIRE:
			var p:Dictionary=particles[i]
			var t:=age/(1.85*float(p.life))
			if t>=1.0:continue
			var dir:Vector3=p.dir
			var at:=origin+Vector3(dir.x,0.0,dir.z)*(0.30+1.35*(1.0-exp(-age*4.0)))
			var height:float=(2.0+1.6*sin(t*PI))*(0.78+dir.y*0.25)*(1.0-t*0.55)
			var width:float=(1.65+0.70*sin(t*PI))*(0.85+absf(dir.x)*0.25)
			at.y+=height*0.43-0.55+age*0.30
			var opacity:float=(1.0-smoothstep(0.46,1.0,t))*0.90
			fire.set_instance_transform(fi,Transform3D(Basis.IDENTITY.scaled(Vector3(width,height,1.0)),at))
			fire.set_instance_custom_data(fi,Color(t,float(p.seed),opacity,0.0));fi+=1
		for i in SMOKE:
			var p:Dictionary=particles[FIRE+i]
			var delay:=float(i%6)*0.07
			var t:=maxf(0.0,age-delay)/(3.8*float(p.life))
			if t<=0.0 or t>=1.0:continue
			var dir:Vector3=p.dir
			var elapsed:=maxf(0.0,age-delay)
			var at:=origin+Vector3(dir.x,0.0,dir.z)*(0.35+2.0*(1.0-exp(-elapsed*2.0)))
			at+=Vector3(0.60*elapsed,dir.y*elapsed*2.4+elapsed*elapsed*0.12,0.18*elapsed)
			var scale:float=(0.8+elapsed*1.15)*(0.80+0.25*absf(dir.z))
			var opacity:=0.88*smoothstep(0.0,0.12,t)*(1.0-smoothstep(0.58,1.0,t))
			puff(smoke,si,at,scale,t,float(p.seed),opacity,float(p.angle)+elapsed*0.15);si+=1
		if age<0.48:
			for i in SPARKS:
				var p:Dictionary=particles[FIRE+SMOKE+i]
				var velocity:Vector3=p.dir*float(4+i%5)
				var at:=origin+velocity*age+Vector3.DOWN*4.9*age*age
				var orient:=Basis(Quaternion(Vector3.UP,velocity.normalized()))
				sparks.set_instance_transform(sp,Transform3D(orient.scaled_local(Vector3(0.012,0.12,0.012)),at))
				sparks.set_instance_color(sp,Color(1.0,0.57,0.19,(1.0-age/0.48)*0.8));sp+=1
	fire.visible_instance_count=fi
	smoke.visible_instance_count=si
	sparks.visible_instance_count=sp
