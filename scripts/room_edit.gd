class_name RoomEdit
extends RefCounted
## Mudanças no cômodo inteiro com a ferramenta Mover: levar o cômodo para outro lugar
## (lift / drop, por cima do RoomKit) e empurrar ou puxar uma parede (push_plan / push).


# ---------- Mover o cômodo ----------

## Tira do lugar o cômodo em que o ponto `p` está, com tudo dentro, e devolve o que precisa para
## colocá-lo de novo: {kit, at, roofs}. {"why": motivo} se não dá. Parede dividida com outro
## cômodo fica (o vizinho precisa dela) e vai uma cópia junto. copy = não tira nada.
static func lift(data: BuildData, p: Vector2, copy := false) -> Dictionary:
	var tris := data.room_tris(p)
	if tris.is_empty():
		return {"why": "Isso não é um cômodo fechado: clique dentro de um cômodo."}
	var at := Vector2i(1 << 20, 1 << 20)
	var cells := {}
	for t in tris:
		cells[Vector2i(t.x, t.y)] = true
		at = Vector2i(mini(at.x, t.x), mini(at.y, t.y))
	if _any(cells, data.stair_cells(data.level)):
		return {"why": "Este cômodo tem escada, que está presa no andar de cima: tire a escada antes."}
	if _any(cells, data.stair_cells(data.level - 1)):
		return {"why": "A escada do andar de baixo chega neste cômodo: ele não pode sair daqui."}
	for c in cells:
		if data.is_wet(c):
			return {"why": "Este cômodo tem água: piscina e lago não saem do lugar."}
	var kit := RoomKit.capture(data, p)

	# paredes que saem: as que não fecham outro cômodo do lado de lá
	var gone := {}
	var other := {} # triângulo do lado de lá -> é de outro cômodo?
	for e in kit["edges"]:
		var w := Vector3i(e["x"], e["y"], e["z"]) + Vector3i(at.x, at.y, 0)
		var shared := false
		for s in 2:
			var t := face_tri(w, s)
			if tris.has(t) or not data.in_bounds(Vector2i(t.x, t.y)):
				continue
			if not other.has(t):
				var theirs := data.flood_tris(t, func(id: String) -> bool: return id != "")
				other[t] = not theirs.is_empty()
				for k in theirs:
					other[k] = true
			shared = other[t]
		if not shared:
			gone[w] = true

	var leaving: Array = []
	for i in data.objects.size():
		var o: Dictionary = data.objects[i]
		var m := _center(o)
		if tris.has(Vector3i(floori(m.x), floori(m.y), BuildData.tri_at(m))):
			leaving.append(i)
		elif Catalog.mount(o["type"]) == "wall": # trepadeira, letreiro... do lado de fora da parede
			var span := BuildData.wall_span(o["type"], o["pos"], o["rot"])
			if not span.is_empty() and span.all(func(e): return gone.has(e)):
				leaving.append(i)
				var od := {"type": o["type"], "cx": m.x - at.x, "cy": m.y - at.y, "rot": o["rot"], "v": int(o.get("var", 0)), "dy": float(o.get("dy", 0.0))}
				od.merge(BuildData.extra_of(o))
				kit["objects"].append(od)

	var roofs: Array = [] # telhados só deste cômodo vão junto
	for i in range(data.roofs.size() - 1, -1, -1):
		var r: Dictionary = data.roofs[i]
		if r["level"] == data.level and data._rect_cells(r["rect"]).all(func(c): return cells.has(c)):
			var moved := r.duplicate()
			moved["rect"] = Rect2i(r["rect"].position - at, r["rect"].size)
			roofs.push_front(moved)
			if not copy:
				data.roofs.remove_at(i)
	var out := {"kit": kit, "at": at, "roofs": roofs}
	if copy:
		return out

	for k in range(leaving.size() - 1, -1, -1):
		data.objects.remove_at(leaving[k])
	for w in gone:
		_put(data, w, {})
	var by_cell := {}
	for t in tris:
		by_cell[Vector2i(t.x, t.y)] = int(by_cell.get(Vector2i(t.x, t.y), 0)) + 1
	var part := {}
	for c in by_cell:
		var k := BuildData._ck(c)
		if by_cell[c] == 4:
			data.floors[c.y][c.x] = ""
			data.tfloors.erase(k)
			data.plat.erase(k)
			data.ceils.erase(k)
		else:
			for t in 4:
				if tris.has(Vector3i(c.x, c.y, t)):
					part[Vector3i(c.x, c.y, t)] = true
	data.set_floor_tris(part, "")
	data.set_ceil_tris(part, "")
	data.changed.emit()
	data.drop_unsupported()
	return out


## O que foi tirado, girado `turn` quartos de volta, com o meio deslocado `by` tiles:
## {kit, at, roofs} prontos para conferir (RoomKit.error) e colocar.
static func carried(held: Dictionary, turn: int, by: Vector2) -> Dictionary:
	var kit: Dictionary = held["kit"]
	var mid := Vector2(held["at"]) + Vector2(kit["w"], kit["h"]) / 2.0
	var h: int = kit["h"]
	var w: int = kit["w"]
	var roofs: Array = held["roofs"].map(func(r): return r.duplicate())
	for i in posmod(turn, 4):
		for r in roofs:
			var q: Rect2i = r["rect"]
			r["rect"] = Rect2i(h - q.end.y, q.position.x, q.size.y, q.size.x)
			r["rot"] = posmod(int(r["rot"]) + 1, 4)
		var keep := w
		w = h
		h = keep
	return {"kit": RoomKit.turned(kit, turn), "at": Vector2i((mid + by - Vector2(w, h) / 2.0).round()), "roofs": roofs}


## Coloca o cômodo carregado (já conferido). Devolve quantos móveis não couberam.
static func drop(data: BuildData, c: Dictionary) -> int:
	var lost := RoomKit.stamp(data, c["kit"], c["at"])
	var lot := Rect2i(0, 0, data.cols, data.rows)
	for r in c["roofs"]:
		var rect := Rect2i(r["rect"].position + c["at"], r["rect"].size).intersection(lot)
		if rect.has_area():
			r["rect"] = rect
			data.roofs.append(r)
	data.changed.emit()
	return lost


# ---------- Empurrar e puxar paredes ----------

## Espaços do andar ativo, um número por triângulo (índice de BuildData.flood_mask): 0 = dá
## para fora do lote, 1, 2, 3... = cada espaço fechado por qualquer tipo de parede.
static func regions(data: BuildData) -> PackedInt32Array:
	var cols := data.cols
	var rows := data.rows
	var of := PackedInt32Array()
	of.resize(cols * rows * 4)
	of.fill(-1)
	var stack := PackedInt32Array()
	for x in cols:
		if data.hwalls[0][x] == "":
			stack.append(x * 4)
		if data.hwalls[rows][x] == "":
			stack.append(((rows - 1) * cols + x) * 4 + 2)
	for y in rows:
		if data.vwalls[y][0] == "":
			stack.append(y * cols * 4 + 3)
		if data.vwalls[y][cols] == "":
			stack.append((y * cols + cols - 1) * 4 + 1)
	var n := 0
	var next := 0
	while true:
		while not stack.is_empty():
			var i := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			if of[i] >= 0:
				continue
			var ci := i >> 2
			var x := ci % cols
			var y := ci / cols
			for t: int in BuildData._TRI_LINKS[(1 if data.dwalls[y][x] != "" else 0) + (2 if data.awalls[y][x] != "" else 0)][i & 3]:
				of[ci * 4 + t] = n
				match t:
					0:
						if y > 0 and data.hwalls[y][x] == "":
							stack.append((ci - cols) * 4 + 2)
					1:
						if x < cols - 1 and data.vwalls[y][x + 1] == "":
							stack.append((ci + 1) * 4 + 3)
					2:
						if y < rows - 1 and data.hwalls[y + 1][x] == "":
							stack.append((ci + cols) * 4)
					_:
						if x > 0 and data.vwalls[y][x] == "":
							stack.append((ci - 1) * 4 + 1)
		while next < of.size() and of[next] >= 0:
			next += 1
		if next >= of.size():
			return of
		n += 1
		stack.append(next)
	return of


## Triângulo que encosta na aresta, do lado 0 ou 1.
static func face_tri(e: Vector3i, side: int) -> Vector3i:
	match e.z:
		0: return Vector3i(e.x, e.y, 0) if side == 1 else Vector3i(e.x, e.y - 1, 2)
		1: return Vector3i(e.x, e.y, 3) if side == 1 else Vector3i(e.x - 1, e.y, 1)
		2: return Vector3i(e.x, e.y, 2 if side == 1 else 0)
	return Vector3i(e.x, e.y, 2 if side == 1 else 0)


static func _region(data: BuildData, of: PackedInt32Array, t: Vector3i) -> int:
	return of[(t.y * data.cols + t.x) * 4 + t.z] if data.in_bounds(Vector2i(t.x, t.y)) else 0


## O que acontece ao empurrar a parede `e`, clicada do lado `side`: o trecho que anda (`run`, do
## canto ao canto do cômodo), o espaço de cada lado e até onde dá para ir (`lo` <= d <= `hi`, em
## tiles) com o motivo de parar ali. {"why": motivo} se a parede não pode andar.
static func push_plan(data: BuildData, e: Vector3i, side: int) -> Dictionary:
	if data.get_wall_edge(e) == "":
		return {"why": "Clique numa parede para puxar."}
	if BuildData.is_diagonal(e):
		return {"why": "Paredes na diagonal não dá para puxar: só as retas."}
	var of := regions(data)
	var a := side
	if _region(data, of, face_tri(e, a)) == 0 and _region(data, of, face_tri(e, 1 - a)) != 0:
		a = 1 - a # clicou por fora: quem muda de tamanho é o cômodo de dentro
	var room := _region(data, of, face_tri(e, a))
	var along := Vector3i(1, 0, 0) if e.z == 0 else Vector3i(0, 1, 0)
	var goes := func(w: Vector3i) -> bool: return data.get_wall_edge(w) != "" and _region(data, of, face_tri(w, a)) == room
	var first := e
	while goes.call(first - along):
		first -= along
	var run: Array = [first]
	while goes.call(run[-1] + along):
		run.append(run[-1] + along)
	var far := run.map(func(w): return _region(data, of, face_tri(w, 1 - a)))
	var plan := {"run": run, "side": a, "room": room, "far": far, "of": of, "horiz": e.z == 0}

	var busy := {} # células que param a parede
	for o in data.objects:
		var m := Catalog.mount(o["type"])
		if m == "floor" or m == "ceiling":
			for c in data._cells_in(BuildData.hit_rect(o["type"], o["pos"], o["rot"])):
				busy[c] = "Tem móvel no caminho da parede."
		elif m == "wall" and not _rides(o, run):
			for c in data._cells_in(BuildData.object_rect(o["type"], o["pos"], o["rot"])):
				busy[c] = "Tem um item pendurado na parede do lado, no caminho."
	for lv in [data.level, data.level - 1]:
		for c in data.stair_cells(lv):
			busy[c] = "Tem uma escada no caminho."
	for dir in [-1, 1]:
		var got := _reach(data, plan, dir, busy)
		plan["lo" if dir < 0 else "hi"] = dir * got[0]
		plan["why_lo" if dir < 0 else "why_hi"] = got[1]
	return plan


## Item de parede preso só no trecho que anda: vai junto.
static func _rides(o: Dictionary, run: Array) -> bool:
	var span := BuildData.wall_span(o["type"], o["pos"], o["rot"])
	return not span.is_empty() and span.all(func(e): return e in run)


## Célula da coluna `w` (aresta do trecho) na faixa `k` (1, 2...) para o lado dir.
static func _strip(w: Vector3i, dir: int, k: int) -> Vector2i:
	var n := k - 1 if dir > 0 else -k
	return Vector2i(w.x, w.y + n) if w.z == 0 else Vector2i(w.x + n, w.y)


## Aresta atravessada, na faixa da célula `c`, do lado de antes dela.
static func _across(c: Vector2i, horiz: bool) -> Vector3i:
	return Vector3i(c.x, c.y, 1) if horiz else Vector3i(c.x, c.y, 0)


static func _moved(w: Vector3i, d: int) -> Vector3i:
	return w + (Vector3i(0, d, 0) if w.z == 0 else Vector3i(d, 0, 0))


## Quantos tiles a parede anda para o lado dir: [tiles, por que parou].
static func _reach(data: BuildData, plan: Dictionary, dir: int, busy: Dictionary) -> Array:
	var run: Array = plan["run"]
	var grows := dir == (1 if plan["side"] == 0 else -1) # para longe do cômodo
	var k := 0
	while true:
		for i in run.size():
			var c := _strip(run[i], dir, k + 1)
			if not data.in_bounds(c):
				return [k, "É a borda do terreno."]
			if busy.has(c):
				return [k, busy[c]]
			if data.is_wet(c):
				return [k, "Tem água no caminho."]
			if data.get_wall_edge(Vector3i(c.x, c.y, 2)) != "" or data.get_wall_edge(Vector3i(c.x, c.y, 3)) != "":
				return [k, "Tem uma parede diagonal no caminho."]
			if data.get_wall_edge(_moved(run[i], dir * (k + 1))) != "":
				return [k, "Tem outra parede logo ali."]
			if i > 0 and data.get_wall_edge(_across(c, plan["horiz"])) != "" and not (grows and plan["far"][i] != plan["far"][i - 1]):
				return [k, "Tem outra parede no caminho."]
		k += 1
	return []


## Arestas em que o trecho fica depois de andar `d`.
static func pushed_edges(plan: Dictionary, d: int) -> Array:
	return plan["run"].map(func(w): return _moved(w, d))


## Células da faixa entre o lugar de antes e o novo.
static func strip_cells(plan: Dictionary, d: int) -> Array:
	var out: Array = []
	for w in plan["run"]:
		for k in range(1, absi(d) + 1):
			out.append(_strip(w, signi(d), k))
	return out


## Anda a parede `d` tiles (dentro de lo..hi): as paredes do lado esticam ou encolhem, o piso e o
## teto acompanham, e vão junto portas, pinturas, quadros e o telhado que termina nela.
static func push(data: BuildData, plan: Dictionary, d: int) -> void:
	d = clampi(d, plan["lo"], plan["hi"])
	if d == 0:
		return
	var run: Array = plan["run"]
	var horiz: bool = plan["horiz"]
	var dir := signi(d)
	var a: int = plan["side"]
	var room: int = plan["room"]
	var far: Array = plan["far"]
	var grows := dir == (1 if a == 0 else -1)
	var of: PackedInt32Array = plan["of"]
	var along := Vector3i(1, 0, 0) if horiz else Vector3i(0, 1, 0)

	for o in data.objects:
		if Catalog.mount(o["type"]) == "wall" and _rides(o, run):
			o["pos"] += (Vector2i(0, d) if horiz else Vector2i(d, 0)) * BuildData.SUB

	# paredes do lado e divisórias: modelo = a que já chega no trecho, do lado de onde ele vem
	var models: Array = []
	for j in run.size() + 1:
		var w: Vector3i = run[j] if j < run.size() else run[-1] + along
		models.append(_plain(_take(data, _across(_strip(w, -dir, 1), horiz)), _take(data, run[mini(j, run.size() - 1)])))
	# piso e teto: o do espaço que ganha a faixa, célula vizinha à parede
	var fill: Array = []
	for i in run.size():
		var t := face_tri(run[i], a if grows else 1 - a)
		var c := Vector2i(t.x, t.y)
		if far[i] == room: # parede solta no meio do mesmo espaço: só ela anda
			fill.append(null)
		elif not data.in_bounds(c) or (not grows and far[i] == 0):
			fill.append(["", BuildData.CEIL_DEFAULT, 0.0, data.in_bounds(c) and data.found.has(BuildData._ck(c))])
		else:
			var f := data.get_tri_floor(c, t.z)
			fill.append(["" if Catalog.is_pool(f) else f, data.get_ceil(c, t.z), float(data.plat.get(BuildData._ck(c), 0.0)), data.found.has(BuildData._ck(c))])

	var recs := run.map(func(w): return _take(data, w))
	for w in run:
		_put(data, w, {})
	for i in run.size():
		_put(data, _moved(run[i], d), recs[i])

	for k in range(1, absi(d) + 1):
		for j in run.size() + 1:
			var left: int
			var right: int
			var w: Vector3i = run[j] if j < run.size() else run[-1] + along
			var c := _strip(w, dir, k)
			var e := _across(c, horiz)
			left = (room if grows else far[j - 1]) if j > 0 else _region(data, of, face_tri(e, 0))
			right = (room if grows else far[j]) if j < run.size() else _region(data, of, face_tri(e, 1))
			if (j > 0 and far[j - 1] == room) or (j < run.size() and far[j] == room):
				continue
			if left != right and data.get_wall_edge(e) == "":
				_put(data, e, models[j])
			elif left == right and data.get_wall_edge(e) != "":
				_put(data, e, {})
		for i in run.size():
			if fill[i] == null:
				continue
			var c := _strip(run[i], dir, k)
			var ck := BuildData._ck(c)
			data.floors[c.y][c.x] = fill[i][0]
			data.tfloors.erase(ck)
			for pair in [[data.ceils, fill[i][1], BuildData.CEIL_DEFAULT], [data.plat, fill[i][2], 0.0]]:
				if pair[1] == pair[2]:
					pair[0].erase(ck)
				else:
					pair[0][ck] = pair[1]
			if data.level == 0:
				if fill[i][3]:
					data.found[ck] = true
				else:
					data.found.erase(ck)
	if data.level == 0:
		for c in strip_cells(plan, d):
			data.flatten_corners(BuildData.cell_corners(c))

	var line: int = run[0].y if horiz else run[0].x
	var from: int = run[0].x if horiz else run[0].y
	for i in data.roofs.size(): # telhado do mesmo tamanho que termina (ou começa) na parede
		var r: Rect2i = data.roofs[i]["rect"]
		var ends := [r.position.x, r.end.x, r.position.y, r.end.y]
		var m := 2 if horiz else 0
		if data.roofs[i]["level"] != data.level or ends[2 - m] != from or ends[3 - m] != from + run.size():
			continue
		for s in [m, m + 1]:
			if ends[s] == line:
				data.pull_roof(i, s, line + d)
	data.changed.emit()
	data._drop_left_behind(strip_cells(plan, d), true)


## Tudo o que uma aresta tem: {} se não há parede.
static func _take(data: BuildData, e: Vector3i) -> Dictionary:
	var id := data.get_wall_edge(e)
	if id == "":
		return {}
	var rec := {"id": id}
	for pair in [["wheights", data.wheights], ["woffsets", data.woffsets]]:
		if pair[1].has(BuildData._ek(e)):
			rec[pair[0]] = pair[1][BuildData._ek(e)]
	for s in 2:
		var k := BuildData.paint_key(e, s)
		for pair in [["paint", data.paint], ["paint_low", data.paint_low], ["trims", data.trims]]:
			if pair[1].has(k):
				rec[pair[0] + str(s)] = pair[1][k]
	return rec


## Põe (ou tira, com {}) a aresta com tudo o que _take guardou, sem avisar ninguém.
static func _put(data: BuildData, e: Vector3i, rec: Dictionary) -> void:
	if not data.edge_in_bounds(e):
		return
	[data.hwalls, data.vwalls, data.dwalls, data.awalls][e.z][e.y][e.x] = rec.get("id", "")
	for pair in [["wheights", data.wheights], ["woffsets", data.woffsets]]:
		if rec.has(pair[0]):
			pair[1][BuildData._ek(e)] = rec[pair[0]]
		else:
			pair[1].erase(BuildData._ek(e))
	for s in 2:
		var k := BuildData.paint_key(e, s)
		for pair in [["paint", data.paint], ["paint_low", data.paint_low], ["trims", data.trims]]:
			if rec.has(pair[0] + str(s)):
				var v = rec[pair[0] + str(s)]
				pair[1][k] = v.duplicate() if typeof(v) == TYPE_DICTIONARY else v
			else:
				pair[1].erase(k)


## A parede lisa que continua `rec` (porta e janela viram parede; portão vira cerca). Sem
## parede ali, continua a própria parede que está andando, sem a pintura dela.
static func _plain(rec: Dictionary, fallback: Dictionary) -> Dictionary:
	var src := rec if not rec.is_empty() else fallback
	var out := src.duplicate(true) if not rec.is_empty() else {"id": src["id"]}
	if rec.is_empty() and src.has("wheights"):
		out["wheights"] = src["wheights"]
	var b := Catalog.wall_base(src["id"])
	if b.begins_with("door") or b.begins_with("window"):
		out["id"] = "wall"
	elif b == "gate":
		out["id"] = "fence"
	out.erase("woffsets")
	for s in 2:
		if out.has("trims" + str(s)):
			out["trims" + str(s)].erase("guarnicao")
			if out["trims" + str(s)].is_empty():
				out.erase("trims" + str(s))
	return out


static func _center(o: Dictionary) -> Vector2:
	var r := BuildData.object_rect(o["type"], o["pos"], o["rot"])
	return (Vector2(r.position) + Vector2(r.size) / 2.0) / BuildData.SUB


static func _any(a: Dictionary, b: Dictionary) -> bool:
	for k in a:
		if b.has(k):
			return true
	return false
