extends PanelContainer
## WoW-inspired read-only catalog; only the authoritative server DTO is rendered.
signal conjure_requested(spell_id: int)
signal consume_requested(item_id: int)
const WowStyle = preload("res://ui/WowTheme.gd")
var _list: ItemList
var _detail: Label
var _entries: Array = []
var _selected: int = -1
var _subtitle: Label
var _utility: HBoxContainer
var _utility_buttons: Dictionary={}
var _bag_label: Label
var _bag_actions: HFlowContainer
var _bag_buttons: Dictionary={}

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
	_subtitle=Label.new()
	_subtitle.text="Маг • проверенный каталог"
	_subtitle.add_theme_color_override("font_color",WowStyle.MUTED)
	col.add_child(_subtitle)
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
	_utility=HBoxContainer.new()
	col.add_child(_utility)
	_bag_label=Label.new()
	_bag_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_bag_label)
	_bag_actions=HFlowContainer.new()
	col.add_child(_bag_actions)
	_bag_actions.hide()
	_utility.hide()
	_bag_label.hide()
	var footer: Label = Label.new()
	footer.text="P / Esc — закрыть"
	footer.add_theme_font_size_override("font_size",12)
	col.add_child(footer)
	hide()

# Preview projection uses only the server-authoritative own action slots.
# It deliberately omits unprovided DBC metadata rather than inventing it.
func set_test_slots(slots: Dictionary,persisted_only: bool = false) -> void:
	var entries: Array = []
	for slot: int in range(1,10):
		var row: Dictionary = slots.get(str(slot),{})
		if row.is_empty():
			continue
		entries.append({"id":int(row["id"]),"name":str(row["name"]),"slot":slot,
			"cost":int(row["cost"]),"cast_ticks":int(row["cast_ticks"]),
			"cooldown_ticks":int(row["cooldown_ticks"]),
			"available":bool(row["enabled"]),"reason":"TEST_TRAINING"})
	set_entries(entries,true)
	if persisted_only:
		_subtitle.text="Изученные способности • тестовый матч"

func set_entries(entries: Array,test_training: bool = false) -> void:
	_subtitle.text="Тестовые способности • только в этом матче" if test_training else "Маг • проверенный каталог (не список изученных)"
	if _entries==entries:
		return
	_entries=entries.duplicate(true)
	_list.clear()
	for row: Variant in _entries:
		if row.has("slot"):
			_list.add_item("[%d] %s" % [int(row["slot"]),str(row["name"])])
		else:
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
	if row.get("reason")=="TEST_TRAINING":
		var test_lines: PackedStringArray = PackedStringArray([str(row["name"]),"",
			"Клавиша: %d" % int(row["slot"]),"Мана: %d" % int(row["cost"]),
			"Каст: %.1f с" % (float(row["cast_ticks"])/30.0),
			"Восстановление: %.1f с" % (float(row["cooldown_ticks"])/30.0),"",
			"Доступно в тестовом матче" if bool(row["available"]) else "Недоступно в этом матче"])
		_detail.text="\n".join(test_lines)
		return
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

func _conjure(id: int) -> void:
	conjure_requested.emit(id)
	hide()

func _consume(id: int) -> void:
	consume_requested.emit(id)
	hide()

func set_utility(spells: Array,bag: Array,enabled: bool) -> void:
	var seen: Dictionary={}
	for row: Dictionary in spells:
		var id: int=int(row["id"])
		seen[id]=true
		if not _utility_buttons.has(id):
			var button: Button=Button.new()
			button.text=str(row["name"])
			button.tooltip_text="%d маны" % int(row["cost"])
			button.focus_mode=Control.FOCUS_NONE
			button.pressed.connect(_conjure.bind(id))
			_utility.add_child(button)
			_utility_buttons[id]=button
		_utility_buttons[id].disabled=not enabled
	for id: Variant in _utility_buttons.keys():
		if not seen.has(id):
			_utility_buttons[id].queue_free()
			_utility_buttons.erase(id)
	_utility.visible=not spells.is_empty()
	var parts: PackedStringArray=[]
	for row: Dictionary in bag:
		parts.append("%s ×%d" % [row["name"],int(row["count"])])
	_bag_label.text="Сумка матча: "+", ".join(parts)
	_bag_label.visible=not parts.is_empty()
	var item_ids: Dictionary={}
	for row: Dictionary in bag:
		if not row.has("usable"):
			continue
		var item_id: int=int(row["id"])
		item_ids[item_id]=true
		if not _bag_buttons.has(item_id):
			var button: Button=Button.new()
			button.focus_mode=Control.FOCUS_NONE
			button.pressed.connect(_consume.bind(item_id))
			_bag_actions.add_child(button)
			_bag_buttons[item_id]=button
		var use_button: Button=_bag_buttons[item_id]
		use_button.text="%s ×%d" % [str(row["name"]),int(row["count"])]
		use_button.disabled=not enabled or not bool(row["usable"])
	for id: Variant in _bag_buttons.keys():
		if not item_ids.has(id):
			_bag_buttons[id].queue_free()
			_bag_buttons.erase(id)
	_bag_actions.visible=not item_ids.is_empty()

func row_count() -> int:
	return _entries.size()
