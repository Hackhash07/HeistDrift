extends SceneTree
const Arena=preload("res://game/arena_view.gd")
const Model=preload("res://art/coupe.gd")
var checks:=0
var failures:=0
var input_packets:Array=[]

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

func player(id:String,at:Vector2,health:=100,score:=0,alive:=true)->Dictionary:
	return {"id":id,"name":"Driver "+id,"x":at.x,"z":at.y,"heading":0.0,"vx":14.0,"vz":2.0,"health":health,"score":score,"alive":alive,"weapon":"pulse","ammo":7,"respawn":2.5 if not alive else 0.0,"steering":0.32,"slip":0.68,"braking":false,"shield":0.0,"invulnerable":0.0,"damage_dealt":0}

func frame(list:Array,crates:Array,shots:Array,winner:="",over:=false)->Dictionary:
	return {"players":list,"crates":crates,"projectiles":shots,"time_left":114.2,"winner":winner,"started":true,"round_over":over}

# Project only original source car geometry, not UI or weapon VFX.
func source_car_rect(model:Model,camera:Camera3D)->Rect2:
	var bounds:=Rect2()
	var first:=true
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if not str(mesh.name).begins_with("HD_") or not mesh.is_visible_in_tree() or mesh.mesh==null:continue
		var a:AABB=mesh.mesh.get_aabb()
		for i in 8:
			var point:Vector3=mesh.global_transform*a.get_endpoint(i)
			if camera.is_position_behind(point):continue
			var screen:=camera.unproject_position(point)
			if first:bounds=Rect2(screen,Vector2.ZERO);first=false
			else:bounds=bounds.expand(screen)
	return bounds

func go()->void:
	var arena:=Arena.new()
	arena.setup("A")
	root.add_child(arena)
	arena.set_process(false);arena.set_physics_process(false)
	arena.input_changed.connect(func(throttle,turn,drift,fire):input_packets.append([throttle,turn,drift,fire]))
	check(arena.city.road_only and arena.city.plain_asphalt and arena.city.outside==null and arena.city.environment_pack==null,"actual empty asphalt / sky city mode, no city scenery")
	check(arena.actors.is_empty() and arena.projectiles.is_empty() and arena.crates.is_empty(),"no fictional opponents before server snapshot")
	var loot:=[{"id":"L","x":24.0,"z":8.0,"kind":"pulse","available":true},{"id":"S","x":-20.0,"z":9.0,"kind":"shield","available":false}]
	var shots:=[{"id":12,"x":15.0,"z":2.0,"heading":0.0,"kind":"pulse"}]
	arena.apply_snapshot(frame([player("A",Vector2(12,0)),player("B",Vector2(32,9),100,2)],loot,shots))
	check(arena.actors.size()==2 and arena.actors["A"].model is Model and arena.actors["B"].model is Model,"two authoritative identical source Coupe actors")
	var a:Model=arena.actors["A"].model
	var b:Model=arena.actors["B"].model
	check(a.wheels.size()==4 and b.wheels.size()==4 and a.source_model!=null and b.source_model!=null,"actual authored models and independent wheels")
	check(a.finishes["carbodymat"].get_shader_parameter("lacquer")==b.finishes["carbodymat"].get_shader_parameter("lacquer") and not a.cargo.visible and not b.cargo.visible,"same red source finish and no cargo")
	check(not arena.actors["A"].label.visible and arena.actors["B"].label.visible,"opponent name tag, local no clutter")
	check(arena.crates.size()==2 and arena.crates["L"].node.visible and not arena.crates["S"].node.visible,"authoritative crate availability")
	check(arena.projectiles.size()==1 and arena.projectiles["12"].node.position==Vector3(15,0.76,2),"fictional authoritative projectile at true position")
	check(arena.rank_label.text=="RANK 2 / 2" and arena.health_label.text.contains("100") and arena.ammo_label.text.contains("7") and arena.time_label.text=="01:55","HUD real HP, ammo, rank and timer")
	check(arena.camera.current and arena.camera.position.distance_to(a.position)<15.0,"camera follows local real car")
	arena.apply_snapshot(frame([player("A",Vector2(14,0),75,1),player("B",Vector2(33,9),100,2)],loot,[]))
	check(arena.impacts.size()==1 and arena.projectiles.is_empty() and arena.health_bar.value==75,"server HP loss only creates confirmed non-gory energy impact")
	for i in 10:arena._process(1.0/60.0)
	check(a.position.x>12.0 and a.position.x<=14.0 and b.position.x>32.0,"remote and local visual interpolation")
	arena.apply_snapshot(frame([player("A",Vector2(14,0),0,1,false),player("B",Vector2(33,9),100,2)],loot,[]))
	check(not a.visible and arena.event_label.text.contains("RESPAWNING"),"dead player hidden and respawn UI")
	arena.apply_snapshot(frame([player("A",Vector2(-100,80),100,1,true),player("B",Vector2(33,9),100,2)],loot,[]))
	check(a.visible and a.position==Vector3(-100,0,80) and arena.camera.position.distance_to(a.position)<15,"respawn snaps, no across-map interpolation")
	check(arena.dry_fx.rear_contacts.size()==2,"local dry contact effects configured from source rear wheels")
	arena.apply_snapshot(frame([player("A",Vector2(-100,80),100,3)],[],[],"A",true))
	check(arena.actors.size()==1 and not arena.actors.has("B") and arena.crates.is_empty() and arena.projectiles.is_empty(),"departed opponent and removed items disappear")
	check(arena.event_label.text=="WINNER  Driver A" and arena.rank_label.text=="RANK 1 / 1","winner and actual rank displayed")
	arena._physics_process(1.0/60.0)
	check(input_packets.size()==1 and input_packets[0]==[0.0,0.0,false,false],"round over emits neutral input")
	for size in [Vector2(844,390),Vector2(390,844)]:
		var zones:=Arena.touch_layout(size)
		var valid:=zones.size()==6
		for k in zones:
			var r:Rect2=zones[k]
			valid=valid and r.position.x>=0 and r.position.y>=0 and r.end.x<=size.x and r.end.y<=size.y and r.size.x>=48
			for other in zones:
				if k!=other:valid=valid and not r.intersects(zones[other])
		check(valid,"all six non-overlapping finger buttons fit "+str(size))
		arena.touch_mode=true
		arena.touch_zones=zones
		arena.touch_press(1,zones.throttle.get_center(),true)
		arena.touch_press(2,zones.left.get_center(),true)
		arena.touch_press(3,zones.fire.get_center(),true)
		arena.touch_press(4,zones.drift.get_center(),true)
		var touch:=arena.touch_state()
		check(touch.throttle==1.0 and touch.turn==-1.0 and touch.fire and touch.drift,"simultaneous go/left/fire/drift "+str(size))
		arena.touch_press(3,Vector2.ZERO,false)
		touch=arena.touch_state()
		check(touch.throttle==1.0 and touch.turn==-1.0 and not touch.fire and touch.drift,"independent finger release")
		arena.touch_drag(2,zones.right.get_center())
		check(arena.touch_state().turn==1.0,"drag changes only that finger's action")
		arena.touch_press(5,zones.throttle.get_center(),true)
		arena.touch_press(1,Vector2.ZERO,false)
		check(arena.touch_state().throttle==1.0,"two fingers shared throttle; release one remains")
		arena.touch_drag(5,Vector2.ZERO)
		check(arena.touch_state().throttle==0.0,"drag outside button releases action")
		arena.clear_touch()
		check(arena.touch_state()=={"throttle":0.0,"turn":0.0,"fire":false,"drift":false},"focus/reset clear all fingers")
	arena.apply_snapshot(frame([player("A",Vector2(0,0),100,0)],[],[]))
	arena.touch_zones=Arena.touch_layout(Vector2(844,390))
	arena.touch_press(1,arena.touch_zones.throttle.get_center(),true)
	arena.touch_press(2,arena.touch_zones.right.get_center(),true)
	arena.touch_press(3,arena.touch_zones.fire.get_center(),true)
	arena._physics_process(1.0/60.0)
	check(input_packets[-1]==[1.0,1.0,false,true],"simultaneous touch input emitted to authority")
	# Exercise the actual Godot ScreenTouch/ScreenDrag event path, not
	# only layout/state helpers.
	arena.clear_touch()
	arena.touch_mode=true
	arena.touch_zones=Arena.touch_layout(Vector2(844,390))
	for pair in [[11,"throttle"],[12,"left"],[13,"fire"]]:
		var event:=InputEventScreenTouch.new()
		event.index=pair[0];event.position=arena.touch_zones[pair[1]].get_center();event.pressed=true
		arena._input(event)
	await process_frame
	check(arena.touch_state().throttle==1.0 and arena.touch_state().turn==-1.0 and arena.touch_state().fire,"actual Godot ScreenTouch events track independent indices")
	var release:=InputEventScreenTouch.new()
	release.index=13;release.position=Vector2.ZERO;release.pressed=false
	arena._input(release)
	var drag:=InputEventScreenDrag.new()
	drag.index=12;drag.position=arena.touch_zones.right.get_center();drag.relative=Vector2(50,0)
	arena._input(drag)
	await process_frame
	check(arena.touch_state().throttle==1.0 and arena.touch_state().turn==1.0 and not arena.touch_state().fire,"actual ScreenDrag and release update separate fingers")
	arena.clear_touch()
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT;mouse.position=arena.touch_zones.throttle.get_center();mouse.pressed=true
	arena._input(mouse)
	check(arena.touch_state().throttle==1.0,"touch-overlay mouse emulation enables throttle")
	mouse.pressed=false
	arena._input(mouse)
	check(arena.touch_state().throttle==0.0,"touch-overlay mouse release clears throttle")
	# Inspect actual portrait viewport rectangles and real authored car
	# geometry projected through the active Camera3D, at all three phone sizes.
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for phone_size in [Vector2i(390,844),Vector2i(360,800),Vector2i(320,640)]:
		root.size=phone_size
		for i in 3:await process_frame
		arena.refresh_layout()
		var view:=root.get_visible_rect().size
		check(view==Vector2(phone_size) and arena.portrait_mode and arena.portrait_hud.visible and not arena.hud_screen.visible and arena.touch_mode,"portrait-first HUD and auto touch "+str(phone_size))
		var panels:Array[Rect2]=[arena.portrait_hud.top_rect(),arena.portrait_hud.radar_rect(),arena.portrait_hud.middle_rect(),arena.portrait_hud.standings_rect()]
		var safe:=true
		for i in panels.size():
			var r:=panels[i]
			safe=safe and Rect2(Vector2.ZERO,view).encloses(r)
			for j in panels.size():
				if i!=j:safe=safe and not r.intersects(panels[j])
			for zone in arena.touch_zones.values():safe=safe and not r.intersects(zone)
		for key in arena.touch_zones:
			var r:Rect2=arena.touch_zones[key]
			safe=safe and Rect2(Vector2.ZERO,view).encloses(r) and minf(r.size.x,r.size.y)>=48
			for other in arena.touch_zones:
				if key!=other:safe=safe and not r.intersects(arena.touch_zones[other])
		check(safe,"portrait HUD and >=48px buttons nonoverlap "+str(phone_size))
		for speed in [0.0,30.0]:
			var me:=player("A",Vector2.ZERO)
			me.vx=speed;me.vz=0.0;me.heading=0.0
			var near_loot:=[{"id":"NEAR","kind":"pulse","x":22.0,"z":3.0,"available":true},{"id":"UNAVAILABLE","kind":"spread","x":1.0,"z":0.0,"available":false}]
			arena.camera_initialized=false
			arena.apply_snapshot(frame([me],near_loot,[]))
			arena._process(1.0/60.0)
			arena.update_camera(1.0)
			var car_rect:=source_car_rect(arena.actors["A"].model,arena.camera)
			var horizon:=arena.camera.unproject_position(Vector3(1000,0,0)).y
			var top_of_controls:float=arena.touch_zones.fire.position.y
			check(car_rect.size.x/view.x>0.50 and car_rect.size.x/view.x<0.88 and car_rect.position.y>view.y*0.26 and car_rect.end.y<=top_of_controls+1.0 and horizon/view.y<0.36,"source car substantial and clear of controls, road-focused "+str(phone_size)+" speed "+str(speed))
			var nav:=arena.loot_navigation()
			check(nav.get("id")=="NEAR" and bool(nav.get("projected",false)) and nav.get("distance",0.0)>20.0 and nav.point.y<top_of_controls,"nearest real available loot marker "+str(phone_size)+" speed "+str(speed))
			print("Portrait ",phone_size," speed ",speed," actual car rect ",car_rect," horizon ",horizon," controls start ",top_of_controls," nav ",nav.get("point"))
	root.size=Vector2i(1280,720)
	for i in 3:await process_frame
	arena.touch_mode=false
	arena.refresh_layout()
	check(not arena.portrait_mode and not arena.portrait_hud.visible and arena.hud_screen.visible and arena.camera.keep_aspect==Camera3D.KEEP_HEIGHT,"desktop landscape HUD and chase camera restored")
	arena.queue_free()
	await process_frame
	print(checks," arena view checks, ",failures," failures")
	quit(1 if failures else 0)
