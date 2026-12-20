extends Node

const SPEEDS := [1, 2, 5, 10, 20, 60]
const UNDO_MAX := 200

var map: MapData
var sim: Sim = null
var mode := "edit"	# edit, sim
var tool := "select"
var draw_mode := false
var paused := false
var speed_i := 2
var _acc := 0.0

var has_sel := false
var sel_a := Vector2i.ZERO
var sel_b := Vector2i.ZERO
var inspected = null	# Vector2i или null
var paste := {}
var paste_anchor := Vector2i.ZERO
var paste_flip := false
var paste_rot := 0
var _paste_map := {}

var _undo: Array = []
var _paint_last := Vector2i.ZERO
var _paint_before := {}
var _paint_count := 0
var _dirty := false
var _dirty_t := 0.0

var board: Node2D
var cam: Camera2D
var ui: Control
var _name_label: Label
var _tick_label: Label
var _undo_btn: Button
var _play_btn: Button
var _pause_btn: Button
var _step_btn: Button
var _speed_ob: OptionButton
var _signals_btn: Button
var _schem_btn: Button
var _draw_btn: Button
var _tool_label: Label
var _palette: PanelContainer
var _tool_btns := {}
var _sel_bar: PanelContainer
var _paste_bar: PanelContainer
var _side: PanelContainer
var _side_box: VBoxContainer
var _side_scroll: ScrollContainer
var _side_kind := ""
var _toast: Label
var _toast_t := 0.0
var _modal: Control
var _file_dialog: FileDialog
var _file_cb: Callable

func _ready() -> void:
	map = MapData.load_map(G.current_map)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	board = Node2D.new()
	board.set_script(load("res://scripts/board.gd"))
	board.ed = self
	board.cam = cam
	add_child(board)
	board.tapped.connect(_on_tap)
	board.select_drag.connect(_on_select_drag)
	board.hover_moved.connect(_on_hover)
	board.button_press.connect(_on_button_press)
	board.paint.connect(_on_paint)
	_build_ui()
	_center_camera()
	_update_ui()
	board.refresh()

func _center_camera() -> void:
	if map.blocks.is_empty():
		return
	var sum := Vector2.ZERO
	for c in map.blocks.keys():
		sum += Hex.to_pixel(c)
	cam.position = sum / map.blocks.size()

# ---------- интерфейс ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = G.theme
	layer.add_child(ui)

	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 8
	top.offset_top = 8
	top.offset_right = -8
	ui.add_child(top)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 8)
	top.add_child(tb)
	tb.add_child(G.button("", "back", _go_back))
	_name_label = G.label(map.name, 22, G.ACCENT)
	_name_label.clip_text = true
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tb.add_child(_name_label)
	_tick_label = G.label("", 18, G.TEXT_DIM)
	tb.add_child(_tick_label)
	_undo_btn = G.button("", "undo", undo)
	_undo_btn.tooltip_text = G.t("undo") + " (Ctrl+Z)"
	tb.add_child(_undo_btn)
	_signals_btn = G.button(G.t("signals"), "signals", func(): _open_side("signals"))
	tb.add_child(_signals_btn)
	_schem_btn = G.button(G.t("schematics"), "schematics", func(): _open_side("schematics"))
	tb.add_child(_schem_btn)
	_draw_btn = G.button(G.t("draw_mode"), "brush")
	_draw_btn.toggle_mode = true
	_draw_btn.tooltip_text = G.t("draw_hint")
	_draw_btn.toggled.connect(func(on: bool):
		draw_mode = on
		G.play("click")
		if on:
			toast(G.t("draw_on")))
	tb.add_child(_draw_btn)
	_speed_ob = OptionButton.new()
	_speed_ob.custom_minimum_size = Vector2(0, 52)
	for s in SPEEDS:
		_speed_ob.add_item(G.t("tps") % s)
	_speed_ob.select(speed_i)
	_speed_ob.tooltip_text = G.t("speed")
	_speed_ob.item_selected.connect(func(i: int): speed_i = i)
	tb.add_child(_speed_ob)
	_step_btn = G.button(G.t("step"), "step", _step_once)
	tb.add_child(_step_btn)
	_pause_btn = G.button(G.t("pause"), "pause", _toggle_pause)
	tb.add_child(_pause_btn)
	_play_btn = G.button(G.t("play"), "play", _toggle_play)
	tb.add_child(_play_btn)

	_palette = PanelContainer.new()
	_palette.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_palette.offset_left = 8
	_palette.offset_right = -8
	_palette.offset_bottom = -8
	_palette.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(_palette)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 12)
	_palette.add_child(prow)
	var ps := ScrollContainer.new()
	ps.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ps.custom_minimum_size = Vector2(0, 76)
	ps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(ps)
	_tool_label = G.label("", 20, G.ACCENT)
	_tool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tool_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tool_label.custom_minimum_size = Vector2(150, 0)
	_tool_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prow.add_child(_tool_label)
	var pb := HBoxContainer.new()
	pb.add_theme_constant_override("separation", 6)
	ps.add_child(pb)
	var group := ButtonGroup.new()
	for t in ["select", "erase"] + MapData.TYPES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(68, 68)
		if t == "select":
			b.icon = G.icon("select")
			b.tooltip_text = G.t("tool_select")
		elif t == "erase":
			b.icon = G.icon("erase")
			b.tooltip_text = G.t("tool_erase")
		else:
			var ic := Widgets.BlockIcon.new(MapData.make_block(t))
			ic.set_anchors_preset(Control.PRESET_FULL_RECT)
			b.add_child(ic)
			b.tooltip_text = G.t(t)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.button_pressed = t == tool
		b.pressed.connect(_set_tool.bind(t))
		pb.add_child(b)
		_tool_btns[t] = b
	Widgets.touch_scroll(pb)
	_update_tool_label()

	_sel_bar = _bar([
		G.button(G.t("copy_schem"), "copy", _ask_save_schematic),
		G.button(G.t("clear_sel"), "close", _clear_sel),
	])
	_paste_bar = _bar([
		G.button("", "rot_left", func(): _paste_rotate(1)),
		G.button("", "rot_right", func(): _paste_rotate(-1)),
		G.button(G.t("mirror_flip"), "flip", _paste_flip_toggle),
		G.button(G.t("place"), "check", _paste_place),
		G.button(G.t("cancel"), "close", _paste_cancel),
	])
	var hint := G.label(G.t("paste_hint"), 16, G.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(260, 0)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paste_bar.get_child(0).add_child(hint)
	_paste_bar.get_child(0).move_child(hint, 0)

	_side = PanelContainer.new()
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_top = 0.0
	_side.anchor_bottom = 1.0
	_side.offset_left = -400
	_side.offset_right = -8
	_side.offset_top = 84
	_side.offset_bottom = -104
	ui.add_child(_side)
	_side_scroll = ScrollContainer.new()
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side.add_child(_side_scroll)
	_side_box = VBoxContainer.new()
	_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_box.add_theme_constant_override("separation", 8)
	_side_scroll.add_child(_side_box)
	_side.visible = false

	_toast = G.label("", 18)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.offset_top = 96
	_toast.offset_bottom = 126
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.add_theme_color_override("font_outline_color", G.BG)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_toast)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.filters = PackedStringArray(["*.json"])
	_file_dialog.file_selected.connect(func(p: String): _file_cb.call(p))
	ui.add_child(_file_dialog)

func _bar(children: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_bottom = -112
	ui.add_child(p)
	var h := Widgets.hbox(children)
	p.add_child(h)
	p.visible = false
	return p

func _update_ui() -> void:
	var sim_on := mode == "sim"
	_palette.visible = not sim_on and paste.is_empty()
	_sel_bar.visible = not sim_on and has_sel and paste.is_empty()
	_paste_bar.visible = not sim_on and not paste.is_empty()
	_undo_btn.visible = not sim_on
	_undo_btn.disabled = _undo.is_empty()
	_signals_btn.visible = not sim_on
	_schem_btn.visible = not sim_on
	_draw_btn.visible = not sim_on
	_speed_ob.visible = sim_on
	_step_btn.visible = sim_on
	_pause_btn.visible = sim_on
	_play_btn.text = G.t("stop") if sim_on else G.t("play")
	_play_btn.icon = G.icon("stop" if sim_on else "play")
	_pause_btn.text = G.t("resume") if paused else G.t("pause")
	_pause_btn.icon = G.icon("play" if paused else "pause")
	_tick_label.visible = sim_on
	if sim_on:
		_tick_label.text = G.t("tick") % sim.tick
	_name_label.text = map.name

func toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	_toast_t = 2.5

func _set_tool(t: String) -> void:
	tool = t
	_update_tool_label()
	G.play("click")

static func tool_name(t: String) -> String:
	if t == "select":
		return G.t("tool_select")
	if t == "erase":
		return G.t("tool_erase")
	return G.t(t)

func _update_tool_label() -> void:
	_tool_label.text = tool_name(tool)

# ---------- изменения карты ----------

func push_undo() -> void:
	_push_undo_state(map.to_dict())

func _push_undo_state(d: Dictionary) -> void:
	_undo.append(d)
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_undo_btn.disabled = false

func changed() -> void:
	_dirty = true
	_dirty_t = 0.4
	board.refresh()

func undo() -> void:
	if mode != "edit" or _undo.is_empty():
		return
	map.load_dict(_undo.pop_back())
	if inspected != null and not map.blocks.has(inspected):
		inspected = null
		if _side_kind == "inspector":
			_close_side()
	_refresh_side()
	changed()
	_update_ui()
	G.play("undo")

func _save_now() -> void:
	if _dirty:
		map.save()
		_dirty = false

func _process(delta: float) -> void:
	if _dirty:
		_dirty_t -= delta
		if _dirty_t <= 0.0:
			_save_now()
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	if mode == "sim" and not paused:
		_acc += delta * SPEEDS[speed_i]
		var n := 0
		var hit := false
		while _acc >= 1.0 and n < 120:
			_acc -= 1.0
			sim.step()
			hit = hit or sim.just_hit
			n += 1
		if _acc > 1.0:
			_acc = 0.0
		if n > 0:
			if hit:
				G.play("hit")
			board.refresh()
			_tick_label.text = G.t("tick") % sim.tick

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _modal != null:
			_modal_close()
		elif not paste.is_empty():
			_paste_cancel()
		elif _side.visible:
			_close_side()
		else:
			_go_back()
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_PREDELETE:
		if map != null:
			_save_now()

func _unhandled_key_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_Z and ev.is_command_or_control_pressed() and not ev.shift_pressed:
		undo()
		get_viewport().set_input_as_handled()

func _go_back() -> void:
	_save_now()
	G.play("click")
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

# ---------- поле ----------

func _on_tap(cell: Vector2i) -> void:
	if mode != "edit":
		return
	if not paste.is_empty():
		if cell == paste_anchor:
			_paste_place()
		else:
			paste_anchor = cell
			board.refresh()
		return
	match tool:
		"select":
			if has_sel:
				_clear_sel()
			if map.blocks.has(cell):
				_inspect(cell)
			elif _side_kind == "inspector":
				_close_side()
		"erase":
			if map.blocks.has(cell):
				push_undo()
				map.blocks.erase(cell)
				if inspected == cell:
					_close_side()
				G.play("erase")
				changed()
		_:
			if map.blocks.has(cell):
				_inspect(cell)
			else:
				push_undo()
				map.blocks[cell] = MapData.make_block(tool)
				G.play("place")
				_inspect(cell)
				changed()
	_update_ui()

func _on_hover(cell: Vector2i) -> void:
	if not paste.is_empty() and mode == "edit":
		paste_anchor = cell
		board.refresh()

func _on_select_drag(a: Vector2i, b: Vector2i, done: bool) -> void:
	if mode != "edit":
		return
	has_sel = true
	sel_a = a
	sel_b = b
	if done:
		_update_ui()
	board.refresh()

# Рисование протяжкой: блок выбранного инструмента ставится в каждую пустую клетку по пути,
# ластик стирает. Вся протяжка отменяется одним Ctrl+Z.
func _on_paint(cell: Vector2i, phase: int) -> void:
	if mode != "edit" or not paste.is_empty():
		return
	var cells := [cell]
	if phase == 0:
		_paint_before = map.to_dict()
		_paint_count = 0
	else:
		cells = Hex.line(_paint_last, cell)
	_paint_last = cell
	var n := map.paint(cells, tool)
	if n > 0:
		_paint_count += n
		if inspected != null and not map.blocks.has(inspected):
			_close_side()
		G.play("erase" if tool == "erase" else "place")
		board.refresh()
	if phase == 2:
		if _paint_count > 0:
			_push_undo_state(_paint_before)
			changed()
		_paint_before = {}
		_update_ui()

func _clear_sel() -> void:
	has_sel = false
	board.refresh()
	_update_ui()

func _on_button_press(cell: Vector2i, down: bool) -> void:
	if sim == null:
		return
	sim.press(cell, down)
	if down:
		G.play("press")
	board.refresh()

# ---------- симуляция ----------

func _toggle_play() -> void:
	if mode == "edit":
		_save_now()
		_paste_cancel()
		has_sel = false
		_close_side()
		mode = "sim"
		paused = false
		_acc = 0.0
		sim = Sim.new(map)
		G.play("start")
		toast(G.t("sim_hint"))
	else:
		mode = "edit"
		sim = null
		G.play("stop")
	board.refresh()
	_update_ui()

func _toggle_pause() -> void:
	paused = not paused
	_acc = 0.0
	G.play("click")
	_update_ui()

func _step_once() -> void:
	if sim == null:
		return
	if not paused:
		paused = true
	sim.step()
	if sim.just_hit:
		G.play("hit")
	G.play("click")
	board.refresh()
	_update_ui()

# ---------- боковая панель ----------

func _open_side(kind: String) -> void:
	if _side_kind == kind and _side.visible and kind != "inspector":
		_close_side()
		return
	_side_kind = kind
	_side.visible = true
	_refresh_side()
	G.play("click")

func _close_side() -> void:
	_side.visible = false
	_side_kind = ""
	inspected = null
	board.refresh()

func _refresh_side() -> void:
	if not _side.visible:
		return
	var scroll := _side_scroll.scroll_vertical
	for c in _side_box.get_children():
		_side_box.remove_child(c)
		c.queue_free()
	match _side_kind:
		"inspector":
			_build_inspector()
		"signals":
			_build_signals()
		"schematics":
			_build_schematics()
	Widgets.touch_scroll(_side_box)
	await get_tree().process_frame
	_side_scroll.scroll_vertical = scroll

func _header(text: String) -> void:
	var h := HBoxContainer.new()
	var l := G.label(text, 24, G.ACCENT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(G.button("", "close", _close_side))
	_side_box.add_child(h)

func _section(text: String) -> void:
	_side_box.add_child(HSeparator.new())
	_side_box.add_child(G.label(text, 18, G.TEXT_DIM))

func _inspect(cell: Vector2i) -> void:
	inspected = cell
	_side_kind = "inspector"
	_side.visible = true
	_refresh_side()
	board.refresh()

func _edit(fn: Callable) -> void:
	push_undo()
	fn.call(map.blocks[inspected])
	changed()
	_refresh_side()
	_update_ui()

func _build_inspector() -> void:
	if inspected == null or not map.blocks.has(inspected):
		return
	var b: Dictionary = map.blocks[inspected]
	var t: String = b["type"]
	_header(G.t(t))
	var actions := []
	if t in MapData.ROTATABLE:
		var key := "dir" if t == "laser" else "axis"
		actions.append(G.button("", "rot_left", func(): _edit(func(x): x[key] = posmod(x[key] + 1, 6))))
		actions.append(G.button("", "rot_right", func(): _edit(func(x): x[key] = posmod(x[key] - 1, 6))))
		actions[0].tooltip_text = G.t("rotate")
		actions[1].tooltip_text = G.t("rotate")
	var del := G.button(G.t("delete"), "trash", func():
		push_undo()
		map.blocks.erase(inspected)
		G.play("erase")
		_close_side()
		changed()
		_update_ui())
	actions.append(del)
	_side_box.add_child(Widgets.hbox(actions))
	match t:
		"laser":
			_color_row(b, 4, false)
			_section(G.t("power"))
			_side_box.add_child(Widgets.option([G.t("always"), G.t("by_signal")], 0 if b["always"] else 1, func(i: int): _edit(func(x): x["always"] = i == 0)))
			if not b["always"]:
				_rx_section(b["rx"], G.t("receiver"))
		"filter":
			_color_row(b, 4, false)
		"target":
			_color_row(b, 4, true)
			_section(G.t("sides"))
			var sc := Widgets.SidesControl.new()
			sc.mask = b["sides"]
			sc.color = BlockDraw.laser_color(b["color"])
			sc.changed.connect(func(m: int):
				push_undo()
				map.blocks[inspected]["sides"] = m
				changed()
				_update_ui())
			var cc := CenterContainer.new()
			cc.add_child(sc)
			_side_box.add_child(cc)
			_src_section(b["src"])
		"obstacle":
			_section(G.t("initial"))
			_side_box.add_child(Widgets.option([G.t("closed"), G.t("opened")], 0 if b["closed"] else 1, func(i: int): _edit(func(x): x["closed"] = i == 0)))
			_rx_section(b["rx"], G.t("receiver"))
		"button":
			_src_section(b["src"])
		"display":
			_section(G.t("color"))
			var row := []
			for i in G.DISPLAY_COLORS.size():
				row.append(Widgets.color_button(G.DISPLAY_COLORS[i], b["color"] == i, func(): _edit(func(x): x["color"] = i)))
			var fl := HFlowContainer.new()
			for c in row:
				fl.add_child(c)
			_side_box.add_child(fl)
			_section(G.t("disp_mode"))
			_side_box.add_child(Widgets.option([G.t("pixels"), G.t("char")], 0 if b["mode"] == "pixels" else 1, func(i: int): _edit(func(x): x["mode"] = "pixels" if i == 0 else "char")))
			var n := 9 if b["mode"] == "pixels" else 8
			for i in n:
				var title := G.t("pixel_n") % [i / 3 + 1, i % 3 + 1] if n == 9 else G.t("bit_n") % [i, 1 << i]
				_rx_section(b["inputs"][i], title)

func _color_row(b: Dictionary, n: int, any: bool) -> void:
	_section(G.t("color"))
	var fl := HFlowContainer.new()
	for i in n:
		fl.add_child(Widgets.color_button(G.LASER_COLORS[i], b["color"] == i, func(): _edit(func(x): x["color"] = i)))
	if any:
		fl.add_child(Widgets.color_button(G.ANY_TINT, b["color"] == G.ANY_COLOR, func(): _edit(func(x): x["color"] = G.ANY_COLOR), true))
	_side_box.add_child(fl)

func _set_slot_signal(slot: Dictionary, sid: int) -> void:
	push_undo()
	if sid == -2:
		sid = map.create_signal()
	slot["sig"] = sid
	changed()
	_refresh_side()
	_update_ui()

func _rx_section(slot: Dictionary, title: String) -> void:
	_section(title)
	_side_box.add_child(Widgets.signal_selector(map, slot["sig"], func(sid: int): _set_slot_signal(slot, sid)))
	_side_box.add_child(Widgets.check(G.t("invert"), slot["inv"], func(on: bool):
		push_undo()
		slot["inv"] = on
		changed()
		_update_ui()))

func _src_section(slot: Dictionary) -> void:
	_section(G.t("source"))
	var modes := ["toggle", "hold", "once"]
	_side_box.add_child(G.label(G.t("mode"), 16, G.TEXT_DIM))
	_side_box.add_child(Widgets.option([G.t("mode_toggle"), G.t("mode_hold"), G.t("mode_once")], modes.find(slot["mode"]), func(i: int):
		push_undo()
		slot["mode"] = modes[i]
		changed()
		_update_ui()))
	_side_box.add_child(G.label(G.t("signal"), 16, G.TEXT_DIM))
	_side_box.add_child(Widgets.signal_selector(map, slot["sig"], func(sid: int): _set_slot_signal(slot, sid)))
	_side_box.add_child(Widgets.check(G.t("invert"), slot["inv"], func(on: bool):
		push_undo()
		slot["inv"] = on
		changed()
		_update_ui()))

# ---------- сигналы ----------

func _build_signals() -> void:
	_header(G.t("signals"))
	if map.signals.is_empty():
		var l := G.label(G.t("no_signals"), 18, G.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_side_box.add_child(l)
		return
	for s in map.signals:
		var sid: int = s["id"]
		var le := LineEdit.new()
		le.text = s["name"]
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.custom_minimum_size = Vector2(0, 46)
		var commit := func(_x = null):
			var nm := le.text.strip_edges()
			if nm != "" and nm != map.signal_name(sid):
				push_undo()
				map.rename_signal(sid, nm)
				changed()
				_update_ui()
		le.text_submitted.connect(commit)
		le.focus_exited.connect(commit)
		var del := G.button("", "trash", func():
			push_undo()
			map.delete_signal(sid)
			changed()
			_refresh_side()
			_update_ui())
		del.tooltip_text = G.t("delete")
		_side_box.add_child(Widgets.hbox([le, del]))
		_side_box.add_child(G.label(G.t("uses") % map.usage(sid), 15, G.TEXT_DIM))

# ---------- схемы ----------

func _build_schematics() -> void:
	_header(G.t("schematics"))
	_side_box.add_child(G.button(G.t("import"), "import", _import_schematic))
	var list := G.list_json(G.SCHEM_DIR)
	if list.is_empty():
		var l := G.label(G.t("no_schems"), 18, G.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_side_box.add_child(l)
		return
	for it in list:
		_side_box.add_child(HSeparator.new())
		var sid: String = it["id"]
		var le := LineEdit.new()
		le.text = it["name"]
		le.custom_minimum_size = Vector2(0, 46)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var commit := func(_x = null):
			var nm := le.text.strip_edges()
			var d = G.read_json(G.SCHEM_DIR + "/" + sid + ".json")
			if nm != "" and d is Dictionary and nm != str(d.get("name", "")):
				d["name"] = nm
				G.write_json(G.SCHEM_DIR + "/" + sid + ".json", d)
		le.text_submitted.connect(commit)
		le.focus_exited.connect(commit)
		_side_box.add_child(le)
		var place := G.button(G.t("place"), "check", func(): _start_paste(sid))
		var gear := G.button("", "gear", func(): _open_schem_settings(sid))
		gear.tooltip_text = G.t("schem_settings")
		var exp := G.button("", "export", func(): _export_schematic(sid))
		exp.tooltip_text = G.t("export")
		var del := G.button("", "trash", func():
			_confirm(G.t("confirm_delete") % le.text, func():
				DirAccess.remove_absolute(G.SCHEM_DIR + "/" + sid + ".json")
				_refresh_side()))
		del.tooltip_text = G.t("delete")
		place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_side_box.add_child(Widgets.hbox([place, gear, exp, del]))

func _ask_save_schematic() -> void:
	var probe := map.extract(sel_a, sel_b, "")
	if probe["blocks"].is_empty():
		toast(G.t("empty_sel"))
		return
	var n := G.list_json(G.SCHEM_DIR).size() + 1
	var le := LineEdit.new()
	le.text = G.t("schem_default") % n
	le.custom_minimum_size = Vector2(380, 50)
	_modal_open(G.t("schem_name"), [le], G.t("save"), func():
		var nm := le.text.strip_edges()
		if nm == "":
			nm = G.t("schem_default") % n
		var d := map.extract(sel_a, sel_b, nm)
		G.write_json(G.SCHEM_DIR + "/" + G.new_id() + ".json", d)
		_clear_sel()
		toast(nm)
		G.play("place")
		if _side_kind == "schematics":
			_refresh_side())
	Widgets.begin_edit(le)
	le.select_all()

func _start_paste(sid: String) -> void:
	var d := MapData.clean_schematic(G.read_json(G.SCHEM_DIR + "/" + sid + ".json"))
	if d.is_empty():
		toast(G.t("import_fail"))
		return
	_close_side()
	has_sel = false
	var asked := 0
	for s in d["signals"]:
		if not s["fresh"]:
			asked += 1
	if asked == 0:
		_begin_paste(d, {})
		return
	var mapping := {}
	var rows := [G.label(G.t("signal_map_hint"), 16, G.TEXT_DIM)]
	rows[0].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows[0].custom_minimum_size = Vector2(420, 0)
	for s in d["signals"]:
		if s["fresh"]:
			var nl := G.label(s["name"], 18)
			nl.custom_minimum_size = Vector2(150, 0)
			nl.clip_text = true
			var fl := G.label(G.t("fresh_new") % map.template_name(s["template"], s["name"]), 16, G.TEXT_DIM)
			fl.clip_text = true
			fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rows.append(Widgets.hbox([nl, fl]))
			continue
		var pre := -2
		for ms in map.signals:
			if ms["name"] == s["name"]:
				pre = ms["id"]
				break
		mapping[s["id"]] = pre
		var sel := Widgets.signal_selector(map, pre, func(v: int): mapping[s["id"]] = v)
		var l := G.label(s["name"], 18)
		l.custom_minimum_size = Vector2(150, 0)
		l.clip_text = true
		rows.append(Widgets.hbox([l, sel]))
	_modal_open(G.t("signal_map"), rows, G.t("next"), func(): _begin_paste(d, mapping))

func _begin_paste(d: Dictionary, mapping: Dictionary) -> void:
	paste = d
	_paste_map = mapping
	paste_flip = false
	paste_rot = 0
	paste_anchor = Hex.from_pixel(cam.position)
	board.refresh()
	_update_ui()

func _paste_rotate(k: int) -> void:
	paste_rot = posmod(paste_rot + k, 6)
	G.play("click")
	board.refresh()

func _paste_flip_toggle() -> void:
	paste_flip = not paste_flip
	G.play("click")
	board.refresh()

func _paste_place() -> void:
	if paste.is_empty():
		return
	push_undo()
	map.place(paste, paste_anchor, paste_flip, paste_rot, _paste_map)
	paste = {}
	G.play("place")
	changed()
	_update_ui()

func _paste_cancel() -> void:
	paste = {}
	board.refresh()
	_update_ui()

func _open_schem_settings(sid: String) -> void:
	var path := G.SCHEM_DIR + "/" + sid + ".json"
	var d := MapData.clean_schematic(G.read_json(path))
	if d.is_empty():
		toast(G.t("import_fail"))
		return
	if d["signals"].is_empty():
		toast(G.t("schem_no_signals"))
		return
	var rows := []
	var hint := G.label(G.t("template_hint"), 16, G.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(460, 0)
	rows.append(hint)
	var edits := []
	for s in d["signals"]:
		rows.append(HSeparator.new())
		var name_le := LineEdit.new()
		name_le.text = s["name"]
		name_le.custom_minimum_size = Vector2(0, 46)
		name_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.append(name_le)
		var tpl_le := LineEdit.new()
		tpl_le.text = s["template"]
		tpl_le.placeholder_text = MapData.DEFAULT_TEMPLATE
		tpl_le.custom_minimum_size = Vector2(0, 46)
		tpl_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tpl_le.editable = s["fresh"]
		var example := G.label("", 15, G.TEXT_DIM)
		example.clip_text = true
		example.custom_minimum_size = Vector2(300, 0)
		var upd := func(_x = null):
			var nm := name_le.text.strip_edges()
			if nm == "":
				nm = s["name"]
			example.text = G.t("template_example") % map.template_name(tpl_le.text, nm)
			example.visible = tpl_le.editable
		tpl_le.text_changed.connect(upd)
		name_le.text_changed.connect(upd)
		var chk := Widgets.check(G.t("fresh_signal"), s["fresh"], func(on: bool):
			tpl_le.editable = on
			upd.call())
		rows.append(chk)
		var tl := G.label(G.t("template"), 16, G.TEXT_DIM)
		rows.append(Widgets.hbox([tl, tpl_le]))
		rows.append(example)
		upd.call()
		edits.append([s["id"], name_le, chk, tpl_le])
	_modal_open(G.t("schem_settings") + ": " + d["name"], rows, G.t("save"), func():
		for e in edits:
			for s in d["signals"]:
				if s["id"] != e[0]:
					continue
				var nm: String = e[1].text.strip_edges()
				if nm != "":
					s["name"] = nm
				s["fresh"] = e[2].button_pressed
				var tp: String = e[3].text.strip_edges()
				s["template"] = tp if tp != "" else MapData.DEFAULT_TEMPLATE
		G.write_json(path, d)
		toast(G.t("saved"))
		G.play("place"))

func _export_schematic(sid: String) -> void:
	var d = G.read_json(G.SCHEM_DIR + "/" + sid + ".json")
	if not d is Dictionary:
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.title = G.t("export")
	_file_dialog.current_file = str(d.get("name", "schematic")).validate_filename() + ".json"
	_file_cb = func(p: String):
		if G.write_json(p, d):
			toast(G.t("export_ok"))
	_file_dialog.popup_centered_ratio(0.8)

func _import_schematic() -> void:
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = G.t("import")
	_file_cb = func(p: String):
		var d := MapData.clean_schematic(G.read_json(p))
		if d.is_empty():
			toast(G.t("import_fail"))
			return
		if d["name"] == "":
			d["name"] = p.get_file().get_basename()
		d["updated"] = Time.get_unix_time_from_system()
		G.write_json(G.SCHEM_DIR + "/" + G.new_id() + ".json", d)
		toast(G.t("import_ok"))
		_refresh_side()
	_file_dialog.popup_centered_ratio(0.8)

# ---------- модальные окна ----------

func _modal_open(title: String, content: Array, ok_text: String, ok_cb: Callable) -> void:
	_modal_close()
	_modal = ColorRect.new()
	_modal.color = Color(0, 0, 0, 0.6)
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_modal)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	v.add_child(G.label(title, 24, G.ACCENT))
	for c in content:
		v.add_child(c)
	var ok := G.button(ok_text, "check", func():
		_modal_close()
		ok_cb.call())
	var cancel := G.button(G.t("cancel"), "close", _modal_close)
	var h := Widgets.hbox([ok, cancel])
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	Widgets.touch_scroll(v)
	await get_tree().process_frame
	var vp := ui.get_viewport_rect().size
	sc.custom_minimum_size = Vector2(v.get_combined_minimum_size().x, minf(v.get_combined_minimum_size().y, vp.y - 80))

func _modal_close() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null

func _confirm(text: String, cb: Callable) -> void:
	var l := G.label(text, 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(360, 0)
	_modal_open(G.t("delete"), [l], G.t("yes"), cb)
