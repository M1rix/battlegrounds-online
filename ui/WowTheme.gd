extends RefCounted
## Shared original WotLK-inspired skin. No imported game textures or fonts.
const GOLD: Color = Color("#e8c779")
const CREAM: Color = Color("#eadcc1")
const MUTED: Color = Color("#b7ab94")
const DARK: Color = Color("#16130f")
const STONE: Color = Color("#29241c")
const EDGE: Color = Color("#a88a4b")
const HP: Color = Color("#31813d")
const MANA: Color = Color("#245baf")
const CAST: Color = Color("#b58c32")

static func frame(color: Color = DARK, border: Color = EDGE, padding: float = 7.0, thickness: int = 2) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(thickness)
	s.set_corner_radius_all(3)
	s.shadow_color = Color(0, 0, 0, 0.65)
	s.shadow_size = 3
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s

static func make() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", CREAM)
	theme.set_color("font_shadow_color", "Label", Color.BLACK)
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 1)
	theme.set_stylebox("panel", "PanelContainer", frame())
	theme.set_stylebox("panel", "Panel", frame())
	for kind: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", kind, frame(Color("#5b1917"), EDGE, 6, 2))
		theme.set_stylebox("hover", kind, frame(Color("#893026"), GOLD, 6, 2))
		theme.set_stylebox("pressed", kind, frame(Color("#34200f"), GOLD, 6, 2))
		theme.set_stylebox("disabled", kind, frame(Color("#211e1a"), Color("#544b37"), 6, 2))
		var focus: StyleBoxFlat = frame(Color.TRANSPARENT, GOLD, 3, 1)
		focus.draw_center = false
		focus.shadow_size = 0
		theme.set_stylebox("focus", kind, focus)
		theme.set_color("font_color", kind, GOLD)
		theme.set_color("font_hover_color", kind, CREAM)
		theme.set_color("font_pressed_color", kind, CREAM)
		theme.set_color("font_disabled_color", kind, Color("#918776"))
	theme.set_stylebox("normal", "LineEdit", frame(Color("#100e0c"), Color("#665337"), 7, 1))
	theme.set_stylebox("focus", "LineEdit", frame(Color("#100e0c"), GOLD, 7, 2))
	theme.set_stylebox("read_only", "LineEdit", frame(STONE, Color("#514332"), 7, 1))
	theme.set_color("font_color", "LineEdit", CREAM)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_color("selection_color", "LineEdit", Color("#705b30"))
	theme.set_stylebox("panel", "ItemList", frame(Color("#100e0c"), Color("#75613b"), 5, 1))
	theme.set_stylebox("selected", "ItemList", frame(Color("#54421e"), GOLD, 3, 1))
	theme.set_stylebox("selected_focus", "ItemList", frame(Color("#6b4c1e"), GOLD, 3, 1))
	theme.set_color("font_color", "ItemList", CREAM)
	theme.set_color("font_selected_color", "ItemList", GOLD)
	theme.set_constant("v_separation", "ItemList", 6)
	theme.set_color("default_color", "RichTextLabel", CREAM)
	theme.set_stylebox("normal", "RichTextLabel", frame(Color("#100e0c"), Color("#4f432d"), 5, 1))
	theme.set_stylebox("panel", "PopupMenu", frame(DARK))
	theme.set_stylebox("hover", "PopupMenu", frame(Color("#54421e"), GOLD, 2, 1))
	theme.set_color("font_color", "PopupMenu", CREAM)
	theme.set_color("font_hover_color", "PopupMenu", GOLD)
	theme.set_stylebox("panel", "TooltipPanel", frame(Color("#110f0d"), GOLD, 7, 1))
	theme.set_color("font_color", "TooltipLabel", CREAM)
	return theme

static func meter(color: Color, height: float = 17.0) -> ProgressBar:
	var p: ProgressBar = ProgressBar.new()
	p.show_percentage = false
	p.max_value = 100
	p.custom_minimum_size.y = height
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("background", frame(Color("#100e0c"), Color("#74613d"), 0, 1))
	p.add_theme_stylebox_override("fill", frame(color, color.lightened(0.25), 0, 1))
	return p

static func status(code: String) -> String:
	match code:
		"OK": return "Готово"
		"OFFLINE": return "Нет соединения"
		"CONNECTING": return "Соединение..."
		"AUTHENTICATING": return "Проверка аккаунта..."
		"DISCONNECTED": return "Соединение потеряно"
		"INVALID_CREDENTIALS": return "Неверное имя аккаунта или пароль"
		"VERSION_MISMATCH": return "Версия клиента не совпадает с сервером"
		"TEAM_FULL": return "В команде нет свободных мест"
		"NOT_READY": return "Не все участники готовы"
		"NOT_ROOM_OWNER": return "Матч запускает лидер группы"
		"ROOM_NOT_FOUND": return "Поле боя не найдено"
		"CHAT_RATE_LIMIT": return "Слишком много сообщений"
		"GCD": return "Способность ещё не готова"
		"COOLDOWN": return "Способность восстанавливается"
		"CASTING": return "Уже произносится заклинание"
		"NO_MANA": return "Недостаточно маны"
		"NOT_ENOUGH_MONEY": return "Недостаточно медных монет"
		"TRAINING_PENDING": return "Обучение выполняется"
		"KNOWN": return "Заклинание уже изучено"
		"REQUIRES_SPELL": return "Сначала изучи предыдущий ранг"
		"STALE_REVISION": return "Профиль изменился, обнови данные"
		"WRONG_TRAINER": return "Неподходящий тренер"
		"OUT_OF_RANGE": return "Цель слишком далеко"
		"NO_LINE_OF_SIGHT": return "Цель вне прямой видимости"
		"INVALID_TARGET": return "Недопустимая цель"
		"FLAG_NOT_IN_RANGE": return "Флаг слишком далеко"
		"NOT_ALIVE": return "Персонаж мёртв"
		"SOURCE_NOT_VERIFIED": return "Механика заклинания ещё не прошла аудит"
		"PROFILE_SCOPE_UNSUPPORTED": return "Профиль вне проверенного набора"
		"UNSUPPORTED_SPELL", "ACTION_NOT_IMPLEMENTED": return "Способность пока недоступна"
		"MATCH_FINISHED": return "Матч завершён"
		_: return code
