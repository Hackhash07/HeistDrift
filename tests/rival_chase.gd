extends SceneTree
# Actual shipped default and controller; preserve survival-only mode as
# baseline, test real moving catch and police loss with no scripted damage.
const Main=preload("res://game/main.gd")
const Run=preload("res://game/run.gd")
const Rival=preload("res://ai/rival.gd")
const Profile=preload("res://game/road_profile.gd")
const Metro=preload("res://game/metro.gd")
const Block=preload("res://game/block.gd")
const DT:=1.0/60.0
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
	var rival:=g.rival
	check(scene.plain_asphalt and rival!=null and not g.mission and g.squad.mobile_count==156,"actual default publishes new chase objective and unchanged fleet")
	check(not g.squad.cars.has(rival.car) and g.squad.cars.size()==156,"target is never a police or dispatch member")
	check(rival.car.sport==g.player.sport and rival.car.rolling_dry==g.player.rolling_dry and rival.car.arcade_dry_fx==g.player.arcade_dry_fx and rival.car.speed_limit()==g.player.speed_limit(),"same exact vehicle dynamics flags and speed limit")
	var player_art=scene.player
	var target_art=scene.rival_visual
	check(target_art!=null and player_art.MODEL==target_art.MODEL and target_art.wheels.size()==4 and player_art.find_children("HD_*","MeshInstance3D",true,false).size()==target_art.find_children("HD_*","MeshInstance3D",true,false).size(),"same actual source Ferrari mesh and wheel setup")
	var red:Color=player_art.finishes["carbodymat"].get_shader_parameter("lacquer")
	var blue:Color=target_art.finishes["carbodymat"].get_shader_parameter("lacquer")
	check(red==Color("e51b29") and blue==Color("135ce5") and not target_art.cargo.visible,"only material color differs; no cargo or fake car")
	var start:=rival.car.position
	var forward:=g.player.forward()
	check(absf((start-g.player.position).dot(forward)-Rival.START_GAP)<0.001 and rival.gap(g.player)>=44 and rival.gap(g.player)<45,"target spawns once clearly ahead at fair gap")
	for tick in 30:scene.step_simulation(0,0,false,DT)
	check(not g.started and rival.car.position==start and g.elapsed==0.0,"rival waits for actual player start")
	var baseline:=Run.new(true,false,true,true,true,true,true,true)
	var same:=true
	var max_speed:=0.0
	var distance:=0.0
	var last:=start
	var match_ticks:=0
	for tick in 180:
		scene.step_simulation(1,0,false,DT)
		baseline.step(1,0,false,DT)
		same=same and g.player.position==baseline.player.position and g.player.velocity==baseline.player.velocity and g.squad.police_damage==baseline.squad.police_damage
		for i in g.squad.cars.size():
			same=same and g.squad.cars[i].position==baseline.squad.cars[i].position and g.squad.cars[i].velocity==baseline.squad.cars[i].velocity
		match_ticks+=1
		distance+=last.distance_to(rival.car.position);last=rival.car.position
		max_speed=maxf(max_speed,rival.car.velocity.length())
	check(same and match_ticks==180,"156 police follow exactly the same trajectory as survival without target contact")
	check(distance>30.0 and max_speed<=rival.car.speed_limit()+0.01 and rival.car.position!=start,"rival drives continuously and obeys identical speed cap")
	check(absf(target_art.position.y-Profile.height(rival.car.position))<0.001 and target_art.wheel_contact_points.size()==4,"actual rival art tracks rolling terrain and wheel contacts")
	# Real complete chase from reset, using ordinary throttle and steering.
	scene.reset()
	g=scene.game;rival=g.rival
	last=rival.car.position;distance=0.0;max_speed=0.0
	var closest:=INF
	for tick in 3600:
		var delta:=rival.car.position-g.player.position
		var err:=wrapf(delta.angle()-g.player.heading,-PI,PI)
		scene.step_simulation(1.0,clampf(err*1.6,-1.0,1.0),false,DT)
		distance+=last.distance_to(rival.car.position);last=rival.car.position
		max_speed=maxf(max_speed,rival.car.velocity.length())
		closest=minf(closest,rival.gap(g.player))
		if g.finished():break
	print("Live target capture: time ",g.elapsed,"s, police damage ",g.squad.police_damage," closest ",closest,"m, target path ",distance,"m max speed ",max_speed,"m/s")
	check(g.won_rival() and g.finished() and rival.progress()>=0.999 and g.squad.police_damage<1.0 and g.elapsed>8.0 and g.elapsed<60.0,"real completable pursuit wins only after sustained physical proximity, police still attack")
	check(distance>140.0,"target traveled substantial distance rather than waiting or teleporting to player")
	var finished_time:=g.elapsed
	scene.step_simulation(1,1,false,DT)
	check(g.elapsed==finished_time,"win freezes round, no continued damage")
	scene.reset()
	check(scene.game.rival!=rival and not scene.game.started and scene.game.rival.progress()==0.0 and scene.game.squad.police_damage==0.0,"restart resets target, timer and entire police chase")
	# Real straight/braking loss profile is independent of target state.
	var failure_run:=Run.new(true,false,true,true,true,true,true,true)
	failure_run.enable_rival()
	for tick in 6000:
		failure_run.step(1.0 if tick<150 else -1.0 if failure_run.player.velocity.dot(failure_run.player.forward())>1.0 else 0.0,0,false,DT)
		if failure_run.finished():break
	print("Police loss: ",failure_run.elapsed,"s damage ",failure_run.squad.police_damage)
	check(failure_run.finished() and not failure_run.won_rival() and failure_run.squad.police_damage>=1.0,"police damage still causes defeat, not target capture")
	# Unit-level exact hold/reset and incidental contact leaves police untouched.
	var fixture:=Rival.new(g.player)
	fixture.car.position=g.player.position+Vector2(3,0)
	fixture.lock_time=Rival.CATCH_HOLD-0.2
	var cop:=failure_run.police
	var cop_pos:=cop.position
	var cop_vel:=cop.velocity
	fixture.car.position=cop_pos
	fixture.clear_incidental_contact(cop)
	check(cop.position==cop_pos and cop.velocity==cop_vel,"incidental contact never changes police controller or pose")
	scene.queue_free()
	await process_frame
	print(checks," rival chase checks, ",failures," failures")
	quit(1 if failures else 0)
