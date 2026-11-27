class_name Scenery
extends RefCounted
## Cenário em volta do terreno (rua, calçadas, casas, carros, árvores): só decoração.
## É gerado uma vez com semente fixa e usado pelo 3D (view3d.gd) e pelo 2D (scenery_view.gd),
## para os dois mostrarem exatamente a mesma vizinhança.
## Coordenadas em tiles: x = coluna, y = linha (no 3D o y vira z).
## A rua passa pela FRENTE do terreno (a borda de baixo no 2D).

const SIDEWALK_W := 1.6
const ROAD_W := 5.0
const GRASS_OUT := Color("7fb468")
const ROAD_COL := Color("3b3e45")
const SIDEWALK_COL := Color("cfc9bd")
const LINE_COL := Color("e8d56a")
const CHIMNEY_COL := Color("9a5a48")
const CAR_COLORS := ["c0392b", "2e86c1", "27ae60", "f1c40f", "8e44ad", "ecf0f1", "e67e22"]
const WALL_COLORS := ["e8dcc4", "cfe0e8", "f0cfd0", "f1e4a8", "d8d8d2", "c9dfc4", "e6c9a8"]
const ROOF_COLORS := ["a8473a", "6b5545", "4f5560", "8a5a2b", "7a3b2a"]
const DOOR_COLORS := ["8a5a2b", "2e4a6b", "7a2b2b", "3d6b4a"]
const ROOF_OVERHANG := 0.5

static var _cache := {}


## Tudo o que existe em volta de um terreno cols x rows. Sempre o mesmo resultado.
static func generate(cols: int, rows: int) -> Dictionary:
	var key := Vector2i(cols, rows)
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var rows_f := float(rows)
	var cx := cols / 2.0
	var road_z := rows_f + SIDEWALK_W
	var far_z := road_z + ROAD_W
	var out := {"cx": cx, "road_z": road_z, "far_z": far_z,
		"cars": [], "street_trees": [], "posts": [], "houses": [], "trees": []}

	# carros estacionados nas duas pistas
	for i in 6:
		var near := i % 2 == 0
		var x := cx - 66.0 + i * 24.0 + rng.randf_range(-6.0, 6.0)
		var lane := road_z + (1.15 if near else ROAD_W - 1.15)
		var col: String = CAR_COLORS[rng.randi() % CAR_COLORS.size()]
		out["cars"].append({"pos": Vector2(x, lane), "yaw": PI / 2 if near else -PI / 2,
			"parts": Models.sort_top_down(Models.parts_colored("carro", col))})

	# árvores na calçada (fora da frente do terreno) e postes do outro lado
	var tx := cx - 80.0
	while tx < cx + 80.0:
		if absf(tx - cx) > cols / 2.0 + 4.0:
			out["street_trees"].append(Vector2(tx, rows_f + 0.8))
		out["posts"].append(Vector2(tx + 4.0, far_z + 0.8))
		tx += 8.0

	# casas: do lado do terreno (olhando para a rua), atrás dele e do outro lado da rua
	var lot := Rect2(-3, -3, cols + 6, rows + 6)
	var placed: Array = []
	for j in 5:
		for i in range(-6, 7):
			var w := rng.randf_range(8.0, 10.0)
			var d := rng.randf_range(7.0, 9.0)
			var hx := cx + 13.0 * i
			var hz := rows_f - 5.0 - 12.0 * j
			var r := Rect2(hx - w / 2.0 - 1.0, hz - d / 2.0 - 1.0, w + 2.0, d + 2.0)
			if r.intersects(lot) or rng.randf() < 0.12:
				continue
			out["houses"].append(_house(Vector2(hx, hz), w, d, 0.0, rng))
			placed.append(r)
	for i in range(-6, 7):
		var w2 := rng.randf_range(8.0, 10.0)
		var d2 := rng.randf_range(7.0, 9.0)
		var hx2 := cx + 13.0 * i
		var hz2 := far_z + SIDEWALK_W + 3.0 + d2 / 2.0
		if rng.randf() < 0.12:
			continue
		out["houses"].append(_house(Vector2(hx2, hz2), w2, d2, PI, rng)) # de frente para a rua
		placed.append(Rect2(hx2 - w2 / 2.0 - 1.0, hz2 - d2 / 2.0 - 1.0, w2 + 2.0, d2 + 2.0))

	# árvores e arbustos espalhados pelos quintais
	for k in 90:
		var p := Vector2(cx + rng.randf_range(-90.0, 90.0), rng.randf_range(-50.0, rows_f + 40.0))
		var yaw := rng.randf() * TAU
		var sc := rng.randf_range(0.8, 1.4)
		var tree := rng.randf() < 0.75
		if lot.grow(2.0).has_point(p) or (p.y > rows_f - 1.0 and p.y < far_z + SIDEWALK_W + 1.0):
			continue
		var blocked := false
		for r in placed:
			if r.grow(1.5).has_point(p):
				blocked = true
				break
		if not blocked:
			out["trees"].append({"type": "arvore" if tree else "arbusto", "pos": p, "yaw": yaw, "scale": sc})

	_cache[key] = out
	return out


## Uma casa de vizinho. A frente fica no lado +y local; `yaw` gira a casa inteira (3D: em torno de Y).
static func _house(pos: Vector2, w: float, d: float, yaw: float, rng: RandomNumberGenerator) -> Dictionary:
	var wall := Color(WALL_COLORS[rng.randi() % WALL_COLORS.size()])
	var roof := Color(ROOF_COLORS[rng.randi() % ROOF_COLORS.size()])
	var door := Color(DOOR_COLORS[rng.randi() % DOOR_COLORS.size()])
	var chimney := 1 if rng.randf() < 0.5 else -1
	return {"pos": pos, "w": w, "d": d, "yaw": yaw, "wall": wall, "roof": roof, "door": door, "chimney": chimney}
