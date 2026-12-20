class_name ScenarioScenery
extends RefCounted
## Entorno dos cenários prontos (Scenarios): tudo fica FORA do terreno, que é sempre plano.
## Cada cenário é uma função que monta um dicionário; o 3D (view3d.gd) só desenha:
##   ground      cor do chão em volta
##   patches     manchas de chão {pos, size, yaw, color, y} (trilhas, areia, neve...)
##   water       espelhos d'água {pos, size, yaw, color, y}
##   decor       itens do catálogo {type, pos, yaw, scale, y, tilt opcional: Vector2 em radianos}
##   hills       morros {pos, size, yaw, tone} e hill_color
##   ridges      serras em anel {center, rx, rz, depth, h0, h1, color, seed} (ver ridge_point)
##   live        elemento vivo {kind, pos: Vector3, size: Vector3} (folhas, pétalas, vagalumes...)
##   blots       manchas irregulares no chão {pos, r: Vector2, yaw, color, y} (folhas caídas, musgo,
##               terra batida); folhinhas soltas são blots bem pequenos. Viram uma malha só.
##   relief      relevo em volta (ver relief/height_at): {origin, nx, nz, h: PackedFloat32Array}, 1 ponto
##               por tile; 0 no terreno e perto dele. Itens sobem com ele (menos os com "abs": true,
##               cujo y já é a altura final); o chão e as manchas sobem no shader.
##   beds        leitos dos riachos {pts, hw, fade, depth}, que o relevo afunda
##   shade       sombras de contato (blots translúcidos com alpha), feitas em _finish
##   glows       janelas que acendem à noite {pos: Vector3, size: Vector3, yaw, light: Vector3 da lâmpada}
##   smoke       pontos de onde sai fumaça (chaminés)
##   towers      prédios da cidade (ver tower): caixas com janelas, sacadas, lojas e telhado; os com
##               "cut" escondem os andares de cima quando a câmera fica do lado deles (não tampam o lote)
##   props       miudezas de caixas {kind: "hidrante"/"caixotes"/"bueiro", pos, yaw, y}
##   lamps       luzes que acendem à noite (Vector3; os postes antigos entram sozinhos em _finish)
##   walls       muros soltos {a, b, h, kind: "tijolo"/"reboco"}
##   bounds      até onde o centro da câmera pode ir
## Coordenadas em tiles, como no bairro: x = coluna, y = linha (no 3D vira z). Semente fixa:
## o mesmo cenário sai sempre igual.

const BUILDERS := ["clareira", "estreito"]

static var _cache := {}


static func has(id: String) -> bool:
	return id in BUILDERS


static func generate(id: String, cols: int, rows: int) -> Dictionary:
	var key := "%s/%d/%d" % [id, cols, rows]
	if _cache.has(key):
		return _cache[key]
	var out := {"ground": Color("7fb468"), "patches": [], "water": [], "decor": [], "hills": [], "hill_color": Color("6fa35a"),
		"live": [], "blots": [], "shade": [], "ridges": [], "beds": [], "relief": {}, "glows": [], "smoke": [], "towers": [], "walls": [], "lamps": [], "props": [], "yard_lines": [], "bounds": Rect2(0, 0, cols, rows).grow(22.0)}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var lot := Rect2(0, 0, cols, rows)
	match id:
		"clareira":
			_clareira(out, rng, lot)
		"estreito":
			_estreito(out, rng, lot)
	_finish(out, rng, lot, Scenarios.find(id).get("season", "verao"))
	_cache[key] = out
	return out


# ---------- peças comuns ----------

## Altura da água dos riachos: abaixo da margem (o leito afunda até -depth no meio).
const WATER_Y := -0.2


## Relevo em volta do terreno: colinas suaves (amp_near perto, amp_far no pé das serras), zero
## no terreno e numa faixa em volta dele, nos lugares planos (flats: cabana, pomar...) e na beira
## dos riachos, cujo leito afunda. Some de novo perto de `reach`, onde o chão volta a ser plano.
static func relief(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, reach: float, amp_near: float, amp_far: float, flats: Array) -> void:
	var area := lot.grow(reach)
	var nx := int(area.size.x) + 1
	var nz := int(area.size.y) + 1
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	var keep := PackedFloat32Array()
	keep.resize(nx * nz)
	keep.fill(1.0)
	var bed := PackedFloat32Array()
	bed.resize(nx * nz)
	for b in out["beds"]: # leito: fundo no meio, sobe até a margem; colinas somem perto da água
		var pts: Array = b["pts"]
		for i in pts.size():
			var c: Vector2 = pts[i] - area.position
			var w: float = b["hw"][i]
			var deep: float = b["depth"] * float(b["fade"][i])
			var R := w + 4.0
			for z in range(maxi(0, floori(c.y - R)), mini(nz, ceili(c.y + R) + 1)):
				for x in range(maxi(0, floori(c.x - R)), mini(nx, ceili(c.x + R) + 1)):
					var d := Vector2(x, z).distance_to(c)
					var k := z * nx + x
					bed[k] = minf(bed[k], -deep * (1.0 - smoothstep(w * 0.25, w + 0.9, d)))
					keep[k] = minf(keep[k], smoothstep(w + 1.0, w + 4.0, d))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	for z in nz:
		for x in nx:
			var k := z * nx + x
			var p := area.position + Vector2(x, z)
			var d := _rect_dist(lot, p)
			var mask := smoothstep(3.0, 14.0, d) * (1.0 - smoothstep(reach - 14.0, reach - 2.0, d)) * keep[k]
			for f: Rect2 in flats:
				if mask <= 0.0:
					break
				mask *= smoothstep(0.0, 4.0, _rect_dist(f, p))
			var hill := 0.0
			if mask > 0.0:
				var amp := lerpf(amp_near, amp_far, smoothstep(70.0, 120.0, d))
				hill = amp * smoothstep(0.35, 0.85, noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * mask
			h[k] = hill + bed[k]
	out["relief"] = {"origin": area.position, "nx": nx, "nz": nz, "h": h}


## Altura do relevo num ponto (0 fora dele e nos cenários sem relevo).
static func height_at(out: Dictionary, p: Vector2) -> float:
	var r: Dictionary = out["relief"]
	if r.is_empty():
		return 0.0
	var q: Vector2 = p - r["origin"]
	var nx: int = r["nx"]
	var nz: int = r["nz"]
	if q.x < 0.0 or q.y < 0.0 or q.x >= nx - 1 or q.y >= nz - 1:
		return 0.0
	var x := int(q.x)
	var z := int(q.y)
	var fx := q.x - x
	var fz := q.y - z
	var h: PackedFloat32Array = r["h"]
	var k := z * nx + x
	return lerpf(lerpf(h[k], h[k + 1], fx), lerpf(h[k + nx], h[k + nx + 1], fx), fz)


static func _rect_dist(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()

## Sombra de contato (o jogo não tem SSAO): mancha escura e esfumada no pé de cada coisa que toca
## o chão. Valor = folga além do pé (copas cobrem mais chão que o tronco).
const SHADE := {"arvore": 0.6, "macieira": 0.6, "pinheiro": 0.5, "arbusto": 0.35, "rocha": 0.3, "tronco": 0.25,
	"pedras": 0.15, "cabana": 0.4, "poco": 0.3, "cerca_rustica": 0.2, "lenha": 0.25, "fardos_feno": 0.25,
	"banco_jardim": 0.25, "toco_machado": 0.2, "espantalho": 0.2, "poste_antigo": 0.15, "lanterna_pedra": 0.15,
	"placa_trilha": 0.15, "cesta_macas": 0.15, "samambaia": 0.15,
	"carro": 0.2, "hatch": 0.2, "van": 0.2, "carro_antigo": 0.2, "moto": 0.1, "bicicleta": 0.08, "mesa_bistro": 0.12, "lixeira_praca": 0.1,
	"vaso": 0.08, "trepadeira_vaso": 0.08, "mangueira": 0.6, "limoeiro": 0.5, "laranjeira": 0.5, "jabuticabeira": 0.5}

## Árvores que, no outono, forram o chão embaixo com folhas da cor da copa.
const LEAFY := ["arvore", "macieira"]


## Acabamento comum a todo cenário: sombras de contato e, no outono, o tapete de folhas de cada copa.
static func _finish(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, season: String) -> void:
	for d in out["decor"]:
		if d["type"] == "poste_antigo": # a cúpula do modelo brilha; a luz de verdade vem daqui
			out["lamps"].append(Vector3(d["pos"].x, d["y"] + 2.7 * float(d["scale"]), d["pos"].y))
		if absf(d["y"]) > 0.2 or not SHADE.has(d["type"]):
			continue
		var top := -0.004 # sombra rente ao chão; em cima de rua ou calçada, rente a elas
		for pt in out["patches"]:
			var half: Vector2 = pt["size"] / 2.0
			if absf(d["pos"].x - pt["pos"].x) < half.x and absf(d["pos"].y - pt["pos"].y) < half.y:
				top = maxf(top, float(pt["y"]) + 0.054)
		var f := Models.low_footprint(d["type"])
		var sc: float = d["scale"]
		var pad: float = SHADE[d["type"]]
		var c: Vector2 = d["pos"] + f.get_center().rotated(-d["yaw"]) * sc
		out["shade"].append({"pos": c, "r": f.size / 2.0 * 1.15 * sc + Vector2(pad, pad) * sc, "yaw": d["yaw"],
			"color": Color(0.1, 0.12, 0.05), "alpha": 0.3, "soft": true, "y": top, "sides": 12})
		if season == "outono" and d["type"] in LEAFY and not lot.grow(0.5).has_point(d["pos"]):
			var p: Vector2 = d["pos"]
			out["blots"].append({"pos": p + Vector2(rng.randfn(0, 0.2), rng.randfn(0, 0.2)), "r": Vector2(1.35, 1.05) * sc * rng.randf_range(0.85, 1.2),
				"yaw": rng.randf() * TAU, "color": SurfaceTex.autumn_leaf(p.x, p.y).darkened(0.08), "y": -0.010, "soft": true, "mix": 0.62})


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


## Curva suave (Catmull-Rom) passando pelos pontos, com um ponto a cada `step` tiles.
static func smooth(pts: Array, step := 0.8) -> Array:
	var c: Array = []
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(1, ceili(p1.distance_to(p2) / step))
		for k in n:
			var t := float(k) / n
			c.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	c.append(pts[-1])
	return c


## Riacho raso por uma curva suave: leito de terra, espelho d'água em pedacinhos (largura que
## varia e afina nas pontas), margem esfumada de terra, areia e seixos, pedras meio afundadas,
## juncos, vitórias-régias nos trechos largos e uma moita com rochas escondendo cada ponta.
## Devolve os retângulos ocupados (para as árvores não nascerem dentro).
static func stream(out: Dictionary, rng: RandomNumberGenerator, pts: Array, w: float, color := Color("5fa8d8")) -> Array:
	var c := smooth(pts, 0.7)
	var used: Array = []
	var n := c.size()
	var wide: Array = [] # [largura, ponto, lado] dos trechos mais largos, para as vitórias-régias
	var hws: Array = []
	var fades: Array = []
	for i in n - 1:
		var a: Vector2 = c[i]
		var b: Vector2 = c[i + 1]
		var d := b - a
		var mid := (a + b) / 2.0
		var yaw := -atan2(d.y, d.x) + PI / 2.0
		var taper := clampf(minf(i, n - 2 - i) / 5.0, 0.3, 1.0)
		var wi := w * taper * (1.0 + 0.16 * sin(i * 0.31) + 0.08 * sin(i * 1.07))
		hws.append(wi / 2.0)
		fades.append(taper)
		# a água fica abaixo da margem e mais larga que o leito: quem desenha a beira é o relevo
		out["water"].append({"pos": mid, "size": Vector2(wi + 1.4, d.length() + 0.3), "yaw": yaw, "color": color, "y": WATER_Y - 0.03})
		used.append(Rect2(mid - Vector2.ONE * (wi / 2.0 + 0.9), Vector2.ONE * (wi + 1.8)))
		var side := Vector2(-d.y, d.x).normalized()
		if i % 2 == 0: # margem esfumada dos dois lados
			for sd in [-1.0, 1.0]:
				out["blots"].append({"pos": mid + side * sd * (wi / 2.0 + 0.45 + rng.randf() * 0.35), "r": Vector2(rng.randf_range(0.6, 1.0), rng.randf_range(0.9, 1.4)),
					"yaw": yaw + rng.randf_range(-0.3, 0.3), "color": Color(["8a7458", "b5a074", "9a8f7a"][rng.randi() % 3]), "y": -0.019 + rng.randf() * 0.004, "soft": true, "mix": 0.9})
		for k in 2: # seixos
			var q := mid + side * (1.0 if rng.randf() < 0.5 else -1.0) * (wi / 2.0 + rng.randf_range(0.05, 0.7)) + d * rng.randf_range(-0.5, 0.5)
			var r := rng.randf_range(0.05, 0.11)
			out["blots"].append({"pos": q, "r": Vector2(r, r * 0.75), "yaw": rng.randf() * TAU, "color": Color(["9a968c", "b8b2a4", "7f7b72"][k + i % 2]), "y": -0.0035, "sides": 5})
		var sd := -1.0 if rng.randf() < 0.5 else 1.0
		var edge := mid + side * sd * (wi / 2.0 + rng.randf_range(-0.15, 0.25))
		var roll := rng.randf()
		if roll < 0.16: # pedra meio afundada na beira
			_add(out, "pedras", edge, rng.randf() * TAU, rng.randf_range(0.6, 1.1), -0.07)
		elif roll < 0.21:
			_add(out, "rocha", edge + side * sd * 0.2, rng.randf() * TAU, rng.randf_range(0.35, 0.55), -0.12)
		elif roll < 0.42: # juncos e taboas em touceiras
			var at := mid + side * sd * (wi / 2.0 + rng.randf_range(0.2, 0.6))
			for k in rng.randi_range(1, 3):
				_add(out, "juncos", at + Vector2(rng.randfn(0, 0.3), rng.randfn(0, 0.3)), rng.randf() * TAU, rng.randf_range(0.7, 1.15))
		if taper >= 1.0 and wi > w * 1.12:
			wide.append([wi, mid, side])
	wide.sort_custom(func(x, y): return x[0] > y[0])
	var lilies: Array = []
	for wd in wide:
		if lilies.size() >= 3 or lilies.any(func(q): return q.distance_to(wd[1]) < 6.0):
			continue
		lilies.append(wd[1])
		for k in rng.randi_range(2, 3):
			_add(out, "vitoria_regia", wd[1] + wd[2] * rng.randf_range(-0.3, 0.3) * wd[0] + Vector2(rng.randfn(0, 0.25), rng.randfn(0, 0.25)),
				rng.randf() * TAU, rng.randf_range(0.6, 0.85), WATER_Y + 0.01)
			out["decor"][-1]["abs"] = true # boia na água, não segue o fundo
	for e in [c[0], c[-1]]: # pontas: o riacho some numa moita com pedras, não na grama
		_add(out, "rocha", e + Vector2(rng.randfn(0, 0.4), rng.randfn(0, 0.4)), rng.randf() * TAU, rng.randf_range(0.9, 1.2))
		_add(out, "rocha", e + Vector2.from_angle(rng.randf() * TAU) * 1.3, rng.randf() * TAU, rng.randf_range(0.6, 0.8))
		for k in 5:
			var q: Vector2 = e + Vector2.from_angle(TAU * k / 5.0 + rng.randf()) * rng.randf_range(1.0, 2.2)
			_add(out, ["arbusto", "samambaia", "arbusto", "juncos", "samambaia"][k], q, rng.randf() * TAU, rng.randf_range(0.9, 1.4))
		used.append(Rect2(e - Vector2(3, 3), Vector2(6, 6)))
	hws.append(hws[-1])
	fades.append(0.3)
	out["beds"].append({"pts": c, "hw": hws, "fade": fades, "depth": 0.48})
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


## Trilha de terra numa curva suave: manchas esfumadas que se emendam (o meio é terra, a borda
## se mistura com a grama), pedrinhas soltas e tufos de capim invadindo as laterais. A ponta que
## encosta no terreno ganha uma mancha mais larga, de terra batida, para a grade não cortar seco.
static func trail(out: Dictionary, rng: RandomNumberGenerator, pts: Array, w: float, color := Color("a8865a")) -> Array:
	var c := smooth(pts, w * 0.4)
	var used: Array = []
	for i in c.size():
		var p: Vector2 = c[i]
		var d: Vector2 = (c[mini(i + 1, c.size() - 1)] - c[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-d.y, d.x)
		var wi := w * (1.0 + 0.12 * sin(i * 0.7) + 0.06 * sin(i * 1.9))
		out["blots"].append({"pos": p + side * rng.randfn(0, 0.06), "r": Vector2(wi * 0.85, wi * 0.75), "yaw": rng.randf() * TAU,
			"color": color, "y": -0.0072 + (i % 3) * 0.0001, "soft": true, "mix": 1.0}) # acima dos tapetes de folhas
		if i % 3 == 0:
			used.append(Rect2(p - Vector2.ONE * (w * 0.6 + 0.3), Vector2.ONE * (w * 1.2 + 0.6)))
		if rng.randf() < 0.45: # pedrinha
			var r := rng.randf_range(0.05, 0.1)
			out["blots"].append({"pos": p + side * rng.randf_range(-0.45, 0.45) * wi, "r": Vector2(r, r * 0.7), "yaw": rng.randf() * TAU,
				"color": Color(["9a968c", "b8b2a4", "857f74"][i % 3]), "y": -0.0035, "sides": 5})
		if rng.randf() < 0.35: # capim invadindo a beira
			var sd := -1.0 if rng.randf() < 0.5 else 1.0
			_add(out, "capim", p + side * sd * wi * rng.randf_range(0.42, 0.62), rng.randf() * TAU, rng.randf_range(0.6, 1.0))
	out["blots"].append({"pos": c[0], "r": Vector2(w * 1.3, w * 1.1), "yaw": rng.randf() * TAU, "color": color.lerp(Color("8a7458"), 0.3),
		"y": -0.0085, "soft": true, "mix": 0.75})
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
		var radius := rng.randf_range(2.4, 6.0) * (1.0 + depth * 0.6)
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
			out["decor"][-1]["tilt"] = Vector2(rng.randfn(0.0, 0.03), rng.randfn(0.0, 0.03)).limit_length(0.07) # nenhuma árvore nasce reta
			placed.append(p)
			break
	if rng.randf() < 0.7: # sub-bosque no pé
		var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.7, 1.8)
		var u: Array = UNDER[_pick(rng, UNDER)]
		_add(out, u[0], q, rng.randf() * TAU, rng.randf_range(u[2], u[3]))


## Sub-bosque: [tipo, peso, escala mínima, máxima].
const UNDER := [["samambaia", 3.0, 0.8, 1.4], ["arbusto", 2.0, 0.8, 1.3], ["capim", 2.0, 0.8, 1.4], ["cogumelos", 1.0, 0.8, 1.3],
	["rocha", 0.6, 0.4, 0.8], ["pedras", 0.6, 0.6, 1.0], ["tronco", 0.4, 0.7, 1.0]]


static func _pick(rng: RandomNumberGenerator, list: Array) -> int:
	var total := 0.0
	for t in list:
		total += t[1]
	var x := rng.randf() * total
	for i in list.size():
		x -= list[i][1]
		if x <= 0.0:
			return i
	return list.size() - 1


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
		out["blots"].append({"pos": p, "r": Vector2(r, r * 0.6), "yaw": rng.randf() * TAU, "color": Color(colors[k % colors.size()]), "y": -0.0035, "sides": 4})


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


## Serras em volta, em camadas (perto = escura, longe = clara; a névoa completa o efeito).
## O pé da primeira fica a ~185 tiles do terreno: a câmera (zoom até 120 e centro até 22 tiles
## fora do lote) nunca entra nela.
## Cada camada é um anel com crista irregular; a mesma conta (ridge_height) é usada pelo 3D
## e pelas árvores plantadas na encosta. layers = [[raio extra, altura mín., máx., cor], ...].
static func ridges(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, layers: Array) -> void:
	for l in layers:
		out["ridges"].append({"center": lot.get_center(), "rx": lot.size.x / 2.0 + l[0], "rz": lot.size.y / 2.0 + l[0], "depth": 50.0,
			"h0": l[1], "h1": l[2], "color": Color(l[3]), "seed": rng.randf() * 100.0, "palette": l[4] if l.size() > 4 else []})


## Altura da crista da serra no ângulo a (0..TAU): picos de vários tamanhos, sem repetir o desenho.
static func ridge_height(r: Dictionary, a: float) -> float:
	var s: float = r["seed"]
	var n := 0.5 * absf(sin(a * 2.0 + s)) + 0.3 * absf(sin(a * 5.0 + s * 1.7)) + 0.2 * (0.5 + 0.5 * sin(a * 11.0 + s * 2.3))
	return lerpf(r["h0"], r["h1"], clampf(n, 0.0, 1.0))


## Ponto da encosta de dentro da serra: u = 0 no pé, 1 na crista. Devolve (x, y, z).
static func ridge_point(r: Dictionary, a: float, u: float) -> Vector3:
	var rx: float = r["rx"]
	var rz: float = r["rz"]
	var back: float = r["depth"] * 0.6
	var k := lerpf(1.0 - back / rx, 1.0, u)
	var c: Vector2 = r["center"]
	return Vector3(c.x + cos(a) * rx * k, lerpf(-1.5, ridge_height(r, a), u), c.y + sin(a) * rz * k)


## Árvores na encosta de dentro de uma serra (a que a câmera vê).
static func ridge_trees(out: Dictionary, rng: RandomNumberGenerator, layer: int, n: int, types: Array) -> void:
	var r: Dictionary = out["ridges"][layer]
	for k in n:
		var a := rng.randf() * TAU
		var u := rng.randf_range(0.05, 0.75)
		var p := ridge_point(r, a, u)
		var t: Array = types[rng.randi() % types.size()]
		var sc := rng.randf_range(t[1], t[2])
		out["decor"].append({"type": t[0], "pos": Vector2(p.x, p.z), "yaw": rng.randf() * TAU, "scale": sc, "y": p.y - 0.4 * sc, "abs": true})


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
	avoid += trail(out, rng, [Vector2(W + 0.3, H * 0.65), Vector2(W + 8.0, H * 0.75), near.lerp(far, -0.15)], 1.4)
	avoid += trail(out, rng, [far.lerp(near, -0.15), far + Vector2(3.0, -8.0), far + Vector2(1.0, -22.0), far + Vector2(6.0, -45.0)], 1.4)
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
	avoid += trail(out, rng, [Vector2(W * 0.45, H + 0.3), fork, fork.lerp(door, 0.5) + Vector2(0, 2.0), door], 1.5)
	avoid += trail(out, rng, [fork, fork + Vector2(4.0, 10.0), fork + Vector2(1.0, 24.0), fork + Vector2(5.0, 48.0)], 1.3)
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
	# janelas da frente e do lado acendem quando escurece (tem alguém em casa)
	out["glows"].append({"pos": _local(cabin, cyaw, Vector3(-0.95, 1.29, 1.03)), "size": Vector3(0.62, 0.5, 0.1), "yaw": cyaw,
		"light": _local(cabin, cyaw, Vector3(-0.95, 1.3, 1.6))})
	out["glows"].append({"pos": _local(cabin, cyaw, Vector3(-1.97, 1.29, -0.4)), "size": Vector3(0.1, 0.5, 0.62), "yaw": cyaw,
		"light": _local(cabin, cyaw, Vector3(-2.6, 1.3, -0.4))})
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
	# em volta do terreno: caixa de correio e lampião na entrada, um lance de cerca na frente e
	# montes de folhas varridas nos cantos (abraçam o lote sem fechar)
	var gate := Vector2(W * 0.45, H)
	_add(out, "caixa_correio", gate + Vector2(1.6, 1.1), 0.0)
	_add(out, "poste_antigo", gate + Vector2(-1.7, 1.0), 0.0)
	avoid.append(Rect2(gate + Vector2(-2.5, 0.2), Vector2(5.0, 2.0)))
	fence_line(out, Vector2(1.0, H + 1.3), Vector2(gate.x - 2.6, H + 1.3), [])
	avoid.append(Rect2(Vector2(0.5, H + 0.6), Vector2(gate.x - 3.0, 1.4)))
	for q in [Vector2(-1.4, H + 1.6), Vector2(W + 1.6, -1.2), Vector2(W * 0.2, -1.5), Vector2(-1.6, H * 0.35)]:
		_add(out, "folhas_secas", q, rng.randf() * TAU, rng.randf_range(1.3, 1.8))
		avoid.append(Rect2(q - Vector2.ONE, Vector2(2, 2)))
	var trees := woods(out, rng, lot, 3.0, 75.0, [["arvore", 6.0, 0.8, 1.9], ["pinheiro", 3.0, 0.8, 1.9], ["arbusto", 1.0, 0.9, 1.4]], avoid, leaf_cols)
	specks(out, rng, trees, 6000, leaf_cols + ["d98a32", "c65a2e", "dcae3c"], lot, 3.5)
	meadow(out, rng, lot, 0.3, 14.0, 900, 130, avoid)
	scatter(out, rng, lot, 8.0, 50.0, 700, [["capim", 0.9, 1.6], ["samambaia", 0.9, 1.3]], avoid)
	scatter(out, rng, lot, 0.8, 9.0, 20, [["cogumelos", 0.8, 1.3], ["pedras", 0.7, 1.2]], avoid)
	scatter(out, rng, lot, 2.0, 14.0, 7, [["rocha", 0.7, 1.4], ["tronco", 0.9, 1.1]], avoid)
	for k in 46: # beira da mata mais seca e amarelada (sol batendo, folhas secando)
		var p := _in_band(rng, lot.grow(2.5), lot.grow(10.0))
		if _free(p, avoid):
			out["blots"].append({"pos": p, "r": Vector2(rng.randf_range(1.6, 3.6), rng.randf_range(1.0, 2.4)), "yaw": rng.randf() * TAU,
				"color": Color(["a3a350", "b0a45a", "94a04c"][k % 3]), "y": -0.034 + (k % 3) * 0.002, "soft": true, "mix": 0.55})
	for k in 60: # fundo da mata: verde escuro de sombra
		var p := _in_band(rng, lot.grow(16.0), lot.grow(70.0))
		out["blots"].append({"pos": p, "r": Vector2(rng.randf_range(4.0, 9.0), rng.randf_range(3.0, 6.5)), "yaw": rng.randf() * TAU,
			"color": Color(["4f7a3e", "56703a", "476b38"][k % 3]), "y": -0.040 + (k % 3) * 0.002, "soft": true, "mix": 0.6})
	for k in 26: # musgo e trevo quebrando o verde
		var p := _in_band(rng, lot.grow(3.5), lot.grow(25.0))
		out["blots"].append({"pos": p, "r": Vector2(rng.randf_range(1.2, 3.0), rng.randf_range(0.8, 2.0)), "yaw": rng.randf() * TAU,
			"color": Color(["5f8f4a", "7aa35a", "8a9a4a"][k % 3]), "y": -0.03 + (k % 3) * 0.0025, "soft": true, "mix": 0.7})
	# relevo: colinas baixas perto, mais altas no pé das serras; planos onde há construção
	relief(out, rng, lot, 170.0, 1.5, 4.0, [Rect2(cabin - Vector2(9, 9), Vector2(18, 18)), Rect2(o + Vector2(-18.0, -1.0), Vector2(19.0, 24.0)),
		Rect2(bench - Vector2(3, 3), Vector2(6, 5)), Rect2(gate - Vector2(4, 0), Vector2(8, 4))])
	# serras: uma perto e escura (com mata na encosta), uma no meio e uma longe e clara
	ridges(out, rng, lot, [[200.0, 22.0, 52.0, "4e6440", ["7a5a30", "8a4a28", "5a6438", "96682a", "4e5e36", "6e3e24"]],
		[275.0, 45.0, 88.0, "6c7058", ["6e6a4c", "7a6448", "62684e"]], [360.0, 75.0, 135.0, "98a28e"]])
	ridge_trees(out, rng, 0, 450, [["pinheiro", 3.2, 4.6], ["arvore", 3.0, 4.2]])
	out["live"].append({"kind": "aves", "n": 4, "pos": Vector3(lot.get_center().x + 6.0, 22.0, lot.get_center().y - 8.0)})
	out["live"].append({"kind": "borboletas", "pos": Vector3(o.x - 8.0, 1.2, 10.0), "size": Vector3(12.0, 1.4, 16.0)})
	out["live"].append({"kind": "folhas", "pos": Vector3(lot.get_center().x, 7.0, lot.get_center().y), "size": Vector3(W + 16.0, 3.0, H + 16.0)})


# ---------- cidade (prédios) ----------

## Cores de fachada de cidade antiga: tons pastel gastos, com a moldura clara ou escura.
const FACADES := ["e8d5b0", "d9a98a", "c9d6c0", "e6c27a", "b8c9d6", "e0b8b0", "f0e6d2", "c4b49a", "d6b98c", "a9c2b8", "e8cfa0", "cf9f84"]
const SHUTTERS := ["3d6b4a", "2e4a6b", "7a2b2b", "8a5a2b", "4f6b6b", "6b4a6b"]
const SHOPS := ["padaria", "cafe", "flores", "quitanda", "livraria", "barbearia"]
const CAR_TONES := ["c98b7a", "8fa9b8", "b5a27a", "9aae8f", "d6c7a8", "7a8a99", "b07a6a", "c4b8a8", "8c9a8a", "a89878", "e0d6c4", "6f7f8c", "a3b5a0", "c2a58c"]

## Um prédio: rect no chão, andares, de que lado fica a fachada (front: 0 = +y, 1 = -y, 2 = +x, 3 = -x),
## de que lados há janelas (win, na mesma ordem), loja no térreo, telhado ("flat"/"tile") e
## cut = direção do lote até ele (Vector2.ZERO = nunca esconde). lod 1 = longe, menos detalhe.
static func tower(out: Dictionary, rng: RandomNumberGenerator, rect: Rect2, floors: int, front: int, opts := {}) -> Dictionary:
	var win := [false, false, false, false]
	win[front] = true
	var t := {"rect": rect, "floors": floors, "fh": 2.9, "front": front, "win": opts.get("win", win),
		"wall": Color(FACADES[rng.randi() % FACADES.size()]), "trim": Color(["f4efe4", "f4efe4", "efe3c8", "5a4a3a"][rng.randi() % 4]),
		"shutter": Color(SHUTTERS[rng.randi() % SHUTTERS.size()]), "roof": "tile" if rng.randf() < 0.55 else "flat",
		"roof_col": Color(["b0573f", "a34a36", "9a5a3e", "b86a48"][rng.randi() % 4]), "shop": "",
		"balcony": rng.randf() < 0.55, "shutters": rng.randf() < 0.7, "cut": Vector2.ZERO, "lod": 0, "seed": rng.randi(), "ivy": [], "small": []}
	if floors >= 2 and front < 2 and rng.randf() < 0.45:
		t["shop"] = SHOPS[rng.randi() % SHOPS.size()]
	t.merge(opts, true)
	out["towers"].append(t)
	return t


## Fileira de prédios colados ao longo de uma rua: de x0 a x1, fachada na linha y (front 0 = olha
## para +y, a rua está em y maior; 1 = olha para -y). Devolve os prédios.
static func tower_row(out: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y: float, front: int, dmin: float, dmax: float,
		fmin: int, fmax: int, lod := 0) -> Array:
	var made: Array = []
	var x := x0
	while x < x1 - 3.0:
		var w := minf(rng.randf_range(6.0, 11.0), x1 - x)
		if x1 - x - w < 4.0:
			w = x1 - x
		var d := rng.randf_range(dmin, dmax)
		var r := Rect2(x, y - d, w, d) if front == 0 else Rect2(x, y, w, d)
		made.append(tower(out, rng, r, rng.randi_range(fmin, fmax), front, {"lod": lod}))
		x += w
	return made


## Rua de paralelepípedo com calçadas dos dois lados (de y0 a y1 no sentido do comprimento, ao longo
## de x se along_x). Calçada de 2 tiles com meio-fio.
## cross = as ruas que cruzam esta ([início, fim] de cada uma): lá a calçada se interrompe.
static func street(out: Dictionary, a: float, b: float, y0: float, y1: float, along_x: bool, cross: Array = []) -> void:
	var road := Color("8d857a")
	var walk := Color("cbc3b4")
	var spans: Array = [] # trechos de calçada, entre os cruzamentos
	var s0 := a
	var cuts := cross.duplicate()
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	for c in cuts:
		if c[0] > s0 and c[0] < b:
			spans.append([s0, c[0]])
		s0 = maxf(s0, c[1])
	if s0 < b:
		spans.append([s0, b])
	var parts := [[y0 + 2.0, y1 - 2.0, road, -0.03 if not along_x else -0.035, [[a, b]]], [y0, y0 + 2.0, walk, 0.0, spans], [y1 - 2.0, y1, walk, 0.0, spans]]
	for pr in parts:
		var c := (float(pr[0]) + float(pr[1])) / 2.0
		var s := float(pr[1]) - float(pr[0])
		for sp in pr[4]:
			var mid := (float(sp[0]) + float(sp[1])) / 2.0
			var len := float(sp[1]) - float(sp[0])
			out["patches"].append({"pos": Vector2(mid, c) if along_x else Vector2(c, mid), "size": Vector2(len, s) if along_x else Vector2(s, len),
				"yaw": 0.0, "color": pr[2], "y": pr[3], "tex": "pedra:0.55:0.85" if pr[2] == road else "portuguesa:0.4:0.55"})
			if pr[2] == walk: # meio-fio do lado da rua
				var e := float(pr[1]) if float(pr[0]) == y0 else float(pr[0])
				out["patches"].append({"pos": Vector2(mid, e) if along_x else Vector2(e, mid), "size": Vector2(len, 0.16) if along_x else Vector2(0.16, len),
					"yaw": 0.0, "color": Color("a9a294"), "y": 0.012})


## Terreno entre prédios: uma faixa de terra entre duas empenas altas, no meio de um centro antigo
## de ruas de paralelepípedo. Muro de tijolo no fundo, o quintal do vizinho com uma árvore por
## cima do muro, varais cruzando lá no alto, bicicleta encostada e poste antigo na calçada.
static func _estreito(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2) -> void:
	out["ground"] = Color("b9ae9a")
	out["hill_color"] = Color("8a9a7a")
	var W := lot.size.x
	var H := lot.size.y
	out["bounds"] = Rect2(-15.0, -12.0, W + 30.0, H + 28.0) # o centro da câmera vai até o meio da rua
	# ruas: a da frente (paralelepípedo), a de trás e duas transversais; mais longe, outras paralelas
	var hs := [[H, H + 10.0], [-21.5, -15.5], [70.0, 78.0], [-58.0, -51.0], [112.0, 119.0], [-98.0, -91.0]]
	var vs := [[-48.0, -40.0], [56.0, 64.0], [-118.0, -110.0], [126.0, 134.0]]
	var X0 := -170.0
	var X1 := 180.0
	for h in hs:
		street(out, X0, X1, h[0], h[1], true, vs)
	for v in vs:
		street(out, -140.0, 150.0, v[0], v[1], false, hs)
	# quadras entre as ruas: duas fileiras costas com costas (fachada para cada rua)
	var xs := [X0]
	for v in vs:
		xs.append_array([v[0], v[1]])
	xs.append(X1)
	xs.sort()
	var ys := [-140.0]
	for h in hs:
		ys.append_array([h[0], h[1]])
	ys.append(150.0)
	ys.sort()
	var near_rows: Array = []
	var yard_rows: Array = [] # [fileira, linha do meio da quadra]: cada prédio ganha um quintal até ela
	for j in range(0, ys.size() - 1, 2):
		var ya: float = ys[j]
		var yb: float = ys[j + 1]
		var half := (yb - ya) / 2.0
		for i in range(0, xs.size() - 1, 2):
			var xa: float = xs[i]
			var xb: float = xs[i + 1]
			var far_b := absf((ya + yb) / 2.0 - H / 2.0) > 60.0 or (xb < -100.0 or xa > 110.0)
			var lod := 1 if far_b else 0
			var fmax := 5 if far_b else 4
			if ya < 0.0 and yb >= H and xa < 0.0 and xb > W: # a quadra do terreno: as fileiras abrem para o lote e os vizinhos
				var fl := tower_row(out, rng, xa, -10.0, yb, 0, 11.0, 17.0, 2, 4)
				var fr := tower_row(out, rng, 21.0, xb, yb, 0, 11.0, 17.0, 2, 4)
				near_rows += fl + fr
				yard_rows += [[fl, 5.0], [fr, 5.0]]
				var back := tower_row(out, rng, xa, xb, ya, 1, 10.0, 13.0, 2, 4)
				for t in back: # atrás do lote: chegam até o muro do fundo
					var r: Rect2 = t["rect"]
					if r.end.x > -1.0 and r.position.x < W + 1.0:
						r.size.y = -1.2 - ya
						t["rect"] = r
						t["cut"] = Vector2(0, -1)
						t["floors"] = mini(t["floors"], 3)
						t["win"] = [true, true, false, false]
				near_rows += back
				yard_rows.append([back.filter(func(t): return t["cut"] == Vector2.ZERO), 5.0])
			else:
				var rows_a := tower_row(out, rng, xa, xb, ya, 1, half * 0.55, half * 0.9, 2, fmax, lod)
				var rows_b := tower_row(out, rng, xa, xb, yb, 0, half * 0.55, half * 0.9, 2, fmax, lod)
				if not far_b:
					near_rows += rows_a + rows_b
					yard_rows += [[rows_a, (ya + yb) / 2.0], [rows_b, (ya + yb) / 2.0]]
	# os dois vizinhos do lote: empenas cegas para o terreno, com poucas janelinhas e a hera subindo
	var L := tower(out, rng, Rect2(-10.0, 13.0, 9.8, H - 13.0), 4, 0, {"cut": Vector2(-1, 0), "wall": Color("e0b8a0"),
		"shop": "cafe", "roof": "tile", "small": [[2, 1, 4.0], [2, 2, 6.0], [2, 2, 12.5], [2, 3, 9.0]], "ivy": [[2, 3.0, 7.5, 0.0]]})
	var A := tower(out, rng, Rect2(-10.0, -1.2, 9.8, 14.2), 2, 3, {"cut": Vector2(-1, 0), "wall": Color("d9cbb0"), "roof": "flat",
		"win": [false, false, false, true], "shop": "", "small": [[2, 1, 4.0], [2, 1, 9.0]], "ivy": [[2, 0.5, 5.0, 0.0], [2, 9.0, 12.5, 0.0]]})
	var R := tower(out, rng, Rect2(W + 0.2, 9.0, 8.8, H - 9.0), 3, 0, {"cut": Vector2(1, 0), "wall": Color("b8c9c0"),
		"shop": "flores", "roof": "flat", "small": [[3, 1, 14.0], [3, 2, 11.5], [3, 2, 15.0]], "ivy": [[3, 16.0, 20.5, 0.0]]})
	# fundo: muro de tijolo; à direita, o muro do quintal do vizinho com a mangueira por cima
	out["walls"] += [{"a": Vector2(-0.2, -0.2), "b": Vector2(W + 0.2, -0.2), "h": 2.6, "kind": "tijolo"},
		{"a": Vector2(W + 0.2, -0.2), "b": Vector2(W + 0.2, 9.0), "h": 2.4, "kind": "reboco"}]
	var yard := Rect2(W + 0.4, -1.0, 8.6, 10.0)
	_add(out, "mangueira", yard.position + Vector2(3.0, 4.0), 0.4, 1.15)
	out["live"].append({"kind": "varal", "poles": true, "sag": 0.15, "lines": [[Vector3(yard.position.x + 5.6, 1.9, 1.0), Vector3(yard.position.x + 5.6, 1.9, 7.8)]]})
	_add(out, "vaso", yard.position + Vector2(1.0, 8.8), 0.0, 1.1)
	_add(out, "gato", Vector2(W + 0.2, 4.5), PI / 2.0, 1.0, 2.4)
	# calçada da frente do lote: poste antigo, bicicleta encostada no café, lixeira e vasos
	_add(out, "poste_antigo", Vector2(W - 0.8, H + 1.4), 0.0)
	_add(out, "bicicleta", Vector2(-3.2, H + 0.55), PI / 2.0)
	_add(out, "lixeira_praca", Vector2(W + 1.4, H + 0.7), 0.0, 0.9)
	_add(out, "trepadeira_vaso", Vector2(-0.8, H + 0.45), 0.0, 1.0)
	# varais cruzando o vão lá no alto, de janela a janela
	out["live"].append({"kind": "varal", "lines": [[Vector3(-0.2, 7.2, 25.5), Vector3(W + 0.2, 6.6, 24.0)],
		[Vector3(-0.2, 7.8, 19.0), Vector3(W + 0.2, 7.0, 20.5)]]})
	# calçada: postes, carros estacionados e mesinhas na frente das lojas
	for k in range(-9, 11):
		var x := k * 13.0 + 3.0
		if x > -2.0 and x < W + 2.0:
			continue
		_add(out, "poste_antigo", Vector2(x, H + 1.4), 0.0)
		_add(out, "poste_antigo", Vector2(x + 6.5, H + 8.6), PI)
	for side in 2: # carros parados em vagas de 6,5 tiles (um não entra no outro); nada na frente do lote
		var x := -38.0 + side * 3.0
		while x < 54.0:
			if absf(x - W / 2.0) > 11.0 and rng.randf() < 0.55:
				var kind: String = ["carro_antigo", "hatch", "carro", "van", "moto", "hatch"][rng.randi() % 6]
				_add(out, kind, Vector2(x + rng.randf_range(-0.3, 0.3), H + 3.0 if side == 0 else H + 7.0), PI / 2.0 if side == 0 else -PI / 2.0)
				if kind != "moto": # tons foscos, pastel e terrosos; alguns com o farol aceso
					out["decor"][-1]["color"] = Color(CAR_TONES[rng.randi() % CAR_TONES.size()])
					out["decor"][-1]["lit"] = rng.randf() < 0.4
			x += 6.5
	for t in near_rows + [L, R]:
		var r: Rect2 = t["rect"]
		if t["shop"] in ["cafe", "padaria"] and t["front"] == 0 and absf(r.end.y - H) < 0.1:
			for k in 2: # mesinha com duas cadeiras
				var tp := Vector2(r.position.x + r.size.x * (0.35 + k * 0.35), H + 1.1)
				_add(out, "mesa_bistro", tp, 0.0, 0.9)
				_add(out, "cadeira_bistro", tp + Vector2(-0.75, 0.0), -PI / 2.0, 0.9)
				_add(out, "cadeira_bistro", tp + Vector2(0.75, 0.0), PI / 2.0, 0.9)
	street_life(out, rng, lot, near_rows + [L, R], vs)
	# quintais no miolo das quadras de perto (o do anexo e o do vizinho da direita já existem)
	var taken := Rect2(-10.5, -1.5, W + 21.5, H + 2.0)
	for yr in yard_rows:
		backyards(out, rng, yr[0], yr[1], taken)
	if not out["yard_lines"].is_empty(): # varais dos quintais: roupa balançando com o vento
		out["live"].append({"kind": "varal", "poles": true, "sag": 0.12, "lines": out["yard_lines"]})
	# chaminés dos fornos (padarias e cafés de perto) soltando fumaça
	for t in near_rows + [L]:
		if not t["shop"] in ["padaria", "cafe"]:
			continue
		var r: Rect2 = t["rect"]
		var y1: float = t["floors"] * t["fh"]
		var cp := Vector2(r.position.x + r.size.x * 0.75, r.get_center().y if t["roof"] == "tile" else r.position.y + r.size.y * 0.3)
		var span: float = r.size.y if t["front"] < 2 else r.size.x
		var top := y1 + 0.24 + span / 2.0 * tan(deg_to_rad(24.0)) + 0.9 if t["roof"] == "tile" else y1 + 1.8
		t["chimney"] = {"pos": cp, "top": top}
		out["smoke"].append(Vector3(cp.x, top + 0.25, cp.y))
	# luzinhas de festa cruzando a rua entre as sacadas, e uma no alto do lote, perto da rua
	var strands: Array = []
	for x in [-22.0, -13.0, W + 9.0, W + 18.0, W + 27.0]:
		strands.append([Vector3(x, 4.7, H + 0.05), Vector3(x + 3.0, 4.5, H + 9.95)])
	strands.append([Vector3(-0.2, 8.6, H - 2.0), Vector3(W + 0.2, 8.3, H - 3.0)])
	out["live"].append({"kind": "varal", "bulbs": true, "sag": 0.45, "lines": strands})
	# horizonte: colinas com mata e casinhas subindo a encosta, e uma serra clara mais longe
	ridges(out, rng, lot, [[245.0, 22.0, 48.0, "86a07a", ["7a9a6a", "8aa878", "6e8e60", "94aa80"]], [330.0, 45.0, 90.0, "a9b6aa"]])
	ridge_trees(out, rng, 0, 520, [["arvore", 3.0, 4.6], ["pinheiro", 3.0, 4.6], ["arvore", 2.6, 3.8]])
	for v in 9: # vilarejos na encosta: grupos de casinhas de telhado vermelho
		var a := TAU * (v + rng.randf_range(0.1, 0.7)) / 9.0
		for k in rng.randi_range(8, 16):
			var aa := a + rng.randf_range(-0.07, 0.07)
			var p := ridge_point(out["ridges"][0], aa, rng.randf_range(0.05, 0.45))
			var sz := Vector2(rng.randf_range(5.0, 8.0), rng.randf_range(4.5, 7.0))
			var th := tower(out, rng, Rect2(Vector2(p.x, p.z) - sz / 2.0, sz), rng.randi_range(1, 3), [0, 1, 2, 3][rng.randi() % 4],
				{"lod": 1, "roof": "tile" if rng.randf() < 0.85 else "flat", "shop": "", "balcony": false, "y0": p.y - 0.6})
			th["fh"] = 3.2
	out["live"].append({"kind": "aves", "n": 5, "pos": Vector3(W / 2.0, 18.0, H / 2.0)})
	# fiação cruzando a rua de fachada a fachada, e um varal de lampadinhas sobre as mesas do café
	var sag := 0.35
	var wires := [[Vector3(-6.0, 6.4, H + 0.05), Vector3(-4.5, 6.0, H + 9.95)], [Vector3(17.5, 6.2, H + 0.05), Vector3(19.0, 6.5, H + 9.95)],
		[Vector3(29.0, 6.6, H + 0.05), Vector3(27.5, 6.1, H + 9.95)]]
	out["live"].append({"kind": "varal", "bare": true, "sag": sag, "lines": wires})
	out["live"].append({"kind": "varal", "bulbs": true, "sag": 0.3, "lines": [[Vector3(-1.2, 3.3, H + 0.05), Vector3(-9.8, 2.85, H + 1.4)]]})
	# pombos: na fiação, no muro do fundo, no muro do quintal, nas platibandas do outro lado da rua
	# e ciscando na calçada do café
	var spots: Array = []
	for wi in 2:
		var w0: Vector3 = wires[wi][0]
		var w1: Vector3 = wires[wi][1]
		var u := rng.randf_range(0.25, 0.4)
		for k in 3:
			var q := w0.lerp(w1, u) - Vector3(0, sag * 4.0 * u * (1.0 - u), 0)
			spots.append({"pos": q, "yaw": PI / 2.0 if rng.randf() < 0.5 else -PI / 2.0})
			u += rng.randf_range(0.04, 0.09)
	for x in [3.2, 3.7, 8.6]:
		spots.append({"pos": Vector3(x, 2.72, -0.2), "yaw": rng.randf_range(-0.6, 0.6)})
	for z in [7.0, 7.5]:
		spots.append({"pos": Vector3(W + 0.2, 2.52, z), "yaw": -PI / 2.0 + rng.randf_range(-0.5, 0.5)})
	for t in near_rows:
		var r: Rect2 = t["rect"]
		if t["front"] == 1 and absf(r.position.y - (H + 10.0)) < 0.1 and t["roof"] == "flat" and r.end.x > -14.0 and r.position.x < W + 14.0:
			for k in rng.randi_range(1, 3):
				spots.append({"pos": Vector3(r.position.x + rng.randf_range(0.6, r.size.x - 0.6), t["floors"] * t["fh"] + 0.9, r.position.y + 0.1), "yaw": PI + rng.randf_range(-0.4, 0.4)})
	for k in 5:
		spots.append({"pos": Vector3(rng.randf_range(-9.0, -3.0), 0.05, H + rng.randf_range(0.4, 1.9)), "yaw": rng.randf() * TAU, "ground": true})
	out["live"].append({"kind": "pombos", "spots": spots})
	# mais vida na calçada: vasos nas portas, patinete, banco e um gato tomando sol
	for t in near_rows + [L, R]:
		var r: Rect2 = t["rect"]
		if t["front"] == 0 and absf(r.end.y - H) < 0.1 and r.end.x > -30.0 and r.position.x < W + 30.0 and rng.randf() < 0.6:
			_add(out, ["vaso", "trepadeira_vaso", "vaso_pequeno", "samambaia"][rng.randi() % 4], Vector2(r.position.x + 0.35, H + 0.35), rng.randf() * TAU, rng.randf_range(0.8, 1.0))
	_add(out, "banco_jardim", Vector2(W + 5.0, H + 1.5), PI)
	_add(out, "gato", Vector2(W + 3.6, H + 0.5), 0.8)
	_add(out, "patinete", Vector2(-11.5, H + 0.5), PI / 2.0)


## Miolo das quadras: atrás de cada prédio da fileira, um quintal até a linha do meio (mid), com
## muro dos lados e no fundo, chão de grama, cimentado ou terra, e o que a família tem lá: árvore
## de fruta, horta, telheiro, varal, mesa, churrasqueira, cachorro, vasos.
static func backyards(out: Dictionary, rng: RandomNumberGenerator, row: Array, mid: float, taken: Rect2) -> void:
	for i in row.size():
		var t: Dictionary = row[i]
		var r: Rect2 = t["rect"]
		var down: bool = t["front"] == 0 # fachada para +y: o quintal fica atrás, em y menor
		var y: Rect2 = Rect2(r.position.x, mid, r.size.x, r.position.y - mid) if down else Rect2(r.position.x, r.end.y, r.size.x, mid - r.end.y)
		if y.size.y < 2.0 or y.intersects(taken):
			continue
		# chão
		var roll := rng.randf()
		if roll < 0.5:
			out["patches"].append({"pos": y.get_center(), "size": y.size - Vector2(0.3, 0.3), "yaw": 0.0,
				"color": Color(["86b06a", "7aa35e", "93b872"][rng.randi() % 3]), "y": -0.075, "tex": "grama:0.25:0.6"})
		elif roll < 0.78:
			out["patches"].append({"pos": y.get_center(), "size": y.size - Vector2(0.3, 0.3), "yaw": 0.0, "color": Color("c9c1b2"), "y": -0.075, "tex": "cimento:0.3:0.7"})
		# muros: lado esquerdo (e o direito no último da fileira) e o fundo, do lado de cima da quadra só
		var h := rng.randf_range(1.7, 2.2)
		var kind := "tijolo" if rng.randf() < 0.45 else "reboco"
		var far_y := y.position.y if down else y.end.y
		out["walls"].append({"a": Vector2(y.position.x, y.position.y), "b": Vector2(y.position.x, y.end.y), "h": h, "kind": kind, "weeds": 1.5})
		if i == row.size() - 1:
			out["walls"].append({"a": Vector2(y.end.x, y.position.y), "b": Vector2(y.end.x, y.end.y), "h": h, "kind": kind, "weeds": 1.5})
		if down:
			out["walls"].append({"a": Vector2(y.position.x, far_y), "b": Vector2(y.end.x, far_y), "h": h, "kind": kind, "weeds": 1.5})
		# o que tem no quintal: cada coisa num canto livre
		var inner := y.grow(-0.9)
		var used: Array = []
		var spot := func(size: Vector2) -> Vector2:
			for k in 20:
				var p := Vector2(rng.randf_range(inner.position.x + size.x / 2.0, inner.end.x - size.x / 2.0),
					rng.randf_range(inner.position.y + size.y / 2.0, inner.end.y - size.y / 2.0))
				var box := Rect2(p - size / 2.0, size)
				if inner.encloses(box) and used.all(func(u): return not u.intersects(box)):
					used.append(box)
					return p
			return Vector2.INF
		var face := 0.0 if down else PI # de frente para a casa
		if rng.randf() < 0.6:
			var p: Vector2 = spot.call(Vector2(3.0, 3.0))
			if p != Vector2.INF:
				_add(out, ["mangueira", "limoeiro", "laranjeira", "jabuticabeira", "arvore", "bananeira"][rng.randi() % 6], p, rng.randf() * TAU, rng.randf_range(0.8, 1.05))
		if rng.randf() < 0.3: # telheiro no fundo
			var p: Vector2 = spot.call(Vector2(3.0, 2.6))
			if p != Vector2.INF:
				tower(out, rng, Rect2(p - Vector2(1.3, 1.0), Vector2(2.6, 2.0)), 1, 0 if not down else 1,
					{"fh": 2.3, "roof": "tile", "win": [false, false, false, false], "shop": "", "plain": true, "balcony": false})
		if rng.randf() < 0.35: # horta: canteiro de terra com pés de tomate, pimenta e morango
			var p: Vector2 = spot.call(Vector2(3.2, 1.6))
			if p != Vector2.INF:
				out["patches"].append({"pos": p, "size": Vector2(3.0, 1.3), "yaw": 0.0, "color": Color("7a5a3e"), "y": -0.03})
				for k in 4:
					_add(out, ["tomateiro", "pimenteira", "morangueiro", "tomateiro"][k], p + Vector2(-1.1 + k * 0.73, 0.0), rng.randf() * TAU, 0.75)
		if rng.randf() < 0.4:
			var p: Vector2 = spot.call(Vector2(1.2, 3.4))
			if p != Vector2.INF:
				out["yard_lines"].append([Vector3(p.x, 1.8, p.y - 1.5), Vector3(p.x, 1.8, p.y + 1.5)])
		var extra := rng.randf()
		if extra < 0.22:
			var p: Vector2 = spot.call(Vector2(2.6, 2.6))
			if p != Vector2.INF:
				_add(out, "mesa_rustica", p, 0.0, 0.9)
		elif extra < 0.34:
			var p: Vector2 = spot.call(Vector2(1.6, 1.4))
			if p != Vector2.INF:
				_add(out, "churrasqueira", p, face)
		elif extra < 0.46:
			var p: Vector2 = spot.call(Vector2(2.4, 1.6))
			if p != Vector2.INF:
				_add(out, "casinha_cachorro", p, face)
				_add(out, "cachorro", p + Vector2(1.1, 0.3), rng.randf() * TAU)
		for k in rng.randi_range(0, 3): # vasos encostados no muro
			var p := Vector2(y.position.x + 0.5, rng.randf_range(y.position.y + 0.6, y.end.y - 0.6))
			_add(out, ["vaso", "vaso_pequeno", "samambaia", "trepadeira_vaso"][rng.randi() % 4], p, rng.randf() * TAU, rng.randf_range(0.8, 1.1))


## Acabamento da rua da frente e do lote: faixas de pedestre, bueiros e tampas de esgoto,
## rachaduras, sujeira e folhas no meio-fio, sombra no pé das fachadas, hidrantes, caixotes,
## bicicletas e lixeiras; no lote, musgo junto às paredes e manchas de desgaste.
static func street_life(out: Dictionary, rng: RandomNumberGenerator, lot: Rect2, rows: Array, vs: Array) -> void:
	var W := lot.size.x
	var H := lot.size.y
	var road_top := -0.035 + 0.05
	var walk_top := 0.05
	var zebra := func(c: Vector2, along_x: bool, width: float, span: float) -> void: # faixas de pedestre
		var n := int(span / 0.7)
		for k in n:
			var o := -span / 2.0 + (k + 0.5) * span / n
			out["patches"].append({"pos": c + (Vector2(0, o) if along_x else Vector2(o, 0)), "size": Vector2(width, 0.4) if along_x else Vector2(0.4, width),
				"yaw": 0.0, "color": Color("e9e5da"), "y": -0.028})
	zebra.call(Vector2(W + 3.5, H + 5.0), true, 2.6, 5.6) # na frente do lote, perto da floricultura
	for v in vs:
		if v[0] > -60.0 and v[1] < 70.0:
			zebra.call(Vector2((v[0] + v[1]) / 2.0, H - 2.0), false, 2.6, v[1] - v[0] - 4.0)
			zebra.call(Vector2((v[0] + v[1]) / 2.0, H + 12.0), false, 2.6, v[1] - v[0] - 4.0)
	# tampas de esgoto (redondas) e bueiros (grelha junto ao meio-fio)
	for k in 9:
		var x := -34.0 + k * 10.0 + rng.randf_range(-2.0, 2.0)
		var z := H + 5.0 + rng.randf_range(-1.2, 1.2)
		out["blots"].append({"pos": Vector2(x, z), "r": Vector2(0.38, 0.38), "yaw": 0.0, "color": Color("4d4943"), "y": road_top + 0.004, "sides": 14})
		out["blots"].append({"pos": Vector2(x, z), "r": Vector2(0.3, 0.3), "yaw": 0.0, "color": Color("66615a"), "y": road_top + 0.005, "sides": 14})
		for e in [0, 1]:
			out["props"].append({"kind": "bueiro", "pos": Vector2(x + 4.0 + e * 1.5, H + 2.25 if e == 0 else H + 7.75), "yaw": 0.0, "y": road_top})
	# rachaduras suaves no paralelepípedo e na calçada
	for k in 40:
		var on_walk := rng.randf() < 0.4
		var z := (H + rng.randf_range(0.3, 1.7) if rng.randf() < 0.5 else H + rng.randf_range(8.3, 9.7)) if on_walk else H + rng.randf_range(2.6, 7.4)
		var p := Vector2(rng.randf_range(-40.0, 54.0), z)
		var yaw := rng.randf() * TAU
		for q in 3: # trinca em zigue-zague
			out["shade"].append({"pos": p, "r": Vector2(rng.randf_range(0.4, 0.8), 0.025), "yaw": yaw, "color": Color(0.12, 0.1, 0.08), "alpha": 0.35,
				"y": (walk_top if on_walk else road_top) + 0.004, "sides": 6})
			p += Vector2.from_angle(-yaw) * 0.6
			yaw += rng.randf_range(-0.7, 0.7)
	# sujeira e folhas juntando no pé do meio-fio, e sombra no pé das fachadas
	for z in [H + 2.15, H + 7.85]:
		var x := -40.0
		while x < 54.0:
			out["shade"].append({"pos": Vector2(x, z + (0.12 if z < H + 5.0 else -0.12)), "r": Vector2(rng.randf_range(0.8, 1.8), rng.randf_range(0.15, 0.3)), "yaw": 0.0,
				"color": Color(0.25, 0.2, 0.12), "alpha": rng.randf_range(0.15, 0.3), "soft": true, "y": road_top + 0.003, "sides": 10})
			if rng.randf() < 0.5:
				for k in rng.randi_range(2, 5):
					var r := rng.randf_range(0.06, 0.1)
					out["blots"].append({"pos": Vector2(x + rng.randfn(0, 0.5), z + (0.2 if z < H + 5.0 else -0.2) + rng.randfn(0, 0.08)), "r": Vector2(r, r * 0.6),
						"yaw": rng.randf() * TAU, "color": Color(["b08a4a", "8a9a4a", "a0703a", "c4a25a"][k % 4]), "y": road_top + 0.006, "sides": 4})
			x += rng.randf_range(1.2, 2.6)
	for z in [H + 0.25, H + 9.75]:
		var x := -40.0
		while x < 54.0:
			if not (z < H + 1.0 and x > -0.5 and x < W + 0.5): # o lote não tem fachada
				out["shade"].append({"pos": Vector2(x, z), "r": Vector2(0.9, 0.32), "yaw": 0.0, "color": Color(0.1, 0.1, 0.14), "alpha": 0.28, "soft": true,
					"y": walk_top + 0.004, "sides": 10})
			x += 1.2
	# hidrantes, caixotes, bicicletas e lixeiras na calçada
	for x in [-14.5, W + 7.5, 33.0]:
		out["props"].append({"kind": "hidrante", "pos": Vector2(x, H + 1.7), "yaw": 0.0, "y": walk_top})
	out["props"].append({"kind": "hidrante", "pos": Vector2(4.0, H + 8.3), "yaw": PI, "y": walk_top})
	for t in rows:
		var r: Rect2 = t["rect"]
		var front_y := r.end.y if t["front"] == 0 else r.position.y
		if absf(front_y - H) > 0.1 and absf(front_y - (H + 10.0)) > 0.1:
			continue
		var out_z := front_y + (0.55 if t["front"] == 0 else -0.55)
		var yaw := 0.0 if t["front"] == 0 else PI
		if t["shop"] == "padaria": # caixotes de entrega na porta
			out["props"].append({"kind": "caixotes", "pos": Vector2(r.position.x + 0.6, out_z + (0.5 if t["front"] == 0 else -0.5)), "yaw": yaw + PI / 2.0, "y": walk_top})
		var roll := rng.randf()
		if roll < 0.22:
			_add(out, "bicicleta", Vector2(r.position.x + r.size.x * rng.randf_range(0.3, 0.7), out_z), PI / 2.0, 1.0, walk_top)
		elif roll < 0.34:
			_add(out, "lixeira", Vector2(r.position.x + r.size.x * rng.randf_range(0.3, 0.7), out_z - (0.1 if t["front"] == 0 else -0.1)), yaw, 0.9, walk_top)
	# lote: musgo onde a parede faz sombra, terra mais escura nos cantos e desgaste no meio
	for k in 70:
		var side := rng.randi() % 3
		var p := Vector2(rng.randf_range(0.2, 1.3), rng.randf_range(0.5, H - 0.5)) if side == 0 else \
			(Vector2(W - rng.randf_range(0.2, 1.3), rng.randf_range(0.5, H - 0.5)) if side == 1 else Vector2(rng.randf_range(0.5, W - 0.5), rng.randf_range(0.2, 1.3)))
		out["shade"].append({"pos": p, "r": Vector2(rng.randf_range(0.5, 1.4), rng.randf_range(0.35, 0.8)), "yaw": rng.randf() * TAU,
			"color": Color(["3a5a2c", "46663a", "50603a"][k % 3]), "alpha": rng.randf_range(0.12, 0.22), "soft": true, "y": 0.006 + (k % 3) * 0.0004, "sides": 12})
	for k in 14:
		out["shade"].append({"pos": Vector2(rng.randf_range(2.0, W - 2.0), rng.randf_range(2.0, H - 2.0)), "r": Vector2(rng.randf_range(1.0, 2.6), rng.randf_range(0.7, 1.8)),
			"yaw": rng.randf() * TAU, "color": Color(["4a3a2a", "6a5a44", "8a7a62"][k % 3]), "alpha": rng.randf_range(0.08, 0.16), "soft": true, "y": 0.005, "sides": 14})
	for e in [0.25, W - 0.25]: # sombra no pé das paredes vizinhas
		for k in int(H / 1.2):
			out["shade"].append({"pos": Vector2(e, 0.6 + k * 1.2), "r": Vector2(0.4, 0.9), "yaw": 0.0, "color": Color(0.08, 0.08, 0.1), "alpha": 0.3, "soft": true, "y": 0.007, "sides": 10})
	for k in int(W / 1.2):
		out["shade"].append({"pos": Vector2(0.6 + k * 1.2, 0.25), "r": Vector2(0.9, 0.4), "yaw": 0.0, "color": Color(0.08, 0.08, 0.1), "alpha": 0.3, "soft": true, "y": 0.007, "sides": 10})
