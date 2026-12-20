extends Control

var _list: VBoxContainer
var _modal: Control

func _ready() -> void:
	theme = G.theme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = G.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var deco := Deco.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(deco)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + k, 24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	var top := HBoxContainer.new()
	var title := G.label(G.t("title"), 56, G.ACCENT)
	title.add_theme_color_override("font_outline_color", Color(G.ACCENT, 0.25))
	title.add_theme_constant_override("outline_size", 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var lang := OptionButton.new()
	lang.add_item("Русский")
	lang.add_item("English")
	lang.select(1 if G.lang == "en" else 0)
	lang.custom_minimum_size = Vector2(170, 52)
	lang.tooltip_text = G.t("language")
	lang.item_selected.connect(func(i: int):
		G.set_lang("en" if i == 1 else "ru")
		get_tree().reload_current_scene())
	top.add_child(lang)
	root.add_child(top)

	var bar := HBoxContainer.new()
	var ml := G.label(G.t("maps"), 26)
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(ml)
	bar.add_child(G.button(G.t("new_map"), "plus", _new_map))
	root.add_child(bar)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(panel)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	sc.add_child(_list)
	_fill()

class Deco extends Control:
	func _draw() -> void:
		var s := 46.0
		var cols := G.LASER_COLORS
		for i in 4:
			var y := size.y * (0.2 + 0.2 * i)
			var x0 := size.x * 0.55
			draw_line(Vector2(x0, y), Vector2(size.x, y - 30 * i), Color(cols[i], 0.06), 10.0, true)
			draw_line(Vector2(x0, y), Vector2(size.x, y - 30 * i), Color(cols[i], 0.12), 2.0, true)
		for i in 7:
			var c := Vector2(size.x * 0.55 + i * s * 1.73, size.y * 0.85)
			var pts := Hex.corners(c, s)
			pts.append(pts[0])
			draw_polyline(pts, Color(G.LINE, 0.25), 1.5, true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _modal != null:
			_modal.queue_free()
			_modal = null
		else:
			get_tree().quit()

func _fill() -> void:
	for c in _list.get_children():
		c.queue_free()
	var maps := G.list_json(G.MAPS_DIR)
	if maps.is_empty():
		var l := G.label(G.t("no_maps"), 20, G.TEXT_DIM)
		_list.add_child(l)
		return
	for m in maps:
		var id: String = m["id"]
		var nm: String = m["name"]
		var open := G.button(nm, "", func(): _open(id))
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.clip_text = true
		open.custom_minimum_size = Vector2(0, 60)
		open.add_theme_font_size_override("font_size", 22)
		var when := G.label(G.t("saved_at") % G.format_time(m["updated"]), 15, G.TEXT_DIM)
		var ren := G.button("", "edit", func(): _rename(id, nm))
		ren.tooltip_text = G.t("rename")
		var del := G.button("", "trash", func(): _delete(id, nm))
		del.tooltip_text = G.t("delete")
		_list.add_child(Widgets.hbox([open, when, ren, del], 10))
	Widgets.touch_scroll(_list)

func _new_map() -> void:
	var n := G.list_json(G.MAPS_DIR).size() + 1
	var m := MapData.new()
	m.id = G.new_id()
	m.name = G.t("map_default") % n
	m.save()
	G.play("place")
	_open(m.id)

func _open(id: String) -> void:
	G.play("click")
	G.current_map = id
	get_tree().change_scene_to_file("res://scenes/editor.tscn")

func _rename(id: String, nm: String) -> void:
	var le := LineEdit.new()
	le.text = nm
	le.custom_minimum_size = Vector2(400, 50)
	_modal_open(G.t("rename"), [le], G.t("save"), func():
		var v := le.text.strip_edges()
		if v == "":
			return
		var m := MapData.load_map(id)
		m.name = v
		m.save()
		_fill())
	le.grab_focus()
	le.select_all()

func _delete(id: String, nm: String) -> void:
	var l := G.label(G.t("confirm_delete") % nm, 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(400, 0)
	_modal_open(G.t("delete"), [l], G.t("yes"), func():
		DirAccess.remove_absolute(G.MAPS_DIR + "/" + id + ".json")
		G.play("erase")
		_fill())

func _modal_open(title: String, content: Array, ok_text: String, ok_cb: Callable) -> void:
	if _modal != null:
		_modal.queue_free()
	_modal = ColorRect.new()
	_modal.color = Color(0, 0, 0, 0.6)
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(G.label(title, 24, G.ACCENT))
	for c in content:
		v.add_child(c)
	var ok := G.button(ok_text, "check", func():
		_modal.queue_free()
		_modal = null
		ok_cb.call())
	var cancel := G.button(G.t("cancel"), "close", func():
		_modal.queue_free()
		_modal = null)
	var h := Widgets.hbox([ok, cancel])
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
