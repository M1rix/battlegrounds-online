extends HBoxContainer
## Read-only WoW-style aura strip. Names/expiry come only from the server DTO.
const WowStyle = preload("res://ui/WowTheme.gd")
const ICONS: Dictionary = {116:preload("res://ui/icons/frost.svg"),133:preload("res://ui/icons/fire.svg"),
	168:preload("res://ui/icons/armor.svg"),6136:preload("res://ui/icons/frost.svg"),122:preload("res://ui/icons/frost.svg")}
const VISIBLE_SLOTS: int = 4
var _slots: Array[PanelContainer] = []
var _icons: Array[TextureRect] = []
var _letters: Array[Label] = []
var _timers: Array[Label] = []
var _overflow: Label
var visible_count: int = 0

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation",3)
	for i: int in range(VISIBLE_SLOTS):
		var panel: PanelContainer = PanelContainer.new()
		panel.custom_minimum_size=Vector2(29,37)
		panel.mouse_filter=Control.MOUSE_FILTER_PASS
		add_child(panel)
		_slots.append(panel)
		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation",0)
		panel.add_child(col)
		var icon: TextureRect = TextureRect.new()
		icon.custom_minimum_size=Vector2(23,23)
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.add_child(icon)
		_icons.append(icon)
		var letter: Label = Label.new()
		letter.custom_minimum_size.y=23
		letter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		letter.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.add_child(letter)
		_letters.append(letter)
		var timer: Label = Label.new()
		timer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		timer.add_theme_font_size_override("font_size",10)
		timer.mouse_filter=Control.MOUSE_FILTER_IGNORE
		col.add_child(timer)
		_timers.append(timer)
		panel.hide()
	_overflow=Label.new()
	_overflow.add_theme_font_size_override("font_size",11)
	_overflow.mouse_filter=Control.MOUSE_FILTER_PASS
	add_child(_overflow)
	_overflow.hide()
	hide()

func _duration(ticks: int) -> String:
	var seconds: int = ceili(float(ticks)/30.0)
	return "%dm" % ceili(float(seconds)/60.0) if seconds>=60 else "%ds" % seconds

func set_auras(rows: Array,tick: int) -> void:
	var active: Array[Dictionary] = []
	for row: Variant in rows:
		if row is Dictionary and row.has_all(["id","name","positive","end_tick"]) and int(row["end_tick"])>tick and not str(row["name"]).is_empty():
			active.append(row)
	visible_count=active.size()
	visible=visible_count>0
	for i: int in range(VISIBLE_SLOTS):
		var panel: PanelContainer = _slots[i]
		panel.visible=i<visible_count
		if not panel.visible:
			panel.tooltip_text=""
			continue
		var row: Dictionary = active[i]
		var positive: bool = bool(row["positive"])
		panel.add_theme_stylebox_override("panel",WowStyle.frame(Color("#17130f"),WowStyle.GOLD if positive else Color("#a74c47"),1,1))
		var texture: Texture2D = ICONS.get(int(row["id"]))
		_icons[i].texture=texture
		_icons[i].visible=texture!=null
		_letters[i].visible=texture==null
		_letters[i].text=str(row["name"]).left(1)
		var duration: String = _duration(int(row["end_tick"])-tick)
		_timers[i].text=duration
		panel.tooltip_text="%s\n%s • %s" % [str(row["name"]),"Бафф" if positive else "Дебафф",duration]
	_overflow.visible=visible_count>VISIBLE_SLOTS
	_overflow.text="+%d" % maxi(0,visible_count-VISIBLE_SLOTS)
	var extra: PackedStringArray = PackedStringArray()
	for i: int in range(VISIBLE_SLOTS,visible_count):
		extra.append(str(active[i]["name"]))
	_overflow.tooltip_text="\n".join(extra)
