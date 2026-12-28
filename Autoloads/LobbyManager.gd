extends Node

signal lobby_created(code: String)
signal lobby_joined(code: String)
signal lobby_error(message: String)
signal host_disconnected(reason: String)
signal player_count_changed(count: int)

@export var firebase_url: String = "https://full-scream-ahead-default-rtdb.firebaseio.com/"

const CODE_CHARS: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const POLL_INTERVAL: float = 1.0
const ICE_SERVERS: Array = [
	{"urls": ["stun:stun.l.google.com:19302"]}
]

const MAX_PLAYERS: int = 4

var current_code: String = ""
var is_host: bool = false
var my_peer_id: int = 0
var connected_peers: Array[int] = []

var _rtc_mp: WebRTCMultiplayerPeer
var _peers: Dictionary = {} # peer_id -> WebRTCPeerConnection
var _poll_timer: float = 0.0
var _is_polling: bool = false

var _client_answer_applied: bool = false
var _added_ice_keys: Dictionary = {} # ice_key -> true (prevents duplicate adds)

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if current_code.is_empty() or _is_polling:
		return

	_poll_timer += delta
	if _poll_timer >= POLL_INTERVAL:
		_poll_timer = 0.0
		if is_host:
			_host_poll_for_clients()
		else:
			_client_poll_for_host_answer()


# --- PUBLIC API ---

func host_lobby() -> void:
	leave_lobby()
	is_host = true
	my_peer_id = 1
	current_code = _generate_code(4)

	_rtc_mp = WebRTCMultiplayerPeer.new()
	var err: Error = _rtc_mp.create_server()
	if err != OK:
		lobby_error.emit("Failed to create WebRTC server: %s" % err)
		return

	multiplayer.multiplayer_peer = _rtc_mp
	connected_peers = [1]

	# Register the lobby in Firebase
	var payload: Dictionary = {
		"created_at": Time.get_unix_time_from_system(),
		"status": "open"
	}
	var ok: bool = await _http_request(HTTPClient.METHOD_PUT, "/lobbies/%s.json" % current_code, payload)
	if not ok:
		lobby_error.emit("Could not reach Firebase.")
		leave_lobby()
		return

	lobby_created.emit(current_code)
	player_count_changed.emit(connected_peers.size())


func join_lobby(raw_code: String) -> void:
	var code: String = raw_code.strip_edges().to_upper()
	if code.length() != 4:
		lobby_error.emit("Enter a 4-character lobby code.")
		return

	leave_lobby()
	is_host = false
	current_code = code

	# 1. Verify lobby exists
	var data: Variant = await _http_get("/lobbies/%s.json" % current_code)
	if data == null or not (data is Dictionary):
		lobby_error.emit("Lobby '%s' not found." % current_code)
		current_code = ""
		return

	# Enforce 4-player max (1 host + up to 3 clients)
	if data.has("clients") and data["clients"] is Dictionary:
		if data["clients"].size() >= MAX_PLAYERS - 1:
			lobby_error.emit("Lobby is full (%d/%d)." % [MAX_PLAYERS, MAX_PLAYERS])
			current_code = ""
			return

	# 2. Pick a random peer ID (> 1)
	randomize()
	my_peer_id = randi_range(2, 999999)

	_rtc_mp = WebRTCMultiplayerPeer.new()
	var err: Error = _rtc_mp.create_client(my_peer_id)
	if err != OK:
		lobby_error.emit("Failed to create WebRTC client: %s" % err)
		return

	multiplayer.multiplayer_peer = _rtc_mp
	connected_peers = [1, my_peer_id]

	# 3. Create WebRTC connection to the host (peer 1)
	var pc: WebRTCPeerConnection = _create_peer_connection(1)
	_peers[1] = pc
	_rtc_mp.add_peer(pc, 1)

	pc.session_description_created.connect(func(type: String, sdp: String) -> void:
		pc.set_local_description(type, sdp)
		await _http_request(
			HTTPClient.METHOD_PUT,
			"/lobbies/%s/clients/%d/offer.json" % [current_code, my_peer_id],
			{"type": type, "sdp": sdp}
		)
	)
	pc.ice_candidate_created.connect(func(media: String, index: int, name_str: String) -> void:
		await _http_request(
			HTTPClient.METHOD_POST,
			"/lobbies/%s/clients/%d/client_ice.json" % [current_code, my_peer_id],
			{"media": media, "index": index, "name": name_str}
		)
	)

	pc.create_offer()
	lobby_joined.emit(current_code)


func leave_lobby() -> void:
	if not current_code.is_empty() and is_host and multiplayer.multiplayer_peer != null:
		_rpc_host_closed_lobby.rpc("Host left the lobby.")
		_http_request(HTTPClient.METHOD_DELETE, "/lobbies/%s.json" % current_code, null)

	for peer_id in _peers.keys():
		var pc: WebRTCPeerConnection = _peers[peer_id]
		if pc != null:
			pc.close()
	_peers.clear()

	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	current_code = ""
	is_host = false
	my_peer_id = 0
	connected_peers.clear()
	_client_answer_applied = false
	_added_ice_keys.clear()


# --- HOST SIGNALING ---
func _host_poll_for_clients() -> void:
	_is_polling = true
	var clients_data: Variant = await _http_get("/lobbies/%s/clients.json" % current_code)
	_is_polling = false

	if clients_data is Dictionary:
		for key in clients_data.keys():
			var peer_id: int = int(key)
			var entry: Dictionary = clients_data[key]
			if not _peers.has(peer_id) and entry.has("offer"):
				if connected_peers.size() >= MAX_PLAYERS:
					continue
				_host_accept_client(peer_id, entry["offer"])

			if _peers.has(peer_id) and entry.has("client_ice"):
				var pc: WebRTCPeerConnection = _peers[peer_id]
				for ice_key in entry["client_ice"].keys():
					if _added_ice_keys.has(ice_key):
						continue
					_added_ice_keys[ice_key] = true
					var ice: Dictionary = entry["client_ice"][ice_key]
					pc.add_ice_candidate(ice["media"], int(ice["index"]), ice["name"])

	# Safety net: runs once per poll even if Firebase returns null
	if multiplayer.multiplayer_peer != null:
		var expected_count: int = multiplayer.get_peers().size() + 1
		if expected_count != connected_peers.size():
			_rebuild_and_sync_peers()


func _host_accept_client(peer_id: int, offer: Dictionary) -> void:
	var pc: WebRTCPeerConnection = _create_peer_connection(peer_id)
	_peers[peer_id] = pc
	_rtc_mp.add_peer(pc, peer_id)

	pc.session_description_created.connect(func(type: String, sdp: String) -> void:
		pc.set_local_description(type, sdp)
		await _http_request(
			HTTPClient.METHOD_PUT,
			"/lobbies/%s/clients/%d/answer.json" % [current_code, peer_id],
			{"type": type, "sdp": sdp}
		)
	)
	pc.ice_candidate_created.connect(func(media: String, index: int, name_str: String) -> void:
		await _http_request(
			HTTPClient.METHOD_POST,
			"/lobbies/%s/clients/%d/host_ice.json" % [current_code, peer_id],
			{"media": media, "index": index, "name": name_str}
		)
	)

	pc.set_remote_description(offer["type"], offer["sdp"])


# --- CLIENT SIGNALING ---

func _client_poll_for_host_answer() -> void:
	_is_polling = true
	var entry: Variant = await _http_get("/lobbies/%s/clients/%d.json" % [current_code, my_peer_id])
	_is_polling = false

	if not (entry is Dictionary) or not _peers.has(1):
		return

	var pc: WebRTCPeerConnection = _peers[1]

	# 1. Apply the host's answer FIRST, and wait until it's actually set
	if not _client_answer_applied:
		if not entry.has("answer"):
			return # Don't touch ICE candidates until the answer exists!
		var ans: Dictionary = entry["answer"]
		pc.set_remote_description(ans["type"], ans["sdp"])
		_client_answer_applied = true
		return # Let WebRTC process the remote description before adding ICE on the next poll

	# 2. Only add ICE candidates AFTER remote description is set
	if entry.has("host_ice"):
		for ice_key in entry["host_ice"].keys():
			if _added_ice_keys.has(ice_key):
				continue
			_added_ice_keys[ice_key] = true
			var ice: Dictionary = entry["host_ice"][ice_key]
			pc.add_ice_candidate(ice["media"], int(ice["index"]), ice["name"])


# --- HELPERS ---

func _create_peer_connection(_target_id: int) -> WebRTCPeerConnection:
	var pc: WebRTCPeerConnection = WebRTCPeerConnection.new()
	pc.initialize({"iceServers": ICE_SERVERS})
	return pc


func _generate_code(length: int) -> String:
	randomize()
	var result: String = ""
	for i in range(length):
		result += CODE_CHARS[randi() % CODE_CHARS.length()]
	return result


func _on_peer_connected(id: int) -> void:
	if is_host:
		_rebuild_and_sync_peers()
	else:
		if not connected_peers.has(id):
			connected_peers.append(id)
		connected_peers.sort()
		player_count_changed.emit(connected_peers.size())


func _on_peer_disconnected(id: int) -> void:
	if _peers.has(id):
		_peers.erase(id)

	if not is_host and id == 1:
		_handle_host_lost("Host disconnected.")
		return

	if is_host:
		_rebuild_and_sync_peers()
	else:
		connected_peers.erase(id)
		player_count_changed.emit(connected_peers.size())


func _on_connected_to_server() -> void:
	print("WebRTC connected to host!")
	# Failsafe: explicitly announce ourselves to the host in case the host missed peer_connected
	_rpc_client_announce.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_announce() -> void:
	if not is_host:
		return
	_rebuild_and_sync_peers()


func _on_connection_failed() -> void:
	lobby_error.emit("WebRTC connection failed.")


func _http_get(path: String) -> Variant:
	var http: HTTPRequest = HTTPRequest.new()
	add_child(http)
	var err: Error = http.request(firebase_url + path)
	if err != OK:
		http.queue_free()
		return null
	var response: Array = await http.request_completed
	http.queue_free()
	if response[1] != 200:
		return null
	return JSON.parse_string(response[3].get_string_from_utf8())


func _http_request(method: int, path: String, body: Variant) -> bool:
	var http: HTTPRequest = HTTPRequest.new()
	add_child(http)
	var json_str: String = "" if body == null else JSON.stringify(body)
	var headers: PackedStringArray = ["Content-Type: application/json"]
	var err: Error = http.request(firebase_url + path, headers, method, json_str)
	if err != OK:
		http.queue_free()
		return false
	var response: Array = await http.request_completed
	http.queue_free()
	return response[1] >= 200 and response[1] < 300

func _on_server_disconnected() -> void:
	if not is_host:
		_handle_host_lost("Host disconnected.")


func _handle_host_lost(reason: String) -> void:
	leave_lobby()
	host_disconnected.emit(reason)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_peer_list(peers: Array) -> void:
	var typed_peers: Array[int] = []
	for p in peers:
		typed_peers.append(int(p))
	connected_peers = typed_peers
	player_count_changed.emit(connected_peers.size())


@rpc("authority", "call_remote", "reliable")
func _rpc_host_closed_lobby(reason: String) -> void:
	_handle_host_lost(reason)

func _rebuild_and_sync_peers() -> void:
	if not is_host:
		return

	var live_peers: Array[int] = [1]
	if multiplayer.multiplayer_peer != null:
		for id in multiplayer.get_peers():
			if id != 1 and not live_peers.has(id):
				live_peers.append(id)

	live_peers.sort()
	connected_peers = live_peers
	_rpc_sync_peer_list.rpc(connected_peers)