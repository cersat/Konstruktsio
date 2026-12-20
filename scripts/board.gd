extends Node2D

signal tapped(cell: Vector2i)
signal select_drag(a: Vector2i, b: Vector2i, done: bool)
signal hover_moved(cell: Vector2i)
signal button_press(cell: Vector2i, down: bool)
# Рисование протяжкой: phase 0 начало, 1 движение, 2 конец.
signal paint(cell: Vector2i, phase: int)

const TAP_DIST := 12.0
const ZOOM_MIN := 0.3
const ZOOM_MAX := 3.0

var ed: Node
var cam: Camera2D

var hover := Vector2i.ZERO
var has_hover := false

var _touches := {}
var _multi := false
var _pinch_dist := 0.0
var _pinch_center := Vector2.ZERO
var _press := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _drag := ""	# "", "pan", "select", "paint"
var _pan_btn := false
var _sel_start := Vector2i.ZERO
var _held_btn = null

var _beams: Node2D
var _overlay: Node2D
var _ghost: Node2D

class Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

func _ready() -> void:
	_beams = Layer.new()
	_beams.fn = _draw_beams
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_beams.material = mat
	add_child(_beams)
	_ghost = Layer.new()
	_ghost.fn = _draw_ghost
	_ghost.modulate = Color(1, 1, 1, 0.55)
	add_child(_ghost)
	_overlay = Layer.new()
	_overlay.fn = _draw_overlay
	add_child(_overlay)

func refresh() -> void:
	queue_redraw()
	_beams.queue_redraw()
	_ghost.queue_redraw()
	_overlay.queue_redraw()

# ---------- координаты ----------

func to_world(s: Vector2) -> Vector2:
	return cam.position + (s - get_viewport_rect().size * 0.5) / cam.zoom

func view_rect() -> Rect2:
	var sz := get_viewport_rect().size / cam.zoom
	return Rect2(cam.position - sz * 0.5, sz)

func _pan(from_s: Vector2, to_s: Vector2) -> void:
	cam.position += to_world(from_s) - to_world(to_s)
	refresh()

func _zoom_at(s: Vector2, f: float) -> void:
	var before := to_world(s)
	var z := clampf(cam.zoom.x * f, ZOOM_MIN, ZOOM_MAX)
	cam.zoom = Vector2(z, z)
	cam.position += before - to_world(s)
	refresh()

# ---------- ввод ----------

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
		else:
			_touches.erase(ev.index)
		if _touches.size() >= 2:
			if not _multi:
				_multi = true
				_cancel_single()
			_pinch_start()
		elif _touches.is_empty():
			_multi = false
		return
	if ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _multi and _touches.size() >= 2:
			var pts := _touches.values()
			var c: Vector2 = (pts[0] + pts[1]) * 0.5
			var dist: float = pts[0].distance_to(pts[1])
			_pan(_pinch_center, c)
			if _pinch_dist > 1.0 and dist > 1.0:
				_zoom_at(c, dist / _pinch_dist)
			_pinch_center = c
			_pinch_dist = dist
		return
	if _multi:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.12)
		elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_pan_btn = mb.pressed
			_last_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = true
				_press_pos = mb.position
				_last_pos = mb.position
				_drag = ""
				var cell := Hex.from_pixel(to_world(mb.position))
				if ed.mode == "sim" and ed.map.blocks.has(cell) and ed.map.blocks[cell]["type"] == "button":
					_held_btn = cell
					button_press.emit(cell, true)
			elif _press:
				_press = false
				var cell := Hex.from_pixel(to_world(mb.position))
				if _held_btn != null:
					button_press.emit(_held_btn, false)
					_held_btn = null
				elif _drag == "select":
					select_drag.emit(_sel_start, cell, true)
				elif _drag == "paint":
					paint.emit(cell, 2)
				elif _drag == "":
					tapped.emit(cell)
				_drag = ""
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _pan_btn:
			_pan(_last_pos, mm.position)
			_last_pos = mm.position
			return
		var cell := Hex.from_pixel(to_world(mm.position))
		if mm.device != InputEvent.DEVICE_ID_EMULATION and (not has_hover or cell != hover):
			hover = cell
			has_hover = true
			hover_moved.emit(cell)
			_overlay.queue_redraw()
		if not _press or _held_btn != null:
			return
		if _drag == "" and mm.position.distance_to(_press_pos) > TAP_DIST:
			if ed.mode == "edit" and ed.tool == "select" and ed.paste.is_empty():
				_drag = "select"
				_sel_start = Hex.from_pixel(to_world(_press_pos))
			elif ed.mode == "edit" and ed.draw_mode and ed.paste.is_empty():
				_drag = "paint"
				paint.emit(Hex.from_pixel(to_world(_press_pos)), 0)
			else:
				_drag = "pan"
		if _drag == "pan":
			_pan(_last_pos, mm.position)
		elif _drag == "select":
			select_drag.emit(_sel_start, cell, false)
		elif _drag == "paint":
			paint.emit(cell, 1)
		_last_pos = mm.position

func _cancel_single() -> void:
	if _held_btn != null:
		button_press.emit(_held_btn, false)
		_held_btn = null
	if _drag == "select":
		select_drag.emit(_sel_start, _sel_start, true)
	elif _drag == "paint":
		paint.emit(Hex.from_pixel(to_world(_last_pos)), 2)
	_press = false
	_drag = ""

func _pinch_start() -> void:
	var pts := _touches.values()
	_pinch_center = (pts[0] + pts[1]) * 0.5
	_pinch_dist = pts[0].distance_to(pts[1])

# ---------- рисование ----------

func _visible_cells() -> Array:
	var vr := view_rect().grow(Hex.SIZE * 2.0)
	var out := []
	var h := Hex.SIZE * 1.5
	var w := Hex.SIZE * Hex.SQRT3
	var r0 := floori(vr.position.y / h)
	var r1 := ceili(vr.end.y / h)
	for r in range(r0, r1 + 1):
		var q0 := floori(vr.position.x / w - r * 0.5)
		var q1 := ceili(vr.end.x / w - r * 0.5)
		for q in range(q0, q1 + 1):
			out.append(Vector2i(q, r))
	return out

func _draw() -> void:
	var cells := _visible_cells()
	var segs := PackedVector2Array()
	for c in cells:
		var pts := Hex.corners(Hex.to_pixel(c), Hex.SIZE)
		segs.append(pts[4]); segs.append(pts[5])
		segs.append(pts[5]); segs.append(pts[0])
		segs.append(pts[0]); segs.append(pts[1])
	draw_multiline(segs, Color(G.LINE, 0.55), 1.0)
	var vr := view_rect().grow(Hex.SIZE * 2.0)
	var sim: Sim = ed.sim
	for c in ed.map.blocks.keys():
		var p := Hex.to_pixel(c)
		if not vr.has_point(p):
			continue
		var b: Dictionary = ed.map.blocks[c]
		BlockDraw.draw_block(self, p, Hex.SIZE, b, _state(c, b, sim))

func _state(c: Vector2i, b: Dictionary, sim: Sim) -> Dictionary:
	if sim == null:
		return {}
	match b["type"]:
		"laser":
			return {"on": sim.laser_on(b)}
		"obstacle":
			return {"closed": sim.obstacle_closed(b)}
		"target":
			return {"hit": sim.hits.get(c, false), "out": sim.out.get(c, false)}
		"button":
			return {"pressed": sim.btn_down.get(c, false), "out": sim.out.get(c, false)}
		"display":
			var bits := []
			for i in 9:
				bits.append(sim.rx_on(b["inputs"][i]))
			return {"bits": bits}
	return {}

static func _clip(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y]
	for i in 4:
		if absf(p[i]) < 0.000001:
			if q[i] < 0:
				return []
		else:
			var t: float = q[i] / p[i]
			if p[i] < 0:
				t0 = maxf(t0, t)
			else:
				t1 = minf(t1, t)
	if t0 > t1:
		return []
	return [a + d * t0, a + d * t1]

func _draw_beams(ci: CanvasItem) -> void:
	var sim: Sim = ed.sim
	if sim == null:
		return
	var vr := view_rect().grow(64.0)
	for bm in sim.beams:
		var seg := _clip(bm[0], bm[1], vr)
		if seg.is_empty():
			continue
		var col: Color = G.LASER_COLORS[bm[2]]
		ci.draw_line(seg[0], seg[1], Color(col, 0.18), 12.0, true)
		ci.draw_line(seg[0], seg[1], Color(col, 0.4), 5.0, true)
		ci.draw_line(seg[0], seg[1], col.lightened(0.5), 2.0, true)

func _draw_ghost(ci: CanvasItem) -> void:
	if ed.paste.is_empty():
		return
	var tb := MapData.transformed(ed.paste, ed.paste_flip, ed.paste_rot)
	for c in tb.keys():
		var cell: Vector2i = ed.paste_anchor + c
		var p := Hex.to_pixel(cell)
		ci.draw_colored_polygon(Hex.corners(p, Hex.SIZE), Color(G.ACCENT, 0.18))
		BlockDraw.draw_block(ci, p, Hex.SIZE, tb[c])

func _draw_overlay(ci: CanvasItem) -> void:
	if ed.has_sel:
		var cells := MapData.region_cells(ed.sel_a, ed.sel_b)
		if cells.size() <= 40000:
			for c in cells:
				ci.draw_colored_polygon(Hex.corners(Hex.to_pixel(c), Hex.SIZE), Color(G.ACCENT, 0.1))
		var corners := [Vector2i(mini(ed.sel_a.x, ed.sel_b.x), mini(ed.sel_a.y, ed.sel_b.y)), Vector2i(maxi(ed.sel_a.x, ed.sel_b.x), mini(ed.sel_a.y, ed.sel_b.y)), Vector2i(maxi(ed.sel_a.x, ed.sel_b.x), maxi(ed.sel_a.y, ed.sel_b.y)), Vector2i(mini(ed.sel_a.x, ed.sel_b.x), maxi(ed.sel_a.y, ed.sel_b.y))]
		var pts := PackedVector2Array()
		for c in corners:
			pts.append(Hex.to_pixel(c))
		pts.append(pts[0])
		ci.draw_polyline(pts, G.ACCENT, 2.0, true)
	if has_hover and ed.mode == "edit" and ed.paste.is_empty():
		var hp := Hex.corners(Hex.to_pixel(hover), Hex.SIZE)
		hp.append(hp[0])
		ci.draw_polyline(hp, Color(G.ACCENT, 0.6), 2.0, true)
	if ed.inspected != null and ed.mode == "edit":
		var ip := Hex.corners(Hex.to_pixel(ed.inspected), Hex.SIZE)
		ip.append(ip[0])
		ci.draw_polyline(ip, Color(1, 1, 1, 0.9), 2.5, true)
