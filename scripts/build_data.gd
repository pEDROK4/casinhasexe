class_name BuildData
extends RefCounted
## Os DADOS da construção. Não desenha nada e não sabe de mouse ou interface.
## Tudo que muda aqui emite o sinal `changed`.

signal changed
## Itens que ficaram sem apoio (parede demolida, móvel de baixo removido) e saíram junto.
signal items_dropped(count: int)

var cols := 24
var rows := 16
var ground: Array = []   # chão base: grade de String, nunca vazia
var floors: Array = []   # pisos por cima do chão ("" = sem piso)
## Paredes ficam nas BORDAS entre células. Uma aresta é Vector3i(x, y, orientação):
##   orientação 0 = horizontal, o lado de CIMA da célula (x, y)  -> hwalls[y][x], y de 0..rows
##   orientação 1 = vertical,   o lado ESQUERDO da célula (x, y) -> vwalls[y][x], x de 0..cols
## Valores: "" (vazio), "wall", "door", "window".
var hwalls: Array = []
var vwalls: Array = []
const NO_EDGE := Vector3i(-1, -1, -1)
## Paredes que seguram itens de parede (quadro, TV...): a parede comum e o muro alto.
const SOLID_WALLS := ["wall", "high_wall"]
## Móveis: lista de {type: String, pos: Vector2i, rot: int}.
## `pos` é o canto superior esquerdo em 1/SUB de tile (SUB=4 -> passos de 1/4 de tile).
var objects: Array = []
const SUB := 4


func _init(c := 24, r := 16) -> void:
	cols = c
	rows = r
	clear(false)


func clear(notify := true) -> void:
	ground = _empty_grid()
	for row in ground:
		row.fill(Catalog.DEFAULT_GROUND)
	floors = _empty_grid()
	hwalls = _empty_grid(cols, rows + 1)
	vwalls = _empty_grid(cols + 1, rows)
	objects = []
	if notify:
		changed.emit()


func _empty_grid(w := -1, h := -1) -> Array:
	if w < 0:
		w = cols
	if h < 0:
		h = rows
	var g := []
	for y in h:
		var row := []
		row.resize(w)
		row.fill("")
		g.append(row)
	return g


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func get_ground(c: Vector2i) -> String:
	return ground[c.y][c.x] if in_bounds(c) else ""


func get_floor(c: Vector2i) -> String:
	return floors[c.y][c.x] if in_bounds(c) else ""


func edge_in_bounds(e: Vector3i) -> bool:
	if e.z == 0:
		return e.x >= 0 and e.x < cols and e.y >= 0 and e.y <= rows
	if e.z == 1:
		return e.x >= 0 and e.x <= cols and e.y >= 0 and e.y < rows
	return false


func get_wall_edge(e: Vector3i) -> String:
	if not edge_in_bounds(e):
		return ""
	return hwalls[e.y][e.x] if e.z == 0 else vwalls[e.y][e.x]


## A aresta de parede mais próxima de uma posição (em unidades de célula, decimal).
## Retorna {"edge": Vector3i, "dist": float} com a distância em células.
static func nearest_edge(p: Vector2) -> Dictionary:
	var hy := roundf(p.y)
	var hd := absf(p.y - hy)
	var vx := roundf(p.x)
	var vd := absf(p.x - vx)
	if hd <= vd:
		return {"edge": Vector3i(floori(p.x), int(hy), 0), "dist": hd}
	return {"edge": Vector3i(int(vx), floori(p.y), 1), "dist": vd}


# ---------- Edição ----------

func set_ground(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or get_ground(c) == id or not Catalog.GROUNDS.has(id):
		return
	ground[c.y][c.x] = id
	changed.emit()


func set_floor(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or get_floor(c) == id:
		return
	floors[c.y][c.x] = id
	changed.emit()


## Motivo (texto) pelo qual `id` não pode ser colocado na aresta `e`, ou "" se pode.
## Regras: porta/janela não entram em meia parede nem cerca; portão só em cerca.
func wall_rule_error(e: Vector3i, id: String) -> String:
	var cur := get_wall_edge(e)
	if id in ["door", "window", "door_linked", "window_linked"] and cur in ["half_wall", "fence", "gate", "high_wall"]:
		return "Meia parede, muro alto e cerca não aceitam porta nem janela."
	if id == "gate" and cur != "fence" and cur != "gate":
		return "O portão só pode ser colocado em uma cerca."
	return ""


func set_wall_edge(e: Vector3i, id: String) -> void:
	if not edge_in_bounds(e) or get_wall_edge(e) == id:
		return
	if e.z == 0:
		hwalls[e.y][e.x] = id
	else:
		vwalls[e.y][e.x] = id
	changed.emit()
	drop_unsupported() # itens presos numa parede que deixou de existir


## v = variação de cor (0 = original). Ela não muda tamanho nem regras, só a aparência.
func place_object(type: String, pos: Vector2i, rot: int, v := 0) -> bool:
	if not can_place_object(type, pos, rot):
		return false
	objects.append({"type": type, "pos": pos, "rot": rot, "var": v})
	changed.emit()
	return true


func can_place_object(type: String, pos: Vector2i, rot: int) -> bool:
	var r := object_rect(type, pos, rot)
	if r.position.x < 0 or r.position.y < 0 or r.end.x > cols * SUB or r.end.y > rows * SUB:
		return false
	if _collides(type, pos, rot):
		return false
	return object_rule_error(type, pos, rot) == ""


## Colisão só entre móveis da mesma camada (chão, parede ou em cima de móveis).
## Na parede, dois itens só colidem se as alturas também se cruzam.
func _collides(type: String, pos: Vector2i, rot: int) -> bool:
	var r := object_rect(type, pos, rot)
	var m := Catalog.mount(type)
	for o in objects:
		if Catalog.mount(o["type"]) != m:
			continue
		if not r.intersects(object_rect(o["type"], o["pos"], o["rot"])):
			continue
		if m == "wall":
			var a0 := float(Catalog.OBJECTS[type]["y"])
			var b0 := float(Catalog.OBJECTS[o["type"]]["y"])
			if a0 + Models.height(type) <= b0 or b0 + Models.height(o["type"]) <= a0:
				continue
		return true
	return false


## Regras de onde o móvel pode ficar em relação à piscina (campo "place" do catálogo).
## Retorna o motivo em texto, ou "" se pode.
func object_rule_error(type: String, pos: Vector2i, rot: int) -> String:
	match Catalog.mount(type):
		"wall":
			return _wall_rule(type, pos, rot)
		"surface":
			if support_index(type, pos, rot) < 0:
				var only: Array = Catalog.OBJECTS[type].get("on", [])
				if not only.is_empty():
					var names := PackedStringArray()
					for t in only:
						names.append(Catalog.OBJECTS[t]["name"].to_lower())
					return "%s só pode ficar inteiro em cima de: %s." % [Catalog.OBJECTS[type]["name"], ", ".join(names)]
				return "Esse item precisa ficar inteiro em cima de uma mesa, balcão ou móvel com tampo."
			return ""
	var place: String = Catalog.OBJECTS[type].get("place", "land")
	var r := object_rect(type, pos, rot)
	var cells := _cells_in(r)
	var wet := 0
	for c in cells:
		if get_floor(c) == "piscina":
			wet += 1
	match place:
		"water":
			if wet < cells.size():
				return "Boias só podem ficar dentro da água da piscina."
		"edge":
			var dry_near := false
			for c in _cells_in(r.grow(1)): # 1/4 de tile em volta
				if get_floor(c) != "piscina":
					dry_near = true
					break
			if wet == 0 or not dry_near:
				return "A escada precisa ficar na beira da piscina (encostando na borda)."
		_:
			if wet > 0:
				return "Esse móvel não pode ficar na água."
	return ""


## Células (tiles) que um retângulo em 1/SUB de tile toca.
func _cells_in(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(floori(r.position.y / float(SUB)), ceili(r.end.y / float(SUB))):
		for x in range(floori(r.position.x / float(SUB)), ceili(r.end.x / float(SUB))):
			out.append(Vector2i(x, y))
	return out


## Coloca sem checar regras (usado para devolver um móvel ao lugar original).
func force_place(type: String, pos: Vector2i, rot: int, v := 0) -> void:
	objects.append({"type": type, "pos": pos, "rot": rot, "var": v})
	changed.emit()


## Apaga o que estiver sob o ponto (em unidades de tile, decimal): primeiro o móvel
## naquele ponto, senão o piso da célula. Chão base e paredes não são afetados
## (parede se apaga com set_wall_edge(e, "")).
func erase_at_point(pf: Vector2) -> void:
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not in_bounds(c):
		return
	var oi := object_index_at_point(pf, ["surface"]) # o que está em cima sai primeiro
	if oi < 0:
		oi = object_index_at_point(pf, ["floor"])
	if oi < 0:
		oi = object_index_at_point(pf, ["rug"]) # o tapete por último
	if oi >= 0:
		remove_object(oi)
		return
	if get_floor(c) != "":
		floors[c.y][c.x] = ""
		changed.emit()


## Tira o piso da célula sob o ponto. Retorna true se havia piso.
func clear_floor_at(pf: Vector2) -> bool:
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not in_bounds(c) or get_floor(c) == "":
		return false
	floors[c.y][c.x] = ""
	changed.emit()
	return true


## Remove um móvel; o que dependia dele (itens em cima) sai junto.
func remove_object(i: int) -> void:
	objects.remove_at(i)
	changed.emit()
	drop_unsupported()


## Remove itens de parede sem parede atrás e itens "em cima" sem móvel embaixo.
## Retorna quantos saíram (e avisa com items_dropped).
func drop_unsupported() -> int:
	var dropped := 0
	for i in range(objects.size() - 1, -1, -1):
		var o: Dictionary = objects[i]
		var bad := false
		match Catalog.mount(o["type"]):
			"wall":
				bad = _wall_rule(o["type"], o["pos"], o["rot"]) != ""
			"surface":
				bad = support_index(o["type"], o["pos"], o["rot"]) < 0
		if bad:
			objects.remove_at(i)
			dropped += 1
	if dropped > 0:
		changed.emit()
		items_dropped.emit(dropped)
	return dropped


## Item de parede: girado só de 90 em 90, com as costas exatamente sobre uma linha da
## grade em que TODAS as arestas que ele cobre são parede inteira ("wall").
func _wall_rule(type: String, pos: Vector2i, rot: int) -> String:
	var msg := "Esse item precisa ficar encostado numa parede inteira (sem porta, janela ou cerca)."
	var rr := posmod(rot, 360)
	if rr % 90 != 0:
		return msg
	var r := object_rect(type, pos, rot)
	var horiz := rr == 0 or rr == 180
	var line: int
	match rr:
		0: line = r.position.y    # frente +z: costas em cima
		180: line = r.end.y
		270: line = r.position.x  # frente +x: costas à esquerda
		_: line = r.end.x         # 90: frente -x
	if posmod(line, SUB) != 0:
		return msg
	var l := line / SUB
	var a0 := floori((r.position.x if horiz else r.position.y) / float(SUB))
	var a1 := ceili((r.end.x if horiz else r.end.y) / float(SUB)) - 1
	for a in range(a0, a1 + 1):
		var e := Vector3i(a, l, 0) if horiz else Vector3i(l, a, 1)
		if not get_wall_edge(e) in SOLID_WALLS:
			return msg
	return ""


## A aresta de PAREDE INTEIRA ("wall") mais próxima do ponto, até max_dist tiles;
## NO_EDGE se não houver. Usada para grudar itens de parede (ignora linhas sem parede).
func nearest_wall_edge(p: Vector2, max_dist := 1.0) -> Vector3i:
	var best := NO_EDGE
	var best_d := max_dist
	var cx := floori(p.x)
	var cy := floori(p.y)
	for y in range(cy - 1, cy + 3):
		for x in range(cx - 1, cx + 2): # arestas horizontais (linha y, de x a x+1)
			var e := Vector3i(x, y, 0)
			if get_wall_edge(e) in SOLID_WALLS:
				var dd := p.distance_to(Vector2(clampf(p.x, x, x + 1), y))
				if dd < best_d:
					best_d = dd
					best = e
	for y in range(cy - 1, cy + 2):
		for x in range(cx - 1, cx + 3): # arestas verticais (linha x, de y a y+1)
			var e := Vector3i(x, y, 1)
			if get_wall_edge(e) in SOLID_WALLS:
				var dd := p.distance_to(Vector2(x, clampf(p.y, y, y + 1)))
				if dd < best_d:
					best_d = dd
					best = e
	return best


## Móvel de chão com tampo ("top") que segura inteiro o item; -1 se nenhum.
func support_index(type: String, pos: Vector2i, rot: int) -> int:
	var r := object_rect(type, pos, rot)
	var pts := [Vector2(r.position), Vector2(r.end.x, r.position.y), Vector2(r.end), Vector2(r.position.x, r.end.y)]
	for k in pts.size():
		pts[k] = pts[k] / float(SUB)
	var only: Array = Catalog.OBJECTS[type].get("on", []) # ex.: cooktop só em balcão/pia/ilha
	for i in objects.size():
		var o: Dictionary = objects[i]
		if Catalog.mount(o["type"]) != "floor" or not Catalog.OBJECTS[o["type"]].has("top"):
			continue
		if not only.is_empty() and not o["type"] in only:
			continue
		var inside := true
		for q in pts:
			if not point_on_object(o, q):
				inside = false
				break
		if inside:
			return i
	return -1


## O ponto (em tiles) está dentro do retângulo GIRADO do móvel (não da caixa que o envolve)?
func point_on_object(o: Dictionary, q: Vector2) -> bool:
	var half := Catalog.size_tiles(o["type"]) / 2.0
	var rr := object_rect(o["type"], o["pos"], o["rot"])
	var c := (Vector2(rr.position) + Vector2(rr.size) / 2.0) / SUB
	var l := (q - c).rotated(-deg_to_rad(o["rot"]))
	return absf(l.x) <= half.x + 0.01 and absf(l.y) <= half.y + 0.01


## Altura (em tiles) da base do móvel: 0 no chão, "y" na parede, o tampo do móvel de baixo.
func elevation_for(type: String, pos: Vector2i, rot: int) -> float:
	match Catalog.mount(type):
		"wall":
			return float(Catalog.OBJECTS[type]["y"])
		"surface":
			var i := support_index(type, pos, rot)
			if i >= 0:
				return float(Catalog.OBJECTS[objects[i]["type"]]["top"])
	return 0.0


# ---------- Consultas ----------

## Índice do móvel sob o ponto; `mounts` limita às camadas pedidas (vazio = todas).
func object_index_at_point(pf: Vector2, mounts: Array = []) -> int:
	for i in range(objects.size() - 1, -1, -1): # o mais recente (por cima) primeiro
		var o: Dictionary = objects[i]
		if not mounts.is_empty() and not Catalog.mount(o["type"]) in mounts:
			continue
		var r := object_rect(o["type"], o["pos"], o["rot"])
		var hit := Rect2(Vector2(r.position) / SUB, Vector2(r.size) / SUB)
		if Catalog.mount(o["type"]) == "wall":
			# o desenho fica um pouco à frente da parede: a área de clique cresce só para a
			# frente (para trás está a parede, e do outro lado dela pode haver outro item)
			var front := Vector2.DOWN.rotated(deg_to_rad(o["rot"])).round()
			hit = hit.merge(Rect2(hit.position + front * 0.15, hit.size))
		if hit.has_point(pf):
			return i
	return -1


## Tamanho (em tiles, decimal) da caixa que envolve o móvel girado em `rot` graus.
static func object_extent(type: String, rot: int) -> Vector2:
	var sz := Catalog.size_tiles(type)
	var a := deg_to_rad(rot)
	var c := absf(cos(a))
	var sn := absf(sin(a))
	return Vector2(sz.x * c + sz.y * sn, sz.x * sn + sz.y * c)


## Caixa do móvel em unidades de 1/SUB de tile (arredondada para cima).
## Em ângulos de 45° a caixa é maior que o móvel: a colisão é conservadora.
static func object_rect(type: String, pos: Vector2i, rot: int) -> Rect2i:
	var e := object_extent(type, rot) * SUB
	return Rect2i(pos, Vector2i(ceili(e.x - 0.001), ceili(e.y - 0.001)))


# ---------- Salvar / carregar ----------

func to_json() -> String:
	var objs := []
	for o in objects:
		var od := {"type": o["type"], "x": o["pos"].x, "y": o["pos"].y, "rot": o["rot"]}
		if int(o.get("var", 0)) > 0:
			od["v"] = int(o["var"]) # variação de cor (só grava quando não é a original)
		objs.append(od)
	return JSON.stringify({
		"version": 4, "cols": cols, "rows": rows,
		"ground": ground, "floors": floors, "hwalls": hwalls, "vwalls": vwalls, "objects": objs,
	})


func load_json(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("floors") or not parsed.has("objects"):
		return false
	var sc := int(parsed.get("cols", 0))
	var sr := int(parsed.get("rows", 0))
	if sc <= 0 or sr <= 0:
		return false
	# o terreno do save pode ter outro tamanho: copia a parte que coincide (canto superior esquerdo)
	var fl := _fit(parsed["floors"], sc, sr, cols, rows, "")
	var hw := _fit(parsed.get("hwalls", []), sc, sr + 1, cols, rows + 1, "")
	var vw := _fit(parsed.get("vwalls", []), sc + 1, sr, cols + 1, rows, "")
	var gr: Array
	if parsed.has("ground"):
		gr = _fit(parsed["ground"], sc, sr, cols, rows, Catalog.DEFAULT_GROUND)
	else:
		# save antigo: grama/cimento eram pisos; viram chão base
		gr = _fit([], sc, sr, cols, rows, Catalog.DEFAULT_GROUND)
		for y in rows:
			for x in cols:
				if Catalog.GROUNDS.has(fl[y][x]):
					gr[y][x] = fl[y][x]
					fl[y][x] = ""
	for y in rows:
		for x in cols:
			if not Catalog.GROUNDS.has(gr[y][x]):
				gr[y][x] = Catalog.DEFAULT_GROUND
			if fl[y][x] != "" and not Catalog.FLOORS.has(fl[y][x]):
				fl[y][x] = ""
	floors = fl
	hwalls = hw
	vwalls = vw
	ground = gr
	# saves antigos (versão < 4) guardavam o móvel em tiles inteiros
	var mult := 1 if int(parsed.get("version", 1)) >= 4 else SUB
	objects = []
	for o in parsed["objects"]:
		if Catalog.OBJECTS.has(o["type"]):
			var pos := Vector2i(int(o["x"]), int(o["y"])) * mult
			var rot := int(o["rot"])
			var r := object_rect(o["type"], pos, rot)
			if r.position.x >= 0 and r.position.y >= 0 and r.end.x <= cols * SUB and r.end.y <= rows * SUB:
				var v := int(o.get("v", 0))
				if v < 0 or v >= Catalog.variants(o["type"]).size():
					v = 0
				objects.append({"type": o["type"], "pos": pos, "rot": rot, "var": v})
	changed.emit()
	return true


## Copia a grade `src` (sw x sh) para uma nova (w x h), cortando ou completando com `fill`.
func _fit(src: Variant, sw: int, sh: int, w: int, h: int, fill: String) -> Array:
	var out := _empty_grid(w, h)
	for row in out:
		row.fill(fill)
	if typeof(src) != TYPE_ARRAY:
		return out
	for y in mini(mini(sh, h), src.size()):
		var row = src[y]
		if typeof(row) != TYPE_ARRAY:
			continue
		for x in mini(mini(sw, w), row.size()):
			if typeof(row[x]) == TYPE_STRING:
				out[y][x] = row[x]
	return out
