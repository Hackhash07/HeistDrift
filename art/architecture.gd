extends RefCounted

# Original near-field architecture. One material batch per finish. All new
# facade pieces are inside the simulation's blocked 52 m square footprint.
const Boxes = preload("res://art/boxes.gd")
const SURFACE = preload("res://art/architecture_surface.gdshader")
const PALETTES := [
	["434c56","23323e","687c8a","173b50","90b9d1"], # glass office
	["817063","4f423b","b6a18c","38343a","e0b785"], # stone hotel
	["5c443e","332e2e","866d5d","29343b","c5a078"], # industrial
	["6c645c","3d3433","999087","2b3943","a9c0ca"], # apartment
	["3d4556","222835","6b788f","173341","91b7d5"], # financial tower
	["767579","3c404b","a19e98","2c3845","d4c5a6"] # civic concrete
]
const LOW := [12.0,11.0,8.6,10.4,13.0,10.0]
const WIDTHS := [[16.0,16.0,16.0],[11.0,26.0,11.0],[22.0,26.0],[10.0,14.0,14.0,10.0],[24.0,24.0],[15.0,18.0,15.0]]
const HEIGHTS := [[20.0,34.0,15.0],[17.0,26.0,17.0],[10.0,15.0],[22.0,31.0,25.0,19.0],[36.0,21.0],[14.0,22.0,14.0]]
const SIGNS := ["AUREL / 24","GRAND NINE","NIGHT MARKET","HABITAT","MERIDIAN","CIVIC GALLERY"]
const SUB_SIGNS := ["L O B B Y","HOTEL","WORKSHOP","RESIDENCES","EXCHANGE","ARTS / HALL"]
var parts := Boxes.new()
var windows := 0
var entry_count := 0
var facade_count := 0
var planter_transforms: Array[Transform3D] = []
var outside_footprint := 0
var signs := 0
var sign_nodes: Array[Label3D] = []
var measured_boxes := 0

func piece(p: Vector3, size: Vector3, color: String, glow := 0.0) -> void:
	# All architecture geometry is local to each wall's rotated block frame.
	# This check deliberately includes upper setbacks, projecting canopies,
	# ground clutter and columns, not just the building's inner shell.
	if absf(p.x)+size.x*0.5>26.001 or absf(p.z)+size.z*0.5>26.001:
		outside_footprint += 1
	measured_boxes += 1
	parts.box(p,size,color,glow)

func label_at(parent: Node3D, text: String, p: Vector3, color: String, width: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = minf(0.012,width/maxf(30.0,text.length()*44.0))
	label.outline_size = 0
	label.modulate = Color(color)*1.4
	label.transform = parts.frame * Transform3D(Basis.IDENTITY,p)
	label.visibility_range_end = 68.0
	parent.add_child(label)
	sign_nodes.append(label)
	signs += 1

func wall(parent: Node3D, row: Transform3D, typ: int, side: int, seed_value: int) -> void:
	parts.frame = row
	var palette: Array = PALETTES[typ]
	var widths: Array = WIDTHS[typ].duplicate()
	var heights: Array = HEIGHTS[typ].duplicate()
	# Opposite elevations change order and rhythm without a random draw call.
	if (side+seed_value)%2==1:
		widths.reverse()
		heights.reverse()
	var cursor := -24.0
	for i in widths.size():
		var width: float=widths[i]-0.34
		var center: float=cursor+widths[i]*0.5
		var height: float=heights[i]+float(posmod(seed_value+side*7+i*3,3)-1)*2.2
		var recess := 21.6-float(posmod(seed_value+side+i,3))*0.42
		var ground_height: float = 5.5 if typ==0 or typ==4 else 4.5
		if typ==2: ground_height=4.9
		facade_count += 1
		# Solid wall behind the visible apertures; stepped front planes and
		# differing roof profiles, rather than one identical big plane.
		piece(Vector3(center,height*0.5,16.5),Vector3(width,height,2.0*(recess-16.5)),palette[0])
		piece(Vector3(center,0.45,recess+0.10),Vector3(width,0.9,0.42),palette[1])
		piece(Vector3(center,ground_height+0.11,recess+0.42),Vector3(width,0.50,1.08),palette[2])
		piece(Vector3(center,height-0.18,recess+0.26),Vector3(width,0.62,0.88),palette[2])
		for edge in [-1.0,1.0]:
			piece(Vector3(center+edge*(width*0.5-0.38),height*0.5,recess+0.33),Vector3(0.72,height,1.03),palette[1])
		ground(parent,typ,center,width,recess,ground_height,i,side,seed_value,palette)
		upper(typ,center,width,recess,ground_height,height,i,side,seed_value,palette)
		roof(typ,center,width,recess,height,i,palette)
		if i==1 and typ in [0,1,4] and posmod(side+seed_value,2)==0:
			feature_sign(parent,typ,center,recess,ground_height,palette)
		cursor += widths[i]


func feature_sign(parent:Node3D,typ:int,x:float,z:float,h:float,pal:Array)->void:
	# A few district landmarks, not a neon line on every elevation.
	var color: String = ["52d8e8","f0b87a","f7a377","7bcab3","c681dc","b2d0e4"][typ]
	var cy := h+4.15
	piece(Vector3(x,cy,z+0.89),Vector3(5.9,2.35,0.64),pal[1])
	piece(Vector3(x,cy,z+1.24),Vector3(5.48,1.98,0.09),color,0.52)
	piece(Vector3(x,cy,z+1.32),Vector3(4.88,1.38,0.08),pal[1])
	label_at(parent,SUB_SIGNS[typ],Vector3(x,cy,z+1.4),color,4.5)

func ground(parent: Node3D,typ:int,x:float,w:float,z:float,h:float,i:int,side:int,seed_value:int,pal:Array) -> void:
	var door_x := x+(w*0.19 if (i+side)%2==0 else -w*0.19)
	var door_width := minf(3.5,w*0.35)
	var frame := z+0.69
	var pane := z+0.13
	# Deep shadow reveals and egress, framed doors, raised lintels and sills.
	piece(Vector3(door_x,h*0.42,pane),Vector3(door_width,h*0.78,0.14),"121a25")
	piece(Vector3(door_x,h*0.42,pane+0.10),Vector3(door_width*0.78,h*0.64,0.10),pal[3],0.12)
	for side_sign in [-1.0,1.0]:
		piece(Vector3(door_x+side_sign*door_width*0.5,h*0.42,frame),Vector3(0.29,h*0.84,0.58),pal[2])
		piece(Vector3(door_x+side_sign*0.28,h*0.41,pane+0.19),Vector3(0.06,0.45,0.08),"ac9d86")
	piece(Vector3(door_x,h*0.85,frame),Vector3(door_width+0.3,0.30,0.94),pal[2])
	piece(Vector3(door_x,0.13,z+1.1),Vector3(door_width+0.6,0.25,1.40),pal[1])
	entry_count += 1
	var display_x := x-w*0.24 if door_x>x else x+w*0.24
	var span := w*0.36
	if typ==2:
		# Warehouse roller shutter, deep header and industrial louvers.
		piece(Vector3(display_x,h*0.39,pane),Vector3(span,h*0.70,0.16),"393d3d")
		for r in range(8):
			piece(Vector3(display_x,0.43+r*(h*0.093),pane+0.12),Vector3(span,0.045,0.05),"786a61")
		piece(Vector3(display_x,h*0.81,frame),Vector3(span+0.4,0.45,0.9),pal[1])
	else:
		var count := 2 if typ==0 or typ==4 else 3
		var segment := span/count
		for k in count:
			var wx := display_x-span*0.5+(k+0.5)*segment
			piece(Vector3(wx,h*0.43,pane),Vector3(segment*0.86,h*0.58,0.14),pal[3],0.09)
			piece(Vector3(wx,h*0.58,pane+0.08),Vector3(segment*0.82,h*0.22,0.025),pal[4],0.28 if (seed_value+i+k)%3==0 else 0.06)
			piece(Vector3(wx,h*0.15,frame),Vector3(segment,0.23,0.64),pal[2])
			piece(Vector3(wx-segment*0.5,h*0.43,frame),Vector3(0.19,h*0.66,0.58),pal[1])
			windows += 1
	# Distinct lobby/entry treatments, not continuous strips. All remain
	# inside the collision footprint even at the deepest projection.
	match typ:
		0,4:
			piece(Vector3(door_x,h*0.88,z+1.35),Vector3(door_width+2.1,0.15,2.00),"425c72")
			piece(Vector3(door_x,h*0.84,z+1.46),Vector3(door_width+1.4,0.10,1.35),"99d7e9",0.65)
		1:
			piece(Vector3(door_x,h*0.91,z+1.33),Vector3(door_width+1.4,0.47,1.9),"64504a")
			for edge in [-1.0,1.0]:
				piece(Vector3(door_x+edge*(door_width*0.5+0.35),h*0.36,z+1.18),Vector3(0.42,h*0.70,0.42),pal[2])
		2:
			piece(Vector3(display_x,h*0.79,z+1.01),Vector3(span+0.8,0.33,1.43),"614b3e")
		3:
			piece(Vector3(door_x,h*0.87,z+0.9),Vector3(door_width+0.95,0.22,1.32),"4c4b4a")
		5:
			piece(Vector3(door_x,h*0.88,z+1.22),Vector3(door_width+1.7,0.58,1.77),pal[2])
	if i==0 or (typ==2 and i==1):
		piece(Vector3(x,h+0.72,z+0.51),Vector3(minf(w*0.76,9.0),0.89,0.20),pal[1])
		label_at(parent,SIGNS[typ] if i==0 else SUB_SIGNS[typ],Vector3(x,h+0.72,z+0.63),"e8cfad" if typ==1 or typ==2 else "86deec",w*0.65)
	# A small believable street-side service element, never in the road.
	var utility_x := x+w*0.32
	if typ==2:
		piece(Vector3(utility_x,0.83,z+1.35),Vector3(0.74,1.42,0.72),"536067")
		piece(Vector3(utility_x,1.62,z+1.35),Vector3(0.82,0.12,0.78),"31383e")
	elif typ!=4:
		piece(Vector3(utility_x,0.45,z+1.52),Vector3(1.5,0.75,1.05),pal[1])
		for tree_x in [-0.41,0.27]:
			planter_transforms.append(parts.frame*Transform3D(Basis.from_scale(Vector3(0.39,0.53,0.40)),Vector3(utility_x+tree_x,1.02,z+1.52)))

func upper(typ:int,x:float,w:float,z:float,ground_height:float,h:float,i:int,side:int,seed_value:int,pal:Array) -> void:
	var storey := 3.25 if typ!=2 else 3.8
	var floor_count := mini(8, floori((h-ground_height-0.8)/storey))
	var count := clampi(roundi(w/(2.65 if typ==0 or typ==4 else 3.6)),2,8)
	var span := (w-1.35)/count
	for floor_index in floor_count:
		var cy := ground_height+(floor_index+0.5)*storey
		var frame_z := z+0.53
		var glass_z := z+0.12
		# Horizontal slabs produce real depth at oblique chase camera angles.
		if typ!=0 or floor_index%2==0:
			piece(Vector3(x,cy-storey*0.48,frame_z),Vector3(w-0.6,0.20,0.73),pal[2])
		for j in count:
			var wx := x-(w-1.35)*0.5+(j+0.5)*span
			var pane_w := span*(0.82 if typ==0 or typ==4 else 0.65)
			var pane_h := storey*(0.74 if typ==0 or typ==4 else 0.56)
			var light_on := posmod(seed_value+side*17+i*9+floor_index*5+j*3,11)<3
			piece(Vector3(wx,cy,glass_z),Vector3(pane_w,pane_h,0.15),pal[4] if light_on else pal[3],0.42 if light_on else 0.015)
			for edge in [-1.0,1.0]:
				piece(Vector3(wx+edge*(pane_w*0.5+0.06),cy,frame_z),Vector3(0.15,pane_h+0.25,0.65),pal[1])
			piece(Vector3(wx,cy-pane_h*0.5-0.10,frame_z),Vector3(pane_w+0.38,0.18,0.76),pal[2])
			if typ==3 and (j+floor_index)%3==0:
				piece(Vector3(wx,cy-pane_h*0.5-0.12,z+1.25),Vector3(pane_w+0.55,0.22,1.74),pal[2])
				piece(Vector3(wx,cy-pane_h*0.5+0.57,z+1.93),Vector3(pane_w+0.5,0.13,0.13),pal[1])
			windows += 1
		if typ==2 and floor_index%2==0:
			piece(Vector3(x,cy+0.7,z+0.51),Vector3(w-1.0,0.17,0.46),pal[2])

func roof(typ:int,x:float,w:float,z:float,h:float,i:int,pal:Array) -> void:
	# Parapets and equipment clustered at distinct setbacks instead of a
	# perfectly flat roofline; profile differs by building recipe.
	piece(Vector3(x,h+0.30,z-1.7),Vector3(w,0.42,4.4),pal[2])
	piece(Vector3(x,h+0.66,z+0.39),Vector3(w,0.73,0.25),pal[1])
	if typ==1 or typ==5:
		piece(Vector3(x,h+1.05,z-2.05),Vector3(w*0.74,0.92,3.5),pal[0])
		piece(Vector3(x,h+1.62,z-2.05),Vector3(w*0.76,0.22,3.7),pal[2])
	elif typ==2:
		for shift in [-0.21,0.21]:
			piece(Vector3(x+w*shift,h+1.1,z-2.3),Vector3(w*0.29,1.5,2.4),"555557")
	elif typ==4:
		piece(Vector3(x,h+1.1,z-1.6),Vector3(w*0.66,1.7,3.2),pal[1])
		piece(Vector3(x,h+2.04,z-1.6),Vector3(w*0.69,0.11,3.35),"7bcbd9",0.35)
	elif typ==3:
		piece(Vector3(x+w*0.14,h+1.0,z-2),Vector3(w*0.27,1.4,2.5),pal[1])

func build(parent: Node3D) -> void:
	# Tune the actual PBR finishes before batching. No broad emissive flat strips.
	for key in parts.materials:
		var mat: StandardMaterial3D = parts.materials[key]
		mat.roughness=0.72
		if key.begins_with("173b50") or key.begins_with("173341") or key.begins_with("2b3943") or key.begins_with("2c3845"):
			mat.roughness=0.28
			mat.metallic=0.19
		if mat.emission_enabled: continue
		for typ in PALETTES.size():
			if key.substr(0,6) in PALETTES[typ].slice(0,3):
				var surface:=ShaderMaterial.new()
				surface.shader=SURFACE
				surface.set_shader_parameter("tint",mat.albedo_color)
				surface.set_shader_parameter("pattern",2 if typ==2 else (1 if typ==1 or typ==3 else 0))
				parts.materials[key]=surface
				break
	parts.build(parent)
	if planter_transforms.is_empty(): return
	var foliage:=SphereMesh.new()
	foliage.radial_segments=7
	foliage.rings=4
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("3b6153")
	mat.roughness=0.87
	foliage.material=mat
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=foliage
	batch.instance_count=planter_transforms.size()
	for i in planter_transforms.size(): batch.set_instance_transform(i,planter_transforms[i])
	var node:=MultiMeshInstance3D.new()
	node.multimesh=batch
	parent.add_child(node)
