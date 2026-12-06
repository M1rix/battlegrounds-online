extends SceneTree
## Explicit native loopback test server. Not a normal launcher option.
const Registry = preload("res://tests/support/M05ActiveRegistry.gd")
const HealthSchedule = preload("res://server/combat/SourceHealthSchedule.gd")
const Cannibalize=preload("res://server/combat/CannibalizeController.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.has_feature("web") or OS.get_environment("M05_ACTIVE_TEST")!="1":
		printerr("M05_ACTIVE_TEST_EXPLICIT_OPT_IN_REQUIRED")
		quit(1)
		return
	var health: HealthSchedule = HealthSchedule.new()
	if health.load_pinned(0)!=OK:
		printerr("M05_ACTIVE_TEST_HEALTH_DATA_INVALID: run setup-data.bat")
		quit(1)
		return
	var utility: Cannibalize=Cannibalize.new()
	if utility.load_pinned()!=OK:
		printerr("M05_ACTIVE_TEST_UTILITY_DATA_INVALID: run setup-data.bat")
		quit(1)
		return
	var registry: Registry = Registry.new()
	if registry.book.load_rank_preview(registry.book.CLIENT_SHA)!=OK:
		printerr("M05_ACTIVE_TEST_SOURCE_LOAD_FAILED")
		quit(1)
		return
	var session: Node = root.get_node_or_null("LobbySession")
	if session==null or session.call("start_server",false)!=OK:
		printerr("M05_ACTIVE_TEST_START_FAILED")
		quit(1)
		return
	var host: Node = session.get("_host")
	host.set("_matches",registry)
	if OS.get_environment("M05_PERSISTED_TEST")=="1":
		host.call("enable_inventory_acceptance")
	print("M05_ACTIVE_TEST_SERVER_READY")
