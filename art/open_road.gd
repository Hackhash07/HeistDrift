extends Node3D
# Bare raised compacted shoulders reveal the existing collision footprints;
# no buildings, vegetation, rivers, road props or commuter meshes.
const Metro=preload("res://game/metro.gd")
const RADIUS:=8
const SHOULDER_HEIGHT:=0.42
var shoulders:=MultiMeshInstance3D.new()
var perimeter:=Node3D.new()
var last_cell:=Vector2i(100000,100000)
var live_cells:Array[Vector2i]=[]
func _ready()->void:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("c5a47d")
	mat.roughness=0.95
	var box:=BoxMesh.new()
	box.size=Vector3.ONE
	box.material=mat
	shoulders.name="RaisedDryShoulders"
	shoulders.multimesh=MultiMesh.new()
	shoulders.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	shoulders.multimesh.mesh=box
	shoulders.multimesh.instance_count=(2*RADIUS+1)*(2*RADIUS+1)
	shoulders.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shoulders)
	# Visible physical perimeter, not an invisible road edge.
	perimeter.name="RoadBoundary"
	add_child(perimeter)
	for i in range(4):
		var side:=MeshInstance3D.new()
		var border:=BoxMesh.new()
		border.size=Vector3(0.65,SHOULDER_HEIGHT,2.0*Metro.LIMIT+0.65) if i<2 else Vector3(2.0*Metro.LIMIT+0.65,SHOULDER_HEIGHT,0.65)
		border.material=mat
		side.mesh=border
		side.position=Vector3((1.0 if i==0 else -1.0)*(Metro.LIMIT+0.325),SHOULDER_HEIGHT/2,0) if i<2 else Vector3(0,SHOULDER_HEIGHT/2,(1.0 if i==2 else -1.0)*(Metro.LIMIT+0.325))
		perimeter.add_child(side)
	around(Vector2(12,36))
func around(point:Vector2)->void:
	var cell:=Vector2i((point/72.0).round())
	if cell==last_cell:return
	last_cell=cell
	live_cells.clear()
	for x in range(maxi(-Metro.R,cell.x-RADIUS),mini(Metro.R,cell.x+RADIUS)+1):
		for z in range(maxi(-Metro.R,cell.y-RADIUS),mini(Metro.R,cell.y+RADIUS)+1):
			var id:=Vector2i(x,z)
			var half:=Metro.half_width(id)
			if half<=0.0:continue
			var at:=Vector3(float(x)*72.0,SHOULDER_HEIGHT*0.5,float(z)*72.0)
			var basis:=Basis.from_scale(Vector3(half*2.0,SHOULDER_HEIGHT,half*2.0))
			shoulders.multimesh.set_instance_transform(live_cells.size(),Transform3D(basis,at))
			live_cells.append(id)
	shoulders.multimesh.visible_instance_count=live_cells.size()
