extends Node
# Original online FFA controller. Only the host runs ArenaRules. All
# other browsers receive authoritative state via built-in RTC channels.
const Network=preload("res://game/arena_network.gd")
const Rules=preload("res://game/arena_rules.gd")
const ArenaView=preload("res://game/arena_view.gd")
const ACCENT:=Color("ffb05b")
const INK:=Color("12212e")
const MUTED:=Color("afbdca")
const SHARE_URL:="https://hackhash07.github.io/HeistDrift/"
var net:Network
var rules:Rules
var arena:ArenaView
var ui:CanvasLayer
var menu:Control
var panel:PanelContainer
var menu_scroll:ScrollContainer
var menu_margin:MarginContainer
var menu_body:VBoxContainer
var menu_title:Label
var menu_subtitle:Label
var menu_intro:Label
var menu_controls_hint:Label
var menu_platform_hint:Label
var menu_pickup_hint:Label
var option_labels:Array[Label]=[]
var option_rows:Array[HBoxContainer]=[]
var home:VBoxContainer
var room:VBoxContainer
var create_options:VBoxContainer
var join_options:VBoxContainer
var status_label:Label
var room_title:Label
var room_info:Label
var roster:VBoxContainer
var start_button:Button
var leave_button:Button
var again_button:Button
var match_actions:HBoxContainer
var name_field:LineEdit
var code_field:LineEdit
var duration:OptionButton
var cap:OptionButton
var score:OptionButton
var open_button:Button
var share_button:Button
var create_tab:Button
var join_tab:Button
var mode:="create"
var room_data:Dictionary={}
var local_input:Dictionary={"throttle":0.0,"turn":0.0,"drift":false,"fire":false}
var pending_fire:=false
var input_serial:=0
var last_input:Dictionary={}
var send_left:=0.0
var snapshot_left:=0.0
var view_left:=0.0
var epoch:=0
var last_tick:=-1
var countdown:=-1.0
var preparing:=false
var running:=false
var result_sent:=false
var return_requested:=false
var request_busy:=false

func _ready()->void:
	get_tree().auto_accept_quit=true
	if OS.has_feature("web"):
		# Match logical canvas coordinates to CSS pixels (including Retina).
		get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		get_window().content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
		scale_web_window()
	net=Network.new()
	add_child(net)
	net.room_updated.connect(on_room_updated)
	net.connected_player.connect(on_peer_connected)
	net.disconnected_player.connect(on_peer_disconnected)
	net.packet_received.connect(on_packet)
	net.error_changed.connect(on_error)
	build_menu()
	get_viewport().size_changed.connect(resize_menu)
	resize_menu()
	if OS.has_feature("web"):
		var shared:Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''",true)
		if shared is String and shared.length()<=12 and not shared.is_empty():
			code_field.text=shared.to_upper()
			select_mode("join")

func style(color:Color,border:Color=Color.TRANSPARENT,radius:int=12)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=color;s.border_color=border;s.set_border_width_all(1 if border.a>0 else 0)
	s.set_corner_radius_all(radius)
	return s

func text(parent:Node,value:String,n:=18,tint:=Color.WHITE)->Label:
	var l:=Label.new()
	l.text=value
	l.add_theme_font_size_override("font_size",n)
	l.add_theme_color_override("font_color",tint)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func btn(parent:Node,label:String,action:Callable,primary:=false)->Button:
	var b:=Button.new()
	b.text=label
	b.custom_minimum_size=Vector2(0,52)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",18)
	if primary:
		b.add_theme_stylebox_override("normal",style(Color("d16a35")))
		b.add_theme_stylebox_override("hover",style(Color("e58a46")))
		b.add_theme_stylebox_override("pressed",style(Color("a7502b")))
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func field(parent:Node,placeholder:String,maxchars:int)->LineEdit:
	var f:=LineEdit.new()
	f.placeholder_text=placeholder
	f.max_length=maxchars
	f.custom_minimum_size=Vector2(0,50)
	f.add_theme_font_size_override("font_size",19)
	f.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(f)
	return f

func option(parent:Node,label:String,values:Array,selected:int)->OptionButton:
	# One labelled row instead of separate vertical label/control pairs.
	# It keeps Create Room visible on portrait phones without tiny targets.
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	option_rows.append(row)
	var title:=text(row,label,15,MUTED)
	title.custom_minimum_size.x=104
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode=TextServer.AUTOWRAP_OFF
	option_labels.append(title)
	var o:=OptionButton.new()
	o.add_theme_font_size_override("font_size",18)
	o.custom_minimum_size=Vector2(0,48)
	o.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	o.fit_to_longest_item=false
	for v in values:o.add_item(str(v[0]),int(v[1]))
	o.select(selected)
	row.add_child(o)
	return o

func build_menu()->void:
	ui=CanvasLayer.new();ui.layer=30;add_child(ui)
	menu=Control.new();menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui.add_child(menu)
	var bg:=ColorRect.new();bg.color=Color("101923");bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);bg.mouse_filter=Control.MOUSE_FILTER_IGNORE;menu.add_child(bg)
	var scroll:=ScrollContainer.new()
	menu_scroll=scroll
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left=12;scroll.offset_right=-12;scroll.offset_top=10;scroll.offset_bottom=-10
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	menu.add_child(scroll)
	var center:=CenterContainer.new()
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	center.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",style(Color("17242f"),Color("3f4e5b"),16))
	center.add_child(panel)
	var margin:=MarginContainer.new()
	menu_margin=margin
	for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,18)
	panel.add_child(margin)
	var body:=VBoxContainer.new();body.add_theme_constant_override("separation",12);margin.add_child(body)
	menu_body=body
	var title:=text(body,"HEIST DRIFT",34,ACCENT);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu_title=title
	var subtitle:=text(body,"ARENA  /  ONLINE FREE-FOR-ALL",17,Color("e7eef4"));subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu_subtitle=subtitle
	menu_intro=text(body,"Real players. Red supercars. Loot, fire, respawn and score.",17,MUTED)
	home=VBoxContainer.new();home.add_theme_constant_override("separation",9);body.add_child(home)
	var tabs:=HBoxContainer.new();tabs.add_theme_constant_override("separation",8);home.add_child(tabs)
	create_tab=btn(tabs,"CREATE",func():select_mode("create"))
	join_tab=btn(tabs,"JOIN",func():select_mode("join"))
	text(home,"Driver name",15,MUTED);name_field=field(home,"Choose a nickname",22);name_field.text="Driver"+str(randi_range(100,999))
	create_options=VBoxContainer.new();create_options.add_theme_constant_override("separation",8);home.add_child(create_options)
	duration=option(create_options,"Round time",[["1 minute",60],["2 minutes",120],["3 minutes",180],["5 minutes",300]],2)
	cap=option(create_options,"Player limit",[["2 players",2],["4 players",4],["6 players",6],["8 players",8]],3)
	score=option(create_options,"Point target",[["3 eliminations",3],["5 eliminations",5],["10 eliminations",10],["20 eliminations",20]],1)
	menu_pickup_hint=text(create_options,"15 arcade pickups · Mystery boxes refill · Friends only",15,MUTED)
	join_options=VBoxContainer.new();join_options.add_theme_constant_override("separation",8);home.add_child(join_options)
	text(join_options,"Room code",15,MUTED);code_field=field(join_options,"Enter six characters",6)
	open_button=btn(home,"Create room",enter_room,true)
	room=VBoxContainer.new();room.add_theme_constant_override("separation",9);body.add_child(room)
	room_title=text(room,"ROOM",26,ACCENT)
	room_info=text(room,"Waiting for players…",16,MUTED)
	var invite_row:=HBoxContainer.new();invite_row.add_theme_constant_override("separation",8);room.add_child(invite_row)
	share_button=btn(invite_row,"Copy link",copy_invite)
	btn(invite_row,"Copy code",func():copy_text(net.room_code,"Room code copied."))
	text(room,"Players",16,ACCENT)
	roster=VBoxContainer.new();room.add_child(roster)
	start_button=btn(room,"Start free-for-all",start_match,true)
	btn(room,"Leave room",leave_room)
	status_label=text(body,"Create a room and share its invite, or join with a code.",15,MUTED)
	status_label.custom_minimum_size.y=35
	menu_controls_hint=text(body,"Keyboard: WASD / arrows • Shift drift • Space / F fire. Touch controls on phones.",14,MUTED)
	if not OS.has_feature("web"):menu_platform_hint=text(body,"Online matchmaking is available at the published browser website.",14,ACCENT)
	room.hide()
	select_mode("create")
	# Separate overlay sits above match UI, away from bottom touch controls.
	var overlay:=Control.new();overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui.add_child(overlay)
	var actions:=HBoxContainer.new()
	match_actions=actions
	actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	actions.alignment=BoxContainer.ALIGNMENT_BEGIN;actions.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.add_child(actions)
	leave_button=btn(actions,"Leave",leave_room);leave_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;leave_button.custom_minimum_size=Vector2(76,32);leave_button.hide()
	again_button=btn(actions,"Rematch",rematch,true);again_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;again_button.custom_minimum_size=Vector2(98,32);again_button.hide()

func scale_web_window()->void:
	if not OS.has_feature("web"):return
	var value:Variant=JavaScriptBridge.eval("JSON.stringify([window.innerWidth,window.innerHeight])",true)
	if not value is String:return
	var css:Variant=JSON.parse_string(value)
	if not css is Array or css.size()!=2:return
	var logical:=Vector2i(maxi(280,int(css[0])),maxi(260,int(css[1])))
	if get_window().content_scale_size!=logical:get_window().content_scale_size=logical

func resize_menu()->void:
	scale_web_window()
	if not is_instance_valid(panel):return
	var view:=get_viewport().get_visible_rect().size
	var w:=view.x
	var h:=view.y
	var portrait:=h>w
	var compact:=portrait or h<640
	panel.custom_minimum_size.x=maxf(280.0,minf(560.0,w-(24.0 if portrait else 32.0)))
	menu_scroll.offset_left=8 if compact else 12
	menu_scroll.offset_right=-8 if compact else -12
	menu_scroll.offset_top=8 if compact else 10
	menu_scroll.offset_bottom=-8 if compact else -10
	for side in ["left","right","top","bottom"]:
		menu_margin.add_theme_constant_override("margin_"+side,12 if compact else 18)
	menu_body.add_theme_constant_override("separation",8 if compact else 12)
	home.add_theme_constant_override("separation",7 if compact else 9)
	create_options.add_theme_constant_override("separation",6 if compact else 8)
	join_options.add_theme_constant_override("separation",6 if compact else 8)
	room.add_theme_constant_override("separation",7 if compact else 9)
	menu_title.add_theme_font_size_override("font_size",30 if compact else 34)
	menu_subtitle.add_theme_font_size_override("font_size",14 if compact else 17)
	menu_intro.visible=not compact
	menu_controls_hint.text="Touch controls: GO · BRAKE · STEER · DRIFT · FIRE" if portrait else "Keyboard: WASD / arrows • Shift drift • Space / F fire. Touch controls on phones."
	menu_controls_hint.add_theme_font_size_override("font_size",13 if compact else 14)
	menu_pickup_hint.add_theme_font_size_override("font_size",14 if compact else 15)
	if is_instance_valid(menu_platform_hint):menu_platform_hint.visible=not compact
	status_label.custom_minimum_size.y=30 if compact else 35
	for label in option_labels:
		label.custom_minimum_size.x=92 if portrait else 118
		label.add_theme_font_size_override("font_size",14 if compact else 15)
	for select in [duration,cap,score]:
		select.add_theme_font_size_override("font_size",16 if compact else 18)
		select.custom_minimum_size.y=48
	for field_in in [name_field,code_field]:
		field_in.custom_minimum_size.y=48 if compact else 50
		field_in.add_theme_font_size_override("font_size",17 if compact else 19)
	for button in [create_tab,join_tab,open_button,share_button,start_button]:
		button.custom_minimum_size.y=48 if compact else 52
		button.add_theme_font_size_override("font_size",16 if compact else 18)
	if is_instance_valid(match_actions):
		var u:=clampf(w/390.0,0.78,1.4)
		match_actions.offset_left=roundi(9*u) if portrait else 8
		match_actions.offset_right=-8
		match_actions.offset_top=roundi(219*u) if portrait else (116 if w<1100 else 145)
		match_actions.offset_bottom=match_actions.offset_top+34

func select_mode(new_mode:String)->void:
	mode=new_mode
	for tab in [create_tab,join_tab]:
		var active:bool=(tab==create_tab and mode=="create") or (tab==join_tab and mode=="join")
		tab.add_theme_stylebox_override("normal",style(Color("b65d32") if active else Color("263644")))
	create_options.visible=mode=="create"
	join_options.visible=mode=="join"
	open_button.text="Create room" if mode=="create" else "Join room"

func enter_room()->void:
	if request_busy:return
	if name_field.text.strip_edges().is_empty():
		status_label.text="Choose a driver name."
		return
	if mode=="join" and code_field.text.strip_edges().length()!=6:
		status_label.text="Enter the six-character room code."
		return
	request_busy=true
	open_button.disabled=true
	status_label.text="Connecting to room service…"
	if mode=="create":
		net.create_room(name_field.text,{"round_seconds":duration.get_selected_id(),"max_players":cap.get_selected_id(),"score_limit":score.get_selected_id()})
	else:
		net.join_room(code_field.text,name_field.text)

func copy_text(value:String,message:String)->void:
	if value.is_empty():return
	DisplayServer.clipboard_set(value)
	status_label.text=message+" You can also copy the code shown above."

func copy_invite()->void:copy_text(SHARE_URL+"?room="+net.room_code,"Invite link copied.")

func on_room_updated(info:Dictionary)->void:
	room_data=info
	request_busy=false;open_button.disabled=false
	if str(info.get("code","")).is_empty() or not bool(info.get("ready",false)):
		if not return_requested and (running or preparing):status_label.text="The room closed. Create or join another."
		clear_match()
		home.show();room.hide();menu.show()
		return_requested=false
		return
	home.hide();room.show()
	room_title.text="ROOM  "+str(info.code)
	var cfg:Dictionary=info.get("settings",{})
	room_info.text=str(cfg.get("round_seconds",180)/60)+" min  •  "+str(cfg.get("score_limit",5))+" points  •  "+str(info.players.size())+"/"+str(cfg.get("max_players",8))+" drivers"
	for child in roster.get_children():child.queue_free()
	var connected:Array=info.get("connected_ids",[])
	for row in info.players:
		var label:=str(row.name)
		if row.id==net.host_id:label+="  (HOST)"
		if row.id==net.local_id:label+="  (YOU)"
		var ready:bool=row.id==net.local_id or (connected.has(row.id) if net.is_host() else connected.has(net.host_id))
		text(roster,label+"  •  "+("Connected" if ready else "Connecting"),17,Color("8fe5db") if ready else MUTED)
	start_button.visible=net.is_host() and not running and not preparing
	start_button.disabled=connected.size()<1 or connected.size()+1!=info.players.size() or bool(info.get("started",false))
	if not running and not preparing:
		status_label.text="Share this room with friends. Wait for every driver to connect." if net.is_host() else "Waiting for host to start. Keep this tab open."
	if bool(info.get("started",false)) and net.is_host() and not running and not preparing:
		begin_countdown()

func on_error(message:String)->void:
	if message.is_empty():return
	request_busy=false;open_button.disabled=false
	status_label.text=message
	if running and not net.is_host() and not net.connected_ids().has(net.host_id):
		status_label.text="Host disconnected. Return to lobby."
		menu.show();room_info.text=message

func on_peer_connected(_id:String,_name:String)->void:
	pass

func on_peer_disconnected(id:String)->void:
	if net.is_host() and rules!=null:rules.remove_player(id)
	elif id==net.host_id and (running or preparing):
		status_label.text="Host disconnected. This match has ended."
		clear_match()
		menu.show()

func start_match()->void:
	if net.is_host() and not preparing and not running:
		start_button.disabled=true
		status_label.text="Starting room…"
		net.claim_start()

func begin_countdown()->void:
	if preparing or not net.is_host() or net.connected_ids().is_empty():return
	rules=Rules.new()
	rules.random_loot=true
	var cfg:=net.settings
	rules.configure(int(cfg.round_seconds),int(cfg.score_limit),int(cfg.max_players))
	for row in net.players:
		if row.id==net.local_id or net.connected_ids().has(row.id):rules.add_player(str(row.id),str(row.name))
	if rules.players.size()<2:
		on_error("At least two connected players are required.")
		return
	epoch+=1;last_tick=-1;last_input.clear()
	result_sent=false
	preparing=true;running=false;countdown=3.0
	start_button.hide();menu.show()
	net.broadcast({"type":"begin","epoch":epoch,"countdown":3.0})

func activate_arena()->void:
	if is_instance_valid(arena):arena.queue_free()
	arena=ArenaView.new()
	arena.setup(net.local_id)
	arena.input_changed.connect(on_input)
	add_child(arena)
	menu.hide();leave_button.show();again_button.hide()
	credit_visibility(false)
	running=true;preparing=false;countdown=-1.0
	last_tick=-1;input_serial=0;pending_fire=false
	if rules!=null and net.is_host():arena.apply_snapshot(rules.snapshot())

func on_input(throttle:float,turn:float,drift:bool,fire:bool)->void:
	if not running:return
	local_input={"throttle":throttle,"turn":turn,"drift":drift,"fire":fire}
	pending_fire=pending_fire or fire
	if net.is_host() and rules!=null:rules.set_input(net.local_id,throttle,turn,drift,fire)

func on_packet(id:String,data:Dictionary)->void:
	var kind:=str(data.get("type",""))
	if net.is_host():
		if kind!="input" or not running or rules==null or int(data.get("epoch",-1))!=epoch:return
		var seq:=int(data.get("seq",-1))
		if seq<0 or seq<=int(last_input.get(id,-1)):return
		var th:Variant=data.get("throttle",0.0);var turn:Variant=data.get("turn",0.0)
		if not (th is float or th is int) or not (turn is float or turn is int):return
		if not is_finite(float(th)) or not is_finite(float(turn)):return
		last_input[id]=seq
		rules.set_input(id,clampf(float(th),-1,1),clampf(float(turn),-1,1),data.get("drift",false)==true,data.get("fire",false)==true)
		return
	if id!=net.host_id:return
	var serial:=int(data.get("epoch",-1))
	if serial<1 or serial<epoch:return
	if kind=="begin" and serial>epoch:
		clear_arena()
		epoch=serial;last_tick=-1
		preparing=true;countdown=clampf(float(data.get("countdown",3)),0,5)
		menu.show()
		return
	if kind not in ["snapshot","result"]:return
	var state:Variant=data.get("state")
	if not state is Dictionary or not state.get("players") is Array or not bool(state.get("started",false)):return
	if serial>epoch:
		clear_arena();epoch=serial;last_tick=-1
	var tick:=int(state.get("tick",-1))
	if tick<last_tick or (tick==last_tick and kind!="result"):return
	if not is_instance_valid(arena):activate_arena()
	arena.apply_snapshot(state);last_tick=tick
	if bool(state.get("round_over",false)):again_button.hide()

func _process(dt:float)->void:
	if preparing:
		countdown=maxf(0,countdown-dt)
		status_label.text="Round starts in "+str(maxi(1,ceili(countdown)))+"…" if countdown>0 else "Waiting for match state…"
		if net.is_host() and countdown<=0 and rules!=null:
			if rules.players.size()<2:
				on_error("A player left before start. Create a new room.")
				preparing=false
				return
			rules.start_round()
			activate_arena()
			net.broadcast({"type":"snapshot","epoch":epoch,"state":rules.snapshot()})

func _physics_process(dt:float)->void:
	if not running:return
	if net.is_host() and rules!=null:
		rules.step(dt)
		snapshot_left-=dt
		view_left-=dt
		if view_left>0 and snapshot_left>0 and (not rules.round_over or result_sent):return
		var state:=rules.snapshot()
		if view_left<=0 and is_instance_valid(arena):
			view_left=1.0/30.0
			arena.apply_snapshot(state)
		if snapshot_left<=0:
			snapshot_left=1.0/15.0
			net.broadcast({"type":"snapshot","epoch":epoch,"state":state})
		if rules.round_over and not result_sent:
			net.broadcast({"type":"result","epoch":epoch,"state":state});result_sent=true
			again_button.visible=net.connected_ids().size()>0
	else:
		send_left-=dt
		if send_left<=0 and net.connected_ids().has(net.host_id):
			send_left=1.0/20.0
			input_serial+=1
			var d:=local_input.duplicate()
			d["type"]="input";d["epoch"]=epoch;d["seq"]=input_serial
			d["fire"]=pending_fire or bool(local_input.fire)
			pending_fire=false
			net.send_to(net.host_id,d)

func clear_arena()->void:
	if is_instance_valid(arena):
		remove_child(arena);arena.queue_free()
	arena=null
	running=false
	leave_button.hide();again_button.hide()
	credit_visibility(true)
	local_input={"throttle":0.0,"turn":0.0,"drift":false,"fire":false}
	pending_fire=false

func credit_visibility(show_link:bool)->void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("document.getElementById('asset-credits') && (document.getElementById('asset-credits').style.display='%s')"%("block" if show_link else "none"),true)

func clear_match()->void:
	clear_arena();rules=null;preparing=false;countdown=-1;epoch=0;last_tick=-1
	result_sent=false

func leave_room()->void:
	return_requested=true
	net.leave_room()
	clear_match();menu.show();room.hide();home.show()
	status_label.text="Left room. Create or join again."

func rematch()->void:
	if not net.is_host() or rules==null or not rules.round_over:return
	clear_arena()
	begin_countdown()
