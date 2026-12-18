class_name ScenarioScenery
extends RefCounted
## Entorno dos cenários prontos (Scenarios): tudo fica FORA do terreno, que é sempre plano.
## Cada cenário é uma função que monta um dicionário; o 3D (view3d.gd) só desenha:
##   ground      cor do chão em volta
##   patches     manchas de chão {pos, size, yaw, color, y} (trilhas, areia, neve...)
##   water       espelhos d'água {pos, size, yaw, color, y}
##   decor       itens do catálogo {type, pos, yaw, scale, y}
##   hills       morros {pos, size, yaw, tone} e hill_color
##   live        elemento vivo {kind, pos: Vector3, size: Vector3} (folhas, pétalas, vagalumes...)
##   blots       manchas irregulares no chão {pos, r: Vector2, yaw, color, y} (folhas caídas, musgo,
##               terra batida); folhinhas soltas são blots bem pequenos. Viram uma malha só.
##   smoke       pontos de onde sai fumaça (chaminés)
##   bounds      até onde o centro da câmera pode ir
## Coordenadas em tiles, como no bairro: x = coluna, y = linha (no 3D vira z). Semente fixa:
## o mesmo cenário sai sempre igual.

const BUILDERS := ["clareira"]

static var _cache := {}


static func has(id: String) -> bool:
	return id in BUILDERS


static func generate(id: String, cols: int, rows: int) -> Dictionary:
	var key := "%s/%d/%d" % [id, cols, rows]
	if _cache.has(key):
		return _cache[key]
	var out := {"ground": Color("7fb468"), "patches": [], "water": [], "decor": [], "hills": [], "hill_color": Color("6fa35a"),
		"live": [], "blots": [], "smoke": [], "bounds": Rect2(0, 0, cols, rows).grow(22.0)}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var lot := Rect2(0, 0, cols, rows)
	match id:
		"clareira":
			_clareira(out, rng, lot)
	_cache[key] = out
	return out


# ---------- peças comuns ----------

static func _add(out: Dictionary, type: String, p: Vector2, yaw: float, scale := 1.0, y := 0.0) -> void:
	out["decor"].append({"type": type, "pos": p, "yaw": yaw, "scale": scale, "y": y})


static func _free(p: Vector2, avoid: Array, pad := 0.0) -> bool:
	for r: Rect2 in avoid:
		if r.grow(pad).has_point(p):
			return false
	return true


## Mata em volta do terreno, de `gap` até `gap + width` tiles dele: rala perto, fechada longe.
## types = [[tipo, peso, escala mínima, máxima], ...]
static func trees_around(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, gap: float, width: float, types: Array,
		per_tile := 1.0 / 12.0, avoid: Array = []) -> void:
	var inner := lot.grow(gap)
	var outer := lot.grow(gap + width)
	var n := int((outer.get_area() - inner.get_area()) * per_tile)
	var total := 0.0
	for t in types:
		total += t[1]
	for k in n:
		var p := Vector2(rng.randf_range(outer.position.x, outer.end.x), rng.randf_range(outer.position.y, outer.end.y))
		if inner.has_point(p) or not _free(p, avoid):
			continue
		var depth := minf(minf(p.x - inner.position.x, inner.end.x - p.x), minf(p.y - inner.position.y, inner.end.y - p.y))
		var into := clampf(-depth / width, 0.0, 1.0)
		if rng.randf() > 0.2 + into * 0.8:
			continue
		var pick := rng.randf() * total
		for t in types:
			pick -= t[1]
			if pick <= 0.0:
				_add(out, t[0], p, rng.randf() * TAU, rng.randf_range(t[2], t[3]) * (1.0 + into * 0.3))
				break


## Coisas soltas numa faixa em volta do terreno (de gap0 a gap1): pedras, cogumelos, tocos...
static func scatter(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, gap0: float, gap1: float, n: int, types: Array, avoid: Array = []) -> void:
	var inner := lot.grow(gap0)
	var outer := lot.grow(gap1)
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 30:
		tries += 1
		var p := Vector2(rng.randf_range(outer.position.x, outer.end.x), rng.randf_range(outer.position.y, outer.end.y))
		if inner.has_point(p) or not _free(p, avoid):
			continue
		var t: Array = types[rng.randi() % types.size()]
		_add(out, t[0], p, rng.randf() * TAU, rng.randf_range(t[1], t[2]))
		placed += 1


## Riacho raso por uma linha de pontos: espelho d'água em pedaços, seixos e juncos nas margens.
## Devolve os retângulos ocupados (para as árvores não nascerem dentro).
static func stream(out: Dictionary, rng: RandomNumberGenerator, pts: Array, w: float, color := Color("5fa8d8")) -> Array:
	var used: Array = []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := b - a
		var mid := (a + b) / 2.0
		var yaw := -atan2(d.y, d.x) + PI / 2.0
		out["patches"].append({"pos": mid, "size": Vector2(w + 1.2, d.length() + 1.0), "yaw": yaw, "color": Color("8a7458"), "y": -0.075})
		out["water"].append({"pos": mid, "size": Vector2(w, d.length() + 0.6), "yaw": yaw, "color": color, "y": -0.03})
		used.append(Rect2(mid - Vector2.ONE * (d.length() / 2.0 + w), Vector2.ONE * (d.length() + w * 2.0)))
		var side := Vector2(-d.y, d.x).normalized()
		for k in int(d.length() / 1.6):
			var t := (k + rng.randf()) / int(d.length() / 1.6)
			var sd := -1.0 if rng.randf() < 0.5 else 1.0
			var p := a + d * t + side * sd * (w / 2.0 + rng.randf_range(0.1, 0.6))
			if rng.randf() < 0.55:
				_add(out, "pedras", p, rng.randf() * TAU, rng.randf_range(0.5, 1.0))
			elif rng.randf() < 0.6:
				_add(out, "juncos", p, rng.randf() * TAU, rng.randf_range(0.7, 1.1))
	return used


## Anel de morros em volta (fecham o horizonte; a névoa apaga os mais longe). Raio de ~200:
## a câmera dos cenários (zoom até 120) nunca chega neles.
static func hill_ring(out: Dictionary, rng: RandomNumberGenerator, center: Vector2, rx: float, rz: float, n: int, hmin: float, hmax: float, rings := 2) -> void:
	for ring in rings:
		var count := n if ring == 0 else int(n * 0.75)
		for k in count:
			var a := TAU * (k + rng.randf() * 0.6) / count
			var far := 1.0 + ring * 0.5 + rng.randf() * 0.2
			var p := center + Vector2(cos(a) * rx * far, sin(a) * rz * far)
			var size := Vector3(rng.randf_range(45.0, 80.0), rng.randf_range(hmin, hmax) * (1.0 + ring * 0.7), rng.randf_range(30.0, 55.0)) * (1.0 + ring * 0.5)
			out["hills"].append({"pos": p, "size": size, "yaw": a + rng.randf_range(-0.3, 0.3), "tone": rng.randf()})


## Trilha de terra saindo do terreno, em pedaços curvos.
static func trail(out: Dictionary, pts: Array, w: float, color := Color("a8865a")) -> Array:
	var used: Array = []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := b - a
		out["patches"].append({"pos": (a + b) / 2.0, "size": Vector2(w, d.length() + w * 0.6), "yaw": -atan2(d.y, d.x) + PI / 2.0, "color": color, "y": -0.04})
		used.append(Rect2((a + b) / 2.0 - Vector2.ONE * (d.length() / 2.0 + w), Vector2.ONE * (d.length() + w * 2.0)))
	return used


## Mata de verdade: árvores em grupos (com moitas e samambaias no pé e um tapete de folhas
## embaixo), algumas soltas e clareirinhas no meio. Rala perto do terreno, fechada longe.
## types = [[tipo, peso, escala mínima, máxima], ...]; litter = cores do tapete (vazio = sem).
static func woods(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, gap: float, width: float, types: Array,
		avoid: Array, litter: Array = [], per_tile := 1.0 / 14.0) -> Array:
	var inner := lot.grow(gap)
	var outer := lot.grow(gap + width)
	var total := 0.0
	for t in types:
		total += t[1]
	var holes: Array = [] # clareirinhas
	for k in int(outer.get_area() / 2500.0):
		holes.append(Rect2(_in_band(rng, inner, outer) - Vector2(3, 3), Vector2(6, 6) * rng.randf_range(0.8, 1.5)))
	var placed: Array = []
	var budget := int((outer.get_area() - inner.get_area()) * per_tile)
	var n_groups := budget / 9
	for g in n_groups:
		var c := _in_band(rng, inner, outer)
		var depth := _depth(c, inner, width)
		var radius := rng.randf_range(3.0, 7.0) * (1.0 + depth * 0.6)
		var count := int(rng.randf_range(5, 12) * (0.4 + depth))
		if not litter.is_empty() and _free(c, avoid, 1.0) and not lot.grow(radius * 1.2 + 0.3).has_point(c):
			out["blots"].append({"pos": c, "r": Vector2(radius * 1.1, radius * 0.8), "yaw": rng.randf() * TAU,
				"color": Color(litter[g % litter.size()]), "y": -0.022 + (g % 4) * 0.0035, "soft": true, "mix": 0.8})
		for k in count:
			var p := c + Vector2(rng.randfn(0.0, radius * 0.5), rng.randfn(0.0, radius * 0.5))
			_tree(out, rng, p, inner, avoid, holes, types, total, depth, placed)
	for k in budget / 4: # soltas
		var p := _in_band(rng, inner, outer)
		if rng.randf() < 0.35 + _depth(p, inner, width) * 0.65:
			_tree(out, rng, p, inner, avoid, holes, types, total, _depth(p, inner, width), placed)
	return placed


static func _tree(out: Dictionary, rng: RandomNumberGenerator, p: Vector2, inner: Rect2, avoid: Array, holes: Array,
		types: Array, total: float, depth: float, placed: Array) -> void:
	if inner.has_point(p) or not _free(p, avoid, 0.8) or not _free(p, holes):
		return
	var pick := rng.randf() * total
	for t in types:
		pick -= t[1]
		if pick <= 0.0:
			_add(out, t[0], p, rng.randf() * TAU, rng.randf_range(t[2], t[3]) * (1.0 + depth * 0.25))
			placed.append(p)
			break
	if rng.randf() < 0.55: # sub-bosque no pé
		var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.7, 1.6)
		_add(out, ["samambaia", "arbusto", "samambaia", "capim"][rng.randi() % 4], q, rng.randf() * TAU, rng.randf_range(0.8, 1.4))


static func _in_band(rng: RandomNumberGenerator, inner: Rect2, outer: Rect2) -> Vector2:
	for k in 40:
		var p := Vector2(rng.randf_range(outer.position.x, outer.end.x), rng.randf_range(outer.position.y, outer.end.y))
		if not inner.has_point(p):
			return p
	return outer.position


## 0 junto da borda de dentro da faixa, 1 no fundo da mata.
static func _depth(p: Vector2, inner: Rect2, width: float) -> float:
	var dx := maxf(inner.position.x - p.x, p.x - inner.end.x)
	var dy := maxf(inner.position.y - p.y, p.y - inner.end.y)
	return clampf(maxf(dx, dy) / width, 0.0, 1.0)


## Folhinhas soltas no chão em volta das árvores (cada uma é um blot de 4 lados).
static func specks(out: Dictionary, rng: RandomNumberGenerator, around: Array, n: int, colors: Array, lot: Rect2, spread := 3.0) -> void:
	if around.is_empty():
		return
	for k in n:
		var p: Vector2 = around[rng.randi() % around.size()] + Vector2(rng.randfn(0, spread), rng.randfn(0, spread))
		if lot.grow(0.2).has_point(p):
			continue
		var r := rng.randf_range(0.07, 0.12)
		out["blots"].append({"pos": p, "r": Vector2(r, r * 0.6), "yaw": rng.randf() * TAU, "color": Color(colors[k % colors.size()]), "y": -0.006, "sides": 4})


## Campo em volta: tufos de capim e flores, mais cheios longe da borda do terreno.
static func meadow(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, gap0: float, gap1: float, n_grass: int, n_flowers: int, avoid: Array) -> void:
	scatter(out, rng, lot, gap0, gap1, n_grass, [["capim", 0.8, 1.6]], avoid)
	scatter(out, rng, lot, gap0, gap1 * 0.7, n_flowers, [["flores_campo", 0.8, 1.3]], avoid)


## Cerca rústica de a até b, em lances de 3 tiles.
static func fence_line(out: Dictionary, a: Vector2, b: Vector2, skip: Array = []) -> void:
	var d := b - a
	var n := int(d.length() / 3.0)
	var yaw := atan2(-d.y, d.x)
	for k in n:
		if k in skip:
			continue
		_add(out, "cerca_rustica", a + d.normalized() * (1.5 + k * 3.0), yaw)


## Ponte de madeira atravessando o trecho a-b de um riacho no meio; devolve as duas cabeceiras.
static func bridge(out: Dictionary, a: Vector2, b: Vector2) -> Array:
	var mid := (a + b) / 2.0
	var across := Vector2(-(b - a).y, (b - a).x).normalized()
	_add(out, "ponte_madeira", mid, atan2(across.x, across.y))
	return [mid - across * 2.3, mid + across * 2.3]


## Ponto do mundo de uma peça local de um item posto em pos com giro yaw.
static func _local(pos: Vector2, yaw: float, l: Vector3) -> Vector3:
	var w := l.rotated(Vector3.UP, yaw)
	return Vector3(pos.x + w.x, l.y, pos.y + w.z)


static func _face(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(d.x, d.y)


## Árvores no corpo dos morros (pinheiros grandes), para não parecerem montes lisos.
## Segue o mesmo desenho do view3d._hills_mesh (anéis e a ondulação da borda).
static func hill_trees(out: Dictionary, rng: RandomNumberGenerator, per_hill: int, types: Array) -> void:
	var rings := [[1.0, 0.0], [0.86, 0.3], [0.6, 0.66], [0.3, 0.9], [0.0, 1.0]]
	for hl in out["hills"]:
		var sz: Vector3 = hl["size"]
		for k in per_hill:
			var a := rng.randf() * TAU
			var u := rng.randf_range(0.2, 0.85)
			var h := 0.0
			for ri in rings.size() - 1:
				var r0: float = rings[ri][0]
				var r1: float = rings[ri + 1][0]
				if u <= r0 and u >= r1:
					h = lerpf(rings[ri][1], rings[ri + 1][1], (r0 - u) / (r0 - r1))
			var j := 1.0 + 0.18 * sin(a * 3.0 + hl["tone"] * 9.0)
			var l := Vector3(cos(a) * u * 0.5 * j * sz.x, 0.0, sin(a) * u * 0.5 * j * sz.z).rotated(Vector3.UP, hl["yaw"])
			var t: Array = types[rng.randi() % types.size()]
			var sc := rng.randf_range(t[1], t[2]) * (sz.y / 30.0)
			out["decor"].append({"type": t[0], "pos": Vector2(hl["pos"].x + l.x, hl["pos"].y + l.z), "yaw": rng.randf() * TAU,
				"scale": sc, "y": h * sz.y - 1.5 - 0.6 * sc})


# ---------- cenários ----------

## Clareira de outono: mata de folhas alaranjadas e pinheiros em grupos, chão forrado de folhas,
## um riacho com ponte e banco, a cabana do lenhador (com fumaça) no fim da trilha, um pomar
## com poço e espantalho ao lado do terreno, cogumelos, rochas e folhas caindo.
static func _clareira(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2) -> void:
	out["ground"] = Color("6f9f55")
	out["hill_color"] = Color("5f8f4a")
	var W := lot.size.x
	var H := lot.size.y
	var leaf_cols := ["b5652d", "c9822f", "a0522d", "d1a04a", "8f4a2a"]
	# riacho no canto de trás à direita
	var sp := [Vector2(W - 6.0, -26.0), Vector2(W - 1.0, -12.0), Vector2(W + 2.0, -3.0),
		Vector2(W + 4.5, 4.0), Vector2(W + 12.0, 9.0), Vector2(W + 30.0, 12.0), Vector2(W + 60.0, 8.0)]
	var avoid := stream(out, rng, sp, 2.2)
	# ponte no trecho comprido e o caminho que sai do lado do terreno, cruza e some na mata
	var ends := bridge(out, sp[4], sp[5])
	var near: Vector2 = ends[0] if ends[0].y > ends[1].y else ends[1]
	var far: Vector2 = ends[1] if near == ends[0] else ends[0]
	avoid += trail(out, [Vector2(W + 0.3, H * 0.65), Vector2(W + 8.0, H * 0.75), near.lerp(far, -0.15)], 1.4)
	avoid += trail(out, [far.lerp(near, -0.15), far + Vector2(3.0, -8.0), far + Vector2(1.0, -22.0), far + Vector2(6.0, -45.0)], 1.4)
	# banco com poste antigo olhando o riacho, do outro lado da ponte
	var bench := far + Vector2(-5.0, -1.5)
	_add(out, "banco_jardim", bench, 0.0)
	_add(out, "poste_antigo", bench + Vector2(1.6, -0.3), 0.0)
	_add(out, "lanterna_pedra", bench + Vector2(-1.8, 0.2), 0.0, 0.8)
	avoid.append(Rect2(bench - Vector2(3, 3), Vector2(6, 5)))
	# trilha da frente, com placa na bifurcação: um lado vai à cabana, o outro some na mata
	var fork := Vector2(W * 0.42, H + 7.0)
	var cabin := Vector2(-7.0, H + 21.0)
	var cyaw := _face(cabin, fork)
	var door := cabin + Vector2(sin(cyaw), cos(cyaw)) * 3.2
	avoid += trail(out, [Vector2(W * 0.45, H + 0.3), fork, fork.lerp(door, 0.5) + Vector2(0, 2.0), door], 1.5)
	avoid += trail(out, [fork, fork + Vector2(4.0, 10.0), fork + Vector2(1.0, 24.0), fork + Vector2(5.0, 48.0)], 1.3)
	_add(out, "placa_trilha", fork + Vector2(1.6, -0.6), 0.6)
	# cabana do lenhador: lenha, toco com machado, poste e fumaça na chaminé
	_add(out, "cabana", cabin, cyaw)
	_add(out, "lenha", Vector2(_local(cabin, cyaw, Vector3(-3.6, 0, -0.4)).x, _local(cabin, cyaw, Vector3(-3.6, 0, -0.4)).z), cyaw + PI / 2.0)
	var stump := _local(cabin, cyaw, Vector3(-2.6, 0, 3.4))
	_add(out, "toco_machado", Vector2(stump.x, stump.z), cyaw + 0.5)
	var lamp := _local(cabin, cyaw, Vector3(2.4, 0, 2.6))
	_add(out, "poste_antigo", Vector2(lamp.x, lamp.z), cyaw)
	var keg := _local(cabin, cyaw, Vector3(3.1, 0, -1.6))
	_add(out, "fardos_feno", Vector2(keg.x, keg.z), cyaw + 0.3)
	out["smoke"].append(_local(cabin, cyaw, Vector3(2.12, 4.25, -0.45)))
	out["blots"].append({"pos": cabin + Vector2(sin(cyaw), cos(cyaw)) * 1.5, "r": Vector2(6.5, 5.0), "yaw": cyaw, "color": Color("8a7458"), "y": -0.016, "soft": true, "mix": 0.85})
	avoid.append(Rect2(cabin - Vector2(8, 8), Vector2(16, 16)))
	# pomar à esquerda do terreno: macieiras, cesta, poço, espantalho no meio das abóboras e cerca
	var o := Vector2(-3.0, 0.0)
	for q in [Vector2(-5.0, 4.0), Vector2(-10.0, 6.5), Vector2(-6.0, 10.5), Vector2(-11.0, 13.0)]:
		_add(out, "macieira", o + q, rng.randf() * TAU, rng.randf_range(0.95, 1.15))
	_add(out, "cesta_macas", o + Vector2(-7.4, 5.4), 0.4)
	_add(out, "poco", o + Vector2(-4.0, 16.0), 0.3)
	_add(out, "espantalho", o + Vector2(-10.0, 17.5), 0.5)
	for k in 7:
		_add(out, "abobora", o + Vector2(-12.5 + k * 0.9 + rng.randf_range(-0.2, 0.2), 18.6 + rng.randf_range(-0.6, 0.6)), rng.randf() * TAU, rng.randf_range(0.8, 1.2))
	_add(out, "fardos_feno", o + Vector2(-14.0, 15.5), 1.2)
	out["blots"].append({"pos": o + Vector2(-4.0, 16.0), "r": Vector2(2.2, 1.8), "yaw": 0.0, "color": Color("8a7458"), "y": -0.016, "soft": true, "mix": 0.85})
	fence_line(out, o + Vector2(-16.0, 1.0), o + Vector2(-16.0, 21.5), [3])
	fence_line(out, o + Vector2(-16.0, 1.0), o + Vector2(-1.0, 1.0), [])
	avoid.append(Rect2(o + Vector2(-17.0, 0.0), Vector2(17.0, 22.0)))
	# mata, chão e miudezas
	var trees := woods(out, rng, lot, 3.0, 75.0, [["arvore", 6.0, 1.0, 1.7], ["pinheiro", 3.0, 1.0, 1.7], ["arbusto", 1.0, 0.9, 1.4]], avoid, leaf_cols)
	specks(out, rng, trees, 6000, leaf_cols + ["d98a32", "c65a2e", "dcae3c"], lot, 3.5)
	meadow(out, rng, lot, 0.3, 14.0, 900, 130, avoid)
	scatter(out, rng, lot, 8.0, 50.0, 700, [["capim", 0.9, 1.6], ["samambaia", 0.9, 1.3]], avoid)
	scatter(out, rng, lot, 0.8, 9.0, 20, [["cogumelos", 0.8, 1.3], ["pedras", 0.7, 1.2]], avoid)
	scatter(out, rng, lot, 2.0, 14.0, 7, [["rocha", 0.7, 1.4], ["tronco", 0.9, 1.1]], avoid)
	for k in 26: # musgo e trevo quebrando o verde
		var p := _in_band(rng, lot.grow(3.5), lot.grow(25.0))
		out["blots"].append({"pos": p, "r": Vector2(rng.randf_range(1.2, 3.0), rng.randf_range(0.8, 2.0)), "yaw": rng.randf() * TAU,
			"color": Color(["5f8f4a", "7aa35a", "8a9a4a"][k % 3]), "y": -0.03 + (k % 3) * 0.0025, "soft": true, "mix": 0.7})
	hill_ring(out, rng, lot.get_center(), W / 2.0 + 200.0, H / 2.0 + 200.0, 30, 22.0, 45.0)
	hill_trees(out, rng, 14, [["pinheiro", 2.6, 3.6], ["arvore", 2.4, 3.2]])
	out["live"].append({"kind": "folhas", "pos": Vector3(lot.get_center().x, 7.0, lot.get_center().y), "size": Vector3(W + 16.0, 3.0, H + 16.0)})
