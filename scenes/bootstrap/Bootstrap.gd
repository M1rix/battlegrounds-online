extends Node

@onready var _status: Label = $UI/Panel/Rows/Status
@onready var _button: Button = $UI/Panel/Rows/Connect
var _mesh: MeshInstance3D

var _native_test: bool = false
var _expect_rejection: bool = false

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--data-smoke") or args.has("--real-data-smoke"):
		_run_data_smoke(args.has("--real-data-smoke"))
		return
	if args.has("--lobby-server"):
		var lobby_error: Error = LobbySession.start_server(args.has("--dev-fixture"))
		if lobby_error != OK:
			printerr("M02_SERVER_ERROR: " + error_string(lobby_error))
			get_tree().quit(1)
		return
	var probe_mode: bool = args.has("--server") or args.has("--smoke-client") or args.has("--smoke-reject") or args.has("--probe")
	if OS.has_feature("web"):
		probe_mode = str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('probe')")) == "1"
	if not probe_mode:
		var lobby: PackedScene = load("res://scenes/lobby/MainLobby.tscn") as PackedScene
		$UI.hide()
		add_child(lobby.instantiate())
		return
	if OS.has_feature("web") and FileAccess.file_exists("res://data/generated/client/manifest.json"):
		if DBCManager.load_catalog() != OK:
			printerr("M01_WEB_DATA_ERROR")
			return
		print("M01_WEB_DATA_PASS")
	if DisplayServer.get_name() != "headless":
		var visual: PackedScene = load("res://scenes/bootstrap/PlaceholderWorld.tscn") as PackedScene
		var world: Node3D = visual.instantiate() as Node3D
		add_child(world)
		_mesh = world.get_node("Placeholder") as MeshInstance3D
	if args.has("--server"):
		var result: Error = NetworkSession.start_server()
		if result != OK:
			printerr("M00_SERVER_ERROR: " + error_string(result))
			get_tree().quit(1)
		return
	NetworkSession.status_changed.connect(_on_status)
	NetworkSession.probe_completed.connect(_on_probe)
	_button.pressed.connect(_connect)
	_native_test = args.has("--smoke-client") or args.has("--smoke-reject")
	_expect_rejection = args.has("--smoke-reject")
	if _native_test:
		_connect()
	elif OS.has_feature("web"):
		_connect()

func _process(delta: float) -> void:
	if is_instance_valid(_mesh):
		_mesh.rotate_y(delta * 0.55)

func _connect() -> void:
	_button.disabled = true
	var url: String = "ws://127.0.0.1:9080"
	if OS.has_feature("web"):
		var location: String = str(JavaScriptBridge.eval("window.location.host"))
		var scheme: String = str(JavaScriptBridge.eval("window.location.protocol"))
		url = ("wss://" if scheme == "https:" else "ws://") + location + "/ws"
	var version: int = 999 if _expect_rejection else NetworkSession.PROTOCOL_VERSION
	var result: Error = NetworkSession.connect_probe(url, version)
	if result != OK:
		_on_status("Connection error: " + error_string(result))
		if _native_test:
			get_tree().quit(1)

func _on_status(message: String) -> void:
	_status.text = message
	_button.disabled = message == "Connecting..."

func _on_probe(accepted: bool) -> void:
	if _native_test:
		get_tree().quit(0 if accepted != _expect_rejection else 1)

func _run_data_smoke(real_data: bool) -> void:
	var result: Error = DBCManager.load_catalog()
	if result != OK:
		printerr("M01_DATA_LOAD_FAILED: " + error_string(result))
		get_tree().quit(1)
		return
	var map_id: int = 489 if real_data else 900001
	var row: Dictionary = DBCManager.get_definition("maps", map_id)
	var expected: String = "PVPZone03" if real_data else "Synthetic test map"
	var field: String = "directory" if real_data else "name"
	if row.get(field) != expected or not DBCManager.get_definition("maps", 999999).is_empty():
		get_tree().quit(1)
		return
	row[field] = "tampered"
	if DBCManager.get_definition("maps", map_id).get(field) != expected:
		get_tree().quit(1)
		return
	if real_data and DBCManager.get_definition("spells", 133).is_empty():
		get_tree().quit(1)
		return
	print("M01_GODOT_REAL_DATA_PASS" if real_data else "M01_GODOT_DATA_PASS")
	get_tree().quit(0)
