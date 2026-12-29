extends SceneTree
const Terrain=preload("res://art/dry_road_terrain.gd")
const FX=preload("res://art/dry_tire_effects.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func _initialize()->void:
	go.call_deferred()
func go()->void:
	var terrain:=Terrain.new()
	root.add_child(terrain)
	var mat:=terrain.chip_meshes[0].surface_get_material(0) as ShaderMaterial
	check(mat!=null and mat.shader.resource_path.ends_with("asphalt_chip.gdshader") and mat.get_shader_parameter("asphalt_color") is Texture2D,"real chip PBR texture bound")
	check(mat.shader.code.contains("AO="),"base contact AO in chip shader")
	var detailed:=terrain.build_cell(Vector2i.ZERO,true)
	var outer:=terrain.build_cell(Vector2i(1,0),false)
	var detailed_casts:=true
	var outer_casts:=false
	var shadow_instances:=0
	for node in detailed.node.get_children():
		if node is MultiMeshInstance3D:
			detailed_casts=detailed_casts and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			shadow_instances+=node.multimesh.instance_count
	for node in outer.node.get_children():
		if node is MultiMeshInstance3D:
			outer_casts=outer_casts or node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(detailed_casts and not outer_casts and shadow_instances==Terrain.NEAR_DEBRIS,"near detail only casts actual chip geometry shadows")
	var fx:=FX.new()
	root.add_child(fx)
	var flying:=fx.debris_node.multimesh.mesh
	check(flying is ArrayMesh and flying.surface_get_array_len(0)==36,"irregular original twelve-triangle flying fragment, not box")
	var position_2d:=Vector2.ZERO
	var max_smoke:=0
	var max_dust:=0
	var dust_height:=0.0
	var smoke_height:=0.0
	for i in 150:
		position_2d+=Vector2(21.0,4.0)*DT
		fx.tick_sample(position_2d,0.0,Vector2(21.0,4.0),0.92,DT,true)
		var dust_count:=0
		var hot_count:=0
		for puff in fx.smoke:
			if puff.dust:
				dust_count+=1
				dust_height=maxf(dust_height,puff.position.y)
			else:
				hot_count+=1
				smoke_height=maxf(smoke_height,puff.position.y)
		max_smoke=maxi(max_smoke,hot_count)
		max_dust=maxi(max_dust,dust_count)
	check(max_smoke>=30 and max_dust>=3 and fx.smoke.size()<=FX.SMOKE_CAP,"separate smoke and dust classes within existing bounded pool")
	check(dust_height<0.48 and smoke_height>dust_height+0.18,"dust stays lower than heated plume")
	fx.reset()
	var brake_dust:=0
	var brake_hot:=0
	var peak_chips:=0
	for i in 90:
		position_2d+=Vector2(19.0,0.0)*DT
		fx.tick_sample(position_2d,0.0,Vector2(19.0,0.0),0.0,DT,true,0.85)
		for puff in fx.smoke:
			if puff.dust: brake_dust+=1
			else: brake_hot+=1
		peak_chips=maxi(peak_chips,fx.debris.size())
	check(brake_dust>0 and brake_hot==0 and fx.mark_count==0 and peak_chips>0,"brake scrub produces cool dust and grit without hot smoke or invented rubber marks")
	for i in 120:
		position_2d+=Vector2(19.0,0.0)*DT
		fx.tick_sample(position_2d,0.0,Vector2(19.0,0.0),0.0,DT,true)
	check(fx.smoke.is_empty() and fx.debris.is_empty() and fx.mark_count==0,"no smoke, dust, debris or invented marks after free rolling")
	print("Surface FX: hot ",max_smoke," dust ",max_dust," max heights ",smoke_height," / ",dust_height,"m, cast-shadow near fragments ",shadow_instances,". ",checks," checks, ",failures," failures.")
	quit(1 if failures else 0)
