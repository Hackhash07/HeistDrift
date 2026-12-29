extends SceneTree
const Lobby=preload("res://game/arena_lobby.gd")
var checks:=0
var failures:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)
func _initialize()->void:run.call_deferred()
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var lobby:Lobby=load("res://arena_menu.tscn").instantiate()
	root.add_child(lobby)
	check(lobby.home.visible and not lobby.room.visible and lobby.mode=="create","create/join home is default")
	check(lobby.duration.get_selected_id()==180 and lobby.score.get_selected_id()==5 and lobby.cap.get_selected_id()==8,"default three-minute FFA options")
	lobby.select_mode("join")
	check(lobby.join_options.visible and not lobby.create_options.visible and lobby.code_field.max_length==6,"six-character room join")
	for size in [Vector2i(1280,720),Vector2i(844,390),Vector2i(390,844),Vector2i(360,800),Vector2i(320,640)]:
		root.size=size
		await process_frame
		lobby.resize_menu()
		for selected_mode in ["create","join"]:
			lobby.select_mode(selected_mode)
			for i in 4:await process_frame
			var actual:=root.get_visible_rect().size
			var panel_bounds:=lobby.panel.get_global_rect()
			var button:=lobby.open_button.get_global_rect()
			var field_in:=lobby.name_field.get_global_rect()
			var scroll:=lobby.menu_scroll.get_v_scroll_bar()
			var overflow:=maxf(0.0,scroll.max_value-scroll.page)
			check(actual==Vector2(size) and panel_bounds.position.x>=0 and panel_bounds.end.x<=actual.x and button.size.y>=48 and field_in.size.y>=48,"real lobby layout "+str(size)+" "+selected_mode+" touch targets")
			if size.y>size.x:
				check(overflow<1.0 and button.position.y>=0 and button.end.y<=actual.y and panel_bounds.position.y>=0 and panel_bounds.end.y<=actual.y,"portrait primary CTA visible without scroll "+str(size)+" "+selected_mode)
			print("Lobby ",size," ",selected_mode," panel ",panel_bounds," CTA ",button," vertical overflow ",overflow)
		if size.y>size.x:
			check(lobby.menu_pickup_hint.text.contains("15 arcade pickups"),"updated pickup description")
	lobby.select_mode("join")

	var p=[{"id":"host","name":"Host"},{"id":"other","name":"Friend"}]
	lobby.net.local_id="host";lobby.net.host_id="host";lobby.net.room_code="ABC234"
	lobby.on_room_updated({"ready":true,"code":"ABC234","players":p,"connected_ids":[],"started":false,"settings":{"round_seconds":180,"score_limit":5,"max_players":8}})
	check(lobby.room.visible and not lobby.home.visible and lobby.start_button.disabled,"roster membership alone cannot unlock Start")
	lobby.on_room_updated({"ready":true,"code":"ABC234","players":p,"connected_ids":["other"],"started":false,"settings":{"round_seconds":180,"score_limit":5,"max_players":8}})
	check(not lobby.start_button.disabled and lobby.roster.get_child_count()>=2,"connected human enables Start; roster displayed")
	print(checks," arena lobby checks, ",failures," failures (native UI fixture; no online claim)")
	quit(1 if failures else 0)
