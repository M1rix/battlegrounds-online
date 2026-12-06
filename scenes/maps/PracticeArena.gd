extends Node3D
const WowStyle = preload("res://ui/WowTheme.gd")
const SpellBookPanel = preload("res://ui/SpellBookPanel.gd")
const UnitFrame = preload("res://ui/UnitFrame.gd")
const MiniMap = preload("res://ui/ArenaMinimap.gd")
const SPELL_ICONS: Array[Texture2D] = [preload("res://ui/icons/frost.svg"), preload("res://ui/icons/fire.svg"), preload("res://ui/icons/armor.svg"), preload("res://ui/icons/blast.svg")]
const SPELL_NAMES: Array[String] = ["Frostbolt", "Fireball", "Frost Armor", "Fire Blast"]
const FlagRules = preload("res://domain/ctf/FlagRules.gd")
const Rules = preload("res://domain/movement/ArenaRules.gd")
const Prediction = preload("res://domain/movement/Prediction.gd")
const Hero = preload("res://scenes/hero/WoWHero.gd")
const HERO_SCENE = preload("res://scenes/hero/Hero.tscn")
var _prediction: Prediction = Prediction.new()
var _heroes: Dictionary = {}
const ProjectileView=preload("res://scenes/maps/ProjectileView.gd")
var _projectile_view: ProjectileView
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
var _last_combat_mode_diagnostic: String = ""
var _combat_rows: Dictionary = {}
var _flag_meshes: Dictionary = {}
var _score: Label
var _resources: Label
var _notice: Label
var _result: Label
var _flag_button: Button
var _player_frame: UnitFrame
var _enemy_frame: UnitFrame
var _objectives: PanelContainer
var _action_panel: PanelContainer
var _chat_panel: PanelContainer
var _minimap: MiniMap
var _cast_bar: ProgressBar
var _cast_label: Label
var _gcd_bar: ProgressBar
var _result_panel: PanelContainer
var _cooldown_labels: Array[Label] = []
var _chat_input: LineEdit
var _chat_view: RichTextLabel
var _chat_channel: String = "general"
var _chat_tabs: Dictionary = {}
var _chat_events: PackedStringArray = []
var _last_combat_event: String = ""
var _motion_scale: float = 1.0
var _forced_yaw: float=0.0
var _was_alive: bool = true
# Test-only bounded observation of the last visible cast/channel per ID.
var _test_cast_seen: Dictionary = {}
var _spellbook: SpellBookPanel
var _spellbook_button: Button

func _ready() -> void:
	_match_id = str(LobbySession.view()["snapshot"].get("match", ""))
	_build_world()
	_projectile_view=ProjectileView.new()
	add_child(_projectile_view)
	_build_hud()
	LobbySession.match_changed.connect(_receive)
	LobbySession.changed.connect(_status_changed)
	if preload("res://ui/BrowserTestGate.gd").enabled():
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

func _passive_panel(parent: Control, at: Vector2, extent: Vector2) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", WowStyle.frame(Color("#16130fe6"), WowStyle.EDGE, 6, 2))
	parent.add_child(panel)
	panel.position = at
	panel.size = extent
	return panel

func _label(text: String, color: Color = WowStyle.CREAM, font_size: int = 13) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_color_override("font_color", color)
	result.add_theme_font_size_override("font_size", font_size)
	return result

func _build_hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var root: Control = Control.new()
	root.name = "WoWHUD"
	root.theme = WowStyle.make()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_frame = UnitFrame.new()
	_player_frame.name = "PlayerFrame"
	root.add_child(_player_frame)
	_player_frame.position = Vector2(10, 10)
	_player_frame.hide()
	_enemy_frame = UnitFrame.new()
	_enemy_frame.name = "TargetFrame"
	root.add_child(_enemy_frame)
	_enemy_frame.position = Vector2(188, 10)
	_enemy_frame.hide()
	var objectives: PanelContainer = _passive_panel(root, Vector2.ZERO, Vector2(230, 54))
	_objectives = objectives
	objectives.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	objectives.offset_left = -114
	objectives.offset_right = 114
	objectives.offset_top = 8
	objectives.offset_bottom = 62
	var objectives_col: VBoxContainer = VBoxContainer.new()
	objectives_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objectives_col.add_theme_constant_override("separation", 2)
	objectives.add_child(objectives_col)
	_info = _label("ПОЛЕ БОЯ", WowStyle.GOLD, 14)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objectives_col.add_child(_info)
	_score = _label("", WowStyle.CREAM, 13)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objectives_col.add_child(_score)
	_resources = _label("", WowStyle.MUTED, 12)
	_resources.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objectives_col.add_child(_resources)
	var map_frame: PanelContainer = _passive_panel(root, Vector2.ZERO, Vector2(142, 170))
	map_frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_frame.offset_left = -150
	map_frame.offset_right = -8
	map_frame.offset_top = 8
	map_frame.offset_bottom = 178
	var map_col: VBoxContainer = VBoxContainer.new()
	map_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_frame.add_child(map_col)
	var map_title: Label = _label("Карта поля боя", WowStyle.GOLD, 12)
	map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_col.add_child(map_title)
	_minimap = MiniMap.new()
	_minimap.name = "Minimap"
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.custom_minimum_size = Vector2(124, 124)
	map_col.add_child(_minimap)
	var leave: Button = Button.new()
	leave.text = "В лобби"
	leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(func() -> void: _clear_input(); LobbySession.send("leave"))
	map_col.add_child(leave)
	_flag_button = Button.new()
	_flag_button.text = "F • Флаг"
	_flag_button.focus_mode = Control.FOCUS_NONE
	_flag_button.tooltip_text = "Подобрать вражеский / вернуть свой флаг"
	_flag_button.pressed.connect(func() -> void: LobbySession.send("interact"))
	map_col.add_child(_flag_button)
	_flag_button.hide()
	_spellbook_button=Button.new()
	_spellbook_button.text="P • Заклинания"
	_spellbook_button.focus_mode=Control.FOCUS_NONE
	_spellbook_button.pressed.connect(_toggle_spellbook)
	map_col.add_child(_spellbook_button)
	_spellbook_button.hide()
	_notice = _label("", Color("#ffb16e"), 14)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_notice)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.offset_left = -235
	_notice.offset_right = 235
	_notice.offset_top = -125
	_notice.offset_bottom = -101
	_target_info = _label("", WowStyle.GOLD, 12)
	_target_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_target_info)
	_target_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_target_info.offset_left = -220
	_target_info.offset_right = 220
	_target_info.offset_top = -98
	_target_info.offset_bottom = -78
	var action_panel: PanelContainer = _passive_panel(root, Vector2.ZERO, Vector2(442, 72))
	_action_panel = action_panel
	action_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	action_panel.offset_left = -228
	action_panel.offset_right = 228
	action_panel.offset_top = -76
	action_panel.offset_bottom = -7
	var action_col: VBoxContainer = VBoxContainer.new()
	action_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_col.add_theme_constant_override("separation", 3)
	action_panel.add_child(action_col)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 3)
	action_col.add_child(bar)
	for slot: int in range(1, 10):
		var button: Button = Button.new()
		button.name = "ActionSlot%d" % slot
		button.custom_minimum_size = Vector2(43, 43)
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		if slot <= SPELL_ICONS.size():
			button.icon = SPELL_ICONS[slot-1]
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.tooltip_text = "%s  [%d]" % [SPELL_NAMES[slot-1], slot]
		else:
			button.tooltip_text = "Пустой слот [%d]" % slot
		button.add_theme_stylebox_override("normal", WowStyle.frame(Color("#15120f"), Color("#99824c"), 3, 2))
		button.add_theme_stylebox_override("hover", WowStyle.frame(Color("#392b16"), WowStyle.GOLD, 3, 2))
		button.add_theme_stylebox_override("pressed", WowStyle.frame(Color("#54411d"), WowStyle.GOLD, 3, 2))
		button.add_theme_stylebox_override("disabled", WowStyle.frame(Color("#1a1815"), Color("#554a33"), 3, 2))
		button.pressed.connect(_action.bind(slot))
		bar.add_child(button)
		_actions.append(button)
		var hotkey: Label = _label(str(slot), WowStyle.CREAM, 11)
		button.add_child(hotkey)
		hotkey.position = Vector2(3, 1)
		var cooldown: Label = _label("", Color.WHITE, 17)
		cooldown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cooldown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_child(cooldown)
		cooldown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_cooldown_labels.append(cooldown)
	_gcd_bar = WowStyle.meter(WowStyle.CAST, 5)
	_gcd_bar.max_value = 45
	action_col.add_child(_gcd_bar)
	_cast_bar = WowStyle.meter(WowStyle.CAST, 18)
	root.add_child(_cast_bar)
	_cast_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_cast_bar.offset_left = -136
	_cast_bar.offset_right = 136
	_cast_bar.offset_top = -97
	_cast_bar.offset_bottom = -79
	_cast_label = _label("", Color.WHITE, 12)
	_cast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cast_bar.add_child(_cast_label)
	_cast_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cast_bar.hide()
	_build_chat(root)
	_spellbook=SpellBookPanel.new()
	root.add_child(_spellbook)
	_spellbook.conjure_requested.connect(func(spell_id: int) -> void: LobbySession.send("conjure","",0,spell_id))
	_spellbook.consume_requested.connect(func(item_id: int) -> void: LobbySession.send("consume","",0,item_id))
	_spellbook.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_spellbook.offset_left=-244
	_spellbook.offset_right=244
	_spellbook.offset_top=-184
	_spellbook.offset_bottom=184
	_spellbook.hide()
	_result_panel = _passive_panel(root, Vector2.ZERO, Vector2(480, 140))
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -240
	_result_panel.offset_right = 240
	_result_panel.offset_top = -70
	_result_panel.offset_bottom = 70
	_result = _label("", WowStyle.GOLD, 23)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_result_panel.add_child(_result)
	_result_panel.hide()
	_result.hide()

func _build_chat(root: Control) -> void:
	var chat: PanelContainer = _passive_panel(root, Vector2.ZERO, Vector2(225, 130))
	_chat_panel = chat
	chat.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chat.offset_left = 7
	chat.offset_right = 232
	chat.offset_top = -142
	chat.offset_bottom = -7
	var col: VBoxContainer = VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	chat.add_child(col)
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tabs)
	for channel: String in ["general", "lfg", "combat"]:
		var button: Button = Button.new()
		button.text = {"general":"Общий", "lfg":"LFG", "combat":"Бой"}[channel]
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(_set_chat.bind(channel))
		tabs.add_child(button)
		_chat_tabs[channel] = button
	_chat_view = RichTextLabel.new()
	_chat_view.bbcode_enabled = false
	_chat_view.scroll_following = true
	_chat_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_view.custom_minimum_size.y = 53
	_chat_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_view.add_theme_font_size_override("normal_font_size", 11)
	col.add_child(_chat_view)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Enter • сообщение"
	_chat_input.max_length = 160
	_chat_input.add_theme_font_size_override("font_size", 12)
	_chat_input.text_submitted.connect(_send_chat)
	_chat_input.focus_entered.connect(_clear_input)
	col.add_child(_chat_input)
	_set_chat("general")

func _set_chat(channel: String) -> void:
	_chat_channel = channel
	for key: Variant in _chat_tabs:
		(_chat_tabs[key] as Button).set_pressed_no_signal(key == channel)
	_chat_input.editable = channel != "combat"
	_refresh_chat()

func _send_chat(message: String) -> void:
	if _chat_channel != "combat" and not message.strip_edges().is_empty():
		LobbySession.send("chat", _chat_channel, 0, 0, message)
	_chat_input.clear()
	_chat_input.release_focus()
	_clear_input()

func _refresh_chat() -> void:
	if _chat_view == null:
		return
	if _chat_channel == "combat":
		_chat_view.text = "\n".join(_chat_events)
		return
	var snapshot: Dictionary = LobbySession.view()["snapshot"]
	var channels: Dictionary = snapshot.get("chat", {})
	var lines: PackedStringArray = PackedStringArray()
	for message: Variant in channels.get(_chat_channel, []):
		lines.append("%s: %s" % [message["sender"], message["text"]])
	_chat_view.text = "\n".join(lines)

func _update_frames() -> void:
	var own: Dictionary = _combat_rows.get(_self_id, {})
	var enemy: Dictionary = _combat_rows.get(_target, {})
	_player_frame.show_unit(own,_last_tick)
	_enemy_frame.show_unit(enemy,_last_tick)
	_minimap.update_map(_authoritative, _yaw, _ctf.get("flags", []))
	if _ctf.is_empty():
		_info.text = "ТРЕНИРОВКА"
		_score.text = "Practice"
		_resources.text = "WASD • ПКМ • Tab"
		return
	var event: String = str(own.get("event", ""))
	if event != _last_combat_event:
		_last_combat_event = event
		if not event.is_empty():
			var line: String = event
			match event:
				"CAST_STARTED": line = "Начато произнесение заклинания"
				"CAST_INTERRUPTED": line = "Произнесение прервано"
				"CAST_FAILED": line = "Заклинание не достигло цели"
				"DEAD": line = "Вы погибли"
				"RESPAWNED":
					line = "Вы возродились"
					_notice.text = ""
			if event.begins_with("HIT_"):
				var spell_id: int = int(event.trim_prefix("HIT_"))
				line = "Попадание: " + str({116:"Frostbolt",133:"Fireball",2136:"Fire Blast"}.get(spell_id, "Заклинание"))
			_chat_events.append(line)
			if _chat_events.size() > 20:
				_chat_events.remove_at(0)
			_refresh_chat()
	var cast_id: int = int(own.get("cast", 0))
	var channel: Dictionary = preload("res://ui/ChannelBarModel.gd").view(own.get("channel",{}),_last_tick)
	_cast_bar.visible = (cast_id != 0 or not channel.is_empty()) and _ctf.get("phase") == "ACTIVE"
	if _cast_bar.visible and not channel.is_empty():
		_cast_bar.max_value=float(channel["max"])
		_cast_bar.value=float(channel["remaining"])
		var channel_id: int=int(own["channel"]["id"])
		var channel_name: String="Cannibalize" if channel_id==20578 else "Arcane Missiles"
		_cast_label.text="%s  %.1fс" % [channel_name,float(channel["remaining"])/30.0]
		_target_info.hide()
	elif _cast_bar.visible:
		var cast_start: int = int(own.get("cast_start", _last_tick))
		var cast_end: int = int(own.get("cast_end", _last_tick))
		_cast_bar.max_value = maxi(1, cast_end - cast_start)
		_cast_bar.value = clampi(_last_tick - cast_start, 0, int(_cast_bar.max_value))
		var names: Dictionary = {116:"Frostbolt",133:"Fireball",2136:"Fire Blast"}
		for slot: Dictionary in own.get("conjure_spells",[]):
			names[int(slot["id"])]=str(slot["name"])
		for slot: Dictionary in own.get("action_slots",{}).values():
			names[int(slot["id"])]=str(slot["name"])
		_cast_label.text = "%s  %.1fс" % [names.get(cast_id, "Заклинание"), maxf(0.0, float(cast_end-_last_tick)/30.0)]
		_target_info.hide()
	else:
		_target_info.show()
	var gcd_left: int = maxi(0, int(own.get("gcd", 0)) - _last_tick)
	_gcd_bar.value = gcd_left
	var cooldowns: Dictionary = own.get("cooldown_end", {})
	for index: int in range(_actions.size()):
		var left: int = maxi(0, int(cooldowns.get(str(index+1), 0)) - _last_tick)
		_cooldown_labels[index].text = str(ceili(float(left)/30.0)) if left > 0 else ""
		_actions[index].modulate = Color("#aaa49a") if left > 0 or gcd_left > 0 else Color.WHITE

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
		actor.set_transform_entry(int(row.get("transform_entry",0)))
		actor.visible = int(row.get("hp", 1)) > 0
		actor.collision_layer = 2 if actor.visible else 0
		if id == _self_id:
			_team = int(row["team"])
			_authoritative = pos
			_forced_yaw=angle
			var alive: bool = int(row.get("hp", 1)) > 0
			if alive != _was_alive:
				_clear_input()
				for pending: Dictionary in _prediction.pending:
					pending["axis"] = Vector2.ZERO
				_was_alive = alive
			_motion_scale = 0.0 if not alive or _ctf.get("phase", "ACTIVE") != "ACTIVE" else clampf(float(row.get("motion_scale",1.0)),0.0,1.0)
			var first: bool = not _prediction.initialized
			_prediction.reconcile(pos, angle, int(snapshot["ack"]),_motion_scale)
			if first:
				_yaw = angle
	for id: Variant in _heroes.keys():
		if not seen.has(id):
			var actor: Hero = _heroes[id]
			actor.queue_free()
			_heroes.erase(id)
	_projectile_view.sync(snapshot.get("projectiles",[]),_last_tick)
	_samples.append(frame)
	while _samples.size() > 8:
		_samples.pop_front()
	_target_info.text = "Цель: " + (_target if not _target.is_empty() else "—")
	_update_ctf()
	_update_frames()
	if _test_window!=null and _cast_bar.is_visible_in_tree():
		var own: Dictionary=_combat_rows.get(_self_id,{})
		var observed: int=int(own.get("cast",0))
		if observed==0:
			observed=int(own.get("channel",{}).get("id",0))
		if observed>0:
			_test_cast_seen[str(observed)]=_last_tick

func _physics_process(_delta: float) -> void:
	if _pick_pending:
		_pick_pending = false
		_pick(_pick_screen)
	if not _prediction.initialized:
		return
	var axis: Vector2 = _axis().limit_length(1.0)
	var frame: Dictionary = _prediction.issue(axis,_yaw,_motion_scale)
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
	local.rotation.y = _forced_yaw if bool(_combat_rows.get(_self_id,{}).get("forced_motion",false)) else _yaw
	_render_remote()
	_projectile_view.render(minf(float(_last_tick),float(_last_tick)-3.0+float(Time.get_ticks_msec()-_received_at)*Rules.HZ/1000.0),_heroes)
	var focus: Vector3 = local.position + Vector3(0, 1.3, 0)
	var offset: Vector3 = Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance
	_camera.position = focus + offset
	_camera.look_at(focus)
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
	if is_instance_valid(_spellbook) and _spellbook.visible:
		if event is InputEventKey:
			if event.pressed and not event.echo and event.keycode in [KEY_P,KEY_ESCAPE]:
				_spellbook.hide()
				_clear_input()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			if event.pressed and event.keycode == KEY_ESCAPE:
				focus.release_focus()
				_clear_input()
				get_viewport().set_input_as_handled()
			return
		if event.pressed and not event.echo and event.keycode == KEY_ENTER and _chat_input.editable:
			_chat_input.grab_focus()
			get_viewport().set_input_as_handled()
			return
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key==KEY_P and event.pressed and not event.echo:
			_toggle_spellbook()
			get_viewport().set_input_as_handled()
			return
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
	if is_instance_valid(_spellbook) and _spellbook.visible:
		return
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
	if slot < 1 or slot > _actions.size():
		return
	if _actions[slot-1].disabled:
		_notice.text = "Способность недоступна"
		return
	_selected_slot = slot
	for index: int in range(_actions.size()):
		_actions[index].set_pressed_no_signal(index + 1 == slot)
	LobbySession.send("action", "", 0, slot)

func _status_changed() -> void:
	var status: String = str(LobbySession.view()["status"])
	_refresh_chat()
	if not _ctf.is_empty():
		_notice.text = "" if status == "OK" else WowStyle.status(status)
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
		"cast_seen": _test_cast_seen, "projectile_seen":_projectile_view.observed,"projectile_count":_projectile_view.active_count(),
		"ctf": _ctf, "combat": _combat_rows, "wow_ui": {"player_visible": _player_frame.is_visible_in_tree(), "target_visible": _enemy_frame.is_visible_in_tree(), "hp": _player_frame._hp.value, "mana": _player_frame._mana.value, "minimap_visible": _minimap.is_visible_in_tree(), "cast_visible": _cast_bar.is_visible_in_tree(), "gcd": _gcd_bar.value, "cooldown4": _cooldown_labels[3].text, "chat_focus": _chat_input.has_focus(), "chat_text": _chat_view.text, "action_count": _actions.size(), "enabled_slots": _enabled_action_slots(), "spellbook_visible": _spellbook.is_visible_in_tree(), "spellbook_rows": _spellbook.row_count(), "player_auras": _player_frame._auras.visible_count, "target_auras": _enemy_frame._auras.visible_count, "layout_clear": _layout_clear()}, "result_visible": _result.is_visible_in_tree(), "result_text": _result.text, "drive_remaining": _test_remaining, "drive_end_seq": _test_end_seq, "actors": actors, "last_pick": _last_pick, "looking": _look, "viewport": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]})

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
	_info.text = "УЩЕЛЬЕ ПЕСНИ ВОЙНЫ"
	if _ctf.get("ruleset") == "SOURCE_LOCKED":
		_info.text = "CTF • БОЙ ЗАБЛОКИРОВАН"
		var blocked: String = str(_ctf.get("preview_block_reason",""))
		if not blocked.is_empty():
			_info.tooltip_text=blocked
	elif _ctf.get("ruleset") == "SOURCE_PREVIEW":
		_info.text = "CTF • SOURCE TEST PREVIEW"
	elif _ctf.get("ruleset") == "FIXTURE":
		_info.text = "CTF • TEST FIXTURE"
	_score.text = "Альянс %d : %d Орда  •  %02d:%02d" % [_ctf["score_a"], _ctf["score_h"], remaining / 60, remaining % 60]
	_resources.text = "A: %s  •  H: %s" % [_flag_status(str(_ctf["flags"][0]["state"])), _flag_status(str(_ctf["flags"][1]["state"]))]
	var own: Dictionary = _combat_rows.get(_self_id, {})
	if int(own.get("hp", 1)) == 0:
		_notice.text = "Возрождение через %d с" % ceili(float(maxi(0, int(own["respawn"]) - _last_tick)) / 30.0)
	_flag_button.disabled = int(own.get("hp", 0)) == 0 or _ctf["phase"] != "ACTIVE"
	var entries: Array = LobbySession.view()["snapshot"].get("source_spellbook",[])
	var slots: Dictionary = own.get("action_slots",{})
	_spellbook.set_utility(own.get("conjure_spells",[]),own.get("backpack",[]),_ctf["phase"]=="ACTIVE" and int(own.get("hp",0))>0)
	var test_training: bool = bool(_ctf.get("test_training",false))
	var test_persisted: bool = bool(_ctf.get("test_persisted",false))
	if test_training or test_persisted:
		_spellbook.set_test_slots(slots,test_persisted)
	else:
		_spellbook.set_entries(entries)
	_spellbook_button.visible = (not slots.is_empty() if (test_training or test_persisted) else not entries.is_empty()) and _ctf["phase"]=="ACTIVE"
	for index: int in range(_actions.size()):
		var slot: Dictionary = slots.get(str(index+1),{})
		_actions[index].disabled = not bool(slot.get("enabled",false)) or _ctf["phase"]!="ACTIVE" or int(own.get("hp",0))<=0
		if slot.is_empty():
			_actions[index].tooltip_text = "Недоступный слот [%d]" % (index+1)
		else:
			var tooltip: String = "%s [%d] • %d маны" % [slot["name"],index+1,int(slot["cost"])]
			if not bool(slot["enabled"]):
				tooltip += "\nБоевые правила ещё не прошли аудит"
			_actions[index].tooltip_text = tooltip
		if test_training or test_persisted:
			_actions[index].text = (["FB","Fire","FA","Blast","Nova","Poly","AM","AI","R"][index] if index>=4 else "") if not slot.is_empty() else "—"
	var diagnostic: String = "%s slots=%d/%d reason=%s" % [str(_ctf.get("ruleset","")), _enabled_action_slots(), _actions.size(), str(_ctf.get("preview_block_reason","NONE"))]
	if diagnostic!=_last_combat_mode_diagnostic:
		_last_combat_mode_diagnostic=diagnostic
		if _ctf.get("ruleset") in ["SOURCE_LOCKED","SOURCE_PREVIEW"]:
			print("M05_CLIENT_COMBAT_MODE ",diagnostic)
	if _ctf["phase"] == "FINISHED":
		_spellbook.hide()
		_result_panel.show()
		_result.show()
		var winner: int = int(_ctf["winner"])
		var title: String = "DRAW" if winner == 0 else ("VICTORY" if winner == _team else "DEFEAT")
		_result.text = "%s  %d : %d\nУбийства %d • Смерти %d • Захваты %d\nВозврат в лобби через %d с" % [title, _ctf["score_a"], _ctf["score_h"], int(own.get("kills", 0)), int(own.get("deaths", 0)), int(own.get("captures", 0)),
			ceili(float(maxi(0, int(_ctf["close_tick"]) - _last_tick)) / 30.0)]
		_clear_input()

func _flag_status(state: String) -> String:
	return {"AT_BASE":"На базе", "CARRIED":"У врага", "DROPPED":"Брошен", "RESPAWNING":"Сброс"}.get(state, state)

func _layout_clear() -> bool:
	var viewport: Rect2 = get_viewport().get_visible_rect()
	var controls: Array[Control] = [_player_frame, _enemy_frame, _objectives, _action_panel, _chat_panel, _minimap]
	for index: int in range(controls.size()):
		var item: Control = controls[index]
		if not item.is_visible_in_tree():
			continue
		var rect: Rect2 = item.get_global_rect()
		if not viewport.encloses(rect):
			return false
		for other: int in range(index + 1, controls.size()):
			if controls[other].is_visible_in_tree() and rect.intersects(controls[other].get_global_rect()):
				return false
	return true

func _enabled_action_slots() -> int:
	var count: int = 0
	for button: Button in _actions:
		if not button.disabled:
			count += 1
	return count

func _toggle_spellbook() -> void:
	if not is_instance_valid(_spellbook) or not _spellbook_button.visible:
		return
	_clear_input()
	_spellbook.visible=not _spellbook.visible
