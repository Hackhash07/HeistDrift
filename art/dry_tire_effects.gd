extends Node3D
# World-space, bounded dry-tire contact visual effects. Neither collision
# surface nor car dynamics are changed. One call per physics tick.
const Car=preload("res://game/car.gd")
const RoadProfile=preload("res://game/road_profile.gd")
const SMOKE_SHADER=preload("res://art/dry_smoke.gdshader")
const MARK_SHADER=preload("res://art/dry_rubber_mark.gdshader")
const SMOKE_CAP:=128
const DEBRIS_CAP:=64
const MARK_CAP:=2400
const MARK_SPACING:=0.34
const MARK_MAX_SEGMENT:=0.48
const CONTACT_HEIGHT:=0.115

class Puff:
	var position:Vector3
	var velocity:Vector3
	var age:=0.0
	var lifetime:=1.0
	var spread:=1.0
	var alpha:=0.26
	var rotation:=0.0
	var spin:=0.0
	var seed:=0.0
	var variant:=0
	var dust:=false
class Chip:
	var position:Vector3
	var velocity:Vector3
	var age:=0.0
	var lifetime:=0.5
	var radius:=0.017
	var spin:=0.0

var terrain_contact:=false
var smoke:Array[Puff]=[]
var debris:Array[Chip]=[]
var marks:MultiMeshInstance3D
var smoke_node:MultiMeshInstance3D
var debris_node:MultiMeshInstance3D
var brake_credit:=0.0
var dust_credit:=0.0
var trail_time:=0.0
var mark_cursor:=0
var mark_count:=0
var mark_total:=0
# Store actual source poses for deterministic tests and debugging. Dummy
# headless RenderingServer may return identity for a MultiMesh getter.
var mark_records:Array[Dictionary]=[]
var rear_contacts:Array[Vector2]=[Vector2(-1.6107,-0.9544),Vector2(-1.6107,0.9443)]
var tire_widths:Array[float]=[0.30,0.30]
var last_contacts:Array[Vector2]=[]
var mark_anchors:Array[Vector2]=[]
var emit_credit:=0.0
var debris_credit:=0.0
var last_intensity:=0.0
var rng:=RandomNumberGenerator.new()

func _ready()->void:
	rng.seed=91816
	var smoke_material:=ShaderMaterial.new()
	smoke_material.shader=SMOKE_SHADER
	smoke_material.set_shader_parameter("puff_atlas",build_puff_atlas())
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	quad.material=smoke_material
	smoke_node=pool(quad,SMOKE_CAP,true,"RollingTireSmoke")
	var chip_mesh:=build_flying_chip()
	var chip_mat:=StandardMaterial3D.new()
	chip_mat.albedo_color=Color(0.13,0.13,0.12)
	chip_mat.roughness=0.95
	chip_mesh.surface_set_material(0,chip_mat)
	debris_node=pool(chip_mesh,DEBRIS_CAP,false,"TinyRubberDebris")
	var mark_mesh:=PlaneMesh.new()
	mark_mesh.size=Vector2.ONE
	var mark_mat:=ShaderMaterial.new()
	mark_mat.shader=MARK_SHADER
	mark_mesh.material=mark_mat
	marks=pool(mark_mesh,MARK_CAP,true,"PersistentRearTireMarks")
	reset()

# Small irregular actual triangulated asphalt/rubber fragment; use flat
# facets rather than a cube. The same bounded MultiMesh pool renders them.
func build_flying_chip()->ArrayMesh:
	var ring:=[Vector3(0.6,-0.1,0.06),Vector3(0.25,-0.15,0.40),Vector3(-0.42,-0.12,0.35),Vector3(-0.58,-0.18,-0.10),Vector3(-0.12,-0.12,-0.46),Vector3(0.42,-0.16,-0.29)]
	var top:=Vector3(-0.09,0.46,0.04)
	var base:=Vector3(0.04,-0.35,-0.06)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ring.size():
		var j:=(i+1)%ring.size()
		for point in [ring[i],ring[j],top,ring[j],ring[i],base]:
			surface.set_smooth_group(-1)
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()

func pool(mesh:Mesh,capacity:int,custom:bool,label:String)->MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=custom
	mm.mesh=mesh
	mm.instance_count=capacity
	mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

# Four original procedural turbulent density sprites, generated once.
# No downloaded textures; noise is radial, irregular and soft at the edges.
func build_puff_atlas()->ImageTexture:
	var size:=96
	var atlas:=Image.create(size*2,size*2,false,Image.FORMAT_RGBA8)
	for variant in 4:
		var noise:=FastNoiseLite.new()
		noise.seed=5413+variant*719
		noise.frequency=0.052
		noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type=FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves=3
		for y in size:
			for x in size:
				var uv:=Vector2((x+0.5)/size,(y+0.5)/size)*2.0-Vector2.ONE
				var a:=atan2(uv.y,uv.x)
				var wobble:=0.12*sin(a*3.0+variant*0.8)+0.06*cos(a*5.0-variant)
				var r:=uv.length()+wobble
				var radial:=1.0-smoothstep(0.22,0.97,r)
				var n:=noise.get_noise_2d(x+variant*41,y+variant*67)*0.5+0.5
				var fine:=0.40+0.60*smoothstep(0.16,0.83,n)
				var density:=pow(maxf(radial,0.0),1.18)*fine
				atlas.set_pixel(x+(variant%2)*size,y+(variant/2)*size,Color(1,1,1,density))
	atlas.generate_mipmaps()
	return ImageTexture.create_from_image(atlas)

# Rear source wheel centers in player-local longitudinal X / lateral Z.
# Width comes from the imported tire mesh if present.
func configure_from_wheels(wheels:Array[Node3D])->void:
	var rear:Array[Dictionary]=[]
	for wheel in wheels:
		if wheel.position.x>=0.0:continue
		var width:=0.30
		for part in wheel.find_children("*","MeshInstance3D",true,false):
			if str(part.name).begins_with("HD_tire") and part.mesh!=null:
				width=clampf(part.mesh.get_aabb().size.z,0.17,0.46)
				break
		rear.append({"contact":Vector2(wheel.position.x,wheel.position.z),"width":width})
	if rear.size()!=2:return
	rear.sort_custom(func(a,b):return a.contact.y<b.contact.y)
	rear_contacts.clear();tire_widths.clear()
	for entry in rear:
		rear_contacts.append(entry.contact)
		tire_widths.append(entry.width)
	last_contacts.clear();mark_anchors.clear()

func reset()->void:
	smoke.clear();debris.clear();mark_records.clear()
	last_contacts.clear();mark_anchors.clear()
	brake_credit=0.0;dust_credit=0.0
	trail_time=0.0
	mark_cursor=0;mark_count=0;mark_total=0
	emit_credit=0.0;debris_credit=0.0;last_intensity=0.0
	rng.seed=91816
	if is_instance_valid(marks):marks.multimesh.visible_instance_count=0
	if is_instance_valid(smoke_node):smoke_node.multimesh.visible_instance_count=0
	if is_instance_valid(debris_node):debris_node.multimesh.visible_instance_count=0

func contacts(position:Vector2,heading:float)->Array[Vector2]:
	var result:Array[Vector2]=[]
	for offset in rear_contacts:result.append(position+offset.rotated(heading))
	return result

func tick(car:Car,dt:float,active:bool=true)->void:
	# The new dry dynamics writes normalized energy. No smoke is invented
	# from a keyboard press or speed alone; non-dry mode is silent.
	var e:Variant=car.get("rear_slip_energy")
	var dry:bool=car.realistic_dry or car.arcade_dry_fx
	tick_sample(car.position,car.heading,car.velocity,float(e) if e!=null else 0.0,dt,active and dry and not car.wet_road,car.brake_scrub)

func tick_sample(position:Vector2,heading:float,velocity:Vector2,energy:float,dt:float,active:bool=true,scrub:float=0.0)->void:
	if dt<=0.0:return
	dt=minf(dt,0.10)
	advance_particles(dt)
	trail_time+=dt
	if mark_count>0:marks.multimesh.mesh.material.set_shader_parameter("trail_time",trail_time)
	var rear:=contacts(position,heading)
	var speed:=velocity.length()
	var e:=clampf(energy,0.0,1.0) if active else 0.0
	var heat:=smoothstep(0.12,0.76,e)*smoothstep(3.0,11.0,speed)
	var wear:=smoothstep(0.09,0.78,e)*smoothstep(2.0,7.0,speed)
	last_intensity=heat
	if not last_contacts.is_empty() and rear[0].distance_to(last_contacts[0])>4.0:
		# Reset trail continuity after a teleport, never paint a giant slash.
		last_contacts.clear();mark_anchors.clear()
	if heat>0.001:
		emit_credit+=dt*lerpf(10.0,46.0,heat)*heat
		var count:=mini(5,int(emit_credit))
		emit_credit-=count
		debris_credit+=dt*11.0*heat*heat
		var chips:=mini(2,int(debris_credit))
		debris_credit-=chips
		for side in 2:
			for i in count:
				var at:=rear[side]
				if last_contacts.size()==2:at=last_contacts[side].lerp(at,(float(i)+0.5)/float(count))
				spawn_puff(at,heading,velocity,heat,side)
			for i in chips:spawn_chip(rear[side],heading,velocity,side)
	else:
		emit_credit=0.0;debris_credit=0.0
	# Contact abrasion lifts a trace of low, warm dust separately from
	# hot rubber vapor. No fake dust from ordinary free rolling; only
	# genuine slip or sustained hard brake scrub can emit it.
	var abrasion:=maxf(smoothstep(0.09,0.75,e)*0.72,smoothstep(0.18,0.75,scrub))*smoothstep(3.0,12.0,speed) if active else 0.0
	if abrasion>0.002:
		dust_credit+=dt*13.0*abrasion
		var dust_count:=mini(2,int(dust_credit));dust_credit-=dust_count
		for i in dust_count:
			var index:=rng.randi_range(0,1)
			spawn_puff(rear[index],heading,velocity,abrasion,index,true)
	else:dust_credit=0.0
	# Hard braking flicks grit without pretending the tires are drifting.
	if active and scrub>0.15 and heat<0.01:
		brake_credit+=dt*scrub*18.0
		if brake_credit>=1.0:
			brake_credit-=1.0
			var index:=rng.randi_range(0,1)
			spawn_chip(rear[index],heading,velocity,index)
	else:brake_credit=0.0
	if wear>0.025:
		if mark_anchors.is_empty():mark_anchors=rear.duplicate()
		for side in 2:
			var delta:=rear[side]-mark_anchors[side]
			var distance:=delta.length()
			if distance>=MARK_SPACING:
				if distance<4.0:
					var pieces:=maxi(1,ceili(distance/MARK_MAX_SEGMENT))
					for i in pieces:
						var a:=mark_anchors[side].lerp(rear[side],float(i)/pieces)
						var b:=mark_anchors[side].lerp(rear[side],float(i+1)/pieces)
						write_mark(a,b,tire_widths[side],wear)
				mark_anchors[side]=rear[side]
	else:mark_anchors.clear()
	last_contacts=rear
	update_instances()

func surface_height(at:Vector2)->float:
	return RoadProfile.height(at) if terrain_contact else 0.0

func spawn_puff(at:Vector2,heading:float,velocity:Vector2,heat:float,side:int,is_dust:bool=false)->void:
	if smoke.size()>=SMOKE_CAP:smoke.pop_front()
	var p:=Puff.new()
	p.dust=is_dust
	var forward:=Vector2.from_angle(heading)
	var lateral:=forward.orthogonal()*(-1.0 if side==0 else 1.0)
	var v:=velocity*0.13-forward*rng.randf_range(0.55,1.35)+lateral*rng.randf_range(0.18,0.58)
	var start:=at+Vector2(rng.randf_range(-0.055,0.055),rng.randf_range(-0.055,0.055))
	p.position=Vector3(start.x,surface_height(start)+CONTACT_HEIGHT,start.y)
	p.velocity=Vector3(v.x,rng.randf_range(0.25,0.54),v.y)
	p.lifetime=rng.randf_range(0.85,1.55)+heat*0.18
	p.spread=rng.randf_range(0.77,1.15)*lerpf(0.8,1.12,heat)
	p.alpha=rng.randf_range(0.33,0.49)*lerpf(0.65,1.0,heat)
	p.rotation=rng.randf()*TAU
	p.spin=rng.randf_range(-1.8,1.8)
	p.seed=rng.randf()*TAU
	p.variant=rng.randi_range(0,3)
	if p.dust:
		# Cool dust travels closer to the surface, settling faster than
		# warm rubber smoke with less opacity and a broader low cloud.
		p.velocity.y*=0.42
		p.lifetime=rng.randf_range(0.48,0.83)
		p.spread*=0.81
		p.alpha*=0.52
		p.spin*=0.58
	smoke.append(p)

func spawn_chip(at:Vector2,heading:float,velocity:Vector2,side:int)->void:
	if debris.size()>=DEBRIS_CAP:debris.pop_front()
	var p:=Chip.new()
	var forward:=Vector2.from_angle(heading)
	var lateral:=forward.orthogonal()*(-1.0 if side==0 else 1.0)
	var v:=velocity*0.09-forward*rng.randf_range(0.8,2.4)+lateral*rng.randf_range(0.4,1.3)
	p.position=Vector3(at.x,surface_height(at)+0.055,at.y)
	p.velocity=Vector3(v.x,rng.randf_range(0.45,1.2),v.y)
	p.lifetime=rng.randf_range(0.32,0.73)
	p.radius=rng.randf_range(0.025,0.050)
	p.spin=rng.randf_range(4.0,12.0)
	debris.append(p)

func advance_particles(dt:float)->void:
	for i in range(smoke.size()-1,-1,-1):
		var p:=smoke[i]
		p.age+=dt
		if p.age>=p.lifetime:smoke.remove_at(i);continue
		var curl:=Vector3(cos(p.seed+p.age*4.1),0,sin(p.seed+p.age*4.1))*0.18
		p.velocity.x*=exp(-dt*0.86);p.velocity.z*=exp(-dt*0.86)
		p.velocity.y=minf(0.86,p.velocity.y+dt*0.24) if not p.dust else maxf(-0.16,p.velocity.y-dt*0.19)
		p.position+=(p.velocity+curl)*dt
		p.position.y=maxf(surface_height(Vector2(p.position.x,p.position.z))+CONTACT_HEIGHT,p.position.y)
		p.rotation+=p.spin*dt
	for i in range(debris.size()-1,-1,-1):
		var p:=debris[i]
		p.age+=dt
		if p.age>=p.lifetime:debris.remove_at(i);continue
		p.velocity.y-=9.81*dt
		p.position+=p.velocity*dt
		var at:=Vector2(p.position.x,p.position.z)
		var floor_height:=surface_height(at)+p.radius
		if p.position.y<floor_height:
			p.position.y=floor_height
			var normal:=RoadProfile.surface_normal(at) if terrain_contact else Vector3.UP
			var vn:=p.velocity.dot(normal)
			if vn<0.0:
				# Damp the tiny chip against the local grade, not an old
				# invisible flat ground plane.
				var tangent:=p.velocity-normal*vn
				p.velocity=tangent*0.65-normal*vn*0.15

func write_mark(a:Vector2,b:Vector2,width:float,wear:float)->void:
	var delta:=b-a
	if delta.length_squared()<0.0001:return
	var mid:=a.lerp(b,0.5)
	var span:=delta.length()
	var frame:=Basis(Vector3.UP,-delta.angle())
	if terrain_contact:
		var slope:=RoadProfile.gradient(mid)
		var tangent:=Vector3(delta.x,slope.dot(delta),delta.y).normalized()
		var normal:=RoadProfile.surface_normal(mid)
		frame=Basis(tangent,normal,tangent.cross(normal).normalized())
		span=Vector3(delta.x,surface_height(b)-surface_height(a),delta.y).length()
	var scale_value:=Vector3(span+0.006,1.0,width*lerpf(0.94,1.08,wear))
	var pose:=Transform3D(frame*Basis.from_scale(scale_value),Vector3(mid.x,surface_height(mid)+(0.017 if terrain_contact else 0.012),mid.y))
	var params:=Color(lerpf(0.21,0.77,wear),rng.randf(),trail_time,1)
	marks.multimesh.set_instance_transform(mark_cursor,pose)
	marks.multimesh.set_instance_custom_data(mark_cursor,params)
	var data:Dictionary={"pose":pose,"strength":params.r,"start":a,"end":b,"width":scale_value.z}
	if mark_records.size()<MARK_CAP:mark_records.append(data)
	else:mark_records[mark_cursor]=data
	mark_cursor=(mark_cursor+1)%MARK_CAP
	mark_count=mini(MARK_CAP,mark_count+1)
	mark_total+=1
	marks.multimesh.visible_instance_count=mark_count

func update_instances()->void:
	var mm:=smoke_node.multimesh
	mm.visible_instance_count=smoke.size()
	var render_order:=smoke.duplicate()
	var camera:=get_viewport().get_camera_3d()
	if is_instance_valid(camera):
		var view_forward:Vector3=-camera.global_basis.z
		render_order.sort_custom(func(a,b):return a.position.dot(view_forward)>b.position.dot(view_forward))
	for i in render_order.size():
		var p:Puff=render_order[i]
		var t:=p.age/p.lifetime
		var diameter:=(0.38+(1.40 if p.dust else 2.05)*pow(t,0.70))*p.spread
		var opacity:=p.alpha*smoothstep(0.0,0.09,t)*(1.0-smoothstep(0.38,1.0,t))
		var center:=p.position+Vector3.UP*(diameter*(0.05 if p.dust else 0.13))
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(diameter,diameter*(0.43 if p.dust else 0.86),1.0)),center))
		# Integer code in Z encodes atlas tile and dust classification.
		mm.set_instance_custom_data(i,Color(opacity,t,float(p.variant+(4 if p.dust else 0))/7.0,fposmod(p.rotation/TAU,1.0)))
	mm=debris_node.multimesh
	mm.visible_instance_count=debris.size()
	for i in debris.size():
		var p:=debris[i]
		var t:=p.age/p.lifetime
		var r:=p.radius*lerpf(1.0,0.2,smoothstep(0.70,1.0,t))
		var basis:=Basis(Vector3(0.6,0.8,0).normalized(),p.age*p.spin)*Basis.from_scale(Vector3(r*2.0,r*0.8,r*1.4))
		mm.set_instance_transform(i,Transform3D(basis,p.position))
