extends Node

const MAPS_DIR := "user://maps"
const SCHEM_DIR := "user://schematics"
const SETTINGS_PATH := "user://settings.json"

const BG := Color(0.023, 0.027, 0.05)
const PANEL := Color(0.043, 0.055, 0.094, 0.94)
const LINE := Color(0.165, 0.2, 0.314)
const ACCENT := Color(0.24, 0.906, 1.0)
const TEXT := Color(0.86, 0.92, 1.0)
const TEXT_DIM := Color(0.52, 0.58, 0.72)

# Цвета лазеров: красный, жёлтый, синий, зелёный. Индекс 4 у мишени — «любой цвет».
const LASER_COLORS := [
	Color(1.0, 0.23, 0.36),
	Color(1.0, 0.88, 0.3),
	Color(0.24, 0.55, 1.0),
	Color(0.24, 1.0, 0.55),
]
const ANY_COLOR := 4
const ANY_TINT := Color(0.92, 0.95, 1.0)

# Цвета дисплея.
const DISPLAY_COLORS := [
	Color(0.92, 0.95, 1.0),
	Color(1.0, 0.23, 0.36),
	Color(1.0, 0.88, 0.3),
	Color(0.24, 0.55, 1.0),
	Color(0.24, 1.0, 0.55),
	Color(0.24, 0.906, 1.0),
	Color(1.0, 0.36, 0.9),
]

var lang := "ru"
var current_map := ""
var theme: Theme
var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _sound_frame := {}

const STR := {
	"title": ["Конструкцио", "Конструкцио"],
	"maps": ["Карты", "Maps"],
	"new_map": ["Новая карта", "New map"],
	"open": ["Открыть", "Open"],
	"rename": ["Переименовать", "Rename"],
	"delete": ["Удалить", "Delete"],
	"no_maps": ["Карт пока нет. Создай первую.", "No maps yet. Create the first one."],
	"map_default": ["Карта %d", "Map %d"],
	"language": ["Язык", "Language"],
	"back": ["Назад", "Back"],
	"undo": ["Отменить", "Undo"],
	"signals": ["Сигналы", "Signals"],
	"schematics": ["Схемы", "Schematics"],
	"play": ["Пуск", "Play"],
	"stop": ["Стоп", "Stop"],
	"pause": ["Пауза", "Pause"],
	"resume": ["Продолжить", "Resume"],
	"step": ["Шаг", "Step"],
	"speed": ["Скорость", "Speed"],
	"tps": ["%d тик/с", "%d tick/s"],
	"tick": ["Тик %d", "Tick %d"],
	"tool_select": ["Выделение", "Select"],
	"tool_erase": ["Ластик", "Eraser"],
	"laser": ["Лазер", "Laser"],
	"mirror": ["Зеркало", "Mirror"],
	"splitter": ["Делитель", "Splitter"],
	"filter": ["Фильтр", "Filter"],
	"target": ["Мишень", "Target"],
	"obstacle": ["Препятствие", "Obstacle"],
	"button": ["Кнопка", "Button"],
	"display": ["Дисплей", "Display"],
	"color": ["Цвет", "Color"],
	"any_color": ["Любой", "Any"],
	"rotate": ["Поворот", "Rotate"],
	"power": ["Работа", "Power"],
	"always": ["Всегда", "Always"],
	"by_signal": ["По сигналу", "By signal"],
	"initial": ["Без сигнала", "Without signal"],
	"closed": ["Закрыто", "Closed"],
	"opened": ["Открыто", "Open"],
	"sides": ["Стороны приёма", "Receiving sides"],
	"source": ["Источник сигнала", "Signal source"],
	"receiver": ["Приём сигнала", "Signal input"],
	"mode": ["Режим", "Mode"],
	"mode_toggle": ["Переключение", "Toggle"],
	"mode_hold": ["Удержание", "Hold"],
	"mode_once": ["Одноразовый", "One-shot"],
	"signal": ["Сигнал", "Signal"],
	"invert": ["Инвертировать", "Invert"],
	"none": ["нет", "none"],
	"create_new": ["Создать новый", "Create new"],
	"signal_default": ["сигнал#%d", "signal#%d"],
	"disp_mode": ["Режим", "Mode"],
	"pixels": ["Пиксели", "Pixels"],
	"char": ["Символ", "Character"],
	"pixel_n": ["Ряд %d, ст. %d", "Row %d, col %d"],
	"bit_n": ["Бит %d (%d)", "Bit %d (%d)"],
	"uses": ["блоков: %d", "blocks: %d"],
	"no_signals": ["Сигналов пока нет. Их создают в настройках блока.", "No signals yet. Create them in block settings."],
	"close": ["Закрыть", "Close"],
	"copy_schem": ["Сохранить схемой", "Save as schematic"],
	"clear_sel": ["Снять выделение", "Clear selection"],
	"schem_name": ["Название схемы", "Schematic name"],
	"schem_default": ["Схема %d", "Schematic %d"],
	"save": ["Сохранить", "Save"],
	"cancel": ["Отмена", "Cancel"],
	"place": ["Поставить", "Place"],
	"mirror_flip": ["Отразить", "Flip"],
	"export": ["Экспорт", "Export"],
	"import": ["Импорт", "Import"],
	"no_schems": ["Схем пока нет. Выдели участок и сохрани его схемой.", "No schematics yet. Select an area and save it as a schematic."],
	"empty_sel": ["В выделении нет блоков", "No blocks in the selection"],
	"signal_map": ["Сигналы схемы", "Schematic signals"],
	"signal_map_hint": ["Выбери, какие сигналы карты подставить вместо сигналов схемы.", "Pick which map signals replace the schematic's signals."],
	"next": ["Дальше", "Next"],
	"paste_hint": ["Нажми на клетку, чтобы подвинуть схему. Нажми ещё раз, чтобы поставить", "Tap a cell to move the schematic. Tap it again to place it"],
	"import_fail": ["Не получилось прочитать файл схемы", "Could not read the schematic file"],
	"export_ok": ["Схема сохранена в файл", "Schematic saved to file"],
	"import_ok": ["Схема загружена", "Schematic imported"],
	"saved_at": ["Изменена %s", "Changed %s"],
	"confirm_delete": ["Удалить «%s»?", "Delete \"%s\"?"],
	"yes": ["Да", "Yes"],
	"draw_mode": ["Рисование", "Draw"],
	"draw_on": ["Рисование: проведи по полю, камера двигается двумя пальцами", "Draw: swipe across the field, move the camera with two fingers"],
	"draw_hint": ["Режим рисования: проведи по полю, чтобы ставить выбранный блок в каждую клетку. Камера двигается двумя пальцами", "Draw mode: swipe across the field to put the selected block in every cell. Move the camera with two fingers"],
	"schem_settings": ["Настройки схемы", "Schematic settings"],
	"schem_no_signals": ["В этой схеме нет сигналов", "This schematic has no signals"],
	"fresh_signal": ["Всегда создавать новый при вставке", "Always create a new one when placing"],
	"template": ["Шаблон имени", "Name template"],
	"template_hint": ["Сигналы схемы можно переименовать. Отмеченные сигналы при вставке схемы всегда создаются новыми, имя берётся из шаблона: {name} заменяется именем сигнала в схеме, {n} заменяется наименьшим номером, при котором такого имени на карте ещё нет.", "You can rename the schematic's signals. Checked signals are always created anew when the schematic is placed, with a name from the template: {name} becomes the signal's name in the schematic, {n} becomes the smallest number that gives a name not yet on the map."],
	"template_example": ["Сейчас получится: %s", "Would be: %s"],
	"fresh_new": ["новый: %s", "new: %s"],
	"saved": ["Сохранено", "Saved"],
	"sim_hint": ["Симуляция: нажимай кнопки на поле", "Simulation: press buttons on the field"],
}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(MAPS_DIR)
	DirAccess.make_dir_recursive_absolute(SCHEM_DIR)
	_load_settings()
	theme = _make_theme()
	_make_sounds()
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func t(key: String) -> String:
	if not STR.has(key):
		return key
	return STR[key][1 if lang == "en" else 0]

# ---------- настройки ----------

func _load_settings() -> void:
	var d = read_json(SETTINGS_PATH)
	if d is Dictionary and d.has("lang"):
		lang = str(d["lang"])
	else:
		lang = "ru" if OS.get_locale_language() in ["ru", "uk", "be", "kk"] else "en"

func set_lang(l: String) -> void:
	lang = l
	write_json(SETTINGS_PATH, {"lang": lang})

# ---------- файлы ----------

func read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)

func write_json(path: String, data) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true

func new_id() -> String:
	return "%d_%06d" % [int(Time.get_unix_time_from_system()), randi() % 1000000]

func list_json(dir: String) -> Array:
	var out := []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for fn in da.get_files():
		if not fn.ends_with(".json"):
			continue
		var d = read_json(dir + "/" + fn)
		if d is Dictionary:
			out.append({"id": fn.get_basename(), "name": str(d.get("name", fn.get_basename())), "updated": float(d.get("updated", 0)), "data": d})
	out.sort_custom(func(a, b): return a["updated"] > b["updated"])
	return out

func format_time(unix: float) -> String:
	var dt := Time.get_datetime_dict_from_unix_time(int(unix) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%02d.%02d.%04d %02d:%02d" % [dt["day"], dt["month"], dt["year"], dt["hour"], dt["minute"]]

# ---------- звук ----------

func _tone(freqs: Array, dur: float, vol: float, noise: float = 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var tt := float(i) / rate
		var k := float(i) / n
		var f: float = lerp(float(freqs[0]), float(freqs[freqs.size() - 1]), k)
		phase += TAU * f / rate
		var env: float = min(1.0, tt * 200.0) * pow(1.0 - k, 2.0)
		var s := sin(phase) * (1.0 - noise) + (randf() * 2.0 - 1.0) * noise
		var v := int(clamp(s * env * vol, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

func _make_sounds() -> void:
	_sounds["place"] = _tone([520, 780], 0.07, 0.35)
	_sounds["erase"] = _tone([400, 160], 0.09, 0.3, 0.3)
	_sounds["click"] = _tone([900, 900], 0.03, 0.2)
	_sounds["hit"] = _tone([1200, 1600], 0.06, 0.18)
	_sounds["press"] = _tone([300, 260], 0.05, 0.35)
	_sounds["start"] = _tone([330, 990], 0.18, 0.3)
	_sounds["stop"] = _tone([880, 220], 0.16, 0.3)
	_sounds["undo"] = _tone([700, 450], 0.06, 0.25)

func play(snd: String) -> void:
	if not _sounds.has(snd):
		return
	var fr := Engine.get_process_frames()
	if _sound_frame.get(snd, -1) == fr:
		return
	_sound_frame[snd] = fr
	for p in _players:
		if not p.playing:
			p.stream = _sounds[snd]
			p.play()
			return

# ---------- тема ----------

func _box(bg: Color, border: Color, bw: int = 2, radius: int = 8, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 2
	s.content_margin_right = pad + 2
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	var btn_n := _box(Color(0.078, 0.094, 0.153), LINE)
	var btn_h := _box(Color(0.094, 0.118, 0.2), ACCENT.darkened(0.35))
	var btn_p := _box(Color(0.11, 0.14, 0.25), ACCENT)
	var btn_d := _box(Color(0.05, 0.06, 0.1), Color(0.12, 0.14, 0.2))
	for cls in ["Button", "OptionButton", "CheckBox"]:
		th.set_stylebox("normal", cls, btn_n)
		th.set_stylebox("hover", cls, btn_h)
		th.set_stylebox("pressed", cls, btn_p)
		th.set_stylebox("hover_pressed", cls, btn_p)
		th.set_stylebox("disabled", cls, btn_d)
		th.set_stylebox("focus", cls, StyleBoxEmpty.new())
		th.set_color("font_color", cls, TEXT)
		th.set_color("font_hover_color", cls, Color.WHITE)
		th.set_color("font_pressed_color", cls, ACCENT)
		th.set_color("font_hover_pressed_color", cls, ACCENT)
		th.set_color("font_disabled_color", cls, TEXT_DIM.darkened(0.3))
		th.set_color("icon_normal_color", cls, TEXT)
		th.set_color("icon_hover_color", cls, Color.WHITE)
		th.set_color("icon_pressed_color", cls, ACCENT)
		th.set_color("icon_hover_pressed_color", cls, ACCENT)
		th.set_color("icon_disabled_color", cls, TEXT_DIM.darkened(0.3))
	th.set_constant("h_separation", "Button", 8)
	th.set_icon("checked", "CheckBox", load("res://icons/check_on.svg"))
	th.set_icon("unchecked", "CheckBox", load("res://icons/check_off.svg"))
	th.set_icon("checked_disabled", "CheckBox", load("res://icons/check_on.svg"))
	th.set_icon("unchecked_disabled", "CheckBox", load("res://icons/check_off.svg"))
	th.set_constant("h_separation", "CheckBox", 10)
	var le := _box(Color(0.03, 0.04, 0.07), LINE, 2, 6, 6)
	var le_f := _box(Color(0.03, 0.04, 0.07), ACCENT, 2, 6, 6)
	th.set_stylebox("normal", "LineEdit", le)
	th.set_stylebox("focus", "LineEdit", le_f)
	th.set_stylebox("read_only", "LineEdit", le)
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("caret_color", "LineEdit", ACCENT)
	th.set_color("selection_color", "LineEdit", ACCENT.darkened(0.5))
	th.set_stylebox("panel", "PanelContainer", _box(PANEL, LINE, 2, 12, 12))
	th.set_stylebox("panel", "Panel", _box(PANEL, LINE, 2, 12, 12))
	th.set_stylebox("panel", "PopupMenu", _box(Color(0.06, 0.075, 0.12), ACCENT.darkened(0.4), 2, 8, 6))
	th.set_stylebox("hover", "PopupMenu", _box(Color(0.11, 0.14, 0.25), Color(0, 0, 0, 0), 0, 6, 4))
	th.set_color("font_color", "PopupMenu", TEXT)
	th.set_color("font_hover_color", "PopupMenu", ACCENT)
	th.set_constant("v_separation", "PopupMenu", 12)
	th.set_color("font_color", "Label", TEXT)
	th.set_stylebox("panel", "AcceptDialog", _box(Color(0.06, 0.075, 0.12), ACCENT.darkened(0.3), 2, 12, 14))
	th.set_stylebox("embedded_border", "Window", _box(Color(0.06, 0.075, 0.12), ACCENT.darkened(0.3), 2, 12, 14))
	th.set_color("title_color", "Window", TEXT)
	var sb := _box(Color(0.08, 0.1, 0.16), Color(0, 0, 0, 0), 0, 6, 0)
	var sg := _box(ACCENT.darkened(0.45), Color(0, 0, 0, 0), 0, 6, 0)
	th.set_stylebox("scroll", "VScrollBar", sb)
	th.set_stylebox("grabber", "VScrollBar", sg)
	th.set_stylebox("grabber_highlight", "VScrollBar", sg)
	th.set_stylebox("grabber_pressed", "VScrollBar", sg)
	th.set_stylebox("scroll", "HScrollBar", sb)
	th.set_stylebox("grabber", "HScrollBar", sg)
	th.set_stylebox("grabber_highlight", "HScrollBar", sg)
	th.set_stylebox("grabber_pressed", "HScrollBar", sg)
	th.set_stylebox("separator", "HSeparator", _box(LINE, Color(0, 0, 0, 0), 0, 0, 0))
	th.set_constant("separation", "HSeparator", 12)
	return th

# ---------- элементы интерфейса ----------

func icon(name: String) -> Texture2D:
	return load("res://icons/%s.svg" % name)

func button(text: String, ic: String = "", cb: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	if ic != "":
		b.icon = icon(ic)
		b.expand_icon = false
	b.custom_minimum_size = Vector2(52, 52)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

func label(text: String, size: int = 20, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
