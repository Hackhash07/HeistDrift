extends Node3D
# Arena presentation only. The server owns movement, collisions, loot,
# projectiles, scores and respawns; this scene never invents simulation actors.
const City=preload("res://art/city.gd")
const Coupe=preload("res://art/coupe.gd")
const Car=preload("res://game/car.gd")
const Block=preload("res://game/block.gd")
const Camera=preload("res://game/chase_camera.gd")
const DryFX=preload("res://art/dry_tire_effects.gd")
const WeaponFX=preload("res://art/arena_weapon_fx.gd")
const WeaponAudio=preload("res://art/arena_audio.gd")
const RADIUS:=180.0
const COLORS:={ "pulse":Color("20d8f2"),"spread":Color("ff5697"),"shield":Color("f7d56c") }
signal input_changed(throttle:float,turn:float,drift:bool,fire:bool)

class ArenaRadar extends Control:
	var snapshot:Dictionary={}
	var local_id:=""
	func update_data(data:Dictionary,id:String)->void:
		snapshot=data;local_id=id;queue_redraw()
	func _draw()->void:
		var center:=size*0.5
		var r:=minf(size.x,size.y)*0.44
		draw_circle(center,r,Color(0.045,0.07,0.10,0.82))
		draw_arc(center,r,0,TAU,96,Color("587080"),2.0,true)
		draw_arc(center,r*150.0/180.0,0,TAU,64,Color(0.8,0.65,0.30,0.35),1.0,true)
		draw_line(center-Vector2(r,0),center+Vector2(r,0),Color(0.4,0.55,0.65,0.14),1.0,true)
		draw_line(center-Vector2(0,r),center+Vector2(0,r),Color(0.4,0.55,0.65,0.14),1.0,true)
		for c in snapshot.get("crates",[]):
			if not bool(c.get("available",false)):continue
			var p:=center+Vector2(float(c.get("x",0.0)),float(c.get("z",0.0)))*r/180.0
			p=center+(p-center).limit_length(r-4.0)
			draw_rect(Rect2(p-Vector2(3.5,3.5),Vector2(7,7)),Color("e3bd62"))
		for a in snapshot.get("players",[]):
			if not bool(a.get("alive",false)):continue
			var p:=center+Vector2(float(a.get("x",0.0)),float(a.get("z",0.0)))*r/180.0
			p=center+(p-center).limit_length(r-5.0)
			var mine:=str(a.get("id",""))==local_id
			draw_circle(p,5.0 if mine else 3.8,Color("8ee5e9") if mine else Color("ed7770"))
			if mine:
				var f:=Vector2.from_angle(float(a.get("heading",0.0)))
				draw_line(p,p+f*12.0,Color("eaffff"),2.2,true)

class TouchOverlay extends Control:
	var zones:Dictionary={}
	var held_actions:Dictionary={}
	var equipped:="none"
	var ammo:=0
	const LABELS:={"left":"LEFT","right":"RIGHT","throttle":"GO","brake":"BRAKE","drift":"DRIFT","fire":"FIRE"}
	func refresh(rects:Dictionary,held:Dictionary)->void:
		zones=rects;held_actions=held;queue_redraw()
	func _draw()->void:
		var font:=ThemeDB.fallback_font
		for action in zones:
			var rect:Rect2=zones[action]
			var pressed:=bool(held_actions.get(action,false))
			var style:=StyleBoxFlat.new()
			var accent:Color={"throttle":Color("64d9bb"),"brake":Color("ffad84"),"fire":Color("ffd07b"),"drift":Color("c1aafa")}.get(action,Color("9ed8ed"))
			if action=="fire" and equipped!="none":accent=WeaponFX.color(equipped)
			style.bg_color=Color(accent.r*0.20,accent.g*0.20,accent.b*0.20,0.86) if pressed else Color(0.025,0.05,0.075,0.72)
			style.border_color=accent if pressed else Color(accent.r,accent.g,accent.b,0.72)
			style.set_border_width_all(2)
			style.set_corner_radius_all(maxi(6,roundi(rect.size.x*0.19)))
			draw_style_box(style,rect)
			var label:String=LABELS[action]
			var n:=maxi(12,roundi(rect.size.x*(0.28 if label.length()<3 else 0.20)))
			var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x
			var at:=rect.get_center()+Vector2(-width/2.0,font.get_ascent(n)*0.40)
			if action=="fire":
				at.y-=rect.size.y*0.11
				var detail:=""+str(ammo)+" LEFT" if equipped!="none" else "FIND LOOT"
				var small:=maxi(10,roundi(rect.size.x*0.135))
				var detail_w:=font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,small).x
				draw_string(font,rect.get_center()+Vector2(-detail_w*0.5,rect.size.y*0.20),detail,HORIZONTAL_ALIGNMENT_LEFT,-1,small,accent)
			draw_string(font,at,label,HORIZONTAL_ALIGNMENT_LEFT,-1,n,Color("ffffff"))


# Portrait-first HUD in actual viewport coordinates instead of scaling a
# landscape dashboard. All values and navigation come from the snapshot.
class PortraitHUD extends Control:
	var state:Dictionary={}
	var expanded_scores:=false
	var marker:Dictionary={}
	func unit()->float:return clampf(size.x/390.0,0.78,1.4)
	func top_rect()->Rect2:
		var u:=unit()
		return Rect2(9*u,9*u,size.x-18*u,80*u)
	func radar_rect()->Rect2:
		var u:=unit()
		return Rect2(9*u,105*u,108*u,108*u)
	func standings_rect()->Rect2:
		var u:=unit()
		var w:=minf(size.x*0.54,198*u) if expanded_scores else 128*u
		var rows: Array=state.get("rows",[])
		var h:float=(34+maxi(1,rows.size())*24)*u if expanded_scores else 108*u
		return Rect2(size.x-w-9*u,105*u,w,h)
	func middle_rect()->Rect2:
		var u:=unit()
		var left:=radar_rect().end.x+5*u
		var right:=size.x-137*u-5*u
		return Rect2(left,105*u,maxf(65*u,right-left),104*u)
	func card(rect:Rect2,bg:=Color(0.027,0.045,0.066,0.88),border:=Color(0.43,0.65,0.72,0.54))->void:
		var box:=StyleBoxFlat.new()
		box.bg_color=bg;box.border_color=border;box.set_border_width_all(1)
		box.set_corner_radius_all(roundi(10*unit()))
		draw_style_box(box,rect)
	func txt(value:String,p:Vector2,n:float,color:Color,align:=0)->void:
		var font:=ThemeDB.fallback_font
		var f:=maxi(11,roundi(n*unit()))
		var width:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,f).x
		var x:=p.x-width*0.5 if align==1 else (p.x-width if align==2 else p.x)
		draw_string(font,Vector2(x,p.y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,f,color)
	func update_state(data:Dictionary)->void:
		state=data;queue_redraw()
	func update_marker(data:Dictionary)->void:
		marker=data;queue_redraw()
	func _draw()->void:
		var u:=unit()
		var top:=top_rect()
		card(top)
		var left:=top.position.x+10*u
		var right:=top.end.x-10*u
		var center:=size.x*0.5
		var y:=top.position.y
		var hp:=clampi(int(state.get("health",0)),0,100)
		var hp_color:=Color("60d5c1") if hp>=35 else Color("ff9e88")
		txt("HEALTH",Vector2(left,y+17*u),11,Color("9eb7c5"))
		txt(str(hp)+" / 100",Vector2(left,y+39*u),19,hp_color)
		var track:=Rect2(left,y+46*u,90*u,6*u)
		draw_rect(track,Color("263b4a"))
		draw_rect(Rect2(track.position,Vector2(track.size.x*hp/100.0,track.size.y)),hp_color)
		var shield:=float(state.get("shield",0))
		if shield>0:txt("SHIELD %.1fs"%shield,Vector2(left,y+67*u),11,Color("86dcff"))
		else:txt("ARENA",Vector2(left,y+67*u),11,Color("a1b5c2"))
		txt("TIME",Vector2(center,y+17*u),11,Color("9eb7c5"),1)
		txt(str(state.get("time","--:--")),Vector2(center,y+43*u),25,Color("fff1cd"),1)
		txt(str(state.get("rank","RANK —")),Vector2(center,y+65*u),12,Color("91dce4"),1)
		txt("SCORE",Vector2(right,y+17*u),11,Color("9eb7c5"),2)
		txt(str(state.get("score",0)),Vector2(right,y+40*u),22,Color("fff1cd"),2)
		txt("%d km/h · %d FPS"%[int(state.get("speed",0)),int(state.get("fps",0))],Vector2(right,y+65*u),11,Color("dce6ee"),2)
		var scores:=standings_rect()
		card(scores)
		txt("STANDINGS "+("−" if expanded_scores else "+"),Vector2(scores.position.x+8*u,scores.position.y+18*u),11,Color("91dce4"))
		var rows:Array=state.get("rows",[])
		for i in mini(rows.size(),8 if expanded_scores else 3):
			var row:Dictionary=rows[i]
			var row_y:=scores.position.y+(39+float(i)*(24 if expanded_scores else 21))*u
			var color:=Color("8ee5e9") if row.mine else Color("dce6ee")
			var name_in:=str(row.name).left(12 if expanded_scores else 10)
			txt("%d %s"%[i+1,name_in],Vector2(scores.position.x+8*u,row_y),12,color)
			txt(str(row.score),Vector2(scores.end.x-8*u,row_y),13,color,2)
		var mid:=middle_rect()
		card(mid)
		txt(str(state.get("weapon","NO WEAPON")).left(14),Vector2(mid.get_center().x,mid.position.y+19*u),12,Color(str(state.get("weapon_color","8ee5e9"))),1)
		txt(str(state.get("ammo","FIND LOOT")),Vector2(mid.get_center().x,mid.position.y+39*u),11,Color("e6edf5"),1)
		draw_line(Vector2(mid.position.x+8*u,mid.position.y+48*u),Vector2(mid.end.x-8*u,mid.position.y+48*u),Color("344d5a"),1)
		var nav_dir:=str(marker.get("direction","NO LOOT"))
		txt(nav_dir,Vector2(mid.get_center().x,mid.position.y+69*u),11,Color("f6ce7e"),1)
		if marker.has("distance"):txt("%d m"%roundi(float(marker.distance)),Vector2(mid.get_center().x,mid.position.y+88*u),13,Color("f6ce7e"),1)
		if bool(marker.get("projected",false)):
			var p:Vector2=marker.point
			var r:=8*u
			var points:=PackedVector2Array([p+Vector2(0,-r),p+Vector2(r,0),p+Vector2(0,r),p+Vector2(-r,0),p+Vector2(0,-r)])
			draw_polyline(points,Color("ffdc85"),2.2*u,true)
			if bool(marker.get("clamped",false)):
				var aim:Vector2=marker.get("aim",Vector2.ZERO)
				draw_line(p,p+aim.normalized()*16*u,Color("ffdc85"),2.0*u,true)
			txt("%d m"%roundi(float(marker.distance)),p+Vector2(0,22*u if bool(marker.get("clamped",false)) else -12*u),12,Color("fff0b5"),1)
		var event:=str(state.get("event",""))
		if not event.is_empty():
			var event_rect:=Rect2(size.x*0.12,size.y*0.32,size.x*0.76,44*u)
			card(event_rect,Color(0.04,0.06,0.08,0.80))
			txt(event.left(33),Vector2(event_rect.get_center().x,event_rect.position.y+27*u),15,Color("ffe0a1"),1)


var local_id:=""
var city:City
var camera:Camera
var dry_fx:DryFX
var actors:Dictionary={}
var crates:Dictionary={}
var projectiles:Dictionary={}
var arena_effects:Dictionary={}
var weapon_audio:WeaponAudio
var impacts:Array[Dictionary]=[]
var snapshot:Dictionary={}
var pending_snapshot:Dictionary={}
var world_built:=false
var configured_local:=""
var old_unbounded:=false
var last_camera_alive:=false
var camera_initialized:=false
var hud:CanvasLayer
var radar:ArenaRadar
var health_label:Label
var health_bar:ProgressBar
var status_label:Label
var time_label:Label
var rank_label:Label
var score_label:Label
var weapon_label:Label
var ammo_label:Label
var speed_label:Label
var fps_label:Label
var event_label:Label
var controls_label:Label
var scoreboard:VBoxContainer
var scoreboard_rows:Array[Label]=[]
var cached_score:=""
var last_local_health:=100
var mesh_cache:Dictionary={}
var touch_overlay:TouchOverlay
var touch_mode:=false
var touch_actions:Dictionary={}
var touch_fingers:Dictionary={}
var touch_zones:Dictionary={}
var hud_screen:Control
var hud_compact:=false
var health_panel:VBoxContainer
var timer_panel:VBoxContainer
var score_panel:VBoxContainer
var radar_panel:VBoxContainer
var weapon_panel:VBoxContainer
var speed_panel:VBoxContainer
var portrait_hud:PortraitHUD
var portrait_radar:ArenaRadar
var portrait_mode:=false
var portrait_camera_active:=false
var last_touch_size:=Vector2.ZERO

func setup(id:String)->void:
	local_id=id
	configured_local=""
	clear_touch()
	camera_initialized=false
	if world_built:
		configure_local_effects()
		update_hud()

func _ready()->void:
	old_unbounded=Block.unbounded
	Block.unbounded=true
	city=City.new()
	city.road_only=true
	city.plain_asphalt=true
	city.expanded=false
	add_child(city)
	camera=Camera.new()
	camera.far=480.0
	add_child(camera)
	camera.make_current()
	dry_fx=DryFX.new()
	add_child(dry_fx)
	weapon_audio=WeaponAudio.new()
	add_child(weapon_audio)
	build_hud()
	touch_mode=DisplayServer.is_touchscreen_available() or (OS.has_feature("web") and get_viewport().get_visible_rect().size.x<950.0)
	get_viewport().size_changed.connect(refresh_layout)
	refresh_layout()
	world_built=true
	var initial:=Car.new()
	initial.sport=true;initial.district=true
	initial.heading=PI
	camera.follow(initial,false,1.0,99.0,true,false,0,0)
	if not pending_snapshot.is_empty():
		var data:=pending_snapshot
		pending_snapshot={}
		apply_snapshot(data)

func _exit_tree()->void:
	if world_built:Block.unbounded=old_unbounded

# Screen-relative touch buttons; input event positions use viewport
# coordinates. Finger indices carry independent actions, including overlap
# in time (e.g. throttle + steer + fire). No mouse-emulation input needed.
static func touch_layout(view_size:Vector2)->Dictionary:
	var short:=minf(view_size.x,view_size.y)
	if view_size.y>view_size.x:
		# Four bottom columns, two right-side upper controls; center road
		# stays clear. Distinct finger zones also fit small portrait phones.
		var margin:=maxf(8.0,view_size.x*0.030)
		var gap:=maxf(6.0,view_size.x*0.023)
		var side:=maxf(26.0,minf((view_size.x-2.0*margin-3.0*gap)/4.0,view_size.y*0.125))
		var y:=view_size.y-margin-side
		var right:=view_size.x-margin-side
		var inner:=right-side-gap
		return {"left":Rect2(margin,y,side,side),"right":Rect2(margin+side+gap,y,side,side),
			"throttle":Rect2(right,y-side-gap,side,side),"brake":Rect2(right,y,side,side),
			"fire":Rect2(inner,y-side-gap,side,side),"drift":Rect2(inner,y,side,side)}
	var side:=maxf(26.0,minf(short*0.205,view_size.x*0.218))
	var margin:=maxf(5.0,short*0.035)
	var gap:=side*0.12
	var y:=view_size.y-margin-side
	var right:=view_size.x-margin-side
	var inner:=right-side-gap
	return {"left":Rect2(margin,y,side,side),"right":Rect2(margin+side+gap,y,side,side),
		"throttle":Rect2(right,y-side-gap,side,side),"brake":Rect2(right,y,side,side),
		"fire":Rect2(inner,y-side-gap,side,side),"drift":Rect2(inner,y,side,side)}

func touch_action_at(p:Vector2)->String:
	for action in touch_zones:
		var rect:Rect2=touch_zones[action]
		if rect.has_point(p):return str(action)
	return ""

func touch_press(index:int,p:Vector2,pressed:bool)->void:
	if pressed:
		touch_fingers[index]=true
		var action:=touch_action_at(p)
		if action.is_empty():touch_actions.erase(index)
		else:touch_actions[index]=action
	else:
		touch_fingers.erase(index)
		touch_actions.erase(index)
	refresh_touch_overlay()

func touch_drag(index:int,p:Vector2)->void:
	if not touch_fingers.has(index):return
	var action:=touch_action_at(p)
	if action.is_empty():touch_actions.erase(index)
	else:touch_actions[index]=action
	refresh_touch_overlay()

func touch_state()->Dictionary:
	var flags:Dictionary={}
	for action in touch_actions.values():flags[action]=true
	return {"throttle":float(flags.has("throttle"))-float(flags.has("brake")),
		"turn":float(flags.has("right"))-float(flags.has("left")),"drift":flags.has("drift"),"fire":flags.has("fire")}

func clear_touch()->void:
	touch_actions.clear();touch_fingers.clear()
	refresh_touch_overlay()

func refresh_touch_overlay()->void:
	if not is_instance_valid(touch_overlay):return
	var flags:Dictionary={}
	for action in touch_actions.values():flags[action]=true
	touch_overlay.visible=touch_mode and not bool(snapshot.get("round_over",false))
	touch_overlay.refresh(touch_zones,flags)

func _input(event:InputEvent)->void:
	if event is InputEventScreenTouch:
		if not touch_mode:
			touch_mode=true
			refresh_layout()
		if event.pressed and portrait_mode and is_instance_valid(portrait_hud) and portrait_hud.standings_rect().has_point(event.position):
			portrait_hud.expanded_scores=not portrait_hud.expanded_scores
			portrait_hud.queue_redraw();get_viewport().set_input_as_handled();return
		touch_press(event.index,event.position,event.pressed and not event.canceled)
		if touch_actions.has(event.index) or not event.pressed:get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if not touch_mode:return
		touch_drag(event.index,event.position)
		if touch_fingers.has(event.index):get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and touch_mode and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and portrait_mode and is_instance_valid(portrait_hud) and portrait_hud.standings_rect().has_point(event.position):
			portrait_hud.expanded_scores=not portrait_hud.expanded_scores
			portrait_hud.queue_redraw();get_viewport().set_input_as_handled();return
		if event.pressed and not touch_action_at(event.position).is_empty():
			touch_press(-999,event.position,true)
			get_viewport().set_input_as_handled()
		elif not event.pressed and touch_fingers.has(-999):
			touch_press(-999,event.position,false)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and touch_mode and touch_fingers.has(-999):
		touch_drag(-999,event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_T:
		touch_mode=not touch_mode
		clear_touch()
		refresh_layout()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:clear_touch()

func held(key:Key,arrow:Key)->float:
	return 1.0 if Input.is_physical_key_pressed(key) or Input.is_key_pressed(arrow) else 0.0

func _physics_process(dt:float)->void:
	var mine:Dictionary=actors.get(local_id,{})
	var enabled:=not mine.is_empty() and bool(mine.alive) and bool(snapshot.get("started",false)) and not bool(snapshot.get("round_over",false))
	var throttle:=held(KEY_W,KEY_UP)-held(KEY_S,KEY_DOWN) if enabled else 0.0
	var turn:=held(KEY_D,KEY_RIGHT)-held(KEY_A,KEY_LEFT) if enabled else 0.0
	var touch:=touch_state()
	if enabled:
		throttle=clampf(throttle+float(touch.throttle),-1.0,1.0)
		turn=clampf(turn+float(touch.turn),-1.0,1.0)
	var drift:=enabled and (Input.is_key_pressed(KEY_SHIFT) or bool(touch.drift))
	var fire:=enabled and (Input.is_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_F) or bool(touch.fire) or (not touch_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)))
	input_changed.emit(throttle,turn,drift,fire)
	if not mine.is_empty() and is_instance_valid(dry_fx):
		var car:Car=mine.car
		dry_fx.tick_sample(car.position,car.heading,car.velocity,car.rear_slip_energy,dt,enabled)
	elif is_instance_valid(dry_fx):
		dry_fx.tick_sample(Vector2.ZERO,0.0,Vector2.ZERO,0.0,dt,false)

func create_actor(id:String,state:Dictionary)->Dictionary:
	var model:=Coupe.new()
	model.name="ArenaCar"
	add_child(model)
	model.build(false)
	model.enable_dry_art()
	model.cargo.hide()
	for finish in model.finishes.values():
		if finish is ShaderMaterial and finish.shader==model.PAINT:
			finish.set_shader_parameter("daylight",true)
	var label:=Label3D.new()
	label.name="PlayerTag"
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=48
	label.pixel_size=0.0065
	label.outline_size=9
	label.modulate=Color("f3f7fb")
	label.position=Vector3(0,1.92,0)
	model.add_child(label)
	var shield:=MeshInstance3D.new()
	shield.name="ShieldHalo"
	var ring:=TorusMesh.new()
	ring.inner_radius=1.43;ring.outer_radius=1.48
	ring.rings=24;ring.ring_segments=8
	shield.mesh=ring
	shield.material_override=paint(Color("7ae8ff"),0.8,0.1)
	shield.position.y=0.14
	shield.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield.hide()
	model.add_child(shield)
	var car:=Car.new()
	car.sport=true;car.district=true;car.arcade_dry_fx=true
	var position:=Vector2(float(state.get("x",0.0)),float(state.get("z",0.0)))
	car.position=position;car.heading=float(state.get("heading",0.0))
	var module:=WeaponFX.mount("none")
	model.add_child(module)
	var actor:Dictionary={"module":module,"equip":"none","model":model,"label":label,"shield":shield,"car":car,"target":position,"heading":car.heading,"alive":false,"health":100,"state":{}}
	actors[id]=actor
	return actor

func configure_local_effects()->void:
	if local_id==configured_local or not actors.has(local_id):return
	var actor:Dictionary=actors[local_id]
	var model:Coupe=actor.model
	dry_fx.configure_from_wheels(model.wheels)
	dry_fx.reset()
	configured_local=local_id

func apply_snapshot(data:Dictionary)->void:
	if not world_built:
		pending_snapshot=data.duplicate(true)
		return
	snapshot=data.duplicate(true)
	if bool(data.get("round_over",false)):clear_touch()
	var seen:Dictionary={}
	for item in data.get("players",[]):
		if not item is Dictionary:continue
		var id:=str(item.get("id",""))
		if id.is_empty() or seen.has(id):continue
		seen[id]=true
		var newly_added:=not actors.has(id)
		var actor:Dictionary=create_actor(id,item) if newly_added else actors[id]
		var car:Car=actor.car
		var p:=Vector2(float(item.get("x",0.0)),float(item.get("z",0.0)))
		var new_heading:=float(item.get("heading",0.0))
		var alive:=bool(item.get("alive",false))
		var was_alive:=bool(actor.alive)
		var health:=clampi(int(item.get("health",100)),0,100)
		# Health loss is actual server evidence for the non-gory pulse hit.
		if not newly_added and was_alive and health<int(actor.health):
			spawn_impact(Vector3(car.position.x,0.85,car.position.y),not alive)
			if id==local_id:weapon_audio.play_cue("hit")
		if id==local_id and was_alive and not alive:clear_touch()
		if newly_added or (alive and not was_alive) or car.position.distance_to(p)>18.0:
			car.position=p;car.heading=new_heading
			if id==local_id:
				camera_initialized=false
				dry_fx.reset()
		var equip:=str(item.get("weapon","none"))
		var ammo:=int(item.get("ammo",0))
		var old_ammo:=int(actor.state.get("ammo",0))
		var old_equip:=str(actor.equip)
		if id==local_id and not newly_added and was_alive and alive:
			if equip!="none" and (equip!=old_equip or ammo>old_ammo):
				weapon_audio.play_cue("pickup")
			elif old_ammo>ammo:
				weapon_audio.play_cue("fire")
			elif float(item.get("shield",0.0))>float(actor.state.get("shield",0.0))+0.25 or float(item.get("turbo",0.0))>float(actor.state.get("turbo",0.0))+0.25:
				weapon_audio.play_cue("pickup")
		if equip!=old_equip:
			actor.module.free()
			var module:=WeaponFX.mount(equip)
			actor.model.add_child(module)
			actor.module=module;actor.equip=equip
		actor.target=p;actor.heading=new_heading;actor.alive=alive;actor.health=health
		actor.state=item.duplicate(true)
		car.velocity=Vector2(float(item.get("vx",0.0)),float(item.get("vz",0.0)))
		car.steering=clampf(float(item.get("steering",0.0)),-1.0,1.0)
		car.rear_slip_energy=clampf(float(item.get("slip",0.0)),0.0,1.0)
		car.sliding=car.rear_slip_energy>0.09 and car.velocity.length()>5.0
		car.braking=bool(item.get("braking",false))
		car.wheel_spin_ratio=1.0+0.25*car.rear_slip_energy
		car.damage=0.0 # combat HP is not fabricated mechanical deformation
		actor.model.visible=alive
		if newly_added or alive!=was_alive:actor.model.sync(car,0.0)
		actor.label.text=display_name(item)
		actor.label.visible=id!=local_id and alive
		actor.label.modulate=Color("f4f8fb") if health>35 else Color("ffb1a0")
		actor.shield.visible=alive and (float(item.get("shield",0.0))>0.0 or float(item.get("invulnerable",0.0))>0.0 or float(item.get("frozen",0.0))>0.0 or float(item.get("turbo",0.0))>0.0)
		if actor.shield.visible:
			actor.shield.material_override=WeaponFX.mat(WeaponFX.color("freeze" if float(item.get("frozen",0))>0.0 else "turbo" if float(item.get("turbo",0))>0.0 else "invulnerability" if float(item.get("invulnerable",0))>0.0 else "shield"),1.3)
	for id in actors.keys():
		if seen.has(id):continue
		var old:Dictionary=actors[id]
		remove_child(old.model);old.model.queue_free();actors.erase(id)
		if id==local_id:
			configured_local=""
			dry_fx.reset()
			camera_initialized=false
	configure_local_effects()
	apply_crates(data.get("crates",[]))
	apply_projectiles(data.get("projectiles",[]))
	apply_weapon_effects(data.get("effects",[]))
	update_hud()
	update_camera(1.0 if not camera_initialized else 0.0)

func paint(color:Color,emission:=0.0,metal:=0.0)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=0.45
	mat.metallic=metal
	if emission>0.0:
		mat.emission_enabled=true;mat.emission=color;mat.emission_energy_multiplier=emission
	return mat

func box(parent:Node3D,name_in:String,at:Vector3,size_in:Vector3,mat:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.name=name_in
	var key:=str(size_in)
	if not mesh_cache.has(key):
		var mesh:=BoxMesh.new();mesh.size=size_in;mesh_cache[key]=mesh
	n.mesh=mesh_cache[key]
	n.material_override=mat
	n.position=at
	parent.add_child(n)
	return n

func color_for(kind:String)->Color:
	return WeaponFX.color(kind)

func create_crate(kind:String)->Node3D:
	# Tall, saturated pickup with a large floating question mark and ground ring.
	# Shared simple meshes/light materials keep 24 visible crates inexpensive.
	var node:=Node3D.new()
	node.name="LootCrate"
	add_child(node)
	var tint:=color_for(kind)
	WeaponFX.cube(node,Vector3(0,0.86,0),Vector3(1.65,1.52,1.65),Color("213548"),0.20)
	for y in [0.14,1.57]:
		WeaponFX.cube(node,Vector3(0,y,0),Vector3(1.78,0.19,1.78),tint,1.2)
	var lid:=WeaponFX.cube(node,Vector3(0,1.71,0),Vector3(0.67,0.07,0.67),tint.lightened(0.32),2.1)
	lid.rotation.y=PI/4.0
	WeaponFX.ring(node,Vector3(0,0.05,0),1.24,tint,0.10)
	var label:=Label3D.new()
	label.text="?" if kind=="mystery" else str(WeaponFX.info(kind)[0]).left(12)
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=72 if kind=="mystery" else 38
	label.pixel_size=0.013
	label.outline_size=12
	label.position.y=2.17
	label.modulate=tint.lightened(0.35)
	node.add_child(label)
	return node

func apply_crates(items:Array)->void:
	var seen:Dictionary={}
	for item in items:
		if not item is Dictionary:continue
		var id:=str(item.get("id",""))
		if id.is_empty() or seen.has(id):continue
		seen[id]=true
		var kind:=str(item.get("kind","pulse"))
		if crates.has(id) and crates[id].kind!=kind:
			var old:Node3D=crates[id].node
			remove_child(old);old.queue_free();crates.erase(id)
		if not crates.has(id):
			crates[id]={"node":create_crate(kind),"kind":kind}
		var entry:Dictionary=crates[id]
		entry.node.position=Vector3(float(item.get("x",0.0)),0,float(item.get("z",0.0)))
		entry.node.visible=bool(item.get("available",false))
	for id in crates.keys():
		if seen.has(id):continue
		var old:Node3D=crates[id].node
		remove_child(old);old.queue_free();crates.erase(id)

func create_projectile(kind:String)->Node3D:
	var node:=WeaponFX.projectile(kind)
	add_child(node)
	return node

func apply_projectiles(items:Array)->void:
	var seen:Dictionary={}
	for item in items:
		if not item is Dictionary:continue
		var id:=str(item.get("id",""))
		if id.is_empty() or seen.has(id):continue
		seen[id]=true
		var kind:=str(item.get("kind","pulse"))
		var base_height:=0.18 if kind in ["mine","decoy","snare"] else 0.76
		var p:=Vector3(float(item.get("x",0.0)),base_height+maxf(0.0,float(item.get("height",0.0))),float(item.get("z",0.0)))
		var heading:=float(item.get("heading",0.0))
		if not projectiles.has(id):
			var node:=create_projectile(str(item.get("kind","pulse")))
			node.position=p;node.rotation.y=-heading
			projectiles[id]={"node":node,"target":p,"heading":heading}
		var entry:Dictionary=projectiles[id]
		entry.target=p
		entry.heading=heading
	for id in projectiles.keys():
		if seen.has(id):continue
		var old:Node3D=projectiles[id].node
		remove_child(old);old.queue_free();projectiles.erase(id)

func apply_weapon_effects(items:Array)->void:
	var seen:Dictionary={}
	for item in items:
		if not item is Dictionary:continue
		var id:=str(item.get("id",""))
		if id.is_empty() or seen.has(id):continue
		seen[id]=true
		if arena_effects.has(id):continue
		var kind:=str(item.get("kind","burst"))
		var origin:=Vector3(float(item.get("x",0.0)),0.84 if kind=="beam" else 0.06,float(item.get("z",0.0)))
		var endpoint:=Vector3(float(item.get("end_x",0.0))-origin.x,0,float(item.get("end_z",0.0))-origin.z)
		var node:=WeaponFX.effect(kind,float(item.get("radius",2.0)),endpoint)
		node.position=origin
		add_child(node)
		arena_effects[id]=node
	for id in arena_effects.keys():
		if seen.has(id):continue
		var node:Node3D=arena_effects[id]
		node.queue_free()
		arena_effects.erase(id)

func spawn_impact(at:Vector3,large:bool)->void:
	if impacts.size()>=24:
		var old:Dictionary=impacts.pop_front()
		remove_child(old.node);old.node.queue_free()
	var node:=Node3D.new();node.name="ConfirmedPulseImpact";node.position=at
	add_child(node)
	var mat:=paint(Color("fff0b1") if large else Color("8ee8ff"),2.6)
	var ring:=MeshInstance3D.new()
	var mesh:=TorusMesh.new()
	mesh.inner_radius=0.68;mesh.outer_radius=0.77;mesh.rings=16;mesh.ring_segments=6
	ring.mesh=mesh;ring.material_override=mat
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring)
	for i in 6:
		var angle:=float(i)*TAU/6.0
		var shard:=box(node,"EnergySpark",Vector3(cos(angle)*0.58,0.08,sin(angle)*0.58),Vector3(0.22,0.07,0.07),mat)
		shard.rotation.y=-angle
		shard.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale=Vector3.ONE*0.35
	impacts.append({"node":node,"age":0.0,"life":0.37 if large else 0.25})

func _process(dt:float)->void:
	if not world_built:return
	var t:=1.0-exp(-maxf(0.0,dt)*14.0)
	var pulse:=0.5+0.5*sin(Time.get_ticks_msec()*0.012)
	for id in actors:
		var actor:Dictionary=actors[id]
		var car:Car=actor.car
		var smoothing:=1.0-exp(-maxf(0.0,dt)*23.0) if id==local_id else t
		car.position=car.position.lerp(actor.target,smoothing)
		car.heading=lerp_angle(car.heading,actor.heading,smoothing)
		actor.model.sync(car,pulse)
	for entry in projectiles.values():
		entry.node.position=entry.node.position.lerp(entry.target,1.0-exp(-maxf(0.0,dt)*32.0))
		entry.node.rotation.y=lerp_angle(entry.node.rotation.y,-float(entry.heading),t)
	for i in range(impacts.size()-1,-1,-1):
		var effect:Dictionary=impacts[i]
		effect.age+=dt
		if effect.age>=effect.life:
			remove_child(effect.node);effect.node.queue_free();impacts.remove_at(i)
		else:
			var f:=float(effect.age)/float(effect.life)
			effect.node.scale=Vector3.ONE*lerpf(0.35,1.7,f)
			effect.node.position.y+=dt*0.36
	update_camera(1.0-exp(-dt*9.0))
	if portrait_mode and is_instance_valid(portrait_hud):
		portrait_hud.update_marker(loot_navigation())

func update_camera(blend:float)->void:
	if not world_built or not actors.has(local_id):return
	var actor:Dictionary=actors[local_id]
	var car:Car=actor.car
	if blend<=0.0 and camera_initialized:return
	if not camera_initialized:
		camera.heading=car.heading
		blend=1.0
		camera_initialized=true
	if portrait_mode:
		portrait_camera(car,blend)
	else:camera.follow(car,false,blend,99.0,false,false,0,2)
	city.surface.position=Vector3(car.position.x,0,car.position.y)

func portrait_camera(car:Car,blend:float)->void:
	# Horizontal FOV retained in a tall viewport: real source model
	# fills the lower-middle, the raised boom pitches toward the asphalt,
	# and the horizon stays above the play area rather than center-screen.
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.near=0.08
	var pace:=smoothstep(1.0,car.speed_limit(),car.velocity.length())
	var direction:=car.forward()
	if car.velocity.dot(direction)>3.0:direction=direction.lerp(car.velocity.normalized(),0.32).normalized()
	camera.heading=lerp_angle(camera.heading,direction.angle(),blend)
	var ahead:=Vector2.from_angle(camera.heading)
	var axis:=Vector3(ahead.x,0.0,ahead.y)
	var anchor:=Vector3(car.position.x,0.0,car.position.y)
	camera.fov=49.0+pace*4.0
	camera.arm=5.20+pace*0.48
	camera.position=anchor-axis*camera.arm+Vector3.UP*(3.65+pace*0.28)
	var view:=get_viewport().get_visible_rect().size
	var compact_height:=clampf(2.16-view.y/maxf(1.0,view.x),0.0,0.45)
	var look_ahead:=maxf(0.65,2.1+pace*1.15-compact_height*7.1)
	var look:=anchor+axis*look_ahead+Vector3.UP*0.38
	camera.safe_look(look,axis)

# Direction and on-screen point for nearest available authoritative loot.
# No marker is fabricated for an unavailable crate or absent local player.
func loot_navigation()->Dictionary:
	if not actors.has(local_id):return {}
	var actor:Dictionary=actors[local_id]
	if not bool(actor.alive):return {}
	var car:Car=actor.car
	var closest:Dictionary={}
	var best:=INF
	var best_cost:=INF
	for item in snapshot.get("crates",[]):
		if not bool(item.get("available",false)):continue
		var p:=Vector2(float(item.get("x",0.0)),float(item.get("z",0.0)))
		var d:=car.position.distance_to(p)
		# Prefer a nearby box in the car's forward hemisphere; a slightly
		# closer cache behind should not send the player away from the
		# actual bright pickup straight ahead. Farther options still compete.
		var alignment:=car.forward().dot((p-car.position).normalized()) if d>0.1 else 1.0
		var cost:=d*(1.0+0.55*maxf(0.0,-alignment)+0.15*(1.0-alignment))
		if cost<best_cost:best_cost=cost;best=d;closest=item
	if closest.is_empty():return {}
	var p:=Vector2(float(closest.x),float(closest.z))
	var delta:=p-car.position
	var angle:=car.forward().angle_to(delta.normalized()) if best>0.1 else 0.0
	var direction:="LOOT AHEAD" if absf(angle)<0.48 else ("LOOT BEHIND" if absf(angle)>2.48 else ("LOOT RIGHT" if angle>0.0 else "LOOT LEFT"))
	var result:Dictionary={"direction":direction,"distance":best,"id":str(closest.id),"kind":str(closest.get("kind","pulse")),"projected":false}
	if is_instance_valid(camera):
		var world:=Vector3(p.x,1.66,p.y)
		if not camera.is_position_behind(world):
			var point:=camera.unproject_position(world)
			var view:=get_viewport().get_visible_rect().size
			var top:=222.0*clampf(view.x/390.0,0.78,1.4)
			var bottom:float=touch_zones.get("fire",Rect2(Vector2(0,view.y),Vector2.ZERO)).position.y-12.0
			if bottom>top+24.0:
				var safe:=Vector2(clampf(point.x,21.0,view.x-21.0),clampf(point.y,top+10.0,bottom-9.0))
				result.projected=true;result.point=safe
				result.clamped=safe.distance_to(point)>0.5
				result.aim=(point-safe).limit_length(1.0)
	return result

func display_name(item:Dictionary)->String:
	var label:=str(item.get("name",item.get("id","Driver"))).strip_edges().replace("\n"," ")
	if label.is_empty():label="Driver"
	return label.left(22)

func panel(parent:Control,anchor:Vector2,rect:Rect2)->VBoxContainer:
	var holder:=PanelContainer.new()
	holder.anchor_left=anchor.x;holder.anchor_right=anchor.x
	holder.anchor_top=anchor.y;holder.anchor_bottom=anchor.y
	holder.offset_left=rect.position.x;holder.offset_top=rect.position.y
	holder.offset_right=rect.end.x;holder.offset_bottom=rect.end.y
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.022,0.036,0.054,0.87)
	style.border_color=Color(0.35,0.52,0.61,0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left=15;style.content_margin_right=15
	style.content_margin_top=12;style.content_margin_bottom=12
	holder.add_theme_stylebox_override("panel",style)
	parent.add_child(holder)
	var box_in:=VBoxContainer.new()
	box_in.add_theme_constant_override("separation",5)
	box_in.mouse_filter=Control.MOUSE_FILTER_IGNORE
	holder.add_child(box_in)
	return box_in

func text_label(parent:Control,txt:String,size_in:int,color:=Color("e9f1f7"),center:=false)->Label:
	var label:=Label.new()
	label.text=txt
	label.add_theme_font_size_override("font_size",size_in)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if center:label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func build_hud()->void:
	hud=CanvasLayer.new();hud.layer=5;add_child(hud)
	hud_screen=Control.new();hud_screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT);hud_screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_screen)
	var screen:=hud_screen
	var top_left:=panel(screen,Vector2.ZERO,Rect2(24,24,320,152))
	health_panel=top_left
	text_label(top_left,"HEIST DRIFT  /  ARENA",18,Color("91dce4"))
	health_label=text_label(top_left,"HP  —",27)
	health_bar=ProgressBar.new();health_bar.min_value=0;health_bar.max_value=100;health_bar.show_percentage=false;health_bar.custom_minimum_size=Vector2(0,13)
	var bar_back:=StyleBoxFlat.new();bar_back.bg_color=Color("263547");bar_back.set_corner_radius_all(4)
	var fill:=StyleBoxFlat.new();fill.bg_color=Color("48c8b8");fill.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("background",bar_back);health_bar.add_theme_stylebox_override("fill",fill);top_left.add_child(health_bar)
	status_label=text_label(top_left,"Waiting for server",18,Color("9cafc0"))
	var time_box:=panel(screen,Vector2(0.5,0),Rect2(-174,24,348,102))
	timer_panel=time_box
	text_label(time_box,"ROUND TIMER",17,Color("9cafc0"),true)
	time_label=text_label(time_box,"--:--",40,Color("fff0ce"),true)
	event_label=text_label(time_box,"",17,Color("f6cc8e"),true)
	var scores:=panel(screen,Vector2(1,0),Rect2(-365,24,341,410))
	score_panel=scores
	text_label(scores,"LIVE STANDINGS",22,Color("91dce4"))
	rank_label=text_label(scores,"Rank —",18,Color("e1c98d"))
	scoreboard=VBoxContainer.new();scoreboard.add_theme_constant_override("separation",5);scores.add_child(scoreboard)
	for i in 8:
		scoreboard_rows.append(text_label(scoreboard,"",18))
	var radar_box:=panel(screen,Vector2(0,1),Rect2(24,-300,250,276))
	radar_panel=radar_box
	text_label(radar_box,"ARENA RADAR",17,Color("93acba"),true)
	radar=ArenaRadar.new();radar.custom_minimum_size=Vector2(220,220);radar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	radar_box.add_child(radar)
	var bottom:=panel(screen,Vector2(0.5,1),Rect2(-268,-148,536,124))
	weapon_panel=bottom
	weapon_label=text_label(bottom,"NO WEAPON",20,Color("91dce4"),true)
	ammo_label=text_label(bottom,"Collect a colored loot crate",22,Color("e9f1f7"),true)
	controls_label=text_label(bottom,"WASD/Arrows  DRIVE     SHIFT  DRIFT     SPACE/F/CLICK  FIRE    T  TOUCH",16,Color("a8b8c7"),true)
	var right:=panel(screen,Vector2(1,1),Rect2(-286,-150,262,126))
	speed_panel=right
	speed_label=text_label(right,"0  KM/H",32,Color("eaf7ff"),true)
	score_label=text_label(right,"SCORE  0",25,Color("e1c98d"),true)
	fps_label=text_label(right,"",15,Color("9cafc0"),true)
	portrait_hud=PortraitHUD.new()
	portrait_hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(portrait_hud)
	portrait_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait_radar=ArenaRadar.new()
	portrait_radar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	portrait_hud.add_child(portrait_radar)
	portrait_hud.hide()
	touch_overlay=TouchOverlay.new()
	touch_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(touch_overlay)
	touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	update_hud()

func place_panel(contents:VBoxContainer,anchor:Vector2,rect:Rect2)->void:
	var holder:Control=contents.get_parent()
	holder.anchor_left=anchor.x;holder.anchor_right=anchor.x
	holder.anchor_top=anchor.y;holder.anchor_bottom=anchor.y
	holder.offset_left=rect.position.x;holder.offset_top=rect.position.y
	holder.offset_right=rect.end.x;holder.offset_bottom=rect.end.y

func refresh_layout()->void:
	if not is_instance_valid(hud_screen):return
	var view:=get_viewport().get_visible_rect().size
	if view.x<1.0 or view.y<1.0:return
	var portrait:=view.y>view.x
	if portrait_mode!=portrait:
		camera_initialized=false
	portrait_mode=portrait
	if portrait and not touch_mode:
		touch_mode=true
	if last_touch_size.distance_to(view)>1.0:
		clear_touch()
	last_touch_size=view
	hud_screen.visible=not portrait
	portrait_hud.visible=portrait
	if is_instance_valid(camera):
		camera.keep_aspect=Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
		camera.close_car_view=true
	if portrait:
		var radar_area:=portrait_hud.radar_rect()
		portrait_radar.position=radar_area.position
		portrait_radar.size=radar_area.size
		touch_zones=touch_layout(view)
		refresh_touch_overlay()
		update_hud()
		if world_built:update_camera(1.0)
		return
	hud_compact=touch_mode or view.x<1100.0
	var factor:float
	if hud_compact:
		factor=view.x/(760.0 if portrait else 1200.0)
	else:factor=minf(1.0,minf(view.x/1600.0,view.y/900.0))
	hud_screen.scale=Vector2.ONE*factor
	hud_screen.size=view/maxf(0.001,factor)
	if hud_compact:
		place_panel(health_panel,Vector2.ZERO,Rect2(12,12,235,106))
		place_panel(timer_panel,Vector2(0.5,0),Rect2(-108,12,216,95))
		place_panel(score_panel,Vector2(1,0),Rect2(-260,12,248,245))
		if portrait:
			place_panel(radar_panel,Vector2.ZERO,Rect2(12,185,186,210))
			place_panel(speed_panel,Vector2(0.5,0),Rect2(-105,136,210,94))
			place_panel(weapon_panel,Vector2(0.5,1),Rect2(-210,-485,420,90))
		else:
			place_panel(radar_panel,Vector2(0,1),Rect2(12,-346,168,176))
			place_panel(speed_panel,Vector2(0.5,0),Rect2(-105,140,210,90))
			place_panel(weapon_panel,Vector2(0.5,1),Rect2(-210,-170,420,90))
		radar.custom_minimum_size=Vector2(150,150)
		controls_label.hide()
		for label in scoreboard_rows:label.add_theme_font_size_override("font_size",15)
	else:
		place_panel(health_panel,Vector2.ZERO,Rect2(24,24,320,152))
		place_panel(timer_panel,Vector2(0.5,0),Rect2(-174,24,348,102))
		place_panel(score_panel,Vector2(1,0),Rect2(-365,24,341,410))
		place_panel(radar_panel,Vector2(0,1),Rect2(24,-300,250,276))
		place_panel(weapon_panel,Vector2(0.5,1),Rect2(-268,-148,536,124))
		place_panel(speed_panel,Vector2(1,1),Rect2(-286,-150,262,126))
		radar.custom_minimum_size=Vector2(220,220)
		controls_label.show()
		for label in scoreboard_rows:label.add_theme_font_size_override("font_size",18)
	touch_zones=touch_layout(view)
	refresh_touch_overlay()
	update_hud()

func update_hud()->void:
	if not is_instance_valid(hud):return
	fps_label.text="%d FPS"%Engine.get_frames_per_second()
	var list:Array=snapshot.get("players",[]).duplicate()
	list.sort_custom(func(a,b):
		var ascore:=int(a.get("score",0));var bscore:=int(b.get("score",0))
		if ascore!=bscore:return ascore>bscore
		var deaths_a:=int(a.get("deaths",0));var deaths_b:=int(b.get("deaths",0))
		if deaths_a!=deaths_b:return deaths_a<deaths_b
		var ad:=float(a.get("damage_dealt",0));var bd:=float(b.get("damage_dealt",0))
		if not is_equal_approx(ad,bd):return ad>bd
		return str(a.get("id",""))<str(b.get("id","")))
	var rank:=0
	var winner:=str(snapshot.get("winner",""))
	var winner_name:=winner
	for i in list.size():
		var item:Dictionary=list[i]
		var id:=str(item.get("id",""))
		if id==local_id:rank=i+1
		if id==winner:winner_name=display_name(item)
		if i>=scoreboard_rows.size():continue
		var label:Label=scoreboard_rows[i]
		label.text="%d  %s%s     %d"%[i+1,display_name(item).left(14 if hud_compact else 22),"  • OUT" if not bool(item.get("alive",false)) else ("  • YOU" if id==local_id else ""),int(item.get("score",0))]
		label.modulate=Color("8ee5e9") if id==local_id else Color("c2ced8")
		label.show()
	for i in range(mini(list.size(),scoreboard_rows.size()),scoreboard_rows.size()):scoreboard_rows[i].hide()
	rank_label.text="RANK %s / %d"%[str(rank) if rank>0 else "—",list.size()]
	var remaining:=maxi(0,ceili(float(snapshot.get("time_left",0.0))))
	time_label.text="%02d:%02d"%[remaining/60,remaining%60] if not snapshot.is_empty() else "--:--"
	event_label.text=""
	if not winner.is_empty():event_label.text="WINNER  "+winner_name
	elif bool(snapshot.get("round_over",false)):event_label.text="ROUND COMPLETE"
	elif not bool(snapshot.get("started",false)):event_label.text="WAITING FOR ROUND"
	var mine:Dictionary=actors.get(local_id,{})
	if mine.is_empty():
		health_label.text="HP  —";health_bar.value=0
		status_label.text="Waiting for player data"
		weapon_label.text="NO WEAPON";ammo_label.text="Collect a colored loot crate"
		speed_label.text="0  KM/H";score_label.text="SCORE  0"
	else:
		var item:Dictionary=mine.state
		var car:Car=mine.car
		var hp:=int(mine.health)
		health_label.text="HP  %d / 100"%hp;health_bar.value=hp
		health_label.modulate=Color("ffb3a8") if hp<35 else Color.WHITE
		var shield_time:=maxf(float(item.get("shield",0.0)),float(item.get("invulnerable",0.0)))
		status_label.text="SHIELD  %.1fs"%shield_time if shield_time>0.0 else "ARMED ARENA" if bool(mine.alive) else "RESPAWNING  %.1fs"%maxf(0.0,float(item.get("respawn",0.0)))
		var weapon:=str(item.get("weapon","none"))
		var ammo:=int(item.get("ammo",0))
		weapon_label.text=str(WeaponFX.info(weapon)[0]) if weapon!="none" else "NO WEAPON"
		weapon_label.modulate=WeaponFX.color(weapon)
		ammo_label.text="%d LEFT · %s"%[ammo,str(WeaponFX.info(weapon)[1])] if weapon!="none" else "Drive through a glowing ? box"
		if is_instance_valid(touch_overlay):
			touch_overlay.equipped=weapon;touch_overlay.ammo=ammo;touch_overlay.queue_redraw()
		speed_label.text="%d  KM/H"%roundi(car.velocity.length()*3.6)
		score_label.text="SCORE  %d"%int(item.get("score",0))
		if not bool(mine.alive) and winner.is_empty() and not bool(snapshot.get("round_over",false)):event_label.text="RESPAWNING  %.1fs"%maxf(0.0,float(item.get("respawn",0.0)))
		elif car.position.length()>150.0 and winner.is_empty():event_label.text="ARENA EDGE  •  TURN INWARD"
	radar.update_data(snapshot,local_id)
	if is_instance_valid(portrait_hud):
		var rows:Array=[]
		for item in list:rows.append({"name":display_name(item),"score":int(item.get("score",0)),"mine":str(item.get("id",""))==local_id})
		var mobile:Dictionary={"health":0,"score":0,"speed":0,"fps":Engine.get_frames_per_second(),"shield":0.0,"time":time_label.text,"rank":rank_label.text,"rows":rows,"weapon":"NO WEAPON","ammo":"FIND LOOT","event":event_label.text}
		if not mine.is_empty():
			var item:Dictionary=mine.state
			var car:Car=mine.car
			var weapon:=str(item.get("weapon","none"))
			mobile.health=int(mine.health);mobile.score=int(item.get("score",0));mobile.speed=roundi(car.velocity.length()*3.6)
			mobile.shield=maxf(float(item.get("shield",0.0)),float(item.get("invulnerable",0.0)))
			if weapon!="none":
				mobile.weapon=str(WeaponFX.info(weapon)[0]);mobile.ammo="%d LEFT"%int(item.get("ammo",0))
				mobile.weapon_color=str(WeaponFX.info(weapon)[2])
		portrait_hud.update_state(mobile)
		portrait_hud.update_marker(loot_navigation())
		portrait_radar.update_data(snapshot,local_id)
