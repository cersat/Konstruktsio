extends Node

# Автотесты симуляции: мишень и кнопка во всех режимах, с инверсией и без.
# Плюс логика рисования протяжкой, шаблонов имён и настроек сигналов схем.
# Запуск: godot --headless res://tests/test_sim.tscn (код выхода 0 = всё прошло).

const T_CELL := Vector2i(3, 0)
const L_CELL := Vector2i(0, 0)
const B_CELL := Vector2i(0, 3)
const MODES := ["hold", "toggle", "once"]

var _fails := 0
var _checks := 0

func _ready() -> void:
	for inv in [false, true]:
		for mode in MODES:
			_test_target(mode, inv)
			_test_button(mode, inv)
	_test_target_concrete()
	_test_button_concrete()
	_test_closed_side()
	_test_inverted_signal_reaches_receiver()
	_test_hex_line()
	_test_paint()
	_test_template_name()
	_test_fresh_signals_on_place()
	_test_schematic_settings_saved()
	print("checks: %d, failed: %d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)

# Что должен выдать источник по последовательности событий (событие уже с учётом инверсии).
func _expected(mode: String, events: Array) -> Array:
	var res := []
	var o := false
	var prev := false
	var fired := false
	for ev in events:
		var rising: bool = ev and not prev
		match mode:
			"hold":
				o = ev
			"toggle":
				if rising:
					o = not o
			"once":
				if rising:
					fired = true
				o = fired
		res.append(o)
		prev = ev
	return res

# Лазер на кнопке-сигнале светит в мишень; кнопкой включаем и выключаем луч.
func _laser_map(mode: String, inv: bool) -> MapData:
	var m := MapData.new()
	var s_btn := m.create_signal()
	var s_tgt := m.create_signal()
	var l := MapData.make_block("laser")
	l["always"] = false
	l["rx"]["sig"] = s_btn
	m.blocks[L_CELL] = l
	var b := MapData.make_block("button")
	b["src"]["sig"] = s_btn
	b["src"]["mode"] = "hold"
	m.blocks[B_CELL] = b
	var t := MapData.make_block("target")
	t["src"]["sig"] = s_tgt
	t["src"]["mode"] = mode
	t["src"]["inv"] = inv
	m.blocks[T_CELL] = t
	return m

func _test_target(mode: String, inv: bool) -> void:
	var name := "target %s inv=%s" % [mode, inv]
	var m := _laser_map(mode, inv)
	var sim := Sim.new(m)
	var hits := [sim.hits.get(T_CELL, false)]
	var outs := [sim.out[T_CELL]]
	# Кнопка: нажата 3 тика, отпущена 3, нажата 3, отпущена 3.
	var plan := [true, true, true, false, false, false, true, true, true, false, false, false]
	for down in plan:
		sim.press(B_CELL, down)
		sim.step()
		hits.append(sim.hits.get(T_CELL, false))
		outs.append(sim.out[T_CELL])
	_check(hits.has(true) and hits.has(false), name + ": луч и попадает, и не попадает " + str(hits))
	var events := []
	for h in hits:
		events.append(h != inv)
	_check(outs == _expected(mode, events), name + ": выход %s, ожидалось %s при попаданиях %s" % [outs, _expected(mode, events), hits])
	if mode == "hold":
		for i in hits.size():
			_check(outs[i] == (hits[i] != inv), name + ": тик %d, попадание %s, выход %s" % [i, hits[i], outs[i]])

func _test_button(mode: String, inv: bool) -> void:
	var name := "button %s inv=%s" % [mode, inv]
	var m := MapData.new()
	var s := m.create_signal()
	var b := MapData.make_block("button")
	b["src"]["sig"] = s
	b["src"]["mode"] = mode
	b["src"]["inv"] = inv
	m.blocks[B_CELL] = b
	var sim := Sim.new(m)
	var downs := [false]
	var outs := [sim.out[B_CELL]]
	var plan := [true, true, false, false, true, false, false]
	for down in plan:
		sim.press(B_CELL, down)
		sim.step()
		downs.append(down)
		outs.append(sim.out[B_CELL])
	var events := []
	for d in downs:
		events.append(d != inv)
	_check(outs == _expected(mode, events), name + ": выход %s, ожидалось %s при нажатиях %s" % [outs, _expected(mode, events), downs])

# Явные случаи, которые не зависят от вспомогательной модели.
func _test_target_concrete() -> void:
	for mode in MODES:
		# Луч всё время в мишени: инвертированная мишень молчит.
		var m := MapData.new()
		var s := m.create_signal()
		m.blocks[L_CELL] = MapData.make_block("laser")
		var t := MapData.make_block("target")
		t["src"]["sig"] = s
		t["src"]["mode"] = mode
		t["src"]["inv"] = true
		m.blocks[T_CELL] = t
		var sim := Sim.new(m)
		for i in 5:
			sim.step()
			_check(sim.hits.get(T_CELL, false), "inv %s: луч попадает, тик %d" % [mode, i])
			_check(not sim.out[T_CELL], "inv %s: луч в мишени, а выход есть, тик %d" % [mode, i])
			_check(not sim.sig.get(s, false), "inv %s: луч в мишени, а сигнал есть, тик %d" % [mode, i])
		# Луча нет вовсе: инвертированная мишень выдаёт сигнал.
		m.blocks.erase(L_CELL)
		sim = Sim.new(m)
		for i in 3:
			sim.step()
		_check(sim.out[T_CELL], "inv %s: луча нет, а выхода нет" % mode)
	# Инвертированное удержание: луч пришёл - выход пропал, ушёл - вернулся.
	var m2 := _laser_map("hold", true)
	var sim2 := Sim.new(m2)
	_check(sim2.out[T_CELL], "inv hold: без луча выход есть")
	sim2.press(B_CELL, true)
	for i in 3:
		sim2.step()
	_check(sim2.hits.get(T_CELL, false) and not sim2.out[T_CELL], "inv hold: луч пришёл, выход должен пропасть")
	sim2.press(B_CELL, false)
	for i in 3:
		sim2.step()
	_check(not sim2.hits.get(T_CELL, false) and sim2.out[T_CELL], "inv hold: луч ушёл, выход должен вернуться")

func _test_button_concrete() -> void:
	var m := MapData.new()
	var s := m.create_signal()
	var b := MapData.make_block("button")
	b["src"]["sig"] = s
	b["src"]["mode"] = "hold"
	b["src"]["inv"] = true
	m.blocks[B_CELL] = b
	var sim := Sim.new(m)
	_check(sim.out[B_CELL], "inv button hold: отпущена, выход должен быть")
	sim.press(B_CELL, true)
	sim.step()
	_check(not sim.out[B_CELL], "inv button hold: нажата, выхода быть не должно")
	sim.press(B_CELL, false)
	sim.step()
	_check(sim.out[B_CELL], "inv button hold: снова отпущена, выход должен быть")

# Луч входит со стороны, которая у мишени выключена: попадания нет.
func _test_closed_side() -> void:
	var m := MapData.new()
	var s := m.create_signal()
	m.blocks[L_CELL] = MapData.make_block("laser")
	var t := MapData.make_block("target")
	t["src"]["sig"] = s
	t["sides"] = 63 & ~(1 << 3)
	m.blocks[T_CELL] = t
	var sim := Sim.new(m)
	sim.step()
	_check(not sim.hits.get(T_CELL, false), "выключенная сторона не должна принимать луч")
	t["sides"] = 1 << 3
	sim = Sim.new(m)
	sim.step()
	_check(sim.hits.get(T_CELL, false), "включённая сторона должна принимать луч")

# Сигнал инвертированной мишени доходит до приёмника (второго лазера) через тик.
func _test_inverted_signal_reaches_receiver() -> void:
	var m := _laser_map("hold", true)
	var s_tgt: int = m.blocks[T_CELL]["src"]["sig"]
	var l2 := MapData.make_block("laser")
	l2["always"] = false
	l2["rx"]["sig"] = s_tgt
	l2["dir"] = 2
	m.blocks[Vector2i(6, 6)] = l2
	var sim := Sim.new(m)
	sim.step()
	_check(sim.laser_on(l2), "без луча в мишени второй лазер должен гореть")
	sim.press(B_CELL, true)
	for i in 4:
		sim.step()
	_check(not sim.laser_on(l2), "луч в мишени: второй лазер должен погаснуть")

# Отрезок между клетками: без разрывов, от начала до конца.
func _test_hex_line() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 300:
		var a := Vector2i(rng.randi_range(-20, 20), rng.randi_range(-20, 20))
		var b := Vector2i(rng.randi_range(-20, 20), rng.randi_range(-20, 20))
		var ln := Hex.line(a, b)
		var ok: bool = ln[0] == a and ln[ln.size() - 1] == b and ln.size() == Hex.distance(a, b) + 1
		for k in range(1, ln.size()):
			ok = ok and Hex.distance(ln[k - 1], ln[k]) == 1
		_check(ok, "линия %s -> %s с разрывом или не той длины" % [a, b])
	_check(Hex.line(Vector2i(2, 3), Vector2i(2, 3)) == [Vector2i(2, 3)], "линия из одной клетки")

# Рисование: блок встаёт в пустые клетки, занятые не трогаются, ластик стирает.
func _test_paint() -> void:
	var m := MapData.new()
	var keep := MapData.make_block("laser")
	keep["color"] = 2
	m.blocks[Vector2i(2, 0)] = keep
	var cells := Hex.line(Vector2i(0, 0), Vector2i(4, 0))
	var n := m.paint(cells, "mirror")
	_check(n == 4, "рисование: должно встать 4 зеркала, встало %d" % n)
	_check(m.blocks[Vector2i(2, 0)]["type"] == "laser" and m.blocks[Vector2i(2, 0)]["color"] == 2, "рисование не должно трогать занятую клетку")
	for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(3, 0), Vector2i(4, 0)]:
		_check(m.blocks.has(c) and m.blocks[c]["type"] == "mirror", "рисование: в %s нет зеркала" % c)
	_check(m.paint(cells, "mirror") == 0, "повторное рисование по тем же клеткам ничего не меняет")
	_check(m.paint(cells, "select") == 0 and m.blocks.size() == 5, "выделение не рисует")
	n = m.paint([Vector2i(1, 0), Vector2i(2, 0), Vector2i(9, 9)], "erase")
	_check(n == 2 and not m.blocks.has(Vector2i(1, 0)) and not m.blocks.has(Vector2i(2, 0)), "ластик протяжкой стирает блоки")

func _test_template_name() -> void:
	var m := MapData.new()
	_check(m.template_name("", "вход") == "вход-1", "пустой шаблон = {name}-{n}")
	_check(m.template_name("{name}#{n}", "A") == "A#1", "шаблон с {name} и {n}")
	m.create_signal("A#1")
	m.create_signal("A#2")
	_check(m.template_name("{name}#{n}", "A") == "A#3", "занятые номера пропускаются")
	m.create_signal("такт")
	_check(m.template_name("такт", "x") == "такт-2", "без {n} к занятому имени добавляется номер")
	_check(m.template_name("свободно", "x") == "свободно", "без {n} свободное имя остаётся как есть")
	_check(m.template_name("  ", "q") == "q-1", "шаблон из пробелов = шаблон по умолчанию")

# Схема с двумя сигналами: «вход» всегда новый по шаблону, «шина» подставляется из карты.
func _schem_with_fresh() -> Dictionary:
	var src := MapData.new()
	var s_in := src.create_signal("вход")
	var s_bus := src.create_signal("шина")
	var b := MapData.make_block("button")
	b["src"]["sig"] = s_in
	src.blocks[Vector2i(0, 0)] = b
	var l := MapData.make_block("laser")
	l["always"] = false
	l["rx"]["sig"] = s_bus
	src.blocks[Vector2i(1, 0)] = l
	var d := src.extract(Vector2i(0, 0), Vector2i(1, 0), "тест")
	for s in d["signals"]:
		_check(s["fresh"] == false and s["template"] == MapData.DEFAULT_TEMPLATE, "новая схема: сигнал без шаблона по умолчанию")
		if s["name"] == "вход":
			s["fresh"] = true
			s["template"] = "{name}#{n}"
	return MapData.clean_schematic(JSON.parse_string(JSON.stringify(d)))

func _test_fresh_signals_on_place() -> void:
	var d := _schem_with_fresh()
	var m := MapData.new()
	var bus := m.create_signal("шина")
	var bus_schem := -1
	for s in d["signals"]:
		if s["name"] == "шина":
			bus_schem = s["id"]
	var mapping := {bus_schem: bus}
	m.place(d, Vector2i(0, 0), false, 0, mapping)
	m.place(d, Vector2i(0, 5), false, 0, mapping)
	m.place(d, Vector2i(0, 10), false, 0, {})
	var b1: Dictionary = m.blocks[Vector2i(0, 0)]
	var b2: Dictionary = m.blocks[Vector2i(0, 5)]
	var b3: Dictionary = m.blocks[Vector2i(0, 10)]
	_check(m.signal_name(b1["src"]["sig"]) == "вход#1", "первая вставка: сигнал вход#1, а не %s" % m.signal_name(b1["src"]["sig"]))
	_check(m.signal_name(b2["src"]["sig"]) == "вход#2", "вторая вставка: сигнал вход#2, а не %s" % m.signal_name(b2["src"]["sig"]))
	_check(m.signal_name(b3["src"]["sig"]) == "вход#3", "третья вставка: сигнал вход#3")
	_check(b1["src"]["sig"] != b2["src"]["sig"], "новые сигналы должны быть разными")
	_check(m.blocks[Vector2i(1, 0)]["rx"]["sig"] == bus and m.blocks[Vector2i(1, 5)]["rx"]["sig"] == bus, "обычный сигнал подставляется из карты")
	_check(m.signal_name(m.blocks[Vector2i(1, 10)]["rx"]["sig"]) == G.t("signal_default") % 5, "без выбора обычный сигнал создаётся новым")
	_check(m.signals.size() == 5, "на карте должно быть 5 сигналов, а их %d" % m.signals.size())

# Настройки сигналов схемы переживают сохранение в JSON, экспорт и импорт.
func _test_schematic_settings_saved() -> void:
	var d := _schem_with_fresh()
	for s in d["signals"]:
		if s["name"] == "шина":
			s["name"] = "data"
	var text := JSON.stringify(d, "\t")
	var back := MapData.clean_schematic(JSON.parse_string(text))
	var found := 0
	for s in back["signals"]:
		if s["name"] == "вход":
			found += 1
			_check(s["fresh"] and s["template"] == "{name}#{n}", "после импорта сигнал «вход» остаётся новым с шаблоном")
		elif s["name"] == "data":
			found += 1
			_check(not s["fresh"], "после импорта «data» остаётся обычным")
	_check(found == 2, "после импорта переименованные сигналы на месте")
	var old := MapData.clean_schematic({"blocks": [{"type": "button", "q": 0, "r": 0, "src": {"sig": 3}}], "signals": [{"id": 3, "name": "старый"}]})
	_check(old["signals"][0]["fresh"] == false and old["signals"][0]["template"] == MapData.DEFAULT_TEMPLATE, "старые схемы без настроек читаются")
