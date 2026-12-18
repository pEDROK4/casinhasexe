class_name Traffic
extends Node
## Vida na rua: carros passando de vez em quando (cada um na sua mão) e pedestres nas
## calçadas, às vezes levando um cachorro. Aqui só se calcula onde cada um está;
## quem desenha é o 3D (view3d.gd).
## Coordenadas em tiles (x = coluna, y = linha), iguais às do Scenery.

const CAR_SPEED := Vector2(5.0, 9.0)   # tiles por segundo (mín, máx)
const WALK_SPEED := Vector2(0.9, 1.5)
const CAR_EVERY := Vector2(2.0, 9.0)   # segundos entre um carro e outro (sorteado)
const PED_EVERY := Vector2(5.0, 14.0)
const SKIN := ["f2c9a0", "e0ac7e", "c68a5a", "8d5a3b", "5c3a24"]
const HAIR := ["2b1d14", "5c3a24", "d9b24a", "1c1c1e", "a0522d", "d8d8d8"]
const SHIRT := ["e53935", "1e88e5", "43a047", "fdd835", "8e24aa", "fb8c00", "f4f1ea", "263238", "ec407a"]
const PANTS := ["2e3f63", "3a3d44", "6b4a2b", "8d939b", "1c1c1e", "c9b48a"]
const DOG := ["a0703f", "f3e0b0", "2b2b2e", "d9a35b", "f4f1ea"]

var agents: Array = [] # {id, kind: car|ped|dog, pos: Vector2, dir: ±1, speed, phase, cores...}
var _next_id := 1
var _car_timer := 0.5
var _ped_timer := 1.5
var _rng := RandomNumberGenerator.new()
var _roads: Array = [] # {axis: "x" (horizontal) ou "z" (vertical), lanes: {dir: coordenada da faixa}, center}
var _walks: Array = [] # y das duas calçadas da rua principal
var _cx := 0.0


## Terreno de outro tamanho: as ruas mudam de lugar, então começa tudo de novo.
func reset(cols: int, rows: int) -> void:
	agents.clear()
	_roads.clear()
	_walks.clear()
	setup(cols, rows)


func setup(cols: int, rows: int) -> void:
	var sc := Scenery.generate(cols, rows)
	_cx = sc["cx"]
	var road_z: float = sc["road_z"]
	var far_z: float = sc["far_z"]
	var rw := Scenery.ROAD_W
	# cada um anda pela direita (como no Brasil); a rua da frente do terreno vem primeiro
	for z0 in sc["hroads"]:
		var r := {"axis": "x", "lanes": {1: z0 + rw - 1.25, -1: z0 + 1.25}, "center": _cx, "mid": z0 + rw / 2.0}
		if is_equal_approx(z0, road_z):
			_roads.push_front(r)
		else:
			_roads.append(r)
	for x0 in sc["vroads"]:
		_roads.append({"axis": "z", "lanes": {1: x0 + 1.25, -1: x0 + rw - 1.25}, "center": rows / 2.0, "mid": x0 + rw / 2.0})
	_walks = [rows + 1.15, far_z + 0.4]
	_rng.randomize()


func _process(dt: float) -> void:
	_car_timer -= dt
	if _car_timer <= 0.0:
		_car_timer = _rng.randf_range(CAR_EVERY.x, CAR_EVERY.y)
		_spawn_car()
	_ped_timer -= dt
	if _ped_timer <= 0.0:
		_ped_timer = _rng.randf_range(PED_EVERY.x, PED_EVERY.y)
		_spawn_ped()
	for a in agents:
		var v: float = a["speed"]
		var along := 1 if a.get("axis", "x") == "z" else 0 # 0 = anda em x, 1 = anda em y
		if a["kind"] == "car": # não atravessa o carro da frente: segura a velocidade dele
			for b in agents:
				if b != a and b["kind"] == "car" and b["road"] == a["road"] and b["dir"] == a["dir"] and b["model"] != "bicicleta":
					var gap: float = (b["pos"][along] - a["pos"][along]) * a["dir"]
					if gap > 0.0 and gap < 6.0:
						v = minf(v, b["speed"] * clampf((gap - 3.5) / 2.5, 0.0, 1.0))
		a["pos"][along] += v * a["dir"] * dt
		a["phase"] += v * dt * 5.0
	for i in range(agents.size() - 1, -1, -1): # quem já passou some
		var a: Dictionary = agents[i]
		if a["kind"] == "car":
			var rd: Dictionary = _roads[a["road"]]
			var at: float = a["pos"].y if rd["axis"] == "z" else a["pos"].x
			if (at - rd["center"]) * a["dir"] > 125.0:
				agents.remove_at(i)
		elif (a["pos"].x - _cx) * a["dir"] > 70.0:
			agents.remove_at(i)


func _new(kind: String, pos: Vector2, dir: int, speed: float) -> Dictionary:
	var a := {"id": _next_id, "kind": kind, "pos": pos, "dir": dir, "speed": speed, "phase": _rng.randf() * TAU}
	_next_id += 1
	agents.append(a)
	return a


func _spawn_car() -> void:
	var dir := 1 if _rng.randf() < 0.5 else -1
	# metade dos carros passa na rua da frente; o resto em qualquer rua do bairro
	var ri := 0 if _rng.randf() < 0.45 else _rng.randi() % _roads.size()
	var rd: Dictionary = _roads[ri]
	var c: float = rd["center"] - 120.0 * dir
	# 12% motos, 8% bicicletas (bem no cantinho da faixa), o resto carros de vários modelos
	var roll := _rng.randf()
	var model: String = "moto" if roll < 0.12 else ("bicicleta" if roll < 0.2 else Catalog.CAR_MODELS[_rng.randi() % Catalog.CAR_MODELS.size()])
	var lane: float = rd["lanes"][dir]
	if model == "bicicleta":
		lane += signf(lane - float(rd["mid"])) * 0.75
	var start := Vector2(lane, c) if rd["axis"] == "z" else Vector2(c, lane)
	for b in agents: # não nasce em cima de outro carro
		if b["kind"] == "car" and b["road"] == ri and b["dir"] == dir and b["pos"].distance_to(start) < 8.0:
			return
	var speed := _rng.randf_range(CAR_SPEED.x, CAR_SPEED.y)
	if model == "moto":
		speed = _rng.randf_range(7.0, 10.0)
	elif model == "bicicleta":
		speed = _rng.randf_range(2.2, 3.4)
	var a := _new("car", start, dir, speed)
	a["road"] = ri
	a["axis"] = rd["axis"]
	a["model"] = model
	if model == "moto" or model == "bicicleta": # piloto
		a["skin"] = Color(SKIN[_rng.randi() % SKIN.size()])
		a["shirt"] = Color(SHIRT[_rng.randi() % SHIRT.size()])
		a["pants"] = Color(PANTS[_rng.randi() % PANTS.size()])
		a["hair"] = Color(HAIR[_rng.randi() % HAIR.size()])
	a["color"] = Scenery.CAR_COLORS[_rng.randi() % Scenery.CAR_COLORS.size()]


func _spawn_ped() -> void:
	var dir := 1 if _rng.randf() < 0.5 else -1
	var walk: float = _walks[_rng.randi() % _walks.size()]
	var pos := Vector2(_cx - 65.0 * dir, walk + _rng.randf_range(-0.12, 0.12))
	var p := _new("ped", pos, dir, _rng.randf_range(WALK_SPEED.x, WALK_SPEED.y))
	p["skin"] = Color(SKIN[_rng.randi() % SKIN.size()])
	p["hair"] = Color(HAIR[_rng.randi() % HAIR.size()])
	p["shirt"] = Color(SHIRT[_rng.randi() % SHIRT.size()])
	p["pants"] = Color(PANTS[_rng.randi() % PANTS.size()])
	if _rng.randf() < 0.35: # passeando com o cachorro, um pouco à frente
		var d := _new("dog", pos + Vector2(0.9 * dir, 0.3), dir, p["speed"])
		d["color"] = Color(DOG[_rng.randi() % DOG.size()])


## Bonequinho quadradão: [centro, tamanho, cor, balanço]; balanço ±1 = perna/braço que vai
## para a frente/trás ao andar. Olha para +z (o 3D gira para o lado em que ele anda).
static func person_parts(a: Dictionary) -> Array:
	return [
		[Vector3(-0.08, 0.25, 0), Vector3(0.11, 0.5, 0.13), a["pants"], 1.0],
		[Vector3(0.08, 0.25, 0), Vector3(0.11, 0.5, 0.13), a["pants"], -1.0],
		[Vector3(0, 0.71, 0), Vector3(0.32, 0.44, 0.18), a["shirt"], 0.0],
		[Vector3(-0.21, 0.72, 0), Vector3(0.08, 0.4, 0.1), a["shirt"], -1.0],
		[Vector3(0.21, 0.72, 0), Vector3(0.08, 0.4, 0.1), a["shirt"], 1.0],
		[Vector3(0, 1.04, 0), Vector3(0.22, 0.22, 0.22), a["skin"], 0.0],
		[Vector3(0, 1.16, -0.02), Vector3(0.24, 0.07, 0.25), a["hair"], 0.0],
	]


## Piloto sentado (moto: de capacete; bicicleta: pernas pedalando). Mesmo formato de person_parts.
static func rider_parts(a: Dictionary) -> Array:
	var moto: bool = a["model"] == "moto"
	var hip := 0.6 if moto else 0.43 # altura do banco (ver os modelos da moto e da bicicleta)
	var z0 := -0.14 if moto else -0.1
	var parts := [
		[Vector3(0, hip + 0.22, z0 + 0.04), Vector3(0.3, 0.42, 0.18), a["shirt"], 0.0],
		[Vector3(0, hip + 0.54, z0 + 0.08), Vector3(0.22, 0.22, 0.22), a["skin"], 0.0],
		[Vector3(-0.17, hip + 0.28, z0 + 0.2), Vector3(0.08, 0.08, 0.32), a["shirt"], 0.0],
		[Vector3(0.17, hip + 0.28, z0 + 0.2), Vector3(0.08, 0.08, 0.32), a["shirt"], 0.0],
	]
	for sx in [-1.0, 1.0]:
		parts.append([Vector3(0.09 * sx, hip, z0 + 0.12), Vector3(0.11, 0.1, 0.26), a["pants"], 0.0]) # coxa
		parts.append([Vector3(0.12 * sx, hip - 0.2, z0 + 0.24), Vector3(0.1, 0.3, 0.1), a["pants"], 0.0 if moto else sx]) # canela
	if moto:
		parts.append([Vector3(0, hip + 0.58, z0 + 0.07), Vector3(0.27, 0.22, 0.28), a["shirt"].darkened(0.4), 0.0]) # capacete
		parts.append([Vector3(0, hip + 0.56, z0 + 0.22), Vector3(0.2, 0.08, 0.01), Color("2a3a48"), 0.0])        # viseira
	else:
		parts.append([Vector3(0, hip + 0.66, z0 + 0.08), Vector3(0.24, 0.07, 0.25), a["hair"], 0.0])
	return parts


static func dog_parts(a: Dictionary) -> Array:
	var c: Color = a["color"]
	return [
		[Vector3(0, 0.28, 0), Vector3(0.18, 0.15, 0.42), c, 0.0],
		[Vector3(0.06, 0.1, 0.15), Vector3(0.05, 0.2, 0.05), c.darkened(0.15), 1.0],
		[Vector3(-0.06, 0.1, 0.15), Vector3(0.05, 0.2, 0.05), c.darkened(0.15), -1.0],
		[Vector3(0.06, 0.1, -0.15), Vector3(0.05, 0.2, 0.05), c.darkened(0.15), -1.0],
		[Vector3(-0.06, 0.1, -0.15), Vector3(0.05, 0.2, 0.05), c.darkened(0.15), 1.0],
		[Vector3(0, 0.4, 0.25), Vector3(0.15, 0.14, 0.16), c, 0.0],
		[Vector3(0, 0.37, 0.35), Vector3(0.08, 0.06, 0.06), c.darkened(0.3), 0.0],
		[Vector3(0, 0.36, -0.25), Vector3(0.04, 0.04, 0.14), c, 0.0],
	]
