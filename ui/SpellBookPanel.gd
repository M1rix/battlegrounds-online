extends PanelContainer
## WoW-inspired read-only catalog; only the authoritative server DTO is rendered.
const WowStyle = preload("res://ui/WowTheme.gd")
var _list: ItemList
var _detail: Label
var _entries: Array = []
var _selected: int = -1

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel",WowStyle.frame(Color("#19150fee"),WowStyle.GOLD,10,2))
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation",6)
	add_child(col)
	var header: HBoxContainer = HBoxContainer.new()
	col.add_child(header)
	var title: Label = Label.new()
	title.text="КНИГА ЗАКЛИНАНИЙ"
	title.add_theme_color_override("font_color",WowStyle.GOLD)
	title.add_theme_font_size_override("font_size",19)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close: Button = Button.new()
	close.text="×"
	close.focus_mode=Control.FOCUS_NONE
	close.pressed.connect(hide)
	header.add_child(close)
	var sub: Label = Label.new()
	sub.text="Маг • проверенный каталог (не список изученных)"
	sub.add_theme_color_override("font_color",WowStyle.MUTED)
	col.add_child(sub)
	var pages: HBoxContainer = HBoxContainer.new()
	pages.size_flags_vertical=Control.SIZE_EXPAND_FILL
	col.add_child(pages)
	_list=ItemList.new()
	_list.custom_minimum_size=Vector2(215,245)
	_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_select)
	pages.add_child(_list)
	var detail_panel: PanelContainer = PanelContainer.new()
	detail_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pages.add_child(detail_panel)
	_detail=Label.new()
	_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_detail.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	_detail.custom_minimum_size.x=205
	detail_panel.add_child(_detail)
	var footer: Label = Label.new()
	footer.text="P / Esc — закрыть"
	footer.add_theme_font_size_override("font_size",12)
	col.add_child(footer)
	hide()

func set_entries(entries: Array) -> void:
	if _entries==entries:
		return
	_entries=entries.duplicate(true)
	_list.clear()
	for row: Variant in _entries:
		_list.add_item("%s • ур. %d" % [row["name"],int(row["required_level"])])
		_list.set_item_custom_fg_color(_list.item_count-1,WowStyle.MUTED if not bool(row["available"]) else WowStyle.GOLD)
	if not _entries.is_empty():
		_list.select(0)
		_select(0)
	else:
		_detail.text="Нет проверенных данных"
		_selected=-1

func _select(index: int) -> void:
	if index<0 or index>=_entries.size():
		return
	_selected=index
	var row: Dictionary = _entries[index]
	var lines: PackedStringArray = PackedStringArray([
		str(row["name"]),"", "Требуемый уровень: %d" % int(row["required_level"]),
		"Каст: %.1f с" % (float(row["cast_ms"])/1000.0),
		"Восстановление: %.1f с" % (float(row["cooldown_ms"])/1000.0)])
	if float(row["range_yards"])>0:
		lines.append("Дальность: %.1f ярдов" % float(row["range_yards"]))
	if row.has("cost"):
		lines.append("Мана: %d" % int(row["cost"]))
	if int(row["duration_ms"])>0:
		lines.append("Базовая длительность: %.1f с" % (float(row["duration_ms"])/1000.0))
	lines.append("")
	lines.append("Требуется более высокий уровень" if row["reason"]=="REQUIRES_LEVEL" else "Боевые правила ещё не прошли приёмку")
	_detail.text="\n".join(lines)

func row_count() -> int:
	return _entries.size()
