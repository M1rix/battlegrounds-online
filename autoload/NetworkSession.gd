extends Node
## M00 only: versioned echo proof. NOT production authentication.

signal status_changed(message: String)
signal probe_completed(accepted: bool)

const PROTOCOL_VERSION: int = 1
const CONTENT_VERSION: String = "m00-placeholder-v1"
const SERVER_PORT: int = 9080
const MAX_PEERS: int = 4
const TIMEOUT_MS: int = 10000
const AUTHORITY_ID: int = 1
const MAX_PACKET_BYTES: int = 16384

var _transport: WebSocketMultiplayerPeer
var _server_mode: bool = false
var _pending: bool = false
var _deadline: int = 0
var _nonce: int = 0
var _requested_version: int = PROTOCOL_VERSION
var _peer_deadlines: Dictionary = {}
var _probed: Dictionary = {}

func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func start_server() -> Error:
	_close()
	_server_mode = true
	_transport = WebSocketMultiplayerPeer.new()
	_transport.inbound_buffer_size = 65536
	_transport.outbound_buffer_size = 65536
	_transport.max_queued_packets = 32
	var result: Error = _transport.create_server(SERVER_PORT, "127.0.0.1")
	if result != OK:
		_close()
		return result
	multiplayer.multiplayer_peer = _transport
	print("M00_SERVER_READY")
	return OK

func connect_probe(url: String, version: int = PROTOCOL_VERSION) -> Error:
	_close()
	_server_mode = false
	_requested_version = version
	_transport = WebSocketMultiplayerPeer.new()
	_transport.inbound_buffer_size = 65536
	_transport.outbound_buffer_size = 65536
	_transport.max_queued_packets = 32
	var result: Error = _transport.create_client(url)
	if result != OK:
		_close()
		return result
	_pending = true
	_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	multiplayer.multiplayer_peer = _transport
	status_changed.emit("Connecting...")
	return OK

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if _server_mode:
		for key: Variant in _peer_deadlines.keys():
			var peer_id: int = int(key)
			if now >= int(_peer_deadlines[peer_id]):
				_peer_deadlines.erase(peer_id)
				_transport.disconnect_peer(peer_id)
	elif _pending and now >= _deadline:
		_fail("Probe timeout")

func _on_connected() -> void:
	if not _pending:
		return
	_nonce = int(Time.get_ticks_usec() % 2147483647)
	hello.rpc_id(AUTHORITY_ID, _requested_version, CONTENT_VERSION, _nonce)

func _on_peer_connected(peer_id: int) -> void:
	if not _server_mode:
		return
	if _peer_deadlines.size() + _probed.size() >= MAX_PEERS:
		_transport.disconnect_peer(peer_id)
		return
	_peer_deadlines[peer_id] = Time.get_ticks_msec() + TIMEOUT_MS

func _on_peer_disconnected(peer_id: int) -> void:
	_peer_deadlines.erase(peer_id)
	_probed.erase(peer_id)

@rpc("any_peer", "call_remote", "reliable")
func hello(version: int, content: String, nonce: int) -> void:
	if not _server_mode or not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id <= AUTHORITY_ID or not _peer_deadlines.has(peer_id):
		return
	_peer_deadlines.erase(peer_id)
	_probed[peer_id] = true
	var accepted: bool = version == PROTOCOL_VERSION and content == CONTENT_VERSION and nonce >= 0
	hello_result.rpc_id(peer_id, PROTOCOL_VERSION, CONTENT_VERSION, nonce, accepted)
	print("M00_SERVER_PROBE_ACCEPTED" if accepted else "M00_SERVER_PROBE_REJECTED")

@rpc("authority", "call_remote", "reliable")
func hello_result(version: int, content: String, nonce: int, accepted: bool) -> void:
	if _server_mode or not _pending or multiplayer.get_remote_sender_id() != AUTHORITY_ID:
		return
	if version != PROTOCOL_VERSION or content != CONTENT_VERSION or nonce != _nonce:
		_fail("Invalid response")
		return
	_pending = false
	status_changed.emit("Connected: M00 WSS/RPC proof" if accepted else "Protocol rejected")
	print("M00_PROBE_PASS" if accepted else "M00_PROBE_REJECTED")
	probe_completed.emit(accepted)

func _on_connection_failed() -> void:
	if _pending:
		_fail("Connection failed")

func _on_server_disconnected() -> void:
	if _pending:
		_fail("Server disconnected")
	else:
		status_changed.emit("Disconnected")

func _fail(message: String) -> void:
	_pending = false
	_close()
	status_changed.emit(message)
	printerr("M00_PROBE_ERROR: " + message)

func _close() -> void:
	_pending = false
	_server_mode = false
	_peer_deadlines.clear()
	_probed.clear()
	if _transport != null:
		_transport.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_transport = null
