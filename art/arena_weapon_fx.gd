extends RefCounted
## Original abstract energy pickups and their presentation. No gameplay logic
## is calculated here; the host's snapshot alone determines weapon/impact state.
const INFO := {
	"none":["EMPTY","Find a glowing ? box","9caec0"],
	"mystery":["MYSTERY","Drive through to collect","ffd469"],
	"pulse":["PULSE VOLLEY","Straight energy burst","37dfff"],
	"rapid":["RAPID PULSE","Hold FIRE for a stream","b5f16b"],
	"spread":["SCATTER","Wide energy fan","ff59ac"],
	"orb":["SEEKER ORB","Curving energy shot","ff994f"],
	"cannon":["BOUNCE ORB","Heavy energy spheres","ff9c4c"],
	"lob":["ARC BOMB","Delayed area burst","df80ff"],
	"arc":["ARC ORBS","Bouncing energy salvo","df80ff"],
	"snare":["DELAYED SNARE","Delayed energy trap","f78c63"],
	"burst":["NOVA","Large energy blast","ff724b"],
	"mine":["TRAP DISC","Drop a glowing trap","ffbf46"],
	"freeze":["FROST","Temporarily slows rivals","8aeaff"],
	"orbit":["ORBIT GUARD","Contact damage while active","d0a2ff"],
	"decoy":["DECOY BOX","Drop a fake pickup","ffbd63"],
	"beam":["ARC BEAM","Quick energy pulse","b29dff"],
	"shield":["SHIELD","Absorbs a hit","65ddef"],
	"turbo":["BOOST","Brief speed boost","70ef8f"],
	"invulnerability":["STAR GUARD","Temporary protection","ffed78"],
}
static var materials:Dictionary={}
static var meshes:Dictionary={}

static func info(kind:String)->Array:
	return INFO.get(kind,[kind.to_upper().replace("_"," "),"Energy pickup","b6b6f0"])

static func color(kind:String)->Color:
	return Color(str(info(kind)[2]))

static func mat(tint:Color,emission:float=1.0)->StandardMaterial3D:
	var key:=str(tint)+":"+str(emission)
	if not materials.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=tint.darkened(0.15);m.roughness=0.43;m.metallic=0.15
		m.emission_enabled=true;m.emission=tint;m.emission_energy_multiplier=minf(emission*0.24,0.72)
		materials[key]=m
	return materials[key]

static func mesh_node(parent:Node3D,mesh:Mesh,pos:Vector3,tint:Color,emission:float=1.0)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.mesh=mesh;n.position=pos
	n.material_override=mat(tint,emission)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

static func sphere(parent:Node3D,pos:Vector3,r:float,tint:Color,emission:float=1.0)->MeshInstance3D:
	var key:="s"+str(r)
	if not meshes.has(key):
		var m:=SphereMesh.new();m.radius=r;m.height=r*2.0;m.radial_segments=10;m.rings=5;meshes[key]=m
	return mesh_node(parent,meshes[key],pos,tint,emission)

static func cube(parent:Node3D,pos:Vector3,size:Vector3,tint:Color,emission:float=1.0)->MeshInstance3D:
	var key:="b"+str(size)
	if not meshes.has(key):
		var m:=BoxMesh.new();m.size=size;meshes[key]=m
	return mesh_node(parent,meshes[key],pos,tint,emission)

static func ring(parent:Node3D,pos:Vector3,r:float,tint:Color,width:float=0.06)->MeshInstance3D:
	var key:="r"+str(r)+":"+str(width)
	if not meshes.has(key):
		var m:=TorusMesh.new();m.inner_radius=maxf(0.01,r-width);m.outer_radius=r;m.rings=24;m.ring_segments=6;meshes[key]=m
	return mesh_node(parent,meshes[key],pos,tint,2.0)

static func projectile(kind:String)->Node3D:
	var n:=Node3D.new();n.name="Energy_"+kind
	var tint:=color(kind)
	if kind=="decoy":
		# Match our own real mystery pickup's silhouette and coloring.
		tint=color("mystery")
		cube(n,Vector3(0,0.68,0),Vector3(1.65,1.52,1.65),Color("213548"),0.20)
		for y in [-0.04,1.39]:
			cube(n,Vector3(0,y,0),Vector3(1.78,0.19,1.78),tint,1.2)
		var lid:=cube(n,Vector3(0,1.53,0),Vector3(0.67,0.07,0.67),tint.lightened(0.32),2.1)
		lid.rotation.y=PI/4.0
		ring(n,Vector3(0,-0.13,0),1.24,tint,0.10)
		var tag:=Label3D.new();tag.text="?";tag.font_size=72;tag.pixel_size=0.013;tag.outline_size=12
		tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED;tag.position.y=1.99;tag.modulate=tint.lightened(0.35);n.add_child(tag)
	elif kind in ["mine","lob","snare","trap"]:
		var disk:=CylinderMesh.new();disk.top_radius=0.55;disk.bottom_radius=0.65;disk.height=0.24;disk.radial_segments=10
		mesh_node(n,disk,Vector3.ZERO,Color("263548"),0.15)
		ring(n,Vector3(0,0.14,0),0.67,tint,0.11)
		sphere(n,Vector3(0,0.18,0),0.23,tint,2.0)
	elif kind in ["orb","cannon","arc","burst","freeze","nova","rocket","snowball","orbit"]:
		var r:=0.42 if kind=="burst" else 0.28
		sphere(n,Vector3.ZERO,r,tint,3.0)
		var edge:=ring(n,Vector3.ZERO,r*1.38,tint);edge.rotation.x=PI/2.0
		cube(n,Vector3(-r-0.43,0,0),Vector3(0.9,0.09,0.09),tint,2.6)
		if kind=="freeze":sphere(n,Vector3(0.03,0.03,0.03),0.17,Color("f4fcff"),2.5)
	else:
		var length:=0.94 if kind=="rapid" else 1.30
		cube(n,Vector3(0,0,0),Vector3(length,0.15,0.15),tint,2.7)
		cube(n,Vector3(0.30,0,0),Vector3(length*0.38,0.095,0.095),Color("f8ffff"),3.0)
		sphere(n,Vector3(0.45,0,0),0.115,tint,2.8)
	return n

static func mount(kind:String)->Node3D:
	# Small fictional roof module. The authored car and paint remain untouched.
	var n:=Node3D.new();n.name="PickupModule_"+kind
	if kind=="none":return n
	var tint:=color(kind)
	cube(n,Vector3(-0.22,1.30,0),Vector3(0.58,0.14,0.54),Color("303a48"),0.1)
	cube(n,Vector3(-0.22,1.46,0),Vector3(0.42,0.20,0.36),tint,1.9)
	var halo:=ring(n,Vector3(-0.22,1.59,0),0.29,tint,0.08)
	halo.rotation.z=0.16
	if kind in ["spread","rapid"]:
		for z in [-0.29,0.29]:
			cube(n,Vector3(-0.09,1.48,z),Vector3(0.47,0.14,0.12),tint,2.1)
	elif kind in ["orb","cannon","arc","burst","freeze","lob","snare","mine","decoy","orbit"]:
		sphere(n,Vector3(-0.22,1.63,0),0.17,tint,2.2)
	return n

static func effect(kind:String,radius:float,endpoint:Vector3)->Node3D:
	var n:=Node3D.new();n.name="Effect_"+kind
	var tint:=color(kind)
	if kind=="beam":
		var length:=endpoint.length()
		var bar:=cube(n,endpoint*0.5,Vector3(maxf(0.2,length),0.29,0.29),tint,3.0)
		bar.rotation.y=-atan2(endpoint.z,endpoint.x)
	else:
		var r:=clampf(radius,0.35,25.0)
		ring(n,Vector3(0,0.06,0),r,tint,maxf(0.09,r*0.025))
		ring(n,Vector3(0,0.17,0),r*0.62,tint,0.07)
		sphere(n,Vector3(0,0.35,0),minf(0.6,r*0.2),tint,2.2)
	return n
