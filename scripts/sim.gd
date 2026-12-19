class_name Sim
extends RefCounted

# Симуляция по тикам. За один тик:
# 1) значения сигналов = ИЛИ выходов всех источников, привязанных к сигналу;
# 2) по этим сигналам включаются лазеры, открываются препятствия, и лазеры трассируются мгновенно;
# 3) источники (мишени и кнопки) обновляют свои выходы по своему режиму.
# Новые выходы влияют на сигналы следующего тика, поэтому петли работают по тикам.

var map: MapData
var tick := 0
var sig := {}	# id -> bool, значения сигналов в текущем тике
var out := {}	# клетка источника -> bool
var prev_ev := {}	# клетка источника -> bool
var fired := {}	# клетка источника -> сработал ли одноразовый
var btn_down := {}	# клетка кнопки -> bool
var btn_latch := {}	# нажатие с прошлого тика
var hits := {}	# клетка мишени -> bool
var beams: Array = []	# [from, to, color]
var just_hit := false

var _minc := Vector2i.ZERO
var _maxc := Vector2i.ZERO

func _init(m: MapData) -> void:
	map = m
	for c in map.blocks.keys():
		var b: Dictionary = map.blocks[c]
		if b.has("src"):
			out[c] = false
			prev_ev[c] = b["src"]["inv"]
			fired[c] = false
	_bounds()
	step()

func _bounds() -> void:
	var first := true
	for c in map.blocks.keys():
		if first:
			_minc = c
			_maxc = c
			first = false
		else:
			_minc = Vector2i(mini(_minc.x, c.x), mini(_minc.y, c.y))
			_maxc = Vector2i(maxi(_maxc.x, c.x), maxi(_maxc.y, c.y))

func _inside(c: Vector2i) -> bool:
	return c.x >= _minc.x and c.x <= _maxc.x and c.y >= _minc.y and c.y <= _maxc.y

func rx_on(slot: Dictionary) -> bool:
	var v: bool = sig.get(slot["sig"], false) if slot["sig"] > 0 else false
	return v != slot["inv"]

func press(c: Vector2i, down: bool) -> void:
	btn_down[c] = down
	if down:
		btn_latch[c] = true

func step() -> void:
	sig = {}
	for c in out.keys():
		var s: int = map.blocks[c]["src"]["sig"]
		if s > 0:
			sig[s] = sig.get(s, false) or out[c]
	_trace()
	just_hit = false
	for c in out.keys():
		var b: Dictionary = map.blocks[c]
		var ev := false
		if b["type"] == "target":
			ev = hits.get(c, false)
		else:
			ev = btn_down.get(c, false) or btn_latch.get(c, false)
		ev = ev != b["src"]["inv"]
		var rising: bool = ev and not prev_ev[c]
		var o: bool = out[c]
		match b["src"]["mode"]:
			"hold":
				o = ev
			"toggle":
				if rising:
					o = not o
			"once":
				if rising:
					fired[c] = true
				o = fired[c]
		if o and not out[c]:
			just_hit = true
		out[c] = o
		prev_ev[c] = ev
	btn_latch = {}
	tick += 1

func obstacle_closed(b: Dictionary) -> bool:
	return b["closed"] != rx_on(b["rx"])

func laser_on(b: Dictionary) -> bool:
	return b["always"] or rx_on(b["rx"])

func _trace() -> void:
	beams = []
	hits = {}
	var visited := {}
	var stack := []
	for c in map.blocks.keys():
		var b: Dictionary = map.blocks[c]
		if b["type"] == "laser" and laser_on(b):
			stack.append([Hex.to_pixel(c), c, b["dir"], b["color"]])
	var guard := 0
	while not stack.is_empty() and guard < 200000:
		var item: Array = stack.pop_back()
		var p0: Vector2 = item[0]
		var c: Vector2i = item[1]
		var d: int = item[2]
		var col: int = item[3]
		while guard < 200000:
			guard += 1
			c += Hex.DIRS[d]
			var center := Hex.to_pixel(c)
			if not _inside(c):
				beams.append([p0, center + Hex.dir_vec(d) * 100000.0, col])
				break
			var key := Vector4i(c.x, c.y, d, col)
			if visited.has(key):
				beams.append([p0, center, col])
				break
			visited[key] = true
			if not map.blocks.has(c):
				continue
			var b: Dictionary = map.blocks[c]
			var edge := center - Hex.dir_vec(d) * Hex.SIZE * Hex.SQRT3 * 0.5
			match b["type"]:
				"mirror":
					beams.append([p0, center, col])
					p0 = center
					d = posmod(b["axis"] - d, 6)
				"splitter":
					beams.append([p0, center, col])
					p0 = center
					var nd := posmod(b["axis"] - d, 6)
					if nd != d:
						stack.append([center, c, nd, col])
				"filter":
					if b["color"] != col:
						beams.append([p0, edge, col])
						break
				"obstacle":
					if obstacle_closed(b):
						beams.append([p0, edge, col])
						break
				"target":
					if b["color"] == col or b["color"] == G.ANY_COLOR:
						beams.append([p0, center, col])
						var side := (d + 3) % 6
						if b["sides"] & (1 << side):
							hits[c] = true
						break
				_:
					beams.append([p0, edge, col])
					break
