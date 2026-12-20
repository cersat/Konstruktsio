class_name Hex

# Гексы остриём вверх, осевые координаты (q, r).
# Направления против часовой стрелки на экране, начиная с востока.
const SIZE := 32.0
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, -1),
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
]
const SQRT3 := 1.7320508

static func to_pixel(c: Vector2i) -> Vector2:
	return Vector2(SIZE * SQRT3 * (c.x + c.y * 0.5), SIZE * 1.5 * c.y)

static func from_pixel(p: Vector2) -> Vector2i:
	var q := (SQRT3 / 3.0 * p.x - 1.0 / 3.0 * p.y) / SIZE
	var r := (2.0 / 3.0 * p.y) / SIZE
	return cube_round(q, r)

static func cube_round(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))

static func dir_vec(d: int) -> Vector2:
	var a := deg_to_rad(-60.0 * d)
	return Vector2(cos(a), sin(a))

# Угол оси зеркала: a * 30 градусов против часовой стрелки.
static func axis_vec(a: int) -> Vector2:
	var ang := deg_to_rad(-30.0 * a)
	return Vector2(cos(ang), sin(ang))

static func corners(center: Vector2, size: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var ang := deg_to_rad(60.0 * i - 30.0)
		pts.append(center + Vector2(cos(ang), sin(ang)) * size)
	return pts

# Поворот на 60 градусов против часовой стрелки: направление d переходит в d + 1.
static func rot60(c: Vector2i) -> Vector2i:
	return Vector2i(c.x + c.y, -c.x)

# Отражение относительно горизонтали: направление d переходит в -d.
static func flip(c: Vector2i) -> Vector2i:
	return Vector2i(c.x + c.y, -c.y)

static func transform_cell(c: Vector2i, flipped: bool, rot: int) -> Vector2i:
	var r := flip(c) if flipped else c
	for i in posmod(rot, 6):
		r = rot60(r)
	return r

static func transform_dir(d: int, flipped: bool, rot: int) -> int:
	return posmod((-d if flipped else d) + rot, 6)

static func transform_axis(a: int, flipped: bool, rot: int) -> int:
	return posmod((-a if flipped else a) + rot * 2, 6)

static func transform_mask(m: int, flipped: bool, rot: int) -> int:
	var out := 0
	for s in 6:
		if m & (1 << s):
			out |= 1 << transform_dir(s, flipped, rot)
	return out

static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2

# Клетки отрезка от a до b включительно, соседние друг с другом.
static func line(a: Vector2i, b: Vector2i) -> Array:
	var n := distance(a, b)
	var out := [a]
	if n == 0:
		return out
	# Небольшой сдвиг, чтобы точки на границе клеток округлялись одинаково.
	var aq := a.x + 0.000001
	var ar := a.y + 0.000002
	for i in range(1, n + 1):
		var k := float(i) / n
		var c := cube_round(lerpf(aq, b.x + 0.000001, k), lerpf(ar, b.y + 0.000002, k))
		if c != out[out.size() - 1]:
			out.append(c)
	return out
