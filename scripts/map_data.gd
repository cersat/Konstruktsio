class_name MapData
extends RefCounted

const FORMAT := 1
const TYPES := ["laser", "mirror", "splitter", "filter", "target", "obstacle", "button", "display"]
const ROTATABLE := ["laser", "mirror", "splitter"]
# Шаблон имени нового сигнала при вставке схемы: {name} — имя сигнала в схеме, {n} — номер.
const DEFAULT_TEMPLATE := "{name}-{n}"

var id := ""
var name := ""
var next_signal := 1
var signals: Array = []	# [{id, name}]
var blocks := {}	# Vector2i -> Dictionary

static func rx() -> Dictionary:
	return {"sig": -1, "inv": false}

static func src() -> Dictionary:
	return {"mode": "hold", "sig": -1, "inv": false}

static func make_block(type: String) -> Dictionary:
	match type:
		"laser":
			return {"type": type, "color": 0, "dir": 0, "always": true, "rx": rx()}
		"mirror", "splitter":
			return {"type": type, "axis": 1}
		"filter":
			return {"type": type, "color": 0}
		"target":
			return {"type": type, "color": 0, "sides": 63, "src": src()}
		"obstacle":
			return {"type": type, "closed": true, "rx": rx()}
		"button":
			return {"type": type, "src": src()}
		"display":
			var inputs := []
			for i in 9:
				inputs.append(rx())
			return {"type": type, "color": 0, "mode": "pixels", "inputs": inputs}
	return {}

# Все словари {sig, inv} блока: приёмники и источник.
static func signal_slots(b: Dictionary) -> Array:
	var out := []
	if b.has("rx"):
		out.append(b["rx"])
	if b.has("src"):
		out.append(b["src"])
	if b.has("inputs"):
		for i in b["inputs"].size():
			out.append(b["inputs"][i])
	return out

static func clean_block(b: Dictionary) -> Dictionary:
	var t := str(b.get("type", ""))
	if not t in TYPES:
		return {}
	var out := make_block(t)
	for k in out.keys():
		if k == "type" or not b.has(k):
			continue
		var v = b[k]
		match k:
			"color":
				var mx := 3
				if t == "target":
					mx = 4
				elif t == "display":
					mx = G.DISPLAY_COLORS.size() - 1
				out[k] = clampi(int(v), 0, mx)
			"dir", "axis":
				out[k] = posmod(int(v), 6)
			"sides":
				out[k] = int(v) & 63
			"always", "closed":
				out[k] = bool(v)
			"mode":
				if t == "display":
					out[k] = "char" if str(v) == "char" else "pixels"
			"rx":
				out[k] = _clean_slot(v, false)
			"src":
				out[k] = _clean_slot(v, true)
			"inputs":
				if v is Array:
					for i in mini(9, v.size()):
						out[k][i] = _clean_slot(v[i], false)
	return out

static func _clean_slot(v, is_src: bool) -> Dictionary:
	var o := src() if is_src else rx()
	if v is Dictionary:
		o["sig"] = int(v.get("sig", -1))
		o["inv"] = bool(v.get("inv", false))
		if is_src:
			var m := str(v.get("mode", "hold"))
			o["mode"] = m if m in ["toggle", "hold", "once"] else "hold"
	return o

# ---------- сигналы ----------

func create_signal(nm: String = "") -> int:
	var sid := next_signal
	next_signal += 1
	if nm == "":
		nm = G.t("signal_default") % sid
	signals.append({"id": sid, "name": nm})
	return sid

func has_sig(sid: int) -> bool:
	for s in signals:
		if s["id"] == sid:
			return true
	return false

func signal_name(sid: int) -> String:
	for s in signals:
		if s["id"] == sid:
			return s["name"]
	return ""

func rename_signal(sid: int, nm: String) -> void:
	for s in signals:
		if s["id"] == sid:
			s["name"] = nm

func delete_signal(sid: int) -> void:
	for i in range(signals.size() - 1, -1, -1):
		if signals[i]["id"] == sid:
			signals.remove_at(i)
	for b in blocks.values():
		for slot in signal_slots(b):
			if slot["sig"] == sid:
				slot["sig"] = -1

func has_signal_name(nm: String) -> bool:
	for s in signals:
		if s["name"] == nm:
			return true
	return false

# Имя по шаблону, которого ещё нет среди сигналов карты.
# {n} заменяется наименьшим номером от 1, при котором имя свободно.
# Если {n} в шаблоне нет, а имя занято, к нему добавляется «-2», «-3» и так далее.
func template_name(template: String, src_name: String) -> String:
	var tpl := template.strip_edges()
	if tpl == "":
		tpl = DEFAULT_TEMPLATE
	tpl = tpl.replace("{name}", src_name)
	if tpl.contains("{n}"):
		var n := 1
		while has_signal_name(tpl.replace("{n}", str(n))):
			n += 1
		return tpl.replace("{n}", str(n))
	if not has_signal_name(tpl):
		return tpl
	var k := 2
	while has_signal_name("%s-%d" % [tpl, k]):
		k += 1
	return "%s-%d" % [tpl, k]

func usage(sid: int) -> int:
	var n := 0
	for b in blocks.values():
		for slot in signal_slots(b):
			if slot["sig"] == sid:
				n += 1
				break
	return n

# ---------- рисование ----------

# Ставит блок tool в пустые клетки (или стирает блоки, если tool == "erase").
# Занятые клетки не трогаются. Возвращает число изменённых клеток.
func paint(cells: Array, tool: String) -> int:
	var n := 0
	for c in cells:
		if tool == "erase":
			if blocks.has(c):
				blocks.erase(c)
				n += 1
		elif tool in TYPES and not blocks.has(c):
			blocks[c] = make_block(tool)
			n += 1
	return n

# ---------- сохранение ----------

func to_dict() -> Dictionary:
	var bl := []
	for c in blocks.keys():
		var d: Dictionary = blocks[c].duplicate(true)
		d["q"] = c.x
		d["r"] = c.y
		bl.append(d)
	return {
		"format": FORMAT,
		"name": name,
		"updated": Time.get_unix_time_from_system(),
		"next_signal": next_signal,
		"signals": signals.duplicate(true),
		"blocks": bl,
	}

func load_dict(d: Dictionary) -> void:
	name = str(d.get("name", ""))
	next_signal = maxi(1, int(d.get("next_signal", 1)))
	signals = []
	var ids := {}
	for s in d.get("signals", []):
		if s is Dictionary and not ids.has(int(s.get("id", -1))):
			var sid := int(s.get("id", -1))
			if sid < 1:
				continue
			ids[sid] = true
			signals.append({"id": sid, "name": str(s.get("name", ""))})
			next_signal = maxi(next_signal, sid + 1)
	blocks = {}
	for b in d.get("blocks", []):
		if not b is Dictionary:
			continue
		var cb := clean_block(b)
		if cb.is_empty():
			continue
		for slot in signal_slots(cb):
			if not ids.has(slot["sig"]):
				slot["sig"] = -1
		blocks[Vector2i(int(b.get("q", 0)), int(b.get("r", 0)))] = cb

func save() -> void:
	G.write_json(G.MAPS_DIR + "/" + id + ".json", to_dict())

static func load_map(map_id: String) -> MapData:
	var m := MapData.new()
	m.id = map_id
	var d = G.read_json(G.MAPS_DIR + "/" + map_id + ".json")
	if d is Dictionary:
		m.load_dict(d)
	return m

# ---------- схемы ----------

static func region_cells(a: Vector2i, b: Vector2i) -> Array:
	var out := []
	for q in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for r in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			out.append(Vector2i(q, r))
	return out

func extract(a: Vector2i, b: Vector2i, nm: String) -> Dictionary:
	var origin := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var bl := []
	var used := {}
	for c in region_cells(a, b):
		if not blocks.has(c):
			continue
		var d: Dictionary = blocks[c].duplicate(true)
		for slot in signal_slots(d):
			if slot["sig"] > 0:
				used[slot["sig"]] = true
		d["q"] = c.x - origin.x
		d["r"] = c.y - origin.y
		bl.append(d)
	var sigs := []
	for s in signals:
		if used.has(s["id"]):
			sigs.append({"id": s["id"], "name": s["name"], "fresh": false, "template": DEFAULT_TEMPLATE})
	return {"format": FORMAT, "kind": "konstruktsio-schematic", "name": nm, "updated": Time.get_unix_time_from_system(), "signals": sigs, "blocks": bl}

static func clean_schematic(d) -> Dictionary:
	if not d is Dictionary or not d.has("blocks"):
		return {}
	var sigs := []
	var ids := {}
	for s in d.get("signals", []):
		if s is Dictionary and int(s.get("id", -1)) > 0 and not ids.has(int(s["id"])):
			ids[int(s["id"])] = true
			sigs.append({"id": int(s["id"]), "name": str(s.get("name", "")), "fresh": bool(s.get("fresh", false)), "template": str(s.get("template", DEFAULT_TEMPLATE))})
	var bl := []
	for b in d.get("blocks", []):
		if not b is Dictionary:
			continue
		var cb := clean_block(b)
		if cb.is_empty():
			continue
		for slot in signal_slots(cb):
			if not ids.has(slot["sig"]):
				slot["sig"] = -1
		cb["q"] = int(b.get("q", 0))
		cb["r"] = int(b.get("r", 0))
		bl.append(cb)
	if bl.is_empty():
		return {}
	return {"format": FORMAT, "kind": "konstruktsio-schematic", "name": str(d.get("name", "")), "updated": float(d.get("updated", Time.get_unix_time_from_system())), "signals": sigs, "blocks": bl}

# Блоки схемы после поворота и отражения: Vector2i (смещение от якоря) -> блок.
static func transformed(schem: Dictionary, flipped: bool, rot: int) -> Dictionary:
	var out := {}
	for b in schem["blocks"]:
		var c := Hex.transform_cell(Vector2i(b["q"], b["r"]), flipped, rot)
		var nb: Dictionary = b.duplicate(true)
		nb.erase("q")
		nb.erase("r")
		if nb.has("dir"):
			nb["dir"] = Hex.transform_dir(nb["dir"], flipped, rot)
		if nb.has("axis"):
			nb["axis"] = Hex.transform_axis(nb["axis"], flipped, rot)
		if nb.has("sides"):
			nb["sides"] = Hex.transform_mask(nb["sides"], flipped, rot)
		out[c] = nb
	return out

# mapping: id сигнала схемы -> id сигнала карты (-1 нет, -2 создать новый).
# Сигналы схемы с fresh = true всегда создаются новыми по своему шаблону, mapping для них не нужен.
func place(schem: Dictionary, anchor: Vector2i, flipped: bool, rot: int, mapping: Dictionary) -> void:
	var real := {}
	for s in schem["signals"]:
		if s.get("fresh", false):
			real[s["id"]] = create_signal(template_name(str(s.get("template", "")), s["name"]))
			continue
		var m := int(mapping.get(s["id"], -2))
		if m == -2:
			m = create_signal()
		elif m > 0 and not has_sig(m):
			m = -1
		real[s["id"]] = m
	var tb := transformed(schem, flipped, rot)
	for c in tb.keys():
		var b: Dictionary = tb[c]
		for slot in signal_slots(b):
			slot["sig"] = real.get(slot["sig"], -1)
		blocks[anchor + c] = b
