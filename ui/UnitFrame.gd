extends PanelContainer
const WowStyle = preload("res://ui/WowTheme.gd")
const AuraStrip = preload("res://ui/AuraStrip.gd")
var _auras: AuraStrip
var _name: Label
var _portrait: Label
var _hp: ProgressBar
var _mana: ProgressBar
var _hp_text: Label
var _mana_text: Label
var _state: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", WowStyle.frame(Color("#181613e8"), WowStyle.EDGE, 5, 2))
	custom_minimum_size = Vector2(174, 74)
	var frame_col: VBoxContainer = VBoxContainer.new()
	frame_col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	frame_col.add_theme_constant_override("separation",3)
	add_child(frame_col)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_col.add_child(row)
	var portrait: PanelContainer = PanelContainer.new()
	portrait.custom_minimum_size = Vector2(38, 60)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_theme_stylebox_override("panel", WowStyle.frame(Color("#303d54"), WowStyle.GOLD, 3, 2))
	row.add_child(portrait)
	_portrait = Label.new()
	_portrait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait.add_theme_color_override("font_color", WowStyle.GOLD)
	_portrait.add_theme_font_size_override("font_size", 22)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(_portrait)
	var col: VBoxContainer = VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	_name = Label.new()
	_name.clip_text = true
	_name.add_theme_color_override("font_color", WowStyle.GOLD)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_name)
	_hp = WowStyle.meter(WowStyle.HP, 18)
	_mana = WowStyle.meter(WowStyle.MANA, 16)
	col.add_child(_hp)
	col.add_child(_mana)
	_hp_text = _bar_label(_hp)
	_mana_text = _bar_label(_mana)
	_state = Label.new()
	_state.add_theme_font_size_override("font_size", 12)
	_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_state)
	_auras=AuraStrip.new()
	frame_col.add_child(_auras)

func _bar_label(bar: ProgressBar) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label

func show_unit(row: Dictionary,tick: int = 0) -> void:
	_auras.set_auras(row.get("auras",[]),tick)
	visible = not row.is_empty()
	if row.is_empty():
		return
	_name.text = str(row.get("id", ""))
	_portrait.text = "A" if int(row.get("team", 1)) == 1 else "H"
	_portrait.modulate = Color("#80baff") if int(row.get("team", 1)) == 1 else Color("#ff8b7c")
	var combat: bool = row.has("hp") and row.has("mana")
	_hp.visible = combat
	_mana.visible = combat
	if combat:
		_hp.max_value = maxi(1, int(row.get("max_hp", 1)))
		_mana.max_value = maxi(1, int(row.get("max_mana", 1)))
		_hp.value = int(row["hp"])
		_mana.value = int(row["mana"])
		_hp_text.text = "%d / %d" % [int(_hp.value), int(_hp.max_value)]
		_mana_text.text = "%d / %d" % [int(_mana.value), int(_mana.max_value)]
	_state.text = "Нет связи" if not bool(row.get("online", true)) else ("Мёртв" if int(row.get("hp", 1)) == 0 else ("Маг • ур. 10" if combat else "Тренировка"))
