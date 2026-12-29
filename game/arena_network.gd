extends Node
## Browser-only WebRTC transport. The host is the sole authoritative game peer.
## Signaling is JSON over HTTPS; all gameplay packets use direct data channels.
signal room_updated(info: Dictionary)
signal connected_player(id: String, name: String)
signal disconnected_player(id: String)
signal packet_received(id: String, data: Dictionary)
signal error_changed(message: String)

const SIGNALING_URL := "https://heist-drift-arena-rooms.butterycycle130.chatgpt.site/room"
const POLL_INTERVAL := 0.75
const MAX_PLAYERS := 8
const MAX_PACKET := 32768
const MAX_SIGNAL_QUEUE := 256
const MAX_ICE := 128
const MAX_BUFFER := 131072
const MAX_RX_PER_FRAME := 64
const CONNECTION_TIMEOUT := 30.0
const STUN_SERVERS := [{"urls": ["stun:stun.l.google.com:19302"]}]

@export var signaling_url := SIGNALING_URL
var room_code := ""
var local_id := ""
var host_id := ""
var players: Array[Dictionary] = []
var last_error := ""
var started := false
var settings := {"max_players":8, "round_seconds":180, "score_limit":5}

var _token := ""
var _cursor: Variant = 0
var _http: HTTPRequest
var _request: Dictionary = {}
var _queue: Array[Dictionary] = []
var _peers: Dictionary = {}
var _failed: Dictionary = {}
var _poll_left := 0.0
var _retry_left := 0.0
var _leaving := false
var _room_fingerprint := ""

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	_http.body_size_limit = 262144
	add_child(_http)
	_http.request_completed.connect(_http_done)

func is_host() -> bool:
	return not local_id.is_empty() and local_id == host_id

## Remote peers only. A room member is not necessarily a connected RTC peer.
func connected_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _peers:
		if _peers[id].get("open", false):
			ids.append(id)
	ids.sort()
	return ids

func create_room(name: String, options: Dictionary = {}) -> void:
	var body := {"op": "create", "name": name.strip_edges()}
	body.merge(_normalize_settings(options))
	_enter_room(body)

func join_room(code: String, name: String) -> void:
	_enter_room({"op": "join", "code": code.strip_edges().to_upper(), "name": name.strip_edges()})

func _normalize_settings(options: Dictionary) -> Dictionary:
	return {"max_players": clampi(int(options.get("max_players", 8)), 2, 8), "round_seconds": clampi(int(options.get("round_seconds", 180)), 60, 300), "score_limit": clampi(int(options.get("score_limit", 5)), 1, 20)}

## Locks the server roster. Controller should wait for room_updated.started
## rather than assuming a queued HTTP request succeeded.
func claim_start() -> void:
	if not is_host() or _leaving or started or room_code.is_empty():
		return
	if connected_ids().size()+1 < 2:
		_set_error("At least two connected players are required.")
		return
	for request in _queue:
		if request.get("op") == "start":
			return
	if _request.get("op") != "start":
		_queue.append(_auth("start"))

func _enter_room(body: Dictionary) -> void:
	if not _ready_for_signaling():
		return
	if not room_code.is_empty() or not _request.is_empty() or not _queue.is_empty() or _leaving:
		_set_error("Leave the current room/request first.")
		return
	if not _valid_name(body.name):
		_set_error("Choose a player name of 1–24 characters.")
		return
	if body.op == "join" and not _valid_code(body.code):
		_set_error("Enter a valid room code.")
		return
	_set_error("")
	_queue.append(body)
	_retry_left = 0.0

func _ready_for_signaling() -> bool:
	if not OS.has_feature("web"):
		_set_error("Online rooms need the browser build; native WebRTC requires a separate extension.")
		return false
	if not signaling_url.begins_with("https://"):
		_set_error("Online room server is not configured.")
		return false
	return true

func leave_room() -> void:
	if room_code.is_empty():
		# No token yet: cancel outstanding request rather than leak a local session.
		if _http != null:
			_http.cancel_request()
		_request.clear()
		_queue.clear()
		_clear_room()
		return
	if _leaving:
		return
	var body := _auth("leave")
	_leaving = true
	if _http != null:
		_http.cancel_request()
	_request.clear()
	_queue.clear()
	_queue.append(body)
	_retry_left = 0.0
	# Stop accepting game traffic immediately; leave request can finish independently.
	for id: String in _peers.keys():
		_drop_peer(id)
	_emit_room()

func _clear_room() -> void:
	for id: String in _peers.keys():
		_drop_peer(id)
	_failed.clear()
	players.clear()
	room_code = ""
	local_id = ""
	host_id = ""
	started = false
	settings = _normalize_settings({})
	_token = ""
	_cursor = 0
	_leaving = false
	_poll_left = 0.0
	_retry_left = 0.0
	_room_fingerprint = ""
	_emit_room()

func _exit_tree() -> void:
	# No network request is attempted from a destroyed page. Server expiry is
	# responsible for abrupt browser closure; explicit leave_room sends leave.
	for id: String in _peers.keys():
		_drop_peer(id, false)
	if _http != null:
		_http.cancel_request()

func _set_error(message: String) -> void:
	if last_error != message:
		last_error = message
		error_changed.emit(message)

func _auth(op: String) -> Dictionary:
	return {"op": op, "code": room_code, "id": local_id, "token": _token}

func _process(dt: float) -> void:
	if _http == null:
		return
	_poll_left -= dt
	_retry_left -= dt
	for id: String in _peers.keys():
		_poll_peer(id, dt)
	if _request.is_empty() and _retry_left <= 0.0:
		if not room_code.is_empty() and not _leaving and _poll_left <= 0.0:
			var body := _auth("poll")
			body["cursor"] = _cursor
			_start_http(body)
			_poll_left = POLL_INTERVAL
		elif not _queue.is_empty():
			_start_http(_queue.pop_front())

func _start_http(body: Dictionary) -> void:
	_request = body
	var err := _http.request(signaling_url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_request = {}
		_http_failed(body, "Could not start room-server request.")

func _http_failed(body: Dictionary, message: String) -> void:
	_set_error(message)
	var op: String = body.get("op", "")
	if op == "leave":
		_clear_room()
	elif op == "poll":
		_retry_left = 2.0
	elif op == "signal":
		# A dropped negotiation packet could leave the peer stuck. Signal errors
		# are surfaced instead of inventing a connection or retrying duplicate SDP.
		_fail_peer(str(body.get("to", "")), "Negotiation could not reach room server; leave/rejoin.")
	# Create and join are not retried automatically (could allocate duplicate IDs).

func _http_done(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var request := _request
	_request = {}
	if request.is_empty():
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_http_failed(request, "Room server unavailable; check connection.")
		return
	if body.size() > 262144:
		_http_failed(request, "Oversized room-server response.")
		return
	var parsed := JSON.new()
	if parsed.parse(body.get_string_from_utf8()) != OK:
		_http_failed(request, "Invalid room-server JSON.")
		return
	var raw: Variant = parsed.data
	if not raw is Dictionary:
		_http_failed(request, "Invalid room-server response.")
		return
	var response: Dictionary = raw
	if status < 200 or status >= 300 or response.get("ok", false) != true:
		var message: String = str(response.get("error", "Room request rejected.")).left(160)
		var op: String = request.get("op", "")
		_http_failed(request, message)
		# An expired membership cannot recover via further polls.
		if op == "poll" and status in [401,403,404,410]:
			_queue.clear()
			_clear_room()
		return
	_apply_response(request, response)

func _apply_response(request: Dictionary, response: Dictionary) -> void:
	var op: String = request.get("op", "")
	if op == "leave":
		_clear_room()
		_set_error("")
		return
	if op in ["create", "join"]:
		var code: String = str(response.get("code", ""))
		var id: String = str(response.get("id", ""))
		var host: String = str(response.get("host", ""))
		var tok: String = str(response.get("token", ""))
		if not _valid_code(code) or not _valid_id(id) or not _valid_id(host) or tok.is_empty() or tok.length() > 256:
			_set_error("Malformed room credentials.")
			return
		room_code = code
		local_id = id
		host_id = host
		_token = tok
		_poll_left = 0.0
		_set_error("")
	elif op == "poll" and response.has("host") and str(response.host) != host_id:
		# No implicit host migration: clients cannot silently promote themselves.
		_set_error("Host left the room. Create or join a new room.")
		_queue.clear()
		_clear_room()
		return
	if response.has("started"):
		started = response.started == true
	if response.get("settings") is Dictionary:
		settings = _normalize_settings(response.settings)
	elif response.has("max_players") or response.has("round_seconds") or response.has("score_limit"):
		settings = _normalize_settings(response)
	elif op == "create":
		settings = _normalize_settings(request)
	if response.has("players"):
		var roster: Variant = response.players
		if not _reconcile_roster(roster):
			_set_error("Invalid room roster.")
			if op in ["create", "join"]:
				leave_room()
			return
	if response.has("signals"):
		var signals: Variant = response.signals
		if signals is Array and signals.size() <= 256:
			for item: Variant in signals:
				if item is Dictionary:
					_receive_signal(item)
			var next_cursor: Variant = response.get("cursor", _cursor)
			if next_cursor is int or next_cursor is float or (next_cursor is String and next_cursor.length()<=128):
				_cursor = next_cursor
		else:
			_set_error("Invalid signaling batch.")
	if op == "poll" and last_error == "Room server unavailable; check connection.":
		_set_error("")
	_emit_room()

func _valid_code(code: String) -> bool:
	if code.length() < 4 or code.length() > 12:
		return false
	for ch: String in code:
		if not ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			return false
	return true

func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 80:
		return false
	for ch: String in id:
		if not ch in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_":
			return false
	return true

func _valid_name(name: String) -> bool:
	return name.length() >= 1 and name.length() <= 24 and not "\n" in name and not "\r" in name and not "\t" in name

func _room_member(id: String) -> bool:
	for player in players:
		if player.id == id:
			return true
	return false

func _peer_allowed(id: String) -> bool:
	return _valid_id(id) and id != local_id and _room_member(id) and (is_host() or id == host_id)

func _reconcile_roster(raw: Variant) -> bool:
	if not raw is Array or raw.size() > MAX_PLAYERS:
		return false
	var clean: Array[Dictionary] = []
	var seen := {}
	for row: Variant in raw:
		if not row is Dictionary:
			return false
		var id := str(row.get("id", ""))
		var name := str(row.get("name", ""))
		if not _valid_id(id) or not _valid_name(name) or seen.has(id):
			return false
		seen[id] = true
		clean.append({"id": id, "name": name, "host": id == host_id})
	if not seen.has(local_id) or not seen.has(host_id):
		return false
	players = clean
	for id: String in _peers.keys():
		if not _peer_allowed(id):
			_drop_peer(id)
	for id: String in _failed.keys():
		if not seen.has(id):
			_failed.erase(id)
	# Only the host offers. Native tests can validate rosters without RTC.
	if is_host() and OS.has_feature("web") and not _leaving:
		for row in players:
			var id: String = row.id
			if _peer_allowed(id) and not _peers.has(id) and not _failed.has(id):
				_new_peer(id, true)
	return true

func _player_name(id: String) -> String:
	for p in players:
		if p.id == id:
			return p.name
	return id

func _emit_room() -> void:
	var info := {"code": room_code, "id": local_id, "host": host_id, "players": players.duplicate(true), "connected_ids": connected_ids(), "ready": not room_code.is_empty() and not _leaving, "started":started, "settings":settings.duplicate(true)}
	var signature_text := JSON.stringify(info)
	if signature_text != _room_fingerprint:
		_room_fingerprint = signature_text
		room_updated.emit(info)

func _new_peer(id: String, offer: bool) -> bool:
	if _peers.has(id):
		return true
	if not _peer_allowed(id):
		return false
	var pc := WebRTCPeerConnection.new()
	if pc.initialize({"iceServers": STUN_SERVERS}) != OK:
		_fail_peer(id, "WebRTC initialization failed.")
		return false
	var reliable := pc.create_data_channel("arena", {"negotiated":true, "id":0, "ordered":true})
	var fast := pc.create_data_channel("arena-fast", {"negotiated":true, "id":1, "ordered":false, "maxRetransmits":0})
	if reliable == null or fast == null:
		pc.close()
		_fail_peer(id, "WebRTC data channels unavailable.")
		return false
	_peers[id] = {"pc":pc, "reliable":reliable, "fast":fast, "ice":[], "remote_set":false, "open":false, "age":0.0, "disconnected_age":0.0, "remote_pending":false}
	pc.session_description_created.connect(_local_description.bind(id))
	pc.ice_candidate_created.connect(_local_ice.bind(id))
	if offer and pc.create_offer() != OK:
		_fail_peer(id, "Could not create WebRTC offer.")
		return false
	return true

func _local_description(type: String, sdp: String, id: String) -> void:
	if not _peers.has(id):
		return
	var pc: WebRTCPeerConnection = _peers[id].pc
	if type == "answer":
		# Browser emits an answer only after the host offer has been applied.
		_peers[id].remote_set = true
		_peers[id].remote_pending = false
	if pc.set_local_description(type, sdp) != OK:
		_fail_peer(id, "Could not set local session description.")
		return
	_enqueue_signal(id, type, {"sdp":sdp})

func _local_ice(media: String, index: int, candidate: String, id: String) -> void:
	if _peers.has(id) and not candidate.is_empty():
		_enqueue_signal(id, "ice", {"media":media, "index":index, "name":candidate})

func _enqueue_signal(id: String, type: String, payload: Dictionary) -> void:
	if _leaving or not _peer_allowed(id):
		return
	if _queue.size() >= MAX_SIGNAL_QUEUE:
		_fail_peer(id, "Signaling queue overflow.")
		return
	var body := _auth("signal")
	body.merge({"to":id, "type":type, "payload":payload})
	_queue.append(body)

func _receive_signal(item: Dictionary) -> void:
	var id := str(item.get("from", ""))
	var type := str(item.get("type", ""))
	var payload: Variant = item.get("payload")
	if _leaving or not _peer_allowed(id) or _failed.has(id) or not payload is Dictionary:
		return
	# ICE can arrive before SDP; create a responder slot, retaining candidates.
	if not _peers.has(id):
		if is_host() or not type in ["offer","ice"]:
			return
		if not OS.has_feature("web") or not _new_peer(id, false):
			return
	var peer: Dictionary = _peers[id]
	var pc: WebRTCPeerConnection = peer.pc
	if type in ["offer", "answer"]:
		if (is_host() and type != "answer") or (not is_host() and type != "offer") or peer.remote_pending or peer.remote_set:
			return
		var sdp: String = str(payload.get("sdp", ""))
		if sdp.is_empty() or sdp.length() > 65536:
			return
		peer.remote_pending = true
		if pc.set_remote_description(type, sdp) != OK:
			_fail_peer(id, "Remote session description rejected.")
	elif type == "ice":
		var media: String = str(payload.get("media", ""))
		var candidate: String = str(payload.get("name", ""))
		var idx: Variant = payload.get("index", -1)
		if not (idx is int or idx is float) or float(idx)!=floor(float(idx)) or float(idx)<0 or float(idx)>32 or media.length()>120 or candidate.is_empty() or candidate.length()>4096:
			return
		if peer.ice.size() < MAX_ICE:
			peer.ice.append([media, int(idx), candidate])

func _poll_peer(id: String, dt: float) -> void:
	if not _peers.has(id):
		return
	var peer: Dictionary = _peers[id]
	var pc: WebRTCPeerConnection = peer.pc
	var reliable: WebRTCDataChannel = peer.reliable
	var fast: WebRTCDataChannel = peer.fast
	pc.poll()
	if not _peers.has(id):
		return
	# Godot's browser remote-description Promise is asynchronous: wait until
	# signaling state confirms remote SDP has been applied before draining ICE.
	if peer.remote_pending and not peer.remote_set:
		var state := pc.get_signaling_state()
		if (is_host() and state == WebRTCPeerConnection.SIGNALING_STATE_STABLE) or (not is_host() and state == WebRTCPeerConnection.SIGNALING_STATE_HAVE_REMOTE_OFFER):
			peer.remote_set = true
			peer.remote_pending = false
	if peer.remote_set:
		while not peer.ice.is_empty():
			var c: Array = peer.ice.pop_front()
			if pc.add_ice_candidate(c[0], c[1], c[2]) != OK:
				_set_error("A remote ICE candidate could not be applied.")
	reliable.poll()
	fast.poll()
	var connection := pc.get_connection_state()
	var ready := reliable.get_ready_state()
	if ready == WebRTCDataChannel.STATE_OPEN and not peer.open:
		peer.open = true
		peer.age = 0.0
		_set_error("")
		connected_player.emit(id, _player_name(id))
		_emit_room()
	if connection == WebRTCPeerConnection.STATE_DISCONNECTED:
		peer.disconnected_age += dt
	else:
		peer.disconnected_age = 0.0
	if connection in [WebRTCPeerConnection.STATE_FAILED, WebRTCPeerConnection.STATE_CLOSED] or ready in [WebRTCDataChannel.STATE_CLOSING, WebRTCDataChannel.STATE_CLOSED] or peer.disconnected_age > 8.0:
		_fail_peer(id, "Direct peer link lost. Leave/rejoin; relay is not available.")
		return
	if not peer.open:
		peer.age += dt
		if peer.age > CONNECTION_TIMEOUT:
			_fail_peer(id, "Direct peer connection timed out. NAT/firewall may require a relay; none configured.")
			return
	_drain_packets(id, reliable)
	_drain_packets(id, fast)

func _drain_packets(id: String, channel: WebRTCDataChannel) -> void:
	if channel.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
		return
	for _i in mini(channel.get_available_packet_count(), MAX_RX_PER_FRAME):
		var packet := channel.get_packet()
		var data := _decode_packet(packet)
		if not data.is_empty() and _peer_allowed(id) and _peers.has(id):
			packet_received.emit(id, data)

func _decode_packet(packet: PackedByteArray) -> Dictionary:
	if packet.is_empty() or packet.size() > MAX_PACKET:
		return {}
	var parsed := JSON.new()
	if parsed.parse(packet.get_string_from_utf8()) != OK:
		return {}
	var result: Variant = parsed.data
	if result is Dictionary and _json_safe(result, 0):
		return result
	return {}

func _json_safe(value: Variant, depth: int) -> bool:
	if depth > 12:
		return false
	if value == null or value is bool:
		return true
	if value is int or value is float:
		return is_finite(float(value))
	if value is String:
		return value.length() <= MAX_PACKET
	if value is Array:
		if value.size() > 512:
			return false
		for item: Variant in value:
			if not _json_safe(item, depth+1):
				return false
		return true
	if value is Dictionary:
		if value.size() > 128:
			return false
		for key: Variant in value:
			if not key is String or key.length() > 128 or not _json_safe(value[key], depth+1):
				return false
		return true
	return false

func broadcast(data: Dictionary) -> void:
	for id in connected_ids():
		send_to(id, data)

func send_to(id: String, data: Dictionary) -> void:
	if _leaving or not _peer_allowed(id) or not _peers.has(id) or not _peers[id].open or not _json_safe(data,0):
		return
	var bytes := JSON.stringify(data).to_utf8_buffer()
	if bytes.size() > MAX_PACKET:
		_set_error("Gameplay packet exceeded the 32KB limit.")
		return
	var peer: Dictionary = _peers[id]
	var channel: WebRTCDataChannel = peer.reliable
	var kind := str(data.get("type", data.get("kind", "")))
	# Time-sensitive state packets need not block room events. Controller must
	# send sequence/ticks and discard stale messages or missing snapshots.
	var fast: WebRTCDataChannel = peer.fast
	if kind in ["snapshot", "input"] and fast.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		channel = fast
	if channel.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
		return
	if channel.get_buffered_amount() > MAX_BUFFER:
		if channel == peer.reliable and not kind in ["snapshot", "input"]:
			_fail_peer(id, "Reliable channel congested; reconnect.")
		return
	if channel.put_packet(bytes) != OK and channel == peer.reliable:
		_fail_peer(id, "Reliable gameplay packet failed.")

func _drop_peer(id: String, emit: bool = true) -> void:
	if not _peers.has(id):
		return
	var peer: Dictionary = _peers[id]
	_peers.erase(id)
	var reliable: WebRTCDataChannel = peer.reliable
	var fast: WebRTCDataChannel = peer.fast
	var pc: WebRTCPeerConnection = peer.pc
	reliable.close()
	fast.close()
	pc.close()
	if emit and peer.open:
		disconnected_player.emit(id)
		_emit_room()

func _fail_peer(id: String, message: String) -> void:
	if not id.is_empty():
		_failed[id] = true
		_drop_peer(id)
	_set_error(message)
