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

## ---------- Andares ----------
## Cada andar tem pisos, paredes, móveis e pinturas próprios. Os campos acima (floors,
## hwalls, vwalls, objects, paint) são sempre os do andar ATIVO; os outros ficam guardados
## em _stash e trocam de lugar em set_level(). O chão base (ground) é um só.
const LEVELS := 2
const LEVEL_H := 1.6 # altura de um andar (= altura da parede no 3D)
var level := 0
var _stash := {} # andar -> {floors, hwalls, vwalls, objects, paint}
## Telhados: [{rect: Rect2i (células), level: andar em cima do qual fica, style, color}]
var roofs: Array = []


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
	paint = {}
	level = 0
	_stash = {}
	roofs = []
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
func wall_rule_error(e: Vector3i, raw_id: String) -> String:
	var cur := Catalog.wall_base(get_wall_edge(e))
	var id := Catalog.wall_base(raw_id)
	if (id.begins_with("door") or id.begins_with("window")) and cur in ["half_wall", "fence", "gate", "high_wall", "hedge"]:
		return "Meia parede, muro alto, cerca e cerca viva não aceitam porta nem janela."
	if id == "gate" and not cur in ["fence", "gate", "hedge"]:
		return "O portão só pode ser colocado em uma cerca ou cerca viva."
	return ""


func _level_pack() -> Dictionary:
	return {"floors": floors, "hwalls": hwalls, "vwalls": vwalls, "objects": objects, "paint": paint}


func _level_unpack(d: Dictionary) -> void:
	floors = d["floors"]
	hwalls = d["hwalls"]
	vwalls = d["vwalls"]
	objects = d["objects"]
	paint = d["paint"]


func _empty_level() -> Dictionary:
	return {"floors": _empty_grid(), "hwalls": _empty_grid(cols, rows + 1), "vwalls": _empty_grid(cols + 1, rows), "objects": [], "paint": {}}


## Troca o andar ativo sem avisar ninguém (o 3D usa para montar todos os andares).
func use_level(i: int) -> int:
	var prev := level
	if i == level:
		return prev
	_stash[level] = _level_pack()
	_level_unpack(_stash.get(i, _empty_level()))
	_stash.erase(i)
	level = i
	return prev


## Troca o andar que está sendo editado.
func set_level(i: int) -> void:
	i = clampi(i, 0, LEVELS - 1)
	if i == level:
		return
	use_level(i)
	changed.emit()


## Dados de um andar qualquer (sem trocar o ativo).
func level_data(i: int) -> Dictionary:
	return _level_pack() if i == level else _stash.get(i, _empty_level())


## Células com escada no andar `i` (o andar de cima fica sem chão ali: é o vão da escada).
func stair_cells(i: int) -> Dictionary:
	var out := {}
	for o in level_data(i)["objects"]:
		if Catalog.OBJECTS.has(o["type"]) and Catalog.OBJECTS[o["type"]].get("stairs", false):
			for c in _cells_in(object_rect(o["type"], o["pos"], o["rot"])):
				out[c] = true
	return out


## Telhado que cobre a célula `c` (do andar `lv`), ou -1.
func roof_at(c: Vector2i, lv: int) -> int:
	for i in range(roofs.size() - 1, -1, -1):
		if roofs[i]["level"] == lv and roofs[i]["rect"].has_point(c):
			return i
	return -1


func add_roof(r: Rect2i, style: String, color_id: String) -> void:
	roofs.append({"rect": r, "level": level, "style": style, "color": color_id})
	changed.emit()


func remove_roof(i: int) -> void:
	roofs.remove_at(i)
	changed.emit()


## Pintura de um LADO da parede: side 0 = lado de cima/esquerda (-z/-x), 1 = baixo/direita.
var paint := {} # "x,y,z,lado" -> id da pintura (Catalog.PAINTS)


static func paint_key(e: Vector3i, side: int) -> String:
	return "%d,%d,%d,%d" % [e.x, e.y, e.z, side]


func get_paint(e: Vector3i, side: int) -> String:
	return paint.get(paint_key(e, side), "")


## Pinta (id "" = tira a pintura) vários lados de uma vez: lista de [aresta, lado].
func set_paints(faces: Array, id: String) -> void:
	var any := false
	for f in faces:
		var k := paint_key(f[0], f[1])
		if id == "" and paint.has(k):
			paint.erase(k)
			any = true
		elif id != "" and paint.get(k, "") != id and get_wall_edge(f[0]) != "":
			paint[k] = id
			any = true
	if any:
		changed.emit()


## Lados de parede virados para dentro do cômodo que contém `c` (para pintar o cômodo todo).
func room_faces(c: Vector2i) -> Array:
	var out: Array = []
	for cell in room_cells(c):
		for f in [[Vector3i(cell.x, cell.y, 0), 1], [Vector3i(cell.x, cell.y + 1, 0), 0],
				[Vector3i(cell.x, cell.y, 1), 1], [Vector3i(cell.x + 1, cell.y, 1), 0]]:
			if get_wall_edge(f[0]) != "":
				out.append(f)
	return out


func set_wall_edge(e: Vector3i, id: String) -> void:
	if not edge_in_bounds(e) or get_wall_edge(e) == id:
		return
	if id == "": # parede derrubada: a pintura dela some junto
		paint.erase(paint_key(e, 0))
		paint.erase(paint_key(e, 1))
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


## Colisão só entre móveis da mesma camada (chão, parede ou em cima de móveis), pelo
## formato real de cada um (hit_rect). Cadeiras e banquetas ("tuck") podem entrar debaixo
## de mesas e bancadas ("table"), como no The Sims.
## Na parede, dois itens só colidem se as alturas também se cruzam.
func _collides(type: String, pos: Vector2i, rot: int) -> bool:
	var r := hit_rect(type, pos, rot)
	var m := Catalog.mount(type)
	for o in objects:
		if Catalog.mount(o["type"]) != m:
			continue
		if not r.intersects(hit_rect(o["type"], o["pos"], o["rot"])):
			continue
		if _tucks(type, o["type"]) or _tucks(o["type"], type):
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
	if Catalog.OBJECTS[type].get("stairs", false) and level >= LEVELS - 1:
		return "A escada liga um andar ao de cima: coloque-a no térreo."
	if level > 0: # andar de cima: precisa de piso embaixo e não pode ficar no vão da escada
		var holes := stair_cells(level - 1)
		for c in cells:
			if get_floor(c) == "" or holes.has(c):
				return "No andar de cima, o móvel precisa ficar inteiro em cima de piso."
	var wet := 0
	for c in cells:
		if Catalog.is_pool(get_floor(c)):
			wet += 1
	match place:
		"water":
			if wet < cells.size():
				return "Boias só podem ficar dentro da água da piscina."
		"edge":
			var dry_near := false
			for c in _cells_in(r.grow(1)): # 1/4 de tile em volta
				if not Catalog.is_pool(get_floor(c)):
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


## Células do cômodo que contém `c`: tudo o que dá para alcançar sem atravessar parede
## (de qualquer tipo: porta, janela e cerca também fecham). Vazio se o espaço não for
## fechado (vaza para fora do terreno), como no The Sims.
func room_cells(c: Vector2i) -> Array:
	if not in_bounds(c):
		return []
	var seen := {c: true}
	var stack: Array = [c]
	var out: Array = []
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		out.append(cur)
		for step in [[Vector2i(0, -1), Vector3i(cur.x, cur.y, 0)], [Vector2i(0, 1), Vector3i(cur.x, cur.y + 1, 0)],
				[Vector2i(-1, 0), Vector3i(cur.x, cur.y, 1)], [Vector2i(1, 0), Vector3i(cur.x + 1, cur.y, 1)]]:
			if get_wall_edge(step[1]) != "":
				continue
			var n: Vector2i = cur + step[0]
			if not in_bounds(n):
				return [] # vazou para fora do terreno: não é um cômodo
			if not seen.has(n):
				seen[n] = true
				stack.append(n)
	return out


## Põe (ou tira, com id "") o piso em várias células de uma vez (um aviso só).
func set_floor_cells(cells: Array, id: String) -> void:
	var any := false
	for c in cells:
		if in_bounds(c) and get_floor(c) != id:
			floors[c.y][c.x] = id
			any = true
	if any:
		changed.emit()


## Demolir em área: tira móveis (com o centro dentro), paredes (dentro e na borda)
## e pisos do retângulo `r` (em células).
func clear_area(r: Rect2i) -> void:
	var area := Rect2(Vector2(r.position), Vector2(r.size))
	for i in range(objects.size() - 1, -1, -1):
		var o: Dictionary = objects[i]
		var orr := object_rect(o["type"], o["pos"], o["rot"])
		var center := (Vector2(orr.position) + Vector2(orr.size) / 2.0) / SUB
		if area.has_point(center):
			objects.remove_at(i)
	for y in range(r.position.y, r.end.y + 1):
		for x in range(r.position.x, r.end.x):
			if edge_in_bounds(Vector3i(x, y, 0)):
				hwalls[y][x] = ""
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x + 1):
			if edge_in_bounds(Vector3i(x, y, 1)):
				vwalls[y][x] = ""
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if in_bounds(Vector2i(x, y)):
				floors[y][x] = ""
	changed.emit()
	drop_unsupported()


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
## Em que tipos de aresta um item de parede pode ficar (trepadeiras aceitam muro e cerca).
static func wall_kinds(type: String) -> Array:
	return Catalog.OBJECTS[type].get("walls", SOLID_WALLS)


func _wall_rule(type: String, pos: Vector2i, rot: int) -> String:
	var kinds := wall_kinds(type)
	var msg := "Esse item precisa ficar encostado numa parede inteira (sem porta, janela ou cerca)."
	if kinds != SOLID_WALLS:
		msg = "Essa trepadeira precisa de uma parede, muro ou cerca atrás (sem porta nem janela)."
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
		if not get_wall_edge(e) in kinds:
			return msg
	return ""


## A aresta de PAREDE INTEIRA ("wall") mais próxima do ponto, até max_dist tiles;
## NO_EDGE se não houver. Usada para grudar itens de parede (ignora linhas sem parede).
func nearest_wall_edge(p: Vector2, max_dist := 1.0, kinds: Array = SOLID_WALLS) -> Vector3i:
	var best := NO_EDGE
	var best_d := max_dist
	var cx := floori(p.x)
	var cy := floori(p.y)
	for y in range(cy - 1, cy + 3):
		for x in range(cx - 1, cx + 2): # arestas horizontais (linha y, de x a x+1)
			var e := Vector3i(x, y, 0)
			if get_wall_edge(e) in kinds:
				var dd := p.distance_to(Vector2(clampf(p.x, x, x + 1), y))
				if dd < best_d:
					best_d = dd
					best = e
	for y in range(cy - 1, cy + 2):
		for x in range(cx - 1, cx + 3): # arestas verticais (linha x, de y a y+1)
			var e := Vector3i(x, y, 1)
			if get_wall_edge(e) in kinds:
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


## Pode ficar debaixo/por dentro do outro? (cadeira debaixo da mesa, guarda-sol no meio dela)
static func _tucks(a: String, b: String) -> bool:
	return Catalog.OBJECTS[a].get("tuck", false) and Catalog.OBJECTS[b].get("table", false)


## Parte do móvel que colide (1/SUB de tile): o formato real do modelo (Models.footprint),
## girado junto, arredondado para fora. Em ângulos de 45° usa a caixa inteira.
static func hit_rect(type: String, pos: Vector2i, rot: int) -> Rect2i:
	var full := object_rect(type, pos, rot)
	var rr := posmod(rot, 360)
	if rr % 90 != 0:
		return full
	var f := Models.footprint(type)
	var center := (Vector2(full.position) + Vector2(full.size) / 2.0) / SUB
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corner in [f.position, Vector2(f.end.x, f.position.y), Vector2(f.position.x, f.end.y), f.end]:
		var w: Vector2 = center + corner.rotated(deg_to_rad(rr))
		lo = lo.min(w)
		hi = hi.max(w)
	# arredonda com folga de ~1/13 de tile: peças que sobram só um pouquinho do quarto de
	# tile não roubam o quarto inteiro (assim duas cadeiras ficam lado a lado de verdade)
	var a := Vector2i(floori(lo.x * SUB + 0.3), floori(lo.y * SUB + 0.3))
	var b := Vector2i(ceili(hi.x * SUB - 0.3), ceili(hi.y * SUB - 0.3))
	var r := Rect2i(a, b - a).intersection(full)
	return r if r.size.x > 0 and r.size.y > 0 else full


## Caixa do móvel em unidades de 1/SUB de tile (arredondada para cima).
## Em ângulos de 45° a caixa é maior que o móvel: a colisão é conservadora.
static func object_rect(type: String, pos: Vector2i, rot: int) -> Rect2i:
	var e := object_extent(type, rot) * SUB
	return Rect2i(pos, Vector2i(ceili(e.x - 0.001), ceili(e.y - 0.001)))


# ---------- Salvar / carregar ----------

static func _objs_json(list: Array) -> Array:
	var objs := []
	for o in list:
		var od := {"type": o["type"], "x": o["pos"].x, "y": o["pos"].y, "rot": o["rot"]}
		if int(o.get("var", 0)) > 0:
			od["v"] = int(o["var"]) # variação de cor (só grava quando não é a original)
		objs.append(od)
	return objs


## O térreo fica nos campos de sempre (saves antigos continuam abrindo); os andares de
## cima vão em "upper", os telhados em "roofs" e o andar que estava ativo em "active".
func to_json() -> String:
	var l0 := level_data(0)
	var upper := []
	for i in range(1, LEVELS):
		var d := level_data(i)
		upper.append({"floors": d["floors"], "hwalls": d["hwalls"], "vwalls": d["vwalls"], "objects": _objs_json(d["objects"]), "paint": d["paint"]})
	var rf := []
	for r in roofs:
		rf.append({"x": r["rect"].position.x, "y": r["rect"].position.y, "w": r["rect"].size.x, "h": r["rect"].size.y,
			"level": r["level"], "style": r["style"], "color": r["color"]})
	return JSON.stringify({
		"version": 5, "cols": cols, "rows": rows, "ground": ground,
		"floors": l0["floors"], "hwalls": l0["hwalls"], "vwalls": l0["vwalls"], "objects": _objs_json(l0["objects"]), "paint": l0["paint"],
		"upper": upper, "roofs": rf, "active": level,
	})


## Lê a lista de móveis de um save (descarta o que não existe mais ou ficou fora do terreno).
func _parse_objects(list: Variant, mult: int) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for o in list:
		if typeof(o) == TYPE_DICTIONARY and Catalog.OBJECTS.has(o.get("type", "")):
			var pos := Vector2i(int(o["x"]), int(o["y"])) * mult
			var rot := int(o["rot"])
			var r := object_rect(o["type"], pos, rot)
			if r.position.x >= 0 and r.position.y >= 0 and r.end.x <= cols * SUB and r.end.y <= rows * SUB:
				var v := int(o.get("v", 0))
				if v < 0 or v >= Catalog.variants(o["type"]).size():
					v = 0
				out.append({"type": o["type"], "pos": pos, "rot": rot, "var": v})
	return out


static func _parse_paint(pd: Variant) -> Dictionary:
	var out := {}
	if typeof(pd) == TYPE_DICTIONARY:
		for k in pd:
			if Catalog.PAINTS.has(String(pd[k])):
				out[String(k)] = String(pd[k])
	return out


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
	level = 0
	_stash = {}
	floors = fl
	paint = _parse_paint(parsed.get("paint", {}))
	hwalls = hw
	vwalls = vw
	ground = gr
	# saves antigos (versão < 4) guardavam o móvel em tiles inteiros
	var mult := 1 if int(parsed.get("version", 1)) >= 4 else SUB
	objects = _parse_objects(parsed["objects"], mult)
	# andares de cima
	var up = parsed.get("upper", [])
	if typeof(up) == TYPE_ARRAY:
		for i in mini(up.size(), LEVELS - 1):
			var u: Dictionary = up[i]
			var ufl := _fit(u.get("floors", []), sc, sr, cols, rows, "")
			for y in rows:
				for x in cols:
					if ufl[y][x] != "" and not Catalog.FLOORS.has(ufl[y][x]):
						ufl[y][x] = ""
			_stash[i + 1] = {"floors": ufl, "hwalls": _fit(u.get("hwalls", []), sc, sr + 1, cols, rows + 1, ""),
				"vwalls": _fit(u.get("vwalls", []), sc + 1, sr, cols + 1, rows, ""),
				"objects": _parse_objects(u.get("objects", []), 1), "paint": _parse_paint(u.get("paint", {}))}
	roofs = []
	var rf = parsed.get("roofs", [])
	if typeof(rf) == TYPE_ARRAY:
		for r in rf:
			if typeof(r) == TYPE_DICTIONARY and Catalog.ROOF_STYLES.has(String(r.get("style", ""))):
				roofs.append({"rect": Rect2i(int(r["x"]), int(r["y"]), int(r["w"]), int(r["h"])), "level": int(r.get("level", 0)),
					"style": String(r["style"]), "color": String(r.get("color", r["style"]))})
	use_level(clampi(int(parsed.get("active", 0)), 0, LEVELS - 1))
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
