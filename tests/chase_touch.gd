extends SceneTree
const Main=preload("res://game/main.gd")
const Hud=preload("res://game/hud.gd")
const Touch=preload("res://game/chase_touch.gd")
const Squad=preload("res://ai/squad.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

func source_rect(scene:Main)->Rect2:
	var bounds:=Rect2()
	var first:=true
	for mesh in scene.player.find_children("HD_*","MeshInstance3D",true,false):
		if not mesh.is_visible_in_tree() or mesh.mesh==null:continue
		var a:AABB=mesh.mesh.get_aabb()
		for i in 8:
			var point:Vector3=mesh.global_transform*a.get_endpoint(i)
			if scene.camera.is_position_behind(point):continue
			var screen:=scene.camera.unproject_position(point)
			if first:bounds=Rect2(screen,Vector2.ZERO);first=false
			else:bounds=bounds.expand(screen)
	return bounds

func layout_safe(scene:Main,view:Vector2)->bool:
	var panels:=Hud.mobile_rects(view)
	var r:Array[Rect2]=[panels.top,panels.radar,panels.status,panels.pressure]
	var safe:=true
	for i in r.size():
		safe=safe and Rect2(Vector2.ZERO,view).encloses(r[i])
		for j in r.size():
			if i!=j:safe=safe and not r[i].intersects(r[j])
		for zone in scene.touch.zones.values():safe=safe and not r[i].intersects(zone)
	for action in scene.touch.zones:
		var zone:Rect2=scene.touch.zones[action]
		safe=safe and Rect2(Vector2.ZERO,view).encloses(zone) and minf(zone.size.x,zone.size.y)>=48.0
		for other in scene.touch.zones:
			if action!=other:safe=safe and not zone.intersects(scene.touch.zones[other])
	return safe

func send_touch(scene:Main,index:int,action:String,pressed:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=index;event.pressed=pressed
	event.position=scene.touch.zones[action].get_center() if pressed else Vector2.ZERO
	scene.touch._input(event)

func go()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(390,844)
	await process_frame
	var scene:Main=load("res://main.tscn").instantiate()
	root.add_child(scene);scene.set_process(false);scene.set_physics_process(false)
	check(scene.plain_asphalt and scene.city.road_only and scene.city.open_road_scene==null and scene.game.player.arcade_dry_fx and not scene.game.player.realistic_dry,"actual uninterrupted dry solo chase and old arcade handling")
	check(scene.game.squad.cars.size()==Squad.PLAIN_MOBILE and scene.backup.size()==Squad.PLAIN_MOBILE-1 and Hud.fleet_mobile_count(scene.game)==Squad.PLAIN_MOBILE,"actual 156 mobile simulation/render pool and truthful count")
	check(scene.touch.touch_mode and scene.hud.mobile_mode and not scene.game.started,"portrait touch enabled directly without lobby")
	for phone in [Vector2i(390,844),Vector2i(360,800),Vector2i(320,640),Vector2i(320,568)]:
		root.size=phone
		for i in 3:await process_frame
		scene.refresh_touch_layout()
		var view:=root.get_visible_rect().size
		check(view==Vector2(phone) and scene.touch.touch_mode and scene.hud.mobile_mode and layout_safe(scene,view),"portrait HUD and four >=48px controls no overlap "+str(phone))
		for speed in [0.0,30.0]:
			var car:=scene.game.player
			car.position=Vector2.ZERO;car.heading=0.0;car.velocity=Vector2(speed,0)
			scene.sync_world()
			scene.portrait_camera_active=false
			scene.update_camera(1.0)
			var rect:=source_rect(scene)
			var horizon:=scene.camera.unproject_position(Vector3(1000,0,0)).y
			var controls_y:float=scene.touch.zones.throttle.position.y
			check(rect.size.x/view.x>0.50 and rect.size.x/view.x<0.88 and rect.position.y>view.y*0.26 and rect.end.y<=controls_y+1.0 and horizon/view.y<0.36,"actual Ferrari large above controls, road-focused "+str(phone)+" "+str(speed))
			print("Portrait ",phone," speed ",speed," source car ",rect," horizon ",horizon," upper controls ",controls_y)
		check(scene.touch.zones.size()==4 and scene.touch.zones.left.position.x<scene.touch.zones.right.position.x and scene.touch.zones.throttle.position.x==scene.touch.zones.brake.position.x and scene.touch.zones.throttle.end.y<scene.touch.zones.brake.position.y and scene.touch.zones.right.end.x<scene.touch.zones.brake.position.x,"four controls in requested positions")
		send_touch(scene,1,"throttle",true);send_touch(scene,2,"left",true)
		var state:=scene.touch.state()
		check(state.throttle==1.0 and state.turn==-1.0,"independent steering and gas "+str(phone))
		send_touch(scene,3,"brake",true)
		check(scene.touch.state().throttle==0.0 and scene.touch.state().turn==-1.0,"opposing pedals cancel")
		send_touch(scene,1,"throttle",false)
		check(scene.touch.state().throttle==-1.0 and scene.touch.state().turn==-1.0,"steer and brake independently")
		send_touch(scene,3,"brake",false);send_touch(scene,1,"throttle",true)
		var drag:=InputEventScreenDrag.new();drag.index=2;drag.position=scene.touch.zones.right.get_center();scene.touch._input(drag)
		check(scene.touch.state().turn==1.0 and scene.touch.state().throttle==1.0,"raw drag switches only steering finger")
		scene.touch.clear_holds()
		check(scene.touch.state()=={"throttle":0.0,"turn":0.0},"clear all touch holds")
	# Actual Main._physics_process consumes touch state and calls real car.
	scene.reset()
	send_touch(scene,1,"throttle",true);send_touch(scene,2,"left",true)
	for i in 25:scene._physics_process(1.0/60.0)
	check(scene.game.started and scene.game.player.velocity.length()>1.0 and scene.game.player.steering<0.0,"actual concurrent touch starts solo simulation and steers")
	# Brake slows the car and does not select reverse at rest.
	scene.touch.clear_holds()
	var speed_before:=scene.game.player.velocity.length()
	send_touch(scene,5,"brake",true)
	for i in 15:scene._physics_process(1.0/60.0)
	check(scene.game.player.velocity.length()<speed_before,"touch brake slows the actual car")
	scene.reset()
	send_touch(scene,5,"brake",true)
	for i in 15:scene._physics_process(1.0/60.0)
	check(not scene.game.started and scene.game.player.velocity.length()==0.0,"brake at rest does not start or reverse")
	var old_game:=scene.game
	scene.touch.restart_area=Hud.mobile_result_rect(root.get_visible_rect().size)
	var tap:=InputEventScreenTouch.new()
	tap.index=8;tap.pressed=true;tap.position=scene.touch.restart_area.get_center()
	scene.touch._input(tap)
	check(scene.game!=old_game and not scene.game.started and scene.touch.state().throttle==0.0 and scene.backup.size()==Squad.PLAIN_MOBILE-1,"result tap resets simulation and clears holds")
	scene.touch.clear_holds()
	# Last true fleet unit is represented in nearest/closing
	# statistics and actual render pool, never mislabelled as roadblock.
	var g:=scene.game
	g.player.position=Vector2.ZERO;g.player.heading=0;g.player.velocity=Vector2(10,0)
	for i in g.squad.cars.size():
		g.squad.cars[i].position=Vector2(1200+i,1200)
		g.squad.cars[i].velocity=Vector2.ZERO
		g.squad.active[i]=true
	var index:=g.squad.cars.size()-1
	var last:=g.squad.cars[index]
	last.position=Vector2(30,0);last.heading=PI;last.velocity=Vector2(-10,0)
	scene.sync_world()
	var metrics:=Hud.mobile_metrics(g)
	check(metrics.nearest==30.0 and metrics.nearby==1 and metrics.ahead==1 and metrics.closing==1 and Hud.is_oncoming(g,index),"actual extra unit contributes to metrics and oncoming classification")
	check(scene.backup[index-1].visible and not scene.police.visible and scene.backup[index-1].blue.light_energy>0.0,"actual nearby last cruiser visible, distant primary culled, nearby beacon lit")
	last.position=Vector2(100,0);scene.sync_world()
	check(scene.backup[index-1].visible and scene.backup[index-1].blue.light_energy==0.0 and scene.backup[index-1].red.light_energy==0.0,"distant visible cruiser preserves mesh but disables dynamic lights")
	last.position=Vector2(500,0);scene.sync_world()
	check(not scene.backup[index-1].visible,"out-of-range cruiser model culled")
	# Landscape touch remains viable, then restore original desktop HUD.
	root.size=Vector2i(844,390)
	for i in 3:await process_frame
	scene.touch.force_touch=true;scene.refresh_touch_layout()
	check(scene.hud.mobile_mode and layout_safe(scene,root.get_visible_rect().size),"landscape phone HUD and touch controls remain nonoverlapping")
	root.size=Vector2i(1280,720)
	for i in 3:await process_frame
	scene.touch.force_touch=false;scene.refresh_touch_layout()
	check(not scene.touch.touch_mode and not scene.hud.mobile_mode and scene.hud.size==Vector2(1920,1080) and scene.camera.keep_aspect==Camera3D.KEEP_HEIGHT,"desktop HUD and original camera restored with logical design scaling")
	scene.queue_free()
	await process_frame
	print(checks," standalone chase touch checks, ",failures," failures")
	quit(1 if failures else 0)
