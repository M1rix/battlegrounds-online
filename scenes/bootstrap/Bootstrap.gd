extends Node

@onready var _status: Label = $UI/Panel/Rows/Status
@onready var _button: Button = $UI/Panel/Rows/Connect
var _mesh: MeshInstance3D

var _native_test: bool = false
var _expect_rejection: bool = false

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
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
