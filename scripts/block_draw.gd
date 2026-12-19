class_name BlockDraw

const BASE := Color(0.06, 0.075, 0.12)
const RIM := Color(0.3, 0.36, 0.52)
const WHITE := Color(0.9, 0.95, 1.0)

static func glow_line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	ci.draw_line(a, b, Color(col, 0.22), w * 3.2, true)
	ci.draw_line(a, b, Color(col, 0.45), w * 1.8, true)
	ci.draw_line(a, b, col.lightened(0.35), w, true)

static func glow_poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(col, 0.25), w * 3.0, true)
	ci.draw_polyline(closed, col, w, true)

static func laser_color(i: int) -> Color:
	return G.ANY_TINT if i == G.ANY_COLOR else G.LASER_COLORS[i]

# state: {on, closed, hit, out, pressed, bits:Array}
static func draw_block(ci: CanvasItem, p: Vector2, size: float, b: Dictionary, state: Dictionary = {}) -> void:
	var k := size / Hex.SIZE
	var hexp := Hex.corners(p, size * 0.9)
	ci.draw_colored_polygon(hexp, BASE)
	var font := ThemeDB.fallback_font
	match b["type"]:
		"laser":
			var col: Color = G.LASER_COLORS[b["color"]]
			var on: bool = state.get("on", true)
			var c2 := col if on else col.darkened(0.55)
			glow_poly(ci, hexp, c2, 1.6 * k)
			var dv := Hex.dir_vec(b["dir"])
			glow_line(ci, p + dv * size * 0.3, p + dv * size * 0.8, c2, 4.0 * k)
			ci.draw_circle(p, size * 0.34, Color(c2, 0.25))
			ci.draw_arc(p, size * 0.34, 0, TAU, 24, c2, 2.5 * k, true)
			ci.draw_circle(p, size * 0.13, c2.lightened(0.4) if on else c2)
			if not b["always"]:
				ci.draw_arc(p, size * 0.22, 0, TAU, 16, Color(WHITE, 0.6), 1.5 * k, true)
		"mirror", "splitter":
			glow_poly(ci, hexp, RIM, 1.2 * k)
			var av := Hex.axis_vec(b["axis"])
			var a := p - av * size * 0.78
			var e := p + av * size * 0.78
			if b["type"] == "mirror":
				glow_line(ci, a, e, Color(0.75, 0.95, 1.0), 3.0 * k)
			else:
				var n := 7
				for i in n:
					if i % 2 == 0:
						glow_line(ci, a.lerp(e, float(i) / n), a.lerp(e, float(i + 1) / n), Color(0.6, 0.85, 1.0), 2.6 * k)
				ci.draw_line(a, e, Color(0.6, 0.85, 1.0, 0.35), 1.2 * k, true)
		"filter":
			var col: Color = G.LASER_COLORS[b["color"]]
			ci.draw_colored_polygon(Hex.corners(p, size * 0.55), Color(col, 0.22))
			glow_poly(ci, Hex.corners(p, size * 0.55), col, 2.0 * k)
			glow_poly(ci, hexp, Color(col, 0.6), 1.2 * k)
		"target":
			var col := laser_color(b["color"])
			var hit: bool = state.get("hit", false)
			glow_poly(ci, hexp, RIM, 1.2 * k)
			for s in 6:
				if b["sides"] & (1 << s):
					var pts := Hex.corners(p, size * 0.9)
					# сторона в направлении s лежит между углами -s и 1 - s
					var c0: Vector2 = pts[posmod(-s, 6)]
					var c1: Vector2 = pts[posmod(1 - s, 6)]
					glow_line(ci, c0.lerp(c1, 0.15), c0.lerp(c1, 0.85), col, 2.4 * k)
			if b["color"] == G.ANY_COLOR:
				for i in 4:
					ci.draw_arc(p, size * 0.42, TAU * i / 4.0, TAU * (i + 1) / 4.0, 8, G.LASER_COLORS[i], 3.0 * k, true)
			else:
				ci.draw_arc(p, size * 0.42, 0, TAU, 24, col, 3.0 * k, true)
			ci.draw_arc(p, size * 0.24, 0, TAU, 20, col, 2.0 * k, true)
			ci.draw_circle(p, size * 0.1, col.lightened(0.5) if hit or state.get("out", false) else Color(col, 0.5))
			if hit:
				ci.draw_circle(p, size * 0.38, Color(col, 0.3))
		"obstacle":
			var closed: bool = state.get("closed", b["closed"])
			var col := Color(0.62, 0.66, 0.78)
			if closed:
				ci.draw_colored_polygon(Hex.corners(p, size * 0.78), Color(0.2, 0.23, 0.32))
				glow_poly(ci, Hex.corners(p, size * 0.78), col, 2.2 * k)
				for i in 3:
					var o := (i - 1) * size * 0.3
					ci.draw_line(p + Vector2(o - size * 0.25, size * 0.3), p + Vector2(o + size * 0.25, -size * 0.3), Color(col, 0.7), 2.0 * k, true)
			else:
				var pts := Hex.corners(p, size * 0.78)
				for i in 6:
					var c0: Vector2 = pts[i]
					var c1: Vector2 = pts[(i + 1) % 6]
					ci.draw_line(c0.lerp(c1, 0.2), c0.lerp(c1, 0.8), Color(col, 0.6), 2.0 * k, true)
		"button":
			var down: bool = state.get("pressed", false)
			var outv: bool = state.get("out", false)
			var col := Color(1.0, 0.55, 0.2)
			glow_poly(ci, hexp, RIM, 1.2 * k)
			ci.draw_circle(p, size * 0.5, Color(0.12, 0.08, 0.05))
			ci.draw_circle(p, size * (0.36 if down else 0.42), Color(col, 0.85) if outv else Color(col, 0.35))
			ci.draw_arc(p, size * 0.5, 0, TAU, 24, col, 2.0 * k, true)
		"display":
			var col: Color = G.DISPLAY_COLORS[b["color"]]
			var bits: Array = state.get("bits", [])
			var rect := Rect2(p - Vector2(size, size) * 0.62, Vector2(size, size) * 1.24)
			ci.draw_rect(rect, Color(0.02, 0.025, 0.04))
			ci.draw_rect(rect, Color(col, 0.5), false, 1.5 * k)
			if b["mode"] == "pixels":
				var cs := rect.size.x / 3.0
				for i in 9:
					var on: bool = bits[i] if i < bits.size() else false
					var r := Rect2(rect.position + Vector2(i % 3, i / 3) * cs, Vector2(cs, cs)).grow(-cs * 0.12)
					if on:
						ci.draw_rect(r.grow(cs * 0.1), Color(col, 0.3))
						ci.draw_rect(r, col.lightened(0.2))
					else:
						ci.draw_rect(r, Color(col, 0.08))
			else:
				var code := 0
				for i in 8:
					if i < bits.size() and bits[i]:
						code |= 1 << i
				var ch := ""
				if (code >= 32 and code < 127) or code >= 160:
					ch = String.chr(code)
				if bits.is_empty():
					ch = "A"
				var fs := int(size * 1.0)
				if ch != "":
					var sz := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
					var pos := p + Vector2(-sz.x * 0.5, font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.3)
					ci.draw_string(font, pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 0.35 if bits.is_empty() else 1.0))
