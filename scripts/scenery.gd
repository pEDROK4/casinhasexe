class_name Scenery
extends RefCounted
## Cenário em volta do terreno (rua, calçadas, casas, quintais, árvores): só decoração.
## É gerado uma vez com semente fixa e usado pelo 3D (view3d.gd) e pelo 2D (scenery_view.gd),
## para os dois mostrarem exatamente a mesma vizinhança.
## Coordenadas em tiles: x = coluna, y = linha (no 3D o y vira z).
## A rua passa pela FRENTE do terreno (a borda de baixo no 2D).
## Cada casa tem o próprio lote: estilo, cor, cerca, grama, garagem, piscina... tudo sorteado.

const SIDEWALK_W := 1.6
const ROAD_W := 5.0
const GRASS_OUT := Color("7fb468")
const ROAD_COL := Color("3b3e45")
const SIDEWALK_COL := Color("cfc9bd")
const LINE_COL := Color("e8d56a")
const CHIMNEY_COL := Color("9a5a48")
const CAR_COLORS := ["c0392b", "2e86c1", "27ae60", "f1c40f", "8e44ad", "ecf0f1", "e67e22", "2b2b2e", "9aa3ad"]
const WALL_COLORS := ["e8dcc4", "cfe0e8", "f0cfd0", "f1e4a8", "d8d8d2", "c9dfc4", "e6c9a8", "f4f1ea", "b7c9d9", "e8b894"]
const ROOF_COLORS := ["a8473a", "6b5545", "4f5560", "8a5a2b", "7a3b2a", "3d5a6b", "5a6b3d"]
const DOOR_COLORS := ["8a5a2b", "2e4a6b", "7a2b2b", "3d6b4a", "f2efe9", "2b2b2e"]
const LAWN_COLORS := ["86bb6d", "79ad62", "8fc274", "9cb86a", "6ea85c", "82b26a"]
const ROOF_OVERHANG := 0.5
## Estilos de casa: térrea com cumeeira para os lados ou para a frente, sobrado,
## moderna (laje reta) e chalé (telhado bem inclinado).
const STYLES := ["gable", "gable_x", "sobrado", "moderna", "chale"]
const FENCES := ["", "picket", "wood", "hedge", "wall"]
const LOT_W := 12.4 # tamanho do lote de cada vizinho (em tiles)
const LOT_D := 11.4
const FRONT_YARD := 2.6 # distância da frente da casa até a frente do lote

static var _cache := {}


## Tudo o que existe em volta de um terreno cols x rows. Sempre o mesmo resultado.
## O bairro é uma grade de ruas: a rua principal passa na frente do terreno, outras correm
## paralelas atrás e do outro lado, e ruas transversais cortam os quarteirões. Em cada
## quarteirão as casas ficam de frente para a rua, costas com costas, como num bairro de verdade.
static func generate(cols: int, rows: int) -> Dictionary:
	var key := Vector2i(cols, rows)
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var rows_f := float(rows)
	var cx := cols / 2.0
	var sw := SIDEWALK_W
	var road_z := rows_f + sw
	var far_z := road_z + ROAD_W
	var depth := 2.0 * LOT_D + 2.0 * sw # quarteirão com duas fileiras de casas
	var top := -5.0                      # borda de cima do quarteirão do terreno
	# ruas horizontais (z da borda de cima de cada uma) e verticais (x da borda esquerda)
	var hz: Array = [top - ROAD_W - depth - ROAD_W, top - ROAD_W, road_z, far_z + depth]
	var side := cols / 2.0 + 3.0 + 2.0 * LOT_W + sw # meio-quarteirão do terreno
	var bw := 5.0 * LOT_W + 2.0 * sw
	var vx: Array = [cx - side - ROAD_W - bw - ROAD_W, cx - side - ROAD_W, cx + side, cx + side + ROAD_W + bw]
	var out := {"cx": cx, "road_z": road_z, "far_z": far_z, "hroads": hz, "vroads": vx,
		"blocks": [], "street_trees": [], "posts": [], "houses": [], "trees": [], "park": Rect2(),
		"park_items": [], "crosswalks": []}
	# faixas de quarteirão: [início, fim, modo] (modo = de que lado(s) ficam as casas)
	var zs: Array = [[hz[0] - LOT_D - sw, hz[0], "south"]]
	for k in hz.size() - 1:
		zs.append([hz[k] + ROAD_W, hz[k + 1], "both"])
	zs.append([hz[-1] + ROAD_W, hz[-1] + ROAD_W + LOT_D + sw, "north"])
	var xs: Array = [[vx[0] - 2.0 * LOT_W - 2.0 * sw, vx[0]]]
	for k in vx.size() - 1:
		xs.append([vx[k] + ROAD_W, vx[k + 1]])
	xs.append([vx[-1] + ROAD_W, vx[-1] + ROAD_W + 2.0 * LOT_W + 2.0 * sw])
	var terrain := Rect2(-3.0, top, cols + 6.0, road_z - top)
	for zi in zs.size():
		for xi in xs.size():
			var r := Rect2(xs[xi][0], zs[zi][0], xs[xi][1] - xs[xi][0], zs[zi][1] - zs[zi][0])
			out["blocks"].append(r)
			if zi == 3 and xi == 3: # a praça: do outro lado da rua, à direita do terreno
				out["park"] = r
				_park(r, rng, out)
			else:
				_fill_block(r, zs[zi][2], terrain if r.encloses(terrain) else Rect2(), rng, out)
			_block_edge(r, terrain, rng, out)
	# faixas de pedestres nos cruzamentos da rua principal
	for x in vx:
		for e in [x - 1.6, x + ROAD_W + 0.2]:
			out["crosswalks"].append(Rect2(e, road_z, 1.4, ROAD_W))
	# árvores soltas no campo, fora do bairro
	var town := Rect2(xs[0][0], zs[0][0], xs[-1][1] - xs[0][0], zs[-1][1] - zs[0][0])
	for k in 140:
		var p := Vector2(cx + rng.randf_range(-170.0, 170.0), rng.randf_range(town.position.y - 60.0, town.end.y + 60.0))
		if town.grow(2.0).has_point(p):
			continue
		var tree := rng.randf() < 0.8
		out["trees"].append({"type": "arvore" if tree else "arbusto", "pos": p, "yaw": rng.randf() * TAU, "scale": rng.randf_range(0.8, 1.5)})
	_cache[key] = out
	return out


## Divide o miolo do quarteirão (sem a calçada) em lotes. mode: "both" = duas fileiras
## costas com costas; "south"/"north" = uma fileira virada para esse lado. `skip` = área
## sem casas (o terreno do jogador).
static func _fill_block(r: Rect2, mode: String, skip: Rect2, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var inner := r.grow(-SIDEWALK_W)
	var row_list: Array = [0, 1] if mode == "both" else ([1] if mode == "south" else [0])
	var ld := inner.size.y / row_list.size()
	# pedaços em x que sobram fora da área pulada
	var segs: Array = [[inner.position.x, inner.end.x]]
	if skip.size != Vector2.ZERO:
		segs = [[inner.position.x, skip.position.x], [skip.end.x, inner.end.x]]
	for ri in row_list.size():
		var row: int = row_list[ri] # 0 = de frente para a rua de cima, 1 = para a de baixo
		var cz := inner.position.y + ld * (ri + 0.5)
		var yaw := PI if row == 0 else 0.0
		for sg in segs:
			var span: float = sg[1] - sg[0]
			if span < LOT_W * 0.8:
				continue
			var n := maxi(1, floori(span / LOT_W))
			var lw := span / n
			for i in n:
				var c := Vector2(sg[0] + lw * (i + 0.5), cz)
				var h := _house(c, yaw, rng, lw, ld)
				# cercas: frente, um lado, o outro lado só na ponta, fundo só numa das fileiras
				var last := (i == n - 1) if row == 1 else (i == 0)
				h["fence_sides"] = [true, true, last, row == 1 or mode != "both"]
				out["houses"].append(h)


## Calçada do quarteirão: árvores do lado das casas e postes na beira da rua.
static func _block_edge(r: Rect2, terrain: Rect2, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var sw := SIDEWALK_W
	var front_of_lot := Rect2(terrain.position.x - 1.0, terrain.end.y - sw - 0.5, terrain.size.x + 2.0, sw + 1.0)
	for horiz in [true, false]:
		var length := r.size.x if horiz else r.size.y
		var n := int(length / 9.0)
		for k in n:
			var t := (k + 0.5) / n * length
			for e in [0, 1]:
				var tp: Vector2
				var pp: Vector2
				if horiz:
					var z0 := r.position.y if e == 0 else r.end.y
					var dz := 1.0 if e == 0 else -1.0
					tp = Vector2(r.position.x + t, z0 + dz * (sw - 0.45))
					pp = Vector2(r.position.x + t + 4.5, z0 + dz * 0.35)
				else:
					var x0 := r.position.x if e == 0 else r.end.x
					var dx := 1.0 if e == 0 else -1.0
					tp = Vector2(x0 + dx * (sw - 0.45), r.position.y + t)
					pp = Vector2(x0 + dx * 0.35, r.position.y + t + 4.5)
				if not front_of_lot.has_point(tp) and r.grow(-0.2).has_point(tp) and rng.randf() < 0.85:
					out["street_trees"].append(tp)
				if k % 2 == 0 and r.has_point(pp):
					out["posts"].append(pp)


## Praça: grama, caminhos em cruz, chafariz no meio, árvores, bancos e parquinho.
static func _park(r: Rect2, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var c := r.get_center()
	var items: Array = out["park_items"]
	items.append({"type": "fonte", "pos": c, "yaw": 0.0, "scale": 1.6})
	for sx in [-1, 1]:
		items.append({"type": "banco_jardim", "pos": c + Vector2(sx * 5.0, 2.6), "yaw": PI, "scale": 1.0})
		items.append({"type": "banco_jardim", "pos": c + Vector2(sx * 5.0, -2.6), "yaw": 0.0, "scale": 1.0})
	items.append({"type": "balanco", "pos": c + Vector2(r.size.x * 0.28, -r.size.y * 0.25), "yaw": 0.0, "scale": 1.0})
	items.append({"type": "escorregador", "pos": c + Vector2(r.size.x * 0.36, r.size.y * 0.22), "yaw": PI / 2.0, "scale": 1.0})
	items.append({"type": "gol", "pos": c + Vector2(-r.size.x * 0.4, 0), "yaw": PI / 2.0, "scale": 1.0})
	for k in 26:
		var p := Vector2(rng.randf_range(r.position.x + 3.0, r.end.x - 3.0), rng.randf_range(r.position.y + 3.0, r.end.y - 3.0))
		if absf(p.x - c.x) < 2.5 or absf(p.y - c.y) < 2.5 or p.distance_to(c) < 6.0:
			continue # deixa os caminhos e o chafariz livres
		if absf(p.x - (c.x + r.size.x * 0.32)) < 5.0 or absf(p.x - (c.x - r.size.x * 0.4)) < 3.0:
			continue # parquinho e campinho
		var t: String = ["arvore", "arvore", "arvore", "arbusto", "coqueiro", "laranjeira"][rng.randi() % 6]
		items.append({"type": t, "pos": p, "yaw": rng.randf() * TAU, "scale": rng.randf_range(0.8, 1.2)})


static func _pick(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi() % list.size()]


## Um lote de vizinho. Tudo em coordenadas LOCAIS do lote: origem no centro, a frente
## (rua) no lado +y. `yaw` gira o lote inteiro (3D: em torno de Y).
static func _house(pos: Vector2, yaw: float, rng: RandomNumberGenerator, lw: float, ld: float) -> Dictionary:
	var style: String = _pick(rng, STYLES) if rng.randf() > 0.06 else "" # "" = terreno vazio à venda
	var w := rng.randf_range(6.5, 8.5)
	var d := rng.randf_range(5.0, 6.2)
	if style == "chale":
		w = rng.randf_range(5.5, 6.5)
	var h := {"pos": pos, "yaw": yaw, "style": style, "w": w, "d": d, "lw": lw, "ld": ld,
		"floors": 2 if style == "sobrado" else 1,
		"wall": Color(_pick(rng, WALL_COLORS)), "roof": Color(_pick(rng, ROOF_COLORS)),
		"door": Color(_pick(rng, DOOR_COLORS)), "trim": Color(_pick(rng, ["f2efe9", "f2efe9", "2b2b2e", "6b4a2b"])),
		"lawn": Color(_pick(rng, LAWN_COLORS)), "fence": _pick(rng, FENCES),
		"chimney": (1 if rng.randf() < 0.5 else -1) if style != "moderna" and rng.randf() < 0.6 else 0,
		"smoke": rng.randf() < 0.45,
		"porch": style in ["gable", "gable_x", "sobrado"] and rng.randf() < 0.5,
		"garage": rng.randf() < 0.4,
		"lit": rng.randi(), # semente: quais janelas acendem à noite
	}
	# a casa fica um pouco para trás no lote (quintal da frente); garagem ao lado
	var hx := 0.0
	if h["garage"]:
		hx = -1.5 if rng.randf() < 0.5 else 1.5
		w = minf(w, 7.0)
		h["w"] = w
	h["hpos"] = Vector2(hx, ld / 2.0 - FRONT_YARD - d / 2.0)
	var gx: float = hx + (w / 2.0 + 1.6) * (1.0 if hx < 0.0 else -1.0)
	h["gpos"] = Vector2(gx, ld / 2.0 - FRONT_YARD - 1.6) # garagem 3,2 x 3,2
	# entrada: calçadinha até a porta ou entrada de carro até a garagem
	h["drive"] = gx if h["garage"] else INF
	h["car"] = Color(_pick(rng, CAR_COLORS)) if h["garage"] and rng.randf() < 0.6 else Color(0, 0, 0, 0)
	h["car_model"] = _pick(rng, ["carro", "hatch", "suv", "picape", "carro_antigo", "esportivo"])
	# quintal de trás: piscina, cama elástica, horta ou nada
	var back_z := -ld / 2.0 + 1.6
	h["pool"] = Vector2(rng.randf_range(-2.0, 2.0), back_z) if rng.randf() < 0.22 else Vector2.INF
	h["trampoline"] = Vector2(rng.randf_range(-2.5, 2.5), back_z) if h["pool"] == Vector2.INF and rng.randf() < 0.2 else Vector2.INF
	# árvores e canteiros do lote
	var deco: Array = []
	for k in rng.randi_range(1, 4):
		var side := -1.0 if k % 2 == 0 else 1.0
		var p := Vector2(side * rng.randf_range(lw / 2.0 - 1.8, lw / 2.0 - 0.9), rng.randf_range(-ld / 2.0 + 1.2, ld / 2.0 - 1.0))
		var t: String = _pick(rng, ["arvore", "arvore", "arbusto", "macieira", "laranjeira", "coqueiro"])
		deco.append({"type": t, "pos": p, "yaw": rng.randf() * TAU, "scale": rng.randf_range(0.6, 0.9) if t != "arbusto" else rng.randf_range(0.8, 1.2)})
	if rng.randf() < 0.6: # canteiro de flores na frente
		deco.append({"type": "flores", "pos": Vector2(hx + (1.5 if rng.randf() < 0.5 else -1.5), ld / 2.0 - FRONT_YARD + 0.6),
			"color": Color(_pick(rng, ["e57373", "f48fb1", "fdd835", "ba68c8", "ffffff", "ff8a65"]))})
	if rng.randf() < 0.7:
		deco.append({"type": "caixa_correio", "pos": Vector2(hx + 1.0, ld / 2.0 - 0.5), "yaw": 0.0, "scale": 0.8})
	if rng.randf() < 0.25:
		deco.append({"type": _pick(rng, ["gnomo", "flamingo_jardim"]), "pos": Vector2(hx - 1.2, ld / 2.0 - 1.6), "yaw": 0.0, "scale": 1.2})
	h["deco"] = deco
	if style == "": # terreno vazio: só grama, mato e a placa de "vende-se"
		h["deco"] = deco.filter(func(dc): return dc["type"] in ["arvore", "arbusto"])
		h["garage"] = false
		h["pool"] = Vector2.INF
		h["trampoline"] = Vector2.INF
		h["fence"] = ""
	return h


## Ponto do lote (local) em coordenadas do mundo (2D: x, y = linha).
static func to_world(h: Dictionary, local: Vector2) -> Vector2:
	return h["pos"] + local.rotated(-float(h["yaw"])) # mesmo giro do 3D (Basis em torno de Y)
