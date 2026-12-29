extends SceneTree
const Main=preload("res://game/main.gd")
const Squad=preload("res://ai/squad.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()
func run()->void:
	var scene:Main=load("res://main.tscn").instantiate()
	# Retain the historical survival scenario; rival_chase tests the new default.
	scene.rival_enabled=false
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	var g:=scene.game
	var fx=scene.dry_fx
	check(fx!=null and fx.get_parent()==scene and g.player.arcade_dry_fx and not g.player.realistic_dry,"actual playable scene uses restored arcade model and world-space effects")
	check(scene.city.open_road_scene==null and scene.city.road.shader.resource_path.ends_with("plain_asphalt.gdshader") and scene.city.road.get_shader_parameter("asphalt_pbr") is Texture2D,"actual unmarked full PBR road, no shoulders")
	check(scene.player.source_model!=null and scene.player.wheels.size()==4 and scene.player.finishes["tiremat"] is ShaderMaterial,"actual original four tire meshes use dry rubber material")
	# A warm solar key is now physically aligned with the photo; the cool
	# ambient fill balances it. Bound combined blue/red rather than requiring
	# the sun itself to be bluer than red, which rejects golden daylight.
	var key:=scene.city.moon.light_color*scene.city.moon.light_energy
	var fill:=scene.city.env.ambient_light_color*scene.city.env.ambient_light_energy
	check((key.b+fill.b)/(key.r+fill.r)>0.83 and scene.city.env.ambient_light_color.b>=scene.city.env.ambient_light_color.r,"warm key with neutral/cool fill rather than orange-tinted road")
	g.squad.active.fill(false);g.squad.pressure_director=false;g.squad.opposing_waves=false
	# Ordinary driving through the actual main simulation path, no synthetic
	# effect intensity injection. No police in this isolated tire fixture.
	for i in 220:scene.step_simulation(1.0,0.0,false,DT)
	check(fx.mark_count==0 and fx.smoke.is_empty(),"normal dry rolling does not make fake smoke or black trails")
	var peak:=0
	var debris_peak:=0
	var times:=PackedFloat64Array()
	for i in 60:
		var before:=Time.get_ticks_usec()
		scene.step_simulation(0.7,1.0,true,DT)
		times.append((Time.get_ticks_usec()-before)/1000.0)
		peak=maxi(peak,fx.smoke.size());debris_peak=maxi(debris_peak,fx.debris.size())
	var marks:int=fx.mark_count
	times.sort()
	print("Actual scene drift puffs ",peak," chips ",debris_peak," marks ",marks," time p95 ",times[int(times.size()*0.95)],"ms rear slip ",g.player.rear_slip_energy)
	check(peak>0 and debris_peak>0 and marks>0 and g.player.rear_slip_energy>0.1,"actual slip drives visible pooled smoke, debris and rear tire marks")
	check(scene.marks.multimesh.visible_instance_count==0,"no duplicate legacy streaks in plain mode")
	for i in 360:
		var angle:=g.player.velocity.angle_to(g.player.forward())
		scene.step_simulation(0.0,clampf(-angle*1.7,-0.65,0.65),false,DT)
	print("After release puffs ",fx.smoke.size()," marks ",fx.mark_count)
	check(fx.smoke.is_empty() and fx.debris.is_empty() and fx.mark_count>=marks,"smoke and debris dissipate, actual skid marks persist")
	scene.reset()
	check(fx.mark_count==0 and fx.smoke.is_empty() and scene.game.player.arcade_dry_fx and not scene.game.player.realistic_dry,"restart clears effects and keeps restored handling")
	print(checks," dry tire scene checks, ",failures," failures")
	quit(1 if failures else 0)
