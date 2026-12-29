extends SceneTree
# Actual open-asphalt scene, presentation-only distance fade and police model
# visibility. No foreground, and never change difficulty or dispatch rules.
const Main=preload("res://game/main.gd")
const PatrolLOD=preload("res://art/patrol_lod.gd")
const Squad=preload("res://ai/squad.gd")
const Containment=preload("res://ai/containment.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",why)
func _initialize()->void:run.call_deferred()
func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false);scene.set_physics_process(false)
	var g:=scene.game
	check(g.squad.cars.size()==156 and g.rival!=null,"default hard rival and 156 police unchanged")
	var mesh:Mesh=scene.police.distant.mesh
	var mat:=mesh.surface_get_material(0) as ShaderMaterial
	check(mat!=null and mat.shader.resource_path.ends_with("patrol_distance.gdshader") and mat.shader.code.contains("ordered_threshold") and mat.shader.code.contains("discard"),"actual shared opaque patrol material uses ordered distance dissolve")
	check(mat.get_shader_parameter("fade_start")==PatrolLOD.FADE_START and mat.get_shader_parameter("fade_end")==PatrolLOD.FADE_END and PatrolLOD.visibility_at(300.0)==1.0 and absf(PatrolLOD.visibility_at(375.0)-0.5)<0.0001 and PatrolLOD.visibility_at(425.0)==0.0,"continuous 335–415m fade matching actual shader")
	var monotone:=true
	for i in range(300,440):
		monotone=monotone and PatrolLOD.visibility_at(float(i))>=PatrolLOD.visibility_at(float(i+1))
	check(monotone and PatrolLOD.CULL_RANGE-PatrolLOD.FADE_END>=10.0 and PatrolLOD.CULL_RANGE<Squad.DISPATCH_HIDDEN_RANGE and PatrolLOD.CULL_RANGE<Containment.MIN_RANGE,"fully faded before culling; dispatch remains beyond visible range")
	check(mat.shader.code.contains("EMISSION") and mat.shader.code.contains("roof_height>1.72") and mat.shader.code.contains("flash_phase"),"only existing roof lamps flash, not false warning markers")
	var index:=g.squad.cars.size()-1
	var patrol:Node3D=scene.backup[index-1]
	var cop:=g.squad.cars[index]
	var primary:=g.police
	var p:=g.player.position
	# Set both actual actors at known distances for presentation probe.
	# No simulation or AI is altered by sync_world.
	var unchanged:=true
	for d in [300.0,350.0,390.0,420.0,440.0,500.0]:
		cop.position=p+Vector2(d,0);primary.position=p+Vector2(-d,0)
		var a:=cop.position;var b:=primary.position
		scene.sync_world()
		unchanged=unchanged and cop.position==a and primary.position==b
		var expect:bool=d<PatrolLOD.CULL_RANGE
		check(patrol.visible==expect and scene.police.visible==expect,"actual primary and backup visibility at %dm"%d)
		if expect:check(patrol.distant.visible and scene.police.distant.visible and patrol.blue.light_energy==0 and patrol.red.light_energy==0,"shared low detail only and no costly long-distance light at %dm"%d)
	cop.position=p+Vector2(30,0);primary.position=p+Vector2(-30,0)
	scene.sync_world()
	check(patrol.visible and not patrol.distant.visible and patrol.chassis.visible and scene.police.visible and not scene.police.distant.visible and scene.police.chassis.visible,"close arrival restores full modeling and wheel pose")
	check(unchanged and g.squad.cars.size()==156 and g.squad.police_damage==0.0,"visibility projection leaves positions, fleet and gameplay state untouched")
	check(mesh==patrol.distant.mesh and mesh.get_surface_count()==1 and scene.police.distant.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"one cached mesh/surface and no distant shadow pass")
	print("Police fade: start ",PatrolLOD.FADE_START," m, midpoint ",PatrolLOD.visibility_at(375)," end ",PatrolLOD.FADE_END," m, CPU cull ",PatrolLOD.CULL_RANGE," m, dispatch minimum ",Squad.DISPATCH_HIDDEN_RANGE," m")
	print(checks," patrol visibility checks, ",failures," failures")
	scene.queue_free();await process_frame
	quit(1 if failures else 0)
