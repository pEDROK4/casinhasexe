class_name RoomKit
extends RefCounted
## Cômodos prontos: um cômodo inteiro (paredes, pisos, pinturas e móveis) guardado para usar
## de novo, em qualquer casa. Os do jogador ficam em Documentos/Construtor de Casas/Cômodos;
## alguns já vêm com o jogo (ver _builtin).
##
## Um kit é um dicionário que vai direto para o JSON, com tudo contado a partir do canto dele:
## {w, h, cells: [[x, y]], floors: [[x, y, piso]], tris: [[x, y, [4 pisos]]], plat: [[x, y, altura]],
##  ceils: [[x, y, teto]] (ver BuildData.ceils), edges: [{x, y, z, id, hi, off, paint, low, trims}] (os três últimos: um valor por lado),
##  objects: [{type, cx, cy (centro, em tiles), rot, v, dy, ...extras}]}

const BUILTIN := [["pronto:quarto", "Quarto"], ["pronto:banheiro", "Banheiro"], ["pronto:cozinha", "Cozinha"], ["pronto:sala", "Sala"]]

static var _cache := {}


# ---------- Arquivos ----------

static func dir() -> String:
	var d := SaveMenu.save_dir().path_join("Cômodos")
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)
	return d


static func path_for(name: String) -> String:
	return dir().path_join(SaveMenu.path_for(name).get_file())


## Todos: [[id, nome]], os do jogador primeiro.
static func list() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir()):
		if f.get_extension().to_lower() == "json":
			out.append(["meu:" + f.get_basename(), f.get_basename()])
	out.append_array(BUILTIN)
	return out


static func is_mine(id: String) -> bool:
	return id.begins_with("meu:")


## {} se não existe ou está danificado.
static func fetch(id: String) -> Dictionary:
	if not _cache.has(id):
		if is_mine(id):
			var p := dir().path_join(id.substr(4) + ".json")
			_cache[id] = clean(JSON.parse_string(FileAccess.get_file_as_string(p))) if FileAccess.file_exists(p) else {}
		else:
			_cache[id] = _builtin(id)
	return _cache[id]


static func store(name: String, kit: Dictionary) -> String:
	var path := path_for(name)
	if not HouseFiles.write(path, JSON.stringify(kit), false):
		return ""
	var id := "meu:" + path.get_file().get_basename()
	_cache.erase(id)
	return id


static func delete(id: String) -> void:
	if is_mine(id):
		DirAccess.remove_absolute(dir().path_join(id.substr(4) + ".json"))
		_cache.erase(id)


## Confere um kit lido do disco: fica só o que o jogo sabe usar.
static func clean(src: Variant) -> Dictionary:
	if typeof(src) != TYPE_DICTIONARY:
		return {}
	var n := func(v: Variant) -> int: return int(BuildData._num(v))
	var out := {"w": n.call(src.get("w")), "h": n.call(src.get("h")), "cells": [], "floors": [], "tris": [], "plat": [], "ceils": [], "edges": [], "objects": []}
	if out["w"] < 1 or out["h"] < 1 or out["w"] > BuildData.LOT_MAX or out["h"] > BuildData.LOT_MAX:
		return {}
	var rows := func(key: String, size: int) -> Array:
		var l = src.get(key, [])
		return l.filter(func(r): return typeof(r) == TYPE_ARRAY and r.size() == size and BuildData._is_num(r[0]) and BuildData._is_num(r[1]) \
			and r[0] >= 0 and r[1] >= 0 and r[0] < out["w"] and r[1] < out["h"]) if typeof(l) == TYPE_ARRAY else []
	for r in rows.call("cells", 2):
		out["cells"].append([int(r[0]), int(r[1])])
	for r in rows.call("floors", 3):
		if Catalog.FLOORS.has(str(r[2])):
			out["floors"].append([int(r[0]), int(r[1]), str(r[2])])
	for r in rows.call("tris", 3):
		if typeof(r[2]) == TYPE_ARRAY and r[2].size() == 4:
			out["tris"].append([int(r[0]), int(r[1]), r[2].map(func(f): return str(f) if Catalog.FLOORS.has(str(f)) else "")])
	for r in rows.call("plat", 3):
		out["plat"].append([int(r[0]), int(r[1]), clampf(BuildData._num(r[2]), 0.0, BuildData.PLAT_MAX)])
	for r in rows.call("ceils", 3):
		var ids := str(r[2]).split("|")
		if ids.size() in [1, 4] and Array(ids).all(func(id): return Catalog.CEILINGS.has(id)):
			out["ceils"].append([int(r[0]), int(r[1]), str(r[2])])
	for e in src.get("edges", []) if typeof(src.get("edges")) == TYPE_ARRAY else []:
		if typeof(e) != TYPE_DICTIONARY or not Catalog.WALLS.has(Catalog.wall_base(str(e.get("id", "")))):
			continue
		var d := {"x": n.call(e.get("x")), "y": n.call(e.get("y")), "z": clampi(n.call(e.get("z")), 0, 3), "id": str(e["id"]),
			"hi": clampi(int(BuildData._num(e.get("hi"), 1.0)), 0, BuildData.WALL_HEIGHTS.size() - 1), "off": BuildData.clamp_woff(BuildData._num(e.get("off")))}
		for k in ["paint", "low"]:
			var pair = e.get(k)
			d[k] = pair.map(func(p): return str(p) if Catalog.PAINTS.has(str(p)) else "") if typeof(pair) == TYPE_ARRAY and pair.size() == 2 else ["", ""]
		var tr = e.get("trims")
		d["trims"] = [{}, {}]
		if typeof(tr) == TYPE_ARRAY and tr.size() == 2:
			for s in 2:
				for t in tr[s] if typeof(tr[s]) == TYPE_DICTIONARY else {}:
					if Catalog.TRIMS.has(t) and Color.html_is_valid(str(tr[s][t])):
						d["trims"][s][t] = str(tr[s][t])
		out["edges"].append(d)
	for o in src.get("objects", []) if typeof(src.get("objects")) == TYPE_ARRAY else []:
		if typeof(o) != TYPE_DICTIONARY or not Catalog.OBJECTS.has(str(o.get("type", ""))) or not BuildData._is_num(o.get("cx")) or not BuildData._is_num(o.get("cy")):
			continue
		var v: int = n.call(o.get("v"))
		var od := {"type": str(o["type"]), "cx": float(o["cx"]), "cy": float(o["cy"]), "rot": posmod(n.call(o.get("rot")), 360),
			"v": v if v >= 0 and v < Catalog.variants(str(o["type"])).size() else 0, "dy": BuildData._num(o.get("dy"))}
		od.merge(BuildData.clean_extra(od["type"], o, od["v"]))
		out["objects"].append(od)
	return {} if out["cells"].is_empty() else out


# ---------- Guardar ----------

## O cômodo fechado em que o ponto `p` está, no andar ativo. {} se não é um cômodo.
static func capture(data: BuildData, p: Vector2) -> Dictionary:
	var tris := data.room_tris(p)
	if tris.is_empty():
		return {}
	var cells := {}
	var box := Rect2i(Vector2i(floori(p.x), floori(p.y)), Vector2i.ONE)
	for t in tris:
		cells[Vector2i(t.x, t.y)] = true
		box = box.merge(Rect2i(t.x, t.y, 1, 1))
	var o := box.position
	var kit := {"w": box.size.x, "h": box.size.y, "cells": [], "floors": [], "tris": [], "plat": [], "ceils": [], "edges": [], "objects": []}
	var edges := {}
	for c in cells:
		var x: int = c.x - o.x
		var y: int = c.y - o.y
		var k := BuildData._ck(c)
		kit["cells"].append([x, y])
		var whole := true
		for t in 4:
			whole = whole and tris.has(Vector3i(c.x, c.y, t))
		if data.tfloors.has(k) or not whole: # célula cortada por uma diagonal: só o lado de dentro
			var four := [0, 1, 2, 3].map(func(t): return data.get_tri_floor(c, t) if tris.has(Vector3i(c.x, c.y, t)) else "")
			kit["tris"].append([x, y, four])
		elif data.get_floor(c) != "":
			kit["floors"].append([x, y, data.get_floor(c)])
		if data.plat.has(k):
			kit["plat"].append([x, y, data.plat[k]])
		if data.ceils.has(k):
			kit["ceils"].append([x, y, data.ceils[k]])
		var around := [Vector3i(c.x, c.y, 0), Vector3i(c.x + 1, c.y, 1), Vector3i(c.x, c.y + 1, 0), Vector3i(c.x, c.y, 1)]
		for t in 4:
			if tris.has(Vector3i(c.x, c.y, t)):
				edges[around[t]] = true
		edges[Vector3i(c.x, c.y, 2)] = true
		edges[Vector3i(c.x, c.y, 3)] = true
	for e: Vector3i in edges:
		var id := data.get_wall_edge(e)
		if id == "":
			continue
		kit["edges"].append({"x": e.x - o.x, "y": e.y - o.y, "z": e.z, "id": id, "hi": data.wall_h_index(e), "off": data.window_offset(e),
			"paint": [data.get_paint(e, 0), data.get_paint(e, 1)], "low": [data.get_paint_low(e, 0), data.get_paint_low(e, 1)],
			"trims": [data.get_trims(e, 0).duplicate(), data.get_trims(e, 1).duplicate()]})
	for ob in data.objects:
		if Catalog.OBJECTS[ob["type"]].get("stairs", false):
			continue # a escada depende do andar de cima
		var r := BuildData.object_rect(ob["type"], ob["pos"], ob["rot"])
		var m := (Vector2(r.position) + Vector2(r.size) / 2.0) / BuildData.SUB
		if not tris.has(Vector3i(floori(m.x), floori(m.y), BuildData.tri_at(m))):
			continue
		var od := {"type": ob["type"], "cx": m.x - o.x, "cy": m.y - o.y, "rot": ob["rot"], "v": int(ob.get("var", 0)), "dy": float(ob.get("dy", 0.0))}
		od.merge(BuildData.extra_of(ob))
		kit["objects"].append(od)
	return kit


# ---------- Girar ----------

## O kit girado `k` quartos de volta no sentido horário (como a tecla R nos móveis).
static func turned(kit: Dictionary, k: int) -> Dictionary:
	for i in posmod(k, 4):
		kit = _turn(kit)
	return kit


static func _turn(kit: Dictionary) -> Dictionary:
	var h: int = kit["h"]
	var out := {"w": h, "h": kit["w"], "cells": [], "floors": [], "tris": [], "plat": [], "ceils": [], "edges": [], "objects": []}
	for c in kit["cells"]:
		out["cells"].append([h - 1 - c[1], c[0]])
	for key in ["floors", "plat"]:
		for c in kit[key]:
			out[key].append([h - 1 - c[1], c[0], c[2]])
	for c in kit["tris"]: # o triângulo de cima vira o da direita, e assim por diante
		out["tris"].append([h - 1 - c[1], c[0], [c[2][3], c[2][0], c[2][1], c[2][2]]])
	for c in kit.get("ceils", []):
		var f: PackedStringArray = c[2].split("|")
		out["ceils"].append([h - 1 - c[1], c[0], c[2] if f.size() == 1 else "|".join(PackedStringArray([f[3], f[0], f[1], f[2]]))])
	for e in kit["edges"]:
		var old := Vector3i(e["x"], e["y"], e["z"])
		var new: Vector3i = [Vector3i(h - old.y, old.x, 1), Vector3i(h - 1 - old.y, old.x, 0),
			Vector3i(h - 1 - old.y, old.x, 3), Vector3i(h - 1 - old.y, old.x, 2)][old.z]
		var d: Dictionary = e.duplicate()
		d["x"] = new.x
		d["y"] = new.y
		d["z"] = new.z
		var p := _side_point(old, 0)
		if BuildData.side_of(new, Vector2(h - p.y, p.x)) == 1: # o lado 0 de antes agora é o 1
			for k in ["paint", "low", "trims"]:
				d[k] = [e[k][1], e[k][0]]
		out["edges"].append(d)
	for ob in kit["objects"]:
		var d: Dictionary = ob.duplicate()
		d["cx"] = h - ob["cy"]
		d["cy"] = ob["cx"]
		d["rot"] = posmod(int(ob["rot"]) + 90, 360)
		out["objects"].append(d)
	return out


## Um ponto do lado `side` da parede.
static func _side_point(e: Vector3i, side: int) -> Vector2:
	var s := 0.2 if side == 1 else -0.2
	match e.z:
		0: return Vector2(e.x + 0.5, e.y + s)
		1: return Vector2(e.x + s, e.y + 0.5)
		2: return Vector2(e.x + 0.5 - s, e.y + 0.5 + s)
	return Vector2(e.x + 0.5 + s, e.y + 0.5 + s)


# ---------- Colocar ----------

static func _pos_of(ob: Dictionary, at: Vector2i) -> Vector2i:
	var sz := Vector2(BuildData.object_rect(ob["type"], Vector2i.ZERO, ob["rot"]).size)
	return Vector2i(((Vector2(ob["cx"], ob["cy"]) + Vector2(at)) * BuildData.SUB - sz / 2.0).round())


## Por que o kit não cabe com o canto em `at` ("" = cabe).
static func error(data: BuildData, kit: Dictionary, at: Vector2i) -> String:
	if at.x < 0 or at.y < 0 or at.x + kit["w"] > data.cols or at.y + kit["h"] > data.rows:
		return "O cômodo não cabe aqui: passa da borda do terreno."
	var mine := {}
	for c in kit["cells"]:
		mine[Vector2i(c[0], c[1]) + at] = true
	var holes := data.stair_cells(data.level - 1)
	for c in mine:
		if data.is_wet(c):
			return "Tem água nesse lugar."
		if holes.has(c):
			return "A escada do andar de baixo chega aí."
	for o in data.objects:
		for c in data._cells_in(BuildData.hit_rect(o["type"], o["pos"], o["rot"])):
			if mine.has(c):
				return "Tem móvel nesse lugar: o cômodo precisa de espaço livre."
	var walls := {}
	for e in kit["edges"]:
		walls[Vector3i(e["x"] + at.x, e["y"] + at.y, e["z"])] = true
	for c: Vector2i in mine: # paredes que já existem no meio dele
		for e in [Vector3i(c.x, c.y, 0), Vector3i(c.x, c.y, 1), Vector3i(c.x, c.y, 2), Vector3i(c.x, c.y, 3)]:
			var inner: bool = e.z >= 2 or mine.has(c - (Vector2i(0, 1) if e.z == 0 else Vector2i(1, 0)))
			if inner and not walls.has(e) and data.get_wall_edge(e) != "":
				return "Tem parede no meio desse lugar."
	var busy := data.blocked_edges()
	for e in walls:
		if data.get_wall_edge(e) == "" and busy.has(e):
			return "A parede do cômodo passaria por um móvel."
	return ""


## Constrói o kit no andar ativo, com o canto em `at`. Retorna quantos móveis não couberam.
static func stamp(data: BuildData, kit: Dictionary, at: Vector2i) -> int:
	var by_floor := {}
	for f in kit["floors"]:
		if not by_floor.has(f[2]):
			by_floor[f[2]] = []
		by_floor[f[2]].append(Vector2i(f[0], f[1]) + at)
	for id in by_floor:
		data.set_floor_cells(by_floor[id], id)
	for f in kit["tris"]:
		for t in 4:
			if f[2][t] != "":
				data.set_floor_tris({Vector3i(f[0] + at.x, f[1] + at.y, t): true}, f[2][t])
	for p in kit["plat"]:
		data.set_plat(Rect2i(Vector2i(p[0], p[1]) + at, Vector2i.ONE), p[2])
	for c in kit.get("ceils", []):
		var f: PackedStringArray = c[2].split("|")
		for t in 4:
			data.set_ceil_tris({Vector3i(c[0] + at.x, c[1] + at.y, t): true}, f[t] if f.size() == 4 else f[0])
	var keep := [data.build_h, data.build_woff]
	for e in kit["edges"]:
		var w := Vector3i(e["x"] + at.x, e["y"] + at.y, e["z"])
		var cur := data.get_wall_edge(w)
		var shared := cur != ""
		# parede que já estava lá: uma porta ou janela dela não vira parede lisa
		if not (shared and BuildData.uses_height(cur) and Catalog.wall_base(cur) != "wall" and Catalog.wall_base(e["id"]) == "wall"):
			data.build_h = e["hi"]
			data.build_woff = e["off"]
			data.set_wall_edge(w, e["id"])
		for s in 2:
			var ins := _side_point(Vector3i(e["x"], e["y"], e["z"]), s)
			if shared and not [floori(ins.x), floori(ins.y)] in kit["cells"]:
				continue # o lado de fora de uma parede que já existia é do vizinho
			data.set_paints([[w, s]], e["paint"][s], "top")
			data.set_paints([[w, s]], e["low"][s], "bottom")
			for t in e["trims"][s]:
				data.set_trims([[w, s]], t, e["trims"][s][t])
	data.build_h = keep[0]
	data.build_woff = keep[1]
	var lost := 0
	for layer in [["rug", "floor"], ["surface"], ["wall"], ["ceiling"]]: # a mesa antes do que vai em cima dela
		for ob in kit["objects"]:
			if not Catalog.mount(ob["type"]) in layer:
				continue
			var pos := _pos_of(ob, at)
			if data.place_object(ob["type"], pos, ob["rot"], ob["v"], ob["dy"], BuildData.extra_of(ob)):
				continue
			# já estava sobreposto no original (colocado com Alt): continua assim
			data.ignore_collisions = true
			if not data.place_object(ob["type"], pos, ob["rot"], ob["v"], ob["dy"], BuildData.extra_of(ob)):
				lost += 1
			data.ignore_collisions = false
	return lost


# ---------- Os que vêm com o jogo ----------

## Monta o cômodo num terreno de rascunho e guarda como qualquer outro.
static func _builtin(id: String) -> Dictionary:
	var d := sample(id)
	return capture(d, Vector2(1.5, 1.25)) if d != null else {}


## [largura, altura, piso, pintura, aberturas [x, y, z, tipo], móveis [tipo, x, y, giro]] (em tiles).
const SAMPLES := {
	"pronto:quarto": [5, 4, "madeira", "tinta:3", [[3, 4, 0, "door"], [5, 1, 1, "window"], [5, 2, 1, "window"]],
		[["tapete", 1, 1, 0], ["cama_casal", 2, 0, 0], ["criado", 1, 0, 0], ["criado", 4, 0, 0], ["guarda_roupa", 0, 3, 180],
		["abajur", 1.25, 0.25, 0], ["abajur", 4.25, 0.25, 0], ["quadro", 2.5, 0, 0]]],
	"pronto:banheiro": [3, 3, "azulejo", "azulejo_p", [[1, 3, 0, "door"], [0, 1, 1, "window_slim"]],
		[["box", 0, 0, 0], ["vaso", 1, 0, 0], ["pia_banheiro", 2, 0, 0], ["espelho", 2.25, 0, 0], ["tapete_banheiro", 1, 1.25, 0],
		["cesto_roupa", 0.1875, 2.3125, 0], ["toalheiro", 2.75, 1.25, 90]]],
	"pronto:cozinha": [5, 4, "porcelanato", "tinta", [[5, 1, 1, "door"], [1, 0, 0, "window"], [2, 0, 0, "window"]],
		[["geladeira", 0, 0, 0], ["pia", 1, 0, 0], ["fogao", 3, 0, 0], ["armario", 4, 0, 0], ["mesa", 1, 2, 0],
		["cadeira", 0, 2, 270], ["cadeira", 0, 3, 270], ["cadeira", 3, 2, 90], ["cadeira", 3, 3, 90], ["fruteira", 1.75, 2.75, 0]]],
	"pronto:sala": [6, 5, "taco", "tinta:3", [[5, 5, 0, "door"], [6, 2, 1, "window"], [6, 3, 1, "window"]],
		[["tapete", 1.5, 1.5, 0], ["rack", 2, 0, 0], ["tv_mesa", 2.5, 0.25, 0], ["mesa_centro", 2, 2, 0], ["sofa", 2, 4, 180],
		["poltrona", 0, 2, 270], ["estante", 4, 0, 0], ["planta", 0, 0, 0], ["luminaria", 4, 4, 0]]],
}


static func sample(id: String) -> BuildData:
	if not SAMPLES.has(id):
		return null
	var s: Array = SAMPLES[id]
	var d := BuildData.new(s[0], s[1])
	d.set_floor_cells(d._rect_cells(Rect2i(0, 0, s[0], s[1])), s[2])
	for x in s[0]:
		d.set_wall_edge(Vector3i(x, 0, 0), "wall")
		d.set_wall_edge(Vector3i(x, s[1], 0), "wall")
	for y in s[1]:
		d.set_wall_edge(Vector3i(0, y, 1), "wall")
		d.set_wall_edge(Vector3i(s[0], y, 1), "wall")
	for a in s[4]:
		d.set_wall_edge(Vector3i(a[0], a[1], a[2]), a[3])
	d.set_paints(d.room_faces(Vector2i(1, 1)), s[3])
	for o in s[5]:
		d.place_object(o[0], Vector2i(roundi(o[1] * BuildData.SUB), roundi(o[2] * BuildData.SUB)), o[3])
	return d
