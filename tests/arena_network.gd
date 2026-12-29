extends SceneTree
const Net = preload("res://game/arena_network.gd")
var count := 0
var failures := 0
var last_room := {}
func check(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		failures += 1
		printerr("FAIL ", why)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var net := Net.new()
	root.add_child(net)
	net.room_updated.connect(func(info: Dictionary): last_room = info)
	var roster := [{"id":"host-1","name":"Host","host":true},{"id":"guest-2","name":"Guest","host":false}]
	var response := {"ok":true,"id":"host-1","token":"secret","host":"host-1","code":"ROOM01","players":roster,"signals":[],"cursor":0,"settings":{"max_players":5,"round_seconds":180,"score_limit":3},"started":false}
	net._apply_response({"op":"create","name":"Host"},response)
	check(net.is_host() and net.local_id=="host-1" and net.host_id=="host-1" and net.room_code=="ROOM01","host room credentials")
	check(last_room.ready and not last_room.has("token") and not str(last_room).contains("secret"),"sanitized public room status")
	check(net.connected_ids().is_empty(),"roster not presumed connected on native")
	check(last_room.settings.max_players==5 and last_room.settings.score_limit==3 and not last_room.started,"room settings and started state")
	check(net._peer_allowed("guest-2") and not net._peer_allowed("host-1") and not net._peer_allowed("intruder"),"host accepts only valid remote roster peers")
	check(not net._reconcile_roster([roster[0],roster[0]]) and net.players.size()==2,"duplicate roster rejected atomically")
	check(not net._reconcile_roster([roster[1]]) and net.players.size()==2,"missing host roster rejected atomically")
	net.claim_start()
	check(net._queue.is_empty() and not net.started,"start requires actual connected players")
	net._apply_response({"op":"start"}, {"ok":true,"started":true,"players":roster})
	check(net.started and last_room.started,"confirmed server start emitted")
	net._clear_room()
	response.id="guest-2"
	net._apply_response({"op":"join","code":"ROOM01","name":"Guest"},response)
	check(not net.is_host() and net._peer_allowed("host-1") and not net._peer_allowed("guest-2"),"client accepts only host")
	var three := roster.duplicate()
	three.append({"id":"guest-3","name":"Other","host":false})
	check(net._reconcile_roster(three) and not net._peer_allowed("guest-3"),"client star excludes other clients")
	check(net._decode_packet(JSON.stringify({"type":"input","seq":9,"axis":[1.0,0.0]}).to_utf8_buffer()).type=="input","valid JSON packet decoding")
	check(net._decode_packet("[]".to_utf8_buffer()).is_empty() and net._decode_packet("{malformed".to_utf8_buffer()).is_empty(),"malformed/non-dictionary packet rejected")
	check(net._decode_packet("x".repeat(Net.MAX_PACKET+1).to_utf8_buffer()).is_empty(),"oversized message rejected before parser")
	check(not net._json_safe({"axis":Vector2.ONE},0) and not net._json_safe({"speed":INF},0),"non-JSON/invalid finite values rejected")
	var deep: Variant = 0
	for i in 20: deep = {"nest":deep}
	check(not net._json_safe(deep,0),"excess nesting rejected")
	var options := net._normalize_settings({"max_players":99,"round_seconds":5,"score_limit":0})
	check(options.max_players==8 and options.round_seconds==60 and options.score_limit==1,"host settings clamp bounds")
	check(net._valid_code("ROOM01") and not net._valid_code("ROOM-1") and not net._valid_name("bad\nname"),"room code/player-name validation")
	net._apply_response({"op":"poll"}, {"ok":true,"host":"unknown-host"})
	check(net.room_code.is_empty() and net.local_id.is_empty() and not net.started and not net.is_host(),"host loss does not silently promote client")
	net.create_room("Native")
	check(net.room_code.is_empty() and net.last_error.contains("browser build"),"native online unsupported clearly reported")
	net.queue_free()
	print("Arena network protocol: ",count-failures,"/",count," checks. Native only; browser RTC and HTTPS backend need end-to-end test.")
	quit(0 if failures==0 else 1)
