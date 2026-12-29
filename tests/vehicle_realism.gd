extends SceneTree
# Resource and actual scene checks. Headless proves geometry/material wiring,
# not rendered appearance, optical quality or measured GPU frame rate.
const Main=preload("res://game/main.gd")
const Car=preload("res://game/car.gd")
const Profile=preload("res://game/road_profile.gd")
const Squad=preload("res://ai/squad.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",why)
func _initialize()->void:run.call_deferred()

func tri_count(mesh:Mesh)->int:
	return mesh.get_faces().size()/3 if mesh!=null else 0

func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	var car=scene.player
	var sim:=scene.game.player
	check(scene.plain_asphalt and scene.game.squad.count_active()==Squad.PLAIN_MOBILE and scene.backup.size()==Squad.PLAIN_MOBILE-1,"actual live fleet unchanged")
	check(car.MODEL.resource_path=="res://assets/coupe.glb" and car.source_model!=null and car.source_model.find_children("*","MeshInstance3D",true,false).size()>10,"original authored Ferrari exterior retained")
	var original_wheels:=true
	for wheel in car.wheels:
		var tire_found:=false
		var rim_found:=false
		for part in wheel.find_children("*","MeshInstance3D",true,false):
			tire_found=tire_found or str(part.name).begins_with("HD_tire")
			rim_found=rim_found or str(part.name).begins_with("HD_rim")
		original_wheels=original_wheels and tire_found and rim_found and wheel.has_node("BrakeCaliper") and wheel.get_child(0).has_node("BrakeRotor")
	check(car.wheels.size()==4 and original_wheels,"source wheels preserved with actual rotating rotor/stationary caliper components")
	var enclosed:=true
	var cabin_parts:=0
	for node in car.cockpit.get_children():
		if not node is MeshInstance3D:continue
		cabin_parts+=1
		var bounds:AABB=node.transform*node.mesh.get_aabb()
		enclosed=enclosed and bounds.position.x>=-1.57 and bounds.end.x<=0.91 and bounds.position.y>=0.54 and bounds.end.y<=1.22 and bounds.position.z>=-0.76 and bounds.end.z<=0.76
	check(enclosed and cabin_parts>=15 and car.cockpit.has_node("SteeringWheel") and car.cockpit.has_node("Dashboard"),"original fitted enclosed cabin behind source glazing, not empty windows")
	var paint:ShaderMaterial=car.finishes["carbodymat"]
	var glass:ShaderMaterial=car.finishes["glassmat"]
	var mirror:StandardMaterial3D=car.finishes["mirrormat"]
	check(paint.shader.resource_path.ends_with("coachwork.gdshader") and paint.get_shader_parameter("daylight") and paint.shader.code.contains("CLEARCOAT = glazing ? 0.20 : 0.69"),"dielectric paint plus glossy clearcoat uses actual daylight PBR")
	check(glass.shader.resource_path.ends_with("car_glass.gdshader") and glass.shader.code.contains("ALPHA=") and mirror.metallic>0.85 and mirror.roughness<0.12,"separate tinted transparent glass and reflective mirror materials")
	check(car.finishes["headlightgroup"].metallic>0.5 and car.finishes["lightglass"].roughness<0.15 and car.finishes["chrommat"].metallic>0.8,"original source lamps, lenses and alloys have distinct finishes")
	sim.damage=0.79;sim.panel_wear=Vector4(0.81,0.0,0.24,0.0);sim.braking=true
	var before_pos:=sim.position
	var before_heading:=sim.heading
	car.sync(sim,0.5)
	check(paint.get_shader_parameter("damage")==sim.damage and paint.get_shader_parameter("panel_wear")==sim.panel_wear and glass.get_shader_parameter("panel_wear")==sim.panel_wear and paint.shader.code.contains("VERTEX-=") and glass.shader.code.contains("crack"),"actual scored panel state reaches localized dent/scuff/crack shaders")
	check(sim.position==before_pos and sim.heading==before_heading and car.finishes["redlamps"].emission_energy_multiplier>1.0,"visual damage/lamp sync does not modify simulation")
	var patrol=scene.police
	var another=scene.backup[0]
	var body:MeshInstance3D=patrol.chassis.get_node("RoundedCoachwork")
	var cabin:MeshInstance3D=patrol.chassis.get_node("RoundedGlasshouse")
	check(body.mesh==another.chassis.get_node("RoundedCoachwork").mesh and cabin.mesh==another.chassis.get_node("RoundedGlasshouse").mesh,"rounded close police body and canopy geometry are shared across fleet")
	check(patrol.chassis.has_node("DoorShutLines") and patrol.chassis.has_node("CurvedRoofPanel") and patrol.chassis.has_node("HeadlightHousing") and patrol.body_finish.get_shader_parameter("patrol_livery"),"actual curved livery, panel lines, roof and layered lamp housings")
	var police_wheels:=true
	for wheel in patrol.wheels:
		var hub:Node3D=wheel.get_child(0)
		police_wheels=police_wheels and hub.has_node("RoundedPatrolTire") and hub.has_node("OpenMetalAlloy") and hub.has_node("BrakeRotor") and wheel.has_node("BrakeCaliper")
	check(police_wheels and patrol.wheels[0].get_child(0).get_node("RoundedPatrolTire").mesh==another.wheels[0].get_child(0).get_node("RoundedPatrolTire").mesh,"shared rounded wheel and open alloy assemblies with brake components")
	var lod_tris:=tri_count(patrol.distant.mesh)
	var close_tris:=tri_count(body.mesh)+tri_count(cabin.mesh)
	check(patrol.distant.mesh==another.distant.mesh and patrol.distant.mesh.get_surface_count()==1 and lod_tris<900 and close_tris>lod_tris,"independent shared patrol LOD remains one bounded lower-poly surface")
	var probe:=scene.game.police
	probe.position=Vector2(156.0,-94.0);probe.heading=0.81
	patrol.sync_patrol(probe,0.9,true)
	check(patrol.distant.visible and not patrol.chassis.visible and not patrol.wheels[0].visible and absf(patrol.position.y-Profile.height(probe.position))<0.001,"distant LOD follows terrain, hides all close meshes")
	patrol.sync_patrol(probe,0.9,false)
	var contacts:=true
	var max_error:=0.0
	for i in patrol.wheels.size():
		var p:Vector3=patrol.wheel_contact_points[i]
		var actual:Vector3=patrol.wheels[i].global_position-patrol.wheel_contact_normals[i]*patrol.wheel_contact_support[i]
		max_error=maxf(max_error,p.distance_to(actual))
		contacts=contacts and absf(p.y-Profile.height(Vector2(p.x,p.z)))<0.001 and p.distance_to(actual)<0.001
	check(not patrol.distant.visible and patrol.chassis.visible and contacts,"near transition restores exact four-wheel ground contact")
	print("Vehicle realism: ",cabin_parts," original cabin pieces; close patrol body/cabin triangles ",close_tris,", shared far triangles ",lod_tris,", max support error ",max_error,"m; ",scene.game.squad.count_active()," live cars")
	print(checks," vehicle realism checks, ",failures," failures")
	quit(1 if failures else 0)
