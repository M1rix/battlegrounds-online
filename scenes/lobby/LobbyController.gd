extends Control
## Presentation only: server snapshots drive all room/profile/chat state.
const BG: Color = Color("#101820")
const PANEL: Color = Color("#1b2935")
const GOLD: Color = Color("#d8b36a")
const MUTED: Color = Color("#a7bac8")
var _login: VBoxContainer
var _main: HBoxContainer
var _header: Label
var _status: Label
var _username: LineEdit
var _password: LineEdit
var _race: OptionButton
var _resume: Button
var _login_button: Button
var _register_button: Button
var _room_list: ItemList
var _room_details: RichTextLabel
var _capacity: OptionButton
var _chat_view: RichTextLabel
var _chat_input: LineEdit
var _battle_view: VBoxContainer
var _hero_view: VBoxContainer
var _hero_label: Label
var _future_view: Label
var _hero_model: Node3D
var _channel: String = "general"
var _selected: String = ""
var _js: JavaScriptObject
var _callback: JavaScriptObject
var _arena: Node3D
var _arena_id: String = ""

func _ready() -> void:
	_build()
	LobbySession.changed.connect(_refresh)
	if DBCManager.load_catalog() != OK:
		_status.text = "Нет каталога данных. Запусти setup-data.bat и перезапусти игру."
		_login_button.disabled = true
		_register_button.disabled = true
		return
	_refresh()
	if OS.has_feature("web") and not DBCManager.get_definition("maps", 900001).is_empty():
		if str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('m02test')")) == "1":
			_js = JavaScriptBridge.get_interface("window")
			_callback = JavaScriptBridge.create_callback(_test_command)
			_js.m02Command = _callback
			await get_tree().process_frame
			await get_tree().process_frame
			_publish_test()

func _style(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

func _label(parent: Node, text: String, size: int = 15, color: Color = Color.WHITE) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _column(parent: Node) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column

func _panel(parent: Node, minimum: float = 0.0) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL))
	panel.custom_minimum_size.x = minimum
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if minimum == 0:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return _column(panel)

func _line(parent: Node, hint: String, limit: int) -> LineEdit:
	var line: LineEdit = LineEdit.new()
	line.placeholder_text = hint
	line.max_length = limit
	parent.add_child(line)
	return line

func _build() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = BG
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins: MarginContainer = MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	var root: VBoxContainer = _column(margins)
	_label(root, "BATTLEGROUNDS  /  ONLINE", 25, GOLD)
	_header = _label(root, "PvP • WotLK 3.3.5a • Technical Lobby", 14, MUTED)
	_status = _label(root, "Вход в аккаунт", 14, GOLD)
	var login_panel: PanelContainer = PanelContainer.new()
	login_panel.add_theme_stylebox_override("panel", _style(PANEL))
	root.add_child(login_panel)
	_login = _column(login_panel)
	_label(_login, "Вход / регистрация", 21, GOLD)
	_username = _line(_login, "Логин (a-z, 0-9, _)", 24)
	_password = _line(_login, "Пароль (от 10 символов)", 128)
	_password.secret = true
	_password.text_submitted.connect(func(_value: String) -> void: _auth("login"))
	_race = OptionButton.new()
	_race.add_item("Альянс • Human Mage", 1)
	_race.add_item("Орда • Undead Mage", 5)
	_login.add_child(_race)
	var buttons: HBoxContainer = HBoxContainer.new()
	_login.add_child(buttons)
	_login_button = _button(buttons, "Войти", _auth.bind("login"))
	_register_button = _button(buttons, "Создать аккаунт", _auth.bind("register"))
	_resume = _button(buttons, "Восстановить сессию", LobbySession.reconnect)
	_label(_login, "Технический профиль: уровень 10. Пароль не хранится клиентом.", 14, MUTED)
	_main = HBoxContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_theme_constant_override("separation", 10)
	root.add_child(_main)
	var chat: VBoxContainer = _panel(_main, 260)
	_label(chat, "КАНАЛЫ", 17, GOLD)
	var channels: HBoxContainer = HBoxContainer.new()
	chat.add_child(channels)
	_button(channels, "Новости", _set_channel.bind("news"))
	_button(channels, "Общий", _set_channel.bind("general"))
	_button(channels, "LFG", _set_channel.bind("lfg"))
	_chat_view = RichTextLabel.new()
	_chat_view.bbcode_enabled = false
	_chat_view.scroll_following = true
	_chat_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat.add_child(_chat_view)
	_chat_input = _line(chat, "Сообщение...", 160)
	_chat_input.text_submitted.connect(_send_chat)
	_button(chat, "Отправить", func() -> void: _send_chat(_chat_input.text))
	var content: VBoxContainer = _panel(_main)
	var nav: HBoxContainer = HBoxContainer.new()
	content.add_child(nav)
	_button(nav, "Битвы", _show_tab.bind("battles"))
	_button(nav, "Герой", _show_tab.bind("hero"))
	_button(nav, "Магазин", _show_tab.bind("shop"))
	_button(nav, "Таланты / профессии", _show_tab.bind("talents"))
	_battle_view = _column(content)
	_label(_battle_view, "WARSONG GULCH  /  CAPTURE THE FLAG", 17, GOLD)
	_room_list = ItemList.new()
	_room_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_list.custom_minimum_size.y = 80
	_room_list.item_selected.connect(_select_room)
	_battle_view.add_child(_room_list)
	_room_details = RichTextLabel.new()
	_room_details.bbcode_enabled = false
	_room_details.text = "Нет комнат. Создай баттлграунд."
	_room_details.add_theme_font_size_override("normal_font_size", 14)
	_room_details.add_theme_color_override("default_color", MUTED)
	_room_details.custom_minimum_size.y = 82
	_battle_view.add_child(_room_details)
	var actions: HBoxContainer = HBoxContainer.new()
	_battle_view.add_child(actions)
	_capacity = OptionButton.new()
	for slots: int in [1, 2, 5, 10]:
		_capacity.add_item("%dv%d" % [slots, slots], slots)
	actions.add_child(_capacity)
	_button(actions, "CTF", _create.bind("CTF"))
	_button(actions, "Practice", _create.bind("PRACTICE"))
	_button(actions, "В бой!", _join)
	_button(actions, "Ready", _toggle_ready)
	_button(actions, "Старт арены", func() -> void: LobbySession.send("start"))
	_button(actions, "Выйти из БГ", func() -> void: LobbySession.send("leave"))
	_hero_view = _column(content)
	_hero_label = _label(_hero_view, "", 17, GOLD)
	_build_preview()
	_label(_hero_view, "Снаряжение: не экипировано • оригинальная заглушка модели", 14, MUTED)
	_future_view = _label(content, "", 17, MUTED)
	_future_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bottom: HBoxContainer = HBoxContainer.new()
	root.add_child(bottom)
	_button(bottom, "Отключиться", LobbySession.disconnect_client)
	_button(bottom, "Выйти из аккаунта", func() -> void: LobbySession.send("logout"))
	_show_tab("battles")

func _build_preview() -> void:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size.y = 170
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero_view.add_child(container)
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(320, 220)
	viewport.own_world_3d = true
	container.add_child(viewport)
	_hero_model = Node3D.new()
	viewport.add_child(_hero_model)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = GOLD
	var body: MeshInstance3D = MeshInstance3D.new()
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.35
	body.mesh = capsule
	body.position.y = 0.9
	body.material_override = material
	_hero_model.add_child(body)
	var head: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.5
	head.mesh = sphere
	head.position.y = 1.77
	head.material_override = material
	_hero_model.add_child(head)
	var staff: MeshInstance3D = MeshInstance3D.new()
	var rod: BoxMesh = BoxMesh.new()
	rod.size = Vector3(0.10, 1.8, 0.10)
	staff.mesh = rod
	staff.position = Vector3(0.6, 0.95, 0)
	_hero_model.add_child(staff)
	var camera: Camera3D = Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 1.4, 3.5)
	camera.look_at(Vector3(0, 1, 0))
	camera.current = true
	var light: DirectionalLight3D = DirectionalLight3D.new()
	viewport.add_child(light)
	light.rotation_degrees = Vector3(-35, -25, 0)
	light.light_energy = 1.5

func _process(delta: float) -> void:
	if is_instance_valid(_hero_model) and _hero_view.is_visible_in_tree():
		_hero_model.rotate_y(delta * 0.5)

func _auth(mode: String) -> void:
	var password: String = _password.text
	_password.clear()
	LobbySession.authenticate(mode, _username.text, password, _race.get_selected_id())

func _team() -> int:
	return 1 if int(PlayerProfile.snapshot().get("race_id", 1)) == 1 else 2

func _create(mode: String) -> void:
	LobbySession.send("create", "", _team(), _capacity.get_selected_id(), mode)

func _join() -> void:
	LobbySession.send("join", _selected, _team())

func _toggle_ready() -> void:
	var view: Dictionary = LobbySession.view()["snapshot"]
	LobbySession.send("ready", "", 0, 0 if bool(view.get("ready", false)) else 1)

func _select_room(index: int) -> void:
	_selected = str(_room_list.get_item_metadata(index))
	_update_details()

func _set_channel(channel: String) -> void:
	_channel = channel
	_update_chat()

func _send_chat(message: String) -> void:
	LobbySession.send("chat", _channel, 0, 0, message)
	_chat_input.clear()

func _show_tab(tab: String) -> void:
	_battle_view.visible = tab == "battles"
	_hero_view.visible = tab == "hero"
	_future_view.visible = tab in ["shop", "talents"]
	_future_view.text = "Магазин: M06" if tab == "shop" else "Профессии и таланты: M05/M06"

func _refresh() -> void:
	var state: Dictionary = LobbySession.view()
	var authenticated: bool = bool(state["authenticated"])
	(_login.get_parent() as Control).visible = not authenticated
	_main.visible = authenticated
	_status.text = str(state["status"])
	var busy: bool = str(state["status"]) in ["CONNECTING", "AUTHENTICATING"]
	_resume.disabled = busy or not bool(state["can_resume"])
	_login_button.disabled = busy
	_register_button.disabled = busy
	var profile: Dictionary = PlayerProfile.snapshot()
	if authenticated:
		_header.text = "%s  |  Recruit  •  Rating %s  •  Honor %s  •  Gold %s" % [
			profile.get("username", ""), profile.get("rating", 0), profile.get("honor", 0), profile.get("gold", 0)]
		_hero_label.text = "%s • %s Mage • Lv. %s" % [profile.get("username", ""), "Human" if _team() == 1 else "Undead", profile.get("level", 10)]
		var snapshot: Dictionary = state["snapshot"]
		_room_list.clear()
		var rooms: Array = snapshot.get("rooms", [])
		for room: Variant in rooms:
			var id: String = str(room["id"])
			_room_list.add_item("%s  |  Alliance %s/%s  •  Horde %s/%s  |  %s" % [
				id + " " + str(room.get("mode", "PRACTICE")), room["alliance"], room["capacity"], room["horde"], room["capacity"], "IN MATCH" if not str(room.get("match", "")).is_empty() else ("READY" if room["ready"] else "WAITING")])
			var index: int = _room_list.item_count - 1
			_room_list.set_item_metadata(index, id)
			if id == _selected:
				_room_list.select(index)
		_update_details()
		_update_chat()
	else:
		_header.text = "PvP • WotLK 3.3.5a • Technical Lobby"
	_update_arena(str(state["snapshot"].get("match", "")) if authenticated else "")
	_publish_test()

func _update_arena(id: String) -> void:
	if id == _arena_id:
		return
	if is_instance_valid(_arena):
		_arena.queue_free()
		_arena = null
	_arena_id = id
	visible = id.is_empty()
	if not id.is_empty():
		var scene: PackedScene = load("res://scenes/maps/PracticeArena.tscn") as PackedScene
		_arena = scene.instantiate() as Node3D
		get_parent().add_child(_arena)

func _update_details() -> void:
	var snapshot: Dictionary = LobbySession.view()["snapshot"]
	var current: String = str(snapshot.get("room", ""))
	var lines: PackedStringArray = PackedStringArray(["Моя комната: " + (current if not current.is_empty() else "—")])
	for room: Variant in snapshot.get("rooms", []):
		if room["id"] != _selected and room["id"] != current:
			continue
		for member: Variant in room["members"]:
			lines.append("%s %s — %s" % ["A" if int(member["team"]) == 1 else "H", member["name"], "Ready" if member["ready"] else ("Online" if member["online"] else "Reconnect")])
	_room_details.text = "\n".join(lines)

func _update_chat() -> void:
	_chat_input.editable = _channel != "news"
	if _channel == "news":
		_chat_view.text = "M04 • CTF: три захвата флага\nPractice: тренировка движения."
		return
	var snapshot: Dictionary = LobbySession.view()["snapshot"]
	var channels: Dictionary = snapshot.get("chat", {})
	var lines: PackedStringArray = PackedStringArray()
	for message: Variant in channels.get(_channel, []):
		lines.append("%s: %s" % [message["sender"], message["text"]])
	_chat_view.text = "\n".join(lines)

func _publish_test() -> void:
	if _js != null:
		_js.m02State = JSON.stringify(LobbySession.view())
		var size: Vector2 = get_viewport_rect().size
		var login_center: Vector2 = _username.get_global_rect().get_center()
		var password_center: Vector2 = _password.get_global_rect().get_center()
		var register_center: Vector2 = _register_button.get_global_rect().get_center()
		_js.m02UI = JSON.stringify({"viewport": [size.x, size.y], "username": [login_center.x, login_center.y], "password": [password_center.x, password_center.y], "register": [register_center.x, register_center.y]})

func _test_command(args: Array) -> void:
	# Only synthetic test pack plus explicit browser test query enables the bridge.
	if args.is_empty():
		return
	match str(args[0]):
		"register", "login":
			LobbySession.authenticate(str(args[0]), str(args[1]), str(args[2]), int(args[3]))
		"bad_version":
			LobbySession.authenticate("login", str(args[1]), str(args[2]), 1, "wrong")
		"disconnect":
			LobbySession.disconnect_client()
		"resume":
			LobbySession.reconnect()
		"send":
			LobbySession.send(str(args[1]), str(args[2]), int(args[3]), int(args[4]), str(args[5]))
