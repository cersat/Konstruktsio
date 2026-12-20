extends Node

# Проверка интерфейса редактора без экрана: рисование протяжкой, подпись инструмента,
# поля ввода в списках, настройки схемы и вставка схемы с новыми сигналами.
# Запуск: godot --headless res://tests/test_ui.tscn (код выхода 0 = всё прошло).

var _fails := 0
var _checks := 0
var ed: Node
var _map_id := ""
var _schem_id := ""

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)

func _frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	G.lang = "ru"
	var m := MapData.new()
	m.id = "test_ui_" + G.new_id()
	m.name = "тест"
	m.blocks[Vector2i(0, 0)] = MapData.make_block("laser")
	m.save()
	_map_id = m.id
	G.current_map = m.id
	ed = load("res://scenes/editor.tscn").instantiate()
	add_child(ed)
	await _frames()
	await _test_tool_label()
	await _test_paint_drag()
	await _test_schem_settings()
	await _test_tap_edit()
	await _test_paste_fresh()
	DirAccess.remove_absolute(G.MAPS_DIR + "/" + _map_id + ".json")
	if _schem_id != "":
		DirAccess.remove_absolute(G.SCHEM_DIR + "/" + _schem_id + ".json")
	print("ui checks: %d, failed: %d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)

func _test_tool_label() -> void:
	_check(ed._tool_label.text == G.t("tool_select"), "подпись по умолчанию: «Выделение»")
	ed._tool_btns["splitter"].emit_signal("pressed")
	_check(ed.tool == "splitter" and ed._tool_label.text == G.t("splitter"), "подпись после выбора делителя: %s" % ed._tool_label.text)
	ed._tool_btns["erase"].emit_signal("pressed")
	_check(ed._tool_label.text == G.t("tool_erase"), "подпись ластика")
	_check(ed._tool_label.visible and ed._tool_label.is_visible_in_tree(), "подпись видна в редакторе")

func _mouse(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e

func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e

func _screen(cell: Vector2i) -> Vector2:
	var b: Node2D = ed.board
	return (Hex.to_pixel(cell) - ed.cam.position) * ed.cam.zoom + b.get_viewport_rect().size * 0.5

func _drag(from_c: Vector2i, to_c: Vector2i) -> void:
	var b: Node2D = ed.board
	var a := _screen(from_c)
	var z := _screen(to_c)
	b._unhandled_input(_mouse(a, true))
	for i in range(1, 11):
		b._unhandled_input(_motion(a.lerp(z, i / 10.0)))
	b._unhandled_input(_mouse(z, false))

func _test_paint_drag() -> void:
	ed._tool_btns["mirror"].emit_signal("pressed")
	ed.cam.position = Vector2.ZERO
	var before: Vector2 = ed.cam.position
	# Без режима рисования протяжка двигает камеру.
	_drag(Vector2i(2, 2), Vector2i(6, 2))
	_check(ed.cam.position != before, "без режима рисования протяжка двигает камеру")
	_check(ed.map.blocks.size() == 1, "без режима рисования блоки не ставятся")
	ed.cam.position = Vector2.ZERO
	ed._draw_btn.button_pressed = true
	_check(ed.draw_mode, "кнопка включает режим рисования")
	var undo_n: int = ed._undo.size()
	_drag(Vector2i(-1, 2), Vector2i(-6, 2))
	_check(ed.cam.position == Vector2.ZERO, "в режиме рисования камера стоит")
	var ok := true
	for q in range(-6, 0):
		ok = ok and ed.map.blocks.has(Vector2i(q, 2)) and ed.map.blocks[Vector2i(q, 2)]["type"] == "mirror"
	_check(ok, "протяжка поставила зеркала во все клетки по пути")
	_check(ed.map.blocks.size() == 7, "блоков после протяжки должно быть 7, а их %d" % ed.map.blocks.size())
	_check(ed._undo.size() == undo_n + 1, "вся протяжка — один шаг отмены")
	ed.undo()
	_check(ed.map.blocks.size() == 1, "отмена убирает всю протяжку")
	# Ластик протяжкой.
	_drag(Vector2i(-1, 2), Vector2i(-6, 2))
	ed._tool_btns["erase"].emit_signal("pressed")
	_drag(Vector2i(-6, 2), Vector2i(-3, 2))
	_check(ed.map.blocks.size() == 3, "ластик протяжкой стёр 4 зеркала, осталось %d блоков" % ed.map.blocks.size())
	# Тап в режиме рисования работает как раньше: ставит блок и открывает настройки.
	ed._tool_btns["filter"].emit_signal("pressed")
	var b: Node2D = ed.board
	b._unhandled_input(_mouse(_screen(Vector2i(0, -3)), true))
	b._unhandled_input(_mouse(_screen(Vector2i(0, -3)), false))
	_check(ed.map.blocks.has(Vector2i(0, -3)) and ed.inspected == Vector2i(0, -3), "тап в режиме рисования ставит блок и открывает настройки")
	ed._draw_btn.button_pressed = false
	ed._close_side()
	await _frames()

func _make_schem() -> String:
	var src := MapData.new()
	var s_in := src.create_signal("вход")
	var s_bus := src.create_signal("шина")
	var bt := MapData.make_block("button")
	bt["src"]["sig"] = s_in
	src.blocks[Vector2i(0, 0)] = bt
	var l := MapData.make_block("laser")
	l["always"] = false
	l["rx"]["sig"] = s_bus
	src.blocks[Vector2i(1, 0)] = l
	var id := "test_ui_" + G.new_id()
	G.write_json(G.SCHEM_DIR + "/" + id + ".json", src.extract(Vector2i(0, 0), Vector2i(1, 0), "тестовая схема"))
	return id

func _find(node: Node, cls: String, pred: Callable = Callable()) -> Array:
	var out := []
	for c in node.get_children():
		if c.is_class(cls) and (not pred.is_valid() or pred.call(c)):
			out.append(c)
		out.append_array(_find(c, cls, pred))
	return out

func _test_schem_settings() -> void:
	_schem_id = _make_schem()
	ed._open_side("schematics")
	await _frames()
	var gears := _find(ed._side_box, "Button", func(b): return b.icon == G.icon("gear"))
	_check(gears.size() >= 1, "у схемы есть кнопка-шестерёнка")
	if gears.is_empty():
		return
	# Шестерёнка нашей схемы: список отсортирован по времени, наша самая новая.
	gears[0].emit_signal("pressed")
	await _frames(3)
	_check(ed._modal != null, "шестерёнка открывает окно настроек")
	if ed._modal == null:
		return
	var edits := _find(ed._modal, "LineEdit")
	var checks := _find(ed._modal, "CheckBox")
	_check(edits.size() == 4 and checks.size() == 2, "в настройках по полю имени и шаблона и флажку на каждый сигнал")
	_check(_find(ed._modal, "Label", func(l): return l.text.contains("{n}")).size() == 1, "в окне есть подсказка про шаблон")
	if edits.size() != 4 or checks.size() != 2:
		return
	# Сигналы в схеме идут как в карте: «вход», потом «шина».
	edits[0].text = "клок"
	edits[0].text_changed.emit(edits[0].text)
	_check(not edits[1].editable, "шаблон выключен, пока сигнал не отмечен")
	checks[0].button_pressed = true
	_check(edits[1].editable, "флажок включает шаблон")
	edits[1].text = "{name}_{n}"
	edits[1].text_changed.emit(edits[1].text)
	_check(_find(ed._modal, "Label", func(l): return l.text.ends_with("клок_1")).size() == 1, "пример имени по шаблону: клок_1")
	var ok_btn: Array = _find(ed._modal, "Button", func(b): return b.text == G.t("save"))
	ok_btn[0].emit_signal("pressed")
	await _frames()
	var d = G.read_json(G.SCHEM_DIR + "/" + _schem_id + ".json")
	var s0: Dictionary = d["signals"][0]
	var s1: Dictionary = d["signals"][1]
	_check(s0["name"] == "клок" and s0["fresh"] == true and s0["template"] == "{name}_{n}", "настройки сохранились в файл схемы: %s" % [s0])
	_check(s1["name"] == "шина" and s1["fresh"] == false, "второй сигнал не изменился")

func _test_tap_edit() -> void:
	ed._open_side("schematics")
	await _frames()
	var les := _find(ed._side_box, "LineEdit")
	_check(les.size() >= 1, "в списке схем есть поле имени")
	if les.is_empty():
		return
	var le: LineEdit = les[0]
	_check(le.mouse_filter == Control.MOUSE_FILTER_IGNORE and le.focus_mode == Control.FOCUS_NONE, "поле в списке не ловит нажатие само")
	var tc: Control = le.get_meta("tap_catcher")
	var btns := _find(ed._side_box, "Button")
	var all_pass := true
	for b in btns:
		all_pass = all_pass and b.mouse_filter == Control.MOUSE_FILTER_PASS
	_check(all_pass, "кнопки списка пропускают свайп в прокрутку")
	# Свайп: прокрутка началась, поле не открывается.
	tc._gui_input(_mouse(Vector2(10, 10), true))
	tc.notification(Control.NOTIFICATION_SCROLL_BEGIN)
	tc._gui_input(_mouse(Vector2(10, 12), false))
	_check(not le.is_editing() and not le.has_focus(), "после свайпа поле не открывается")
	# Длинная протяжка мышью тоже не открывает поле.
	tc._gui_input(_mouse(Vector2(10, 10), true))
	tc._gui_input(_motion(Vector2(10, 90)))
	tc._gui_input(_mouse(Vector2(10, 90), false))
	_check(not le.is_editing(), "после протяжки поле не открывается")
	# Тап открывает.
	tc._gui_input(_mouse(Vector2(10, 10), true))
	tc._gui_input(_mouse(Vector2(12, 11), false))
	await _frames()
	_check(le.has_focus() and le.is_editing(), "тап открывает поле")
	le.release_focus()
	await _frames()
	_check(le.mouse_filter == Control.MOUSE_FILTER_IGNORE and tc.visible, "после ввода поле снова пропускает свайп")
	ed._close_side()

func _test_paste_fresh() -> void:
	var n0: int = ed.map.signals.size()
	var bus: int = ed.map.create_signal("шина")
	ed._start_paste(_schem_id)
	await _frames(3)
	# «клок» новый всегда, «шина» спрашивается: окно выбора открыто.
	_check(ed._modal != null, "есть обычный сигнал: окно выбора сигналов открыто")
	if ed._modal != null:
		_check(_find(ed._modal, "Label", func(l): return l.text.contains("клок_1")).size() == 1, "в окне показано имя нового сигнала")
		var next: Array = _find(ed._modal, "Button", func(b): return b.text == G.t("next"))
		next[0].emit_signal("pressed")
	await _frames()
	_check(not ed.paste.is_empty(), "схема готова к вставке")
	ed.paste_anchor = Vector2i(10, 10)
	ed._paste_place()
	var b: Dictionary = ed.map.blocks[Vector2i(10, 10)]
	var l: Dictionary = ed.map.blocks[Vector2i(11, 10)]
	_check(ed.map.signal_name(b["src"]["sig"]) == "клок_1", "новый сигнал по шаблону: %s" % ed.map.signal_name(b["src"]["sig"]))
	_check(l["rx"]["sig"] == bus, "обычный сигнал подставлен из карты по имени")
	_check(ed.map.signals.size() == n0 + 2, "создан ровно один новый сигнал")
