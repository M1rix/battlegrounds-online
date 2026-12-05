extends Node3D
const FlagRules = preload("res://domain/ctf/FlagRules.gd")
const Rules = preload("res://domain/movement/ArenaRules.gd")
const Prediction = preload("res://domain/movement/Prediction.gd")
const Hero = preload("res://scenes/hero/WoWHero.gd")
const HERO_SCENE = preload("res://scenes/hero/Hero.tscn")
var _prediction: Prediction = Prediction.new()
var _heroes: Dictionary = {}
var _samples: Array[Dictionary] = []
var _last_tick: int = -1
var _received_at: int = 0
var _match_id: String = ""
var _self_id: String = ""
var _target: String = ""
var _team: int = 0
var _yaw: float = 0.0
var _pitch: float = 0.38
var _distance: float = 6.5
var _keys: Dictionary = {}
var _look: bool = false
var _camera: Camera3D
var _info: Label
var _target_info: Label
var _actions: Array[Button] = []
var _selected_slot: int = 0
var _authoritative: Vector2 = Vector2.ZERO
var _test_window: JavaScriptObject
var _test_callback: JavaScriptObject
var _test_axis: Vector2 = Vector2.ZERO
var _test_override: bool = false
var _test_elapsed: float = 0.0
var _test_remaining: int = 0
var _test_end_seq: int = 0
var _input_suppressed: bool = false
var _pick_pending: bool = false
var _pick_screen: Vector2 = Vector2.ZERO
var _last_pick: String = ""
var _ctf: Dictionary = {}
var _combat_rows: Dictionary = {}
var _flag_meshes: Dictionary = {}
var _score: Label
var _resources: Label
var _notice: Label
var _result: Label
var _flag_button: Button
var _motion_scale: float = 1.0
var _was_alive: bool = true

func _ready() -> void:
	_match_id = str(LobbySession.view()["snapshot"].get("match", ""))
	_build_world()
	_build_hud()
	LobbySession.match_changed.connect(_receive)
	LobbySession.changed.connect(_status_changed)
	if OS.has_feature("web") and not DBCManager.get_definition("maps", 900001).is_empty():
		if str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('m02test')")) == "1":
			_test_window = JavaScriptBridge.get_interface("window")
			_test_callback = JavaScriptBridge.create_callback(_test_command)
			_test_window.m03Command = _test_callback
	var latest: Dictionary = LobbySession.latest_match()
	if not latest.is_empty():
		_receive(latest)

func _exit_tree() -> void:
	_clear_input()
	if _test_window != null:
		_test_window.m03State = "{}"
		_test_window.m03Command = null

func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	node.material_override = material
	add_child(node)

func _build_world() -> void:
	var environment: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#31465c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c6d8ea")
	env.ambient_light_energy = 0.65
	environment.environment = env
	add_child(environment)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	light.light_energy = 1.25
	add_child(light)
	_box(Vector3(36, 0.2, 36), Vector3(0, -0.1, 0), Color("#57705b"))
	for index: int in range(-18, 19, 3):
		_box(Vector3(0.025, 0.015, 36), Vector3(index, 0.01, 0), Color("#435747"))
		_box(Vector3(36, 0.015, 0.025), Vector3(0, 0.01, index), Color("#435747"))
	for wall: Rect2 in Rules.WALLS:
		var center: Vector2 = wall.get_center()
		_box(Vector3(wall.size.x, 2.5, wall.size.y), Vector3(center.x, 1.25, center.y), Color("#84909a"))
	for sign_value: float in [-1.0, 1.0]:
		_box(Vector3(36, 1.4, 0.3), Vector3(0, 0.7, sign_value * 18), Color("#65717c"))
		_box(Vector3(0.3, 1.4, 36), Vector3(sign_value * 18, 0.7, 0), Color("#65717c"))
		_box(Vector3(10, 0.03, 4), Vector3(0, 0.025, sign_value * 11), Color("#326ca0") if sign_value > 0 else Color("#a3423f"))
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 72
	add_child(_camera)
	_camera.position = Vector3(0, 8, 12)
	_camera.look_at(Vector3.ZERO)

func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var root: Control = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var top: VBoxContainer = VBoxContainer.new()
	top.position = Vector2(12, 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	_info = Label.new()
	_info.text = "PRACTICE ARENA • M03 • ожидание сервера"
	top.add_child(_info)
	_target_info = Label.new()
	_target_info.text = "Цель: —"
	top.add_child(_target_info)
	var hints: Label = Label.new()
	hints.text = "WASD • ПКМ: камера / поворот • Tab / ЛКМ: цель • Esc: освободить мышь"
	hints.add_theme_font_size_override("font_size", 14)
	top.add_child(hints)
	_score = Label.new()
	_resources = Label.new()
	_notice = Label.new()
	top.add_child(_score)
	top.add_child(_resources)
	top.add_child(_notice)
	_flag_button = Button.new()
	_flag_button.text = "F • Флаг"
	_flag_button.pressed.connect(func() -> void: LobbySession.send("interact"))
	top.add_child(_flag_button)
	_flag_button.hide()
	_result = Label.new()
	_result.add_theme_font_size_override("font_size", 28)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result.offset_left = -260
	_result.offset_right = 260
	_result.offset_top = -55
	_result.offset_bottom = 55
	_result.add_theme_color_override("font_shadow_color", Color.BLACK)
	_result.add_theme_constant_override("shadow_offset_x", 2)
	_result.add_theme_constant_override("shadow_offset_y", 2)
	_result.hide()
	var leave: Button = Button.new()
	leave.text = "В лобби"
	leave.pressed.connect(func() -> void: _clear_input(); LobbySession.send("leave"))
	root.add_child(leave)
	leave.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -112
	leave.offset_right = -12
	leave.offset_top = 12
	leave.offset_bottom = 45
	var bar: HBoxContainer = HBoxContainer.new()
	root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -270
	bar.offset_right = 270
	bar.offset_top = -62
	bar.offset_bottom = -10
	for slot: int in range(1, 10):
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2(54, 48)
		button.text = "%d\n%s" % [slot, ["Frost", "Fire", "Armor", "Blast", "—", "—", "—", "—", "—"][slot-1]]
		button.toggle_mode = true
		button.pressed.connect(_action.bind(slot))
		bar.add_child(button)
		_actions.append(button)

func _receive(snapshot: Dictionary) -> void:
	if str(snapshot.get("match", "")) != _match_id or int(snapshot["tick"]) <= _last_tick:
		return
	_last_tick = int(snapshot["tick"])
	_received_at = Time.get_ticks_msec()
	_self_id = str(snapshot["self"])
	_target = str(snapshot["target"])
	_ctf = snapshot.get("ctf", {}).duplicate(true)
	_combat_rows.clear()
	var seen: Dictionary = {}
	var frame: Dictionary = {"tick": _last_tick, "players": {}}
	for row: Variant in snapshot["players"]:
		var id: String = str(row["id"])
		seen[id] = true
		_combat_rows[id] = row.duplicate(true)
		var pos: Vector2 = Vector2(float(row["x"]), float(row["z"]))
		var angle: float = float(row["yaw"])
		frame["players"][id] = {"position": pos, "yaw": angle}
		if not _heroes.has(id):
			var hero: Hero = HERO_SCENE.instantiate() as Hero
			add_child(hero)
			hero.setup(id, int(row["team"]), id == _self_id)
			hero.position = Vector3(pos.x, 0, pos.y)
			hero.rotation.y = angle
			_heroes[id] = hero
		var actor: Hero = _heroes[id]
		actor.set_selected(id == _target, id == _self_id)
		actor.set_online(bool(row["online"]))
		actor.visible = int(row.get("hp", 1)) > 0
		actor.collision_layer = 2 if actor.visible else 0
		if id == _self_id:
			_team = int(row["team"])
			_authoritative = pos
			var alive: bool = int(row.get("hp", 1)) > 0
			if alive != _was_alive:
				_clear_input()
				for pending: Dictionary in _prediction.pending:
					pending["axis"] = Vector2.ZERO
				_was_alive = alive
			_motion_scale = 0.0 if not alive or _ctf.get("phase", "ACTIVE") != "ACTIVE" else (0.6 if _last_tick < int(row.get("slow", 0)) else 1.0)
			var first: bool = not _prediction.initialized
			_prediction.reconcile(pos, angle, int(snapshot["ack"]))
			if first:
				_yaw = angle
	for id: Variant in _heroes.keys():
		if not seen.has(id):
			var actor: Hero = _heroes[id]
			actor.queue_free()
			_heroes.erase(id)
	_samples.append(frame)
	while _samples.size() > 8:
		_samples.pop_front()
	_target_info.text = "Цель: " + (_target if not _target.is_empty() else "—")
	_update_ctf()

func _physics_process(_delta: float) -> void:
	if _pick_pending:
		_pick_pending = false
		_pick(_pick_screen)
	if not _prediction.initialized:
		return
	var axis: Vector2 = _axis() if _motion_scale > 0.0 else Vector2.ZERO
	var frame: Dictionary = _prediction.issue(axis.limit_length(1.0) * _motion_scale, _yaw)
	if not frame.is_empty():
		LobbySession.submit_input(_match_id, int(frame["seq"]), axis, _yaw)
		if _test_remaining > 0:
			_test_remaining -= 1
			if _test_remaining == 0:
				_test_end_seq = int(frame["seq"])
				_test_axis = Vector2.ZERO

func _axis() -> Vector2:
	if _input_suppressed:
		return Vector2.ZERO
	if _test_override:
		return _test_axis
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return Vector2.ZERO
	return Vector2(float(bool(_keys.get(KEY_D, false))) - float(bool(_keys.get(KEY_A, false))),
		float(bool(_keys.get(KEY_S, false))) - float(bool(_keys.get(KEY_W, false))))

func _process(delta: float) -> void:
	if not _prediction.initialized or not _heroes.has(_self_id):
		return
	var local: Hero = _heroes[_self_id]
	var destination: Vector3 = Vector3(_prediction.position.x, 0, _prediction.position.y)
	local.position = destination if local.position.distance_to(destination) > 2.0 else local.position.lerp(destination, minf(1.0, delta * 22.0))
	local.rotation.y = _yaw
	_render_remote()
	var focus: Vector3 = local.position + Vector3(0, 1.3, 0)
	var offset: Vector3 = Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance
	_camera.position = focus + offset
	_camera.look_at(focus)
	_info.text = ("PRACTICE ARENA • M03" if _ctf.is_empty() else "WARSONG GULCH • PLACEHOLDER • M04") + "   |   %s   |   x %.1f  z %.1f" % [_self_id, _prediction.position.x, _prediction.position.y]
	if _test_window != null:
		_test_elapsed += delta
		if _test_elapsed >= 0.1:
			_test_elapsed = 0.0
			_publish_test()

func _render_remote() -> void:
	if _samples.is_empty():
		return
	var render_tick: float = minf(float(_last_tick), float(_last_tick) - 3.0 + float(Time.get_ticks_msec() - _received_at) * Rules.HZ / 1000.0)
	var before: Dictionary = _samples[0]
	var after: Dictionary = _samples[-1]
	for index: int in range(_samples.size()):
		if float(_samples[index]["tick"]) <= render_tick:
			before = _samples[index]
		if float(_samples[index]["tick"]) >= render_tick:
			after = _samples[index]
			break
	var alpha: float = clampf((render_tick - float(before["tick"])) / maxf(1.0, float(after["tick"] - before["tick"])), 0, 1)
	for id: Variant in _heroes:
		if id == _self_id or not after["players"].has(id):
			continue
		var actor: Hero = _heroes[id]
		var next: Dictionary = after["players"][id]
		var previous: Dictionary = before["players"].get(id, next)
		var a: Vector2 = previous["position"]
		var b: Vector2 = next["position"]
		var pos: Vector2 = a.lerp(b, alpha)
		actor.position = Vector3(pos.x, 0, pos.y)
		actor.rotation.y = lerp_angle(float(previous["yaw"]), float(next["yaw"]), alpha)

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key in [KEY_W, KEY_A, KEY_S, KEY_D]:
			if event.pressed and not event.echo:
				_input_suppressed = false
			_keys[key] = event.pressed and not _input_suppressed
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.echo:
			if key == KEY_ESCAPE:
				_clear_input()
				get_viewport().set_input_as_handled()
			elif key == KEY_F and not _ctf.is_empty():
				LobbySession.send("interact")
				get_viewport().set_input_as_handled()
			elif key == KEY_TAB:
				LobbySession.send("target", "", 0, 1)
				get_viewport().set_input_as_handled()
			elif key >= KEY_1 and key <= KEY_9:
				_action(key - KEY_1 + 1)
				get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_look = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _look else Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and _look:
		_yaw = wrapf(_yaw - event.relative.x * 0.005, -PI, PI)
		_pitch = clampf(_pitch + event.relative.y * 0.004, 0.12, 1.15)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and not _look:
			_pick_screen = event.position
			_pick_pending = true
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(3.0, _distance - 0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(11.0, _distance + 0.5)

func _pick(screen: Vector2) -> void:
	var origin: Vector3 = _camera.project_ray_origin(screen)
	var direction: Vector3 = _camera.project_ray_normal(screen)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + direction * 80.0, 2)
	if _heroes.has(_self_id):
		var local: Hero = _heroes[_self_id]
		query.exclude = [local.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_last_pick = "MISS"
	if hit.is_empty():
		LobbySession.send("target")
		return
	var hero: Hero = hit.get("collider") as Hero
	if hero != null:
		_last_pick = hero.entity_id
		if hero.team != _team:
			LobbySession.send("target", hero.entity_id)

func _action(slot: int) -> void:
	_selected_slot = slot
	for index: int in range(_actions.size()):
		_actions[index].set_pressed_no_signal(index + 1 == slot)
	LobbySession.send("action", "", 0, slot)

func _status_changed() -> void:
	var status: String = str(LobbySession.view()["status"])
	if not _ctf.is_empty():
		_notice.text = status
	if status == "ACTION_NOT_IMPLEMENTED":
		_target_info.text = "Цель: " + _target + " • способность пока не реализована (M04–M05)"

func _clear_input() -> void:
	_keys.clear()
	_pick_pending = false
	_test_axis = Vector2.ZERO
	_test_remaining = 0
	_test_override = false
	_input_suppressed = true
	_look = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_input()

func _publish_test() -> void:
	var actors: Dictionary = {}
	for id: Variant in _heroes:
		var hero: Hero = _heroes[id]
		var screen: Vector2 = _camera.unproject_position(hero.position + Vector3(0, 0.9, 0))
		actors[id] = {"position": [hero.position.x, hero.position.z], "screen": [screen.x, screen.y], "behind": _camera.is_position_behind(hero.position)}
	var axis: Vector2 = _axis()
	_test_window.m03State = JSON.stringify({"match": _match_id, "tick": _last_tick, "self": _self_id,
		"target": _target, "slot": _selected_slot, "predicted": [_prediction.position.x, _prediction.position.y],
		"authoritative": [_authoritative.x, _authoritative.y], "ack": _prediction.acknowledged,
		"seq": _prediction.sequence, "pending": _prediction.pending.size(), "corrections": _prediction.corrections,
		"max_error": _prediction.max_error, "axis": [axis.x, axis.y], "yaw": _yaw,
		"ctf": _ctf, "combat": _combat_rows, "result_visible": _result.is_visible_in_tree(), "result_text": _result.text, "drive_remaining": _test_remaining, "drive_end_seq": _test_end_seq, "actors": actors, "last_pick": _last_pick, "looking": _look, "viewport": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]})

func _test_command(args: Array) -> void:
	if args.is_empty():
		return
	match str(args[0]):
		"drive":
			_input_suppressed = false
			_test_override = true
			_test_axis = Vector2(float(args[1]), float(args[2]))
			_test_remaining = clampi(int(args[3]), 1, 180)
			_test_end_seq = 0
		"axis":
			_test_remaining = 0
			_input_suppressed = false
			_test_override = true
			_test_axis = Vector2(float(args[1]), float(args[2]))
		"stop":
			_clear_input()
		"yaw":
			_yaw = wrapf(float(args[1]), -PI, PI)
		"bad_frame":
			LobbySession.submit_input(_match_id, _prediction.sequence + 1, Vector2(100, 100), _yaw)
		"blur":
			_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		"target":
			LobbySession.send("target", str(args[1]))

func _update_ctf() -> void:
	if _ctf.is_empty():
		return
	_flag_button.show()
	for flag: Variant in _ctf["flags"]:
		var team: int = int(flag["team"])
		if not _flag_meshes.has(team):
			var marker: Node3D = Node3D.new()
			var pole: MeshInstance3D = MeshInstance3D.new()
			var pole_mesh: CylinderMesh = CylinderMesh.new()
			pole_mesh.top_radius = 0.06
			pole_mesh.bottom_radius = 0.06
			pole_mesh.height = 2.6
			pole.mesh = pole_mesh
			pole.position.y = 1.3
			marker.add_child(pole)
			var cloth: MeshInstance3D = MeshInstance3D.new()
			var mesh: BoxMesh = BoxMesh.new()
			mesh.size = Vector3(0.9, 0.65, 0.1)
			cloth.mesh = mesh
			cloth.position = Vector3(0.45, 2.2, 0)
			var mat: StandardMaterial3D = StandardMaterial3D.new()
			mat.albedo_color = Color("#49a6ff") if team == 1 else Color("#fa544d")
			cloth.material_override = mat
			marker.add_child(cloth)
			add_child(marker)
			_flag_meshes[team] = marker
		var node: Node3D = _flag_meshes[team]
		node.position = Vector3(float(flag["x"]), 0.0, float(flag["z"]))
		node.visible = flag["state"] != "RESPAWNING"
	var remaining: int = ceili(float(_ctf["remaining"]) / 30.0)
	_score.text = "Alliance %d : %d Horde  •  %02d:%02d  •  A %s / H %s" % [
		_ctf["score_a"], _ctf["score_h"], remaining / 60, remaining % 60, _ctf["flags"][0]["state"], _ctf["flags"][1]["state"]]
	var own: Dictionary = _combat_rows.get(_self_id, {})
	var enemy: Dictionary = _combat_rows.get(_target, {})
	_resources.text = "HP %s/%s  •  Mana %s/%s  •  Target HP %s  •  K/D %s/%s" % [
		own.get("hp", 0), own.get("max_hp", 100), own.get("mana", 0), own.get("max_mana", 250),
		enemy.get("hp", "—"), own.get("kills", 0), own.get("deaths", 0)]
	if int(own.get("hp", 1)) == 0:
		_resources.text += " • Respawn %ds" % ceili(float(maxi(0, int(own["respawn"]) - _last_tick)) / 30.0)
	elif int(own.get("cast", 0)) != 0:
		_resources.text += " • Cast %d" % int(own["cast"])
	_flag_button.disabled = int(own.get("hp", 0)) == 0 or _ctf["phase"] != "ACTIVE"
	for index: int in range(_actions.size()):
		_actions[index].disabled = index not in [0, 1, 3] or _ctf["phase"] != "ACTIVE" or int(own.get("hp", 0)) <= 0
	if _ctf["phase"] == "FINISHED":
		_result.show()
		var winner: int = int(_ctf["winner"])
		var title: String = "DRAW" if winner == 0 else ("VICTORY" if winner == _team else "DEFEAT")
		_result.text = "%s  %d : %d\nВозврат в лобби через %d с" % [title, _ctf["score_a"], _ctf["score_h"],
			ceili(float(maxi(0, int(_ctf["close_tick"]) - _last_tick)) / 30.0)]
		_clear_input()
