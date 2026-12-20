class_name Widgets

# Кнопка с нарисованным блоком (палитра).
class BlockIcon extends Control:
	var block: Dictionary
	func _init(b: Dictionary) -> void:
		block = b
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var s := minf(size.x, size.y) * 0.42
		BlockDraw.draw_block(self, size * 0.5, s, block)

# Выбор сторон приёма мишени: шестиугольник, нажатие на сторону включает или выключает её.
class SidesControl extends Control:
	var mask := 63
	var color := Color.WHITE
	signal changed(mask: int)
	func _init() -> void:
		custom_minimum_size = Vector2(150, 150)
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _side_mid(s: int, r: float) -> Vector2:
		return size * 0.5 + Hex.dir_vec(s) * r
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.42
		var pts := Hex.corners(size * 0.5, r)
		for s in 6:
			var c0: Vector2 = pts[posmod(-s, 6)]
			var c1: Vector2 = pts[posmod(1 - s, 6)]
			var on := (mask & (1 << s)) != 0
			if on:
				draw_line(c0, c1, Color(color, 0.3), 12.0, true)
				draw_line(c0, c1, color, 4.0, true)
			else:
				draw_line(c0, c1, Color(G.LINE, 1.0), 3.0, true)
		draw_circle(size * 0.5, r * 0.18, Color(color, 0.6))
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			var v: Vector2 = ev.position - size * 0.5
			if v.length() < 8.0:
				return
			var best := 0
			var bd := -2.0
			for s in 6:
				var dt := v.normalized().dot(Hex.dir_vec(s))
				if dt > bd:
					bd = dt
					best = s
			mask ^= 1 << best
			queue_redraw()
			changed.emit(mask)
			accept_event()

# Квадратная кнопка выбора цвета.
static func color_button(col: Color, selected: bool, cb: Callable, any: bool = false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(46, 46)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(col, 0.85) if not any else Color(0.1, 0.12, 0.2)
	st.set_corner_radius_all(8)
	st.set_border_width_all(3)
	st.border_color = Color.WHITE if selected else Color(col.darkened(0.4), 0.9)
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(k, st)
	if any:
		b.text = "*"
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.tooltip_text = G.t("any_color")
	b.pressed.connect(cb)
	return b

# Выпадающий выбор сигнала: «нет», сигналы карты, «создать новый».
static func signal_selector(map: MapData, current: int, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(0, 48)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.clip_text = true
	ob.fit_to_longest_item = false
	ob.add_item(G.t("none"))
	ob.set_item_metadata(0, -1)
	var sel := 0
	for s in map.signals:
		ob.add_item(s["name"])
		ob.set_item_metadata(ob.item_count - 1, s["id"])
		if s["id"] == current:
			sel = ob.item_count - 1
	ob.add_item("+ " + G.t("create_new"))
	ob.set_item_metadata(ob.item_count - 1, -2)
	if current == -2:
		sel = ob.item_count - 1
	ob.select(sel)
	ob.item_selected.connect(func(i: int): cb.call(int(ob.get_item_metadata(i))))
	return ob

static func option(items: Array, selected: int, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(0, 48)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		ob.add_item(it)
	ob.select(selected)
	ob.item_selected.connect(cb)
	return ob

static func check(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.custom_minimum_size = Vector2(0, 46)
	c.toggled.connect(cb)
	return c

static func hbox(children: Array, sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h

# Ловит нажатие поверх поля ввода в прокручиваемом списке.
# Свайп уходит в ScrollContainer и прокручивает список, поле открывается только по тапу.
class TapCatcher extends Control:
	const TAP_DIST := 16.0
	var edit: LineEdit
	var _down := false
	var _pos := Vector2.ZERO
	var _scrolled := false
	func _init(le: LineEdit) -> void:
		edit = le
		mouse_filter = Control.MOUSE_FILTER_PASS
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_down = true
				_scrolled = false
				_pos = ev.position
			elif _down:
				_down = false
				if not _scrolled and ev.position.distance_to(_pos) <= TAP_DIST:
					Widgets.begin_edit(edit)
		elif ev is InputEventMouseMotion and _down and ev.position.distance_to(_pos) > TAP_DIST:
			_scrolled = true
	func _notification(what: int) -> void:
		if what == NOTIFICATION_SCROLL_BEGIN:
			_scrolled = true

static func tap_edit(le: LineEdit) -> void:
	if le.has_meta("tap_catcher"):
		return
	var tc := TapCatcher.new(le)
	le.add_child(tc)
	le.set_meta("tap_catcher", tc)
	le.mouse_filter = Control.MOUSE_FILTER_IGNORE
	le.focus_mode = Control.FOCUS_NONE
	var done := func(_x = null):
		if not is_instance_valid(le) or le.has_focus():
			return
		le.mouse_filter = Control.MOUSE_FILTER_IGNORE
		le.focus_mode = Control.FOCUS_NONE
		tc.visible = true
	le.focus_exited.connect(done)
	le.editing_toggled.connect(func(on: bool):
		if not on:
			le.release_focus()
			done.call())

static func begin_edit(le: LineEdit) -> void:
	var tc: Control = le.get_meta("tap_catcher", null)
	le.mouse_filter = Control.MOUSE_FILTER_STOP
	le.focus_mode = Control.FOCUS_ALL
	if tc != null:
		tc.visible = false
	le.grab_focus()
	le.edit()
	le.caret_column = le.text.length()

# Настраивает содержимое прокручиваемого списка под касания: кнопки пропускают свайп
# в ScrollContainer (нажатие при этом отменяется), поля ввода открываются только по тапу.
static func touch_scroll(node: Node) -> void:
	for c in node.get_children():
		if c is TapCatcher:
			continue
		if c is LineEdit:
			tap_edit(c)
			continue
		if c is SidesControl:
			continue
		if c is Control and c.mouse_filter == Control.MOUSE_FILTER_STOP and not c is ScrollContainer:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
		touch_scroll(c)
