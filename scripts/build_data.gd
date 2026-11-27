class_name BuildData
extends RefCounted
## Os DADOS da construção. Não desenha nada e não sabe de mouse ou interface.
## Tudo que muda aqui emite o sinal `changed`.

signal changed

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
	if id in ["door", "window", "door_linked", "window_linked"] and cur in ["half_wall", "fence", "gate"]:
		return "Meia parede e cerca não aceitam porta nem janela."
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


func place_object(type: String, pos: Vector2i, rot: int) -> bool:
	if not can_place_object(type, pos, rot):
		return false
	objects.append({"type": type, "pos": pos, "rot": rot})
	changed.emit()
	return true


func can_place_object(type: String, pos: Vector2i, rot: int) -> bool:
	var r := object_rect(type, pos, rot)
	if r.position.x < 0 or r.position.y < 0 or r.end.x > cols * SUB or r.end.y > rows * SUB:
		return false
	for o in objects:
		if r.intersects(object_rect(o["type"], o["pos"], o["rot"])):
			return false
	return true


## Apaga o que estiver sob o ponto (em unidades de tile, decimal): primeiro o móvel
## naquele ponto, senão o piso da célula. Chão base e paredes não são afetados
## (parede se apaga com set_wall_edge(e, "")).
func erase_at_point(pf: Vector2) -> void:
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not in_bounds(c):
		return
	var oi := object_index_at_point(pf)
	if oi >= 0:
		objects.remove_at(oi)
	elif get_floor(c) != "":
		floors[c.y][c.x] = ""
	else:
		return
	changed.emit()


# ---------- Consultas ----------

func object_index_at_point(pf: Vector2) -> int:
	for i in range(objects.size() - 1, -1, -1): # o mais recente (por cima) primeiro
		var o: Dictionary = objects[i]
		var r := object_rect(o["type"], o["pos"], o["rot"])
		if Rect2(Vector2(r.position) / SUB, Vector2(r.size) / SUB).has_point(pf):
			return i
	return -1


## Tamanho (em tiles, decimal) da caixa que envolve o móvel girado em `rot` graus.
static func object_extent(type: String, rot: int) -> Vector2:
	var sz := Vector2(Catalog.OBJECTS[type]["size"])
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
		objs.append({"type": o["type"], "x": o["pos"].x, "y": o["pos"].y, "rot": o["rot"]})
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
				objects.append({"type": o["type"], "pos": pos, "rot": rot})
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
