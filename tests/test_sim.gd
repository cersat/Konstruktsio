extends Node

# Автотесты симуляции: мишень и кнопка во всех режимах, с инверсией и без.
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
