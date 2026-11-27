class_name View3D
extends Node3D
## Visão 3D da casa/terreno. Lê o BuildData e gera a geometria; não altera nada.
## 1 tile = 1 unidade. Eixos: x = coluna, z = linha (igual ao 2D), y = altura.
## Toda a geometria são caixas, desenhadas com MultiMesh (poucas chamadas de desenho).

# Exposição: se a cena ficar clara demais, diminua; se ficar escura, aumente.
const SUN_ENERGY := 0.35
const AMBIENT_ENERGY := 0.25

const WALL_H := 1.6
const WALL_T := 0.18
const DOOR_H := 1.3
const SILL_H := 0.5
const WIN_TOP := 1.2
const GROUND_T := 0.12 # espessura do chão base
const FLOOR_T := 0.05  # espessura dos pisos

const WALL_COL := Color("c9c1b3")
const DOOR_COL := Color("8a5a2b")
const GLASS_COL := Color(0.62, 0.84, 1.0, 0.35)
const SOIL_COL := Color("5b4636")
const POOL_RIM := Color("e3e6e8")

# Cenário em volta (só visual, não dá para interagir)
const GRASS_OUT := Color("7fb468")
const ROAD_COL := Color("3b3e45")
const SIDEWALK_COL := Color("cfc9bd")
const LINE_COL := Color("e8d56a")
const SIDEWALK_W := 1.6
const ROAD_W := 5.0
const CAR_COLORS := ["c0392b", "2e86c1", "27ae60", "f1c40f", "8e44ad", "ecf0f1", "e67e22"]
const WALL_COLORS := ["e8dcc4", "cfe0e8", "f0cfd0", "f1e4a8", "d8d8d2", "c9dfc4", "e6c9a8"]
const ROOF_COLORS := ["a8473a", "6b5545", "4f5560", "8a5a2b", "7a3b2a"]
const DOOR_COLORS := ["8a5a2b", "2e4a6b", "7a2b2b", "3d6b4a"]
const HALF_H := 0.8
const FENCE_H := 0.95
const WOOD_COL := Color("a8814f")
const CAP_COL := Color("a9a193")
const SKIRT_COL := Color("b3ab9d")
const FRAME_COL := Color("f2efe9")
const HANDLE_COL := Color("d4b24a")

var data: BuildData
var shadows := true      # desligue para miniaturas
var transparent := false # fundo transparente (miniaturas)
var terrain := true      # desenhar chão/pisos (desligado nas miniaturas de móveis/paredes)
var surroundings := true # rua, casas e árvores em volta (só visual; desligado nas miniaturas)
var cam: Camera3D
var light: DirectionalLight3D
var env: Environment
var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(50.0)
var dist := 26.0
var target := Vector3.ZERO

var _geo: Node3D
var _opaque: Array = [] # [Transform3D, Color]
var _glass: Array = []
var _framed := false


func _ready() -> void:
	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.shadow_enabled = shadows
	light.light_energy = SUN_ENERGY
	add_child(light)

	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if transparent else Environment.BG_COLOR
	env.background_color = Color(0.62, 0.80, 0.93)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC # comprime os claros em vez de estourar em branco
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	cam = Camera3D.new()
	cam.fov = 50
	cam.near = 0.5 # plano de corte afastado = mais precisão de profundidade (evita z-fighting)
	cam.far = 600
	add_child(cam)
	_update_cam()


func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	if on:
		cam.make_current()


# ---------- Câmera ----------

func _update_cam() -> void:
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)


func _ground_axes() -> Array:
	return [Vector3(cos(yaw), 0, -sin(yaw)), Vector3(-sin(yaw), 0, -cos(yaw))] # direita, frente


## Chamado pelo controlador com os eventos de mouse enquanto o 3D está ativo.
func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var m: int = event.button_mask
		if m & MOUSE_BUTTON_MASK_MIDDLE or (m & MOUSE_BUTTON_MASK_LEFT and event.shift_pressed):
			var ax := _ground_axes()
			var k := dist * 0.0016
			target -= ax[0] * event.relative.x * k
			target += ax[1] * event.relative.y * k
			_update_cam()
		elif m & MOUSE_BUTTON_MASK_LEFT or m & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= event.relative.x * 0.006
			pitch = clampf(pitch + event.relative.y * 0.006, 0.1, 1.45)
			_update_cam()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(4.0, dist * 0.9)
			_update_cam()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(170.0, dist / 0.9)
			_update_cam()


func _process(dt: float) -> void:
	var d := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)))
	var rot := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	if d == Vector2.ZERO and rot == 0.0:
		return
	var ax := _ground_axes()
	target += (ax[0] * d.x + ax[1] * d.y) * dist * 0.6 * dt
	yaw -= rot * 1.6 * dt
	_update_cam()


# ---------- Geração da geometria ----------

func rebuild() -> void:
	if _geo != null:
		remove_child(_geo)
		_geo.queue_free()
	_geo = Node3D.new()
	add_child(_geo)
	_opaque.clear()
	_glass.clear()

	if terrain:
		_build_terrain()
	_build_walls()
	_build_objects()
	if surroundings:
		_build_surroundings()

	_geo.add_child(_make_multimesh(_opaque, false))
	if not _glass.is_empty():
		_geo.add_child(_make_multimesh(_glass, true))
	if not _framed:
		_framed = true
		target = Vector3(data.cols / 2.0, 0, data.rows / 2.0)
		dist = maxf(data.cols, data.rows) * 1.25 # enquadra o terreno todo
		_update_cam()


## Enquadra a câmera num ponto (usado pelas miniaturas).
func frame(center: Vector3, distance: float) -> void:
	_framed = true
	target = center
	dist = distance
	_update_cam()


func _make_multimesh(items: Array, glass: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new() # caixa unitária; cada instância escala e gira
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	# sem brilho especular: evita ruído no cálculo de luz de algumas placas de vídeo
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if glass:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = mat
	return mi


func _box(center: Vector3, size: Vector3, col: Color, glass := false) -> void:
	var item := [Transform3D(Basis.from_scale(size), center), col]
	(_glass if glass else _opaque).append(item)


## Caixa em coordenadas locais de `parent` (usado nos móveis girados).
func _box_in(parent: Transform3D, local_center: Vector3, size: Vector3, col: Color, local_basis := Basis.IDENTITY) -> void:
	_opaque.append([parent * Transform3D(local_basis * Basis.from_scale(size), local_center), col])


func _build_terrain() -> void:
	_box(Vector3(data.cols / 2.0, -GROUND_T - 0.15, data.rows / 2.0), Vector3(data.cols, 0.3, data.rows), SOIL_COL)
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			var shade := 0.04 if (x + y) % 2 == 0 else 0.0 # xadrez leve ajuda a ler a escala
			var f := data.get_floor(c)
			if f == "piscina":
				# sem chão aqui: a água fica um pouco abaixo do nível do terreno
				_box(Vector3(x + 0.5, -GROUND_T + 0.04, y + 0.5), Vector3(1, 0.08, 1), Color.html(Catalog.FLOORS[f]["color"]).darkened(shade))
				continue
			var g: Dictionary = Catalog.GROUNDS[data.get_ground(c)]
			_box(Vector3(x + 0.5, -GROUND_T / 2.0, y + 0.5), Vector3(1, GROUND_T, 1), Color.html(g["color"]).darkened(shade))
			if f != "":
				_box(Vector3(x + 0.5, FLOOR_T / 2.0, y + 0.5), Vector3(1, FLOOR_T, 1), Color.html(Catalog.FLOORS[f]["color"]).darkened(shade))
	_build_pool_rims()


## Borda de pedra da piscina: aparece sozinha onde um tile de piscina encosta num que não é.
func _build_pool_rims() -> void:
	var dirs := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			if data.get_floor(c) != "piscina":
				continue
			for dv in dirs:
				if data.get_floor(c + dv) == "piscina":
					continue
				var mid := Vector3(x + 0.5 + dv.x * 0.5, 0.05, y + 0.5 + dv.y * 0.5)
				var size := Vector3(0.3, 0.1, 1.3) if dv.x != 0 else Vector3(1.3, 0.1, 0.3)
				_box(mid, size, POOL_RIM)


func _build_walls() -> void:
	for y in data.rows + 1:
		for x in data.cols:
			if data.hwalls[y][x] != "":
				_edge(Vector3i(x, y, 0), data.hwalls[y][x])
	for y in data.rows:
		for x in data.cols + 1:
			if data.vwalls[y][x] != "":
				_edge(Vector3i(x, y, 1), data.vwalls[y][x])


func _along(e: Vector3i, n: int) -> Vector3i:
	return e + (Vector3i(n, 0, 0) if e.z == 0 else Vector3i(0, n, 0))


## Tamanho de uma caixa alinhada à aresta: `along` ao longo dela, `thick` na espessura.
func _sz(horiz: bool, along: float, h: float, thick: float) -> Vector3:
	return Vector3(along, h, thick) if horiz else Vector3(thick, h, along)


func _edge(e: Vector3i, id: String) -> void:
	var horiz := e.z == 0
	var ax := Vector3.RIGHT if horiz else Vector3.BACK
	var o := Vector3(e.x, 0, e.y)
	var t := WALL_T
	if id == "wall" or id == "half_wall":
		var wh := WALL_H if id == "wall" else HALF_H
		_box(o + ax * 0.5 + Vector3.UP * wh / 2.0, _sz(horiz, 1.0 + t, wh, t), WALL_COL)
		_box(o + ax * 0.5 + Vector3.UP * (wh + 0.02), _sz(horiz, 1.0 + t + 0.02, 0.04, t + 0.05), CAP_COL)   # capa
		_box(o + ax * 0.5 + Vector3.UP * 0.06, _sz(horiz, 1.0 + t + 0.02, 0.12, t + 0.04), SKIRT_COL)       # rodapé
		return
	if id == "fence" or id == "gate":
		_fence_edge(o, ax, horiz, id == "gate")
		return

	# aberturas: sequências "conexas" viram uma só (igual ao 2D)
	var linked := id.ends_with("_linked")
	if linked and data.get_wall_edge(_along(e, -1)) == id:
		return
	var n := 1
	while linked and data.get_wall_edge(_along(e, n)) == id:
		n += 1
	var length := float(n)

	for a in [0.0, length]: # postes nas pontas (também fecham os cantos)
		_box(o + ax * a + Vector3.UP * WALL_H / 2.0, Vector3(t, WALL_H, t), WALL_COL)

	if id.begins_with("door"):
		var lintel := WALL_H - DOOR_H
		_box(o + ax * length / 2.0 + Vector3.UP * (DOOR_H + lintel / 2.0), _sz(horiz, length, lintel, t), WALL_COL)
		var leaf_dir := Vector3(0, 0, -1) if horiz else Vector3(1, 0, 0) # abre para o mesmo lado do 2D
		var hinges: Array = [[t / 2.0, length - t]] if n == 1 else [[t / 2.0, length / 2.0 - t / 2.0], [length - t / 2.0, length / 2.0 - t / 2.0]]
		for h in hinges:
			var leaf_len: float = h[1]
			var sz := Vector3(0.05, DOOR_H, leaf_len) if horiz else Vector3(leaf_len, DOOR_H, 0.05)
			_box(o + ax * h[0] + leaf_dir * leaf_len / 2.0 + Vector3.UP * DOOR_H / 2.0, sz, DOOR_COL)
			_box(o + ax * h[0] + leaf_dir * (leaf_len - 0.1) + Vector3.UP * 0.65, Vector3(0.09, 0.05, 0.09), HANDLE_COL) # maçaneta
	elif id.begins_with("window"):
		_box(o + ax * length / 2.0 + Vector3.UP * SILL_H / 2.0, _sz(horiz, length, SILL_H, t), WALL_COL)
		var top := WALL_H - WIN_TOP
		_box(o + ax * length / 2.0 + Vector3.UP * (WIN_TOP + top / 2.0), _sz(horiz, length, top, t), WALL_COL)
		_box(o + ax * length / 2.0 + Vector3.UP * (SILL_H + WIN_TOP) / 2.0, _sz(horiz, length - t, WIN_TOP - SILL_H, 0.03), GLASS_COL, true)
		# moldura, divisória horizontal e uma vertical por tile
		var wh := WIN_TOP - SILL_H
		var mid := Vector3.UP * (SILL_H + WIN_TOP) / 2.0
		_box(o + ax * length / 2.0 + Vector3.UP * (SILL_H + 0.02), _sz(horiz, length - t, 0.04, 0.09), FRAME_COL)
		_box(o + ax * length / 2.0 + Vector3.UP * (WIN_TOP - 0.02), _sz(horiz, length - t, 0.04, 0.09), FRAME_COL)
		_box(o + ax * length / 2.0 + mid, _sz(horiz, length - t, 0.03, 0.07), FRAME_COL)
		for i in range(n + 1):
			var a := t / 2.0 + 0.02 if i == 0 else (length - t / 2.0 - 0.02 if i == n else float(i))
			_box(o + ax * a + mid, _sz(horiz, 0.04, wh, 0.09), FRAME_COL)


## Cerca (postes + duas travessas) ou portão (postes grossos + folha aberta).
func _fence_edge(o: Vector3, ax: Vector3, horiz: bool, gate: bool) -> void:
	var pt := 0.12 if gate else 0.08
	var posts: Array = [0.0, 1.0] if gate else [0.0, 0.5, 1.0]
	for a in posts:
		_box(o + ax * a + Vector3.UP * FENCE_H / 2.0, Vector3(pt, FENCE_H, pt), WOOD_COL)
	if not gate:
		for y in [0.35, 0.7]:
			_box(o + ax * 0.5 + Vector3.UP * y, _sz(horiz, 1.0, 0.07, 0.04), WOOD_COL)
		return
	var leaf_dir := Vector3(0, 0, -1) if horiz else Vector3(1, 0, 0) # abre como as portas
	var ln := 1.0 - pt
	var hinge := o + ax * (pt / 2.0)
	for y in [0.3, 0.7]:
		var rail := Vector3(0.04, 0.07, ln) if horiz else Vector3(ln, 0.07, 0.04)
		_box(hinge + leaf_dir * ln / 2.0 + Vector3.UP * y, rail, WOOD_COL)
	_box(hinge + leaf_dir * (ln - 0.03) + Vector3.UP * 0.5, Vector3(0.05, 0.5, 0.05), WOOD_COL)


func _build_objects() -> void:
	for o in data.objects:
		var rect := BuildData.object_rect(o["type"], o["pos"], o["rot"])
		var c2 := (Vector2(rect.position) + Vector2(rect.size) / 2.0) / BuildData.SUB
		# o 2D gira no sentido horário visto de cima; no 3D isso é -ângulo em torno de Y
		var xf := Transform3D(Basis(Vector3.UP, -deg_to_rad(o["rot"])), Vector3(c2.x, 0, c2.y))
		for part in Models.parts(o["type"]):
			_box_in(xf, part[0], part[1], part[2])


# ---------- Cenário em volta (rua, casas, árvores, carros) ----------
## Tudo aqui é decoração fixa gerada com uma semente: sempre igual, sem dados nem cliques.
## A rua passa pela FRENTE do terreno (a borda de baixo no 2D).

func _build_surroundings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var rows_f := float(data.rows)
	var cx := data.cols / 2.0
	var big := 600.0
	# chão amplo, um pouco abaixo do terreno (não briga com ele e esconde a borda de "ilha")
	_box(Vector3(cx, -0.55, rows_f / 2.0), Vector3(big, 1.0, big), GRASS_OUT)

	# calçada, rua e calçada do outro lado
	var road_z := rows_f + SIDEWALK_W
	_box(Vector3(cx, 0.03, rows_f + SIDEWALK_W / 2.0), Vector3(big, 0.16, SIDEWALK_W), SIDEWALK_COL)
	_box(Vector3(cx, 0.0, road_z + ROAD_W / 2.0), Vector3(big, 0.1, ROAD_W), ROAD_COL)
	var far_z := road_z + ROAD_W
	_box(Vector3(cx, 0.03, far_z + SIDEWALK_W / 2.0), Vector3(big, 0.16, SIDEWALK_W), SIDEWALK_COL)
	var zc := road_z + ROAD_W / 2.0
	var x := cx - 110.0
	while x < cx + 110.0: # faixa central tracejada
		_box(Vector3(x, 0.055, zc), Vector3(1.2, 0.01, 0.14), LINE_COL)
		x += 2.6

	# carros estacionados nas duas pistas
	for i in 6:
		var near := i % 2 == 0
		var carx := cx - 66.0 + i * 24.0 + rng.randf_range(-6.0, 6.0)
		var lane := road_z + (1.15 if near else ROAD_W - 1.15)
		var xf := Transform3D(Basis(Vector3.UP, PI / 2 if near else -PI / 2), Vector3(carx, 0.05, lane))
		for part in Models.parts_colored("carro", CAR_COLORS[rng.randi() % CAR_COLORS.size()]):
			_box_in(xf, part[0], part[1], part[2])

	# árvores na calçada (fora da frente do terreno) e postes do outro lado
	var tx := cx - 80.0
	while tx < cx + 80.0:
		if absf(tx - cx) > data.cols / 2.0 + 4.0:
			_decor("arvore", Vector3(tx, 0.11, rows_f + 0.8), 0.0, 0.85)
		_decor("poste", Vector3(tx + 4.0, 0.11, far_z + 0.8), 0.0, 1.0)
		tx += 8.0

	# casas: do lado do terreno (olhando para a rua), atrás dele e do outro lado da rua
	var lot := Rect2(-3, -3, data.cols + 6, data.rows + 6)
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
			_house(Vector3(hx, 0.0, hz), w, d, 0.0, rng)
			placed.append(r)
	for i in range(-6, 7):
		var w2 := rng.randf_range(8.0, 10.0)
		var d2 := rng.randf_range(7.0, 9.0)
		var hx2 := cx + 13.0 * i
		var hz2 := far_z + SIDEWALK_W + 3.0 + d2 / 2.0
		if rng.randf() < 0.12:
			continue
		_house(Vector3(hx2, 0.0, hz2), w2, d2, PI, rng) # de frente para a rua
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
			_decor("arvore" if tree else "arbusto", Vector3(p.x, -0.05, p.y), yaw, sc)


func _decor(type: String, pos: Vector3, yaw: float, scale: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos)
	for part in Models.parts(type):
		_box_in(xf, part[0], part[1], part[2])


## Casa de vizinho: caixa + telhado de duas águas + porta, janelas e chaminé.
## A frente fica no lado +z; `yaw` gira a casa inteira.
func _house(pos: Vector3, w: float, d: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var wall := Color(WALL_COLORS[rng.randi() % WALL_COLORS.size()])
	var roof := Color(ROOF_COLORS[rng.randi() % ROOF_COLORS.size()])
	var door := Color(DOOR_COLORS[rng.randi() % DOOR_COLORS.size()])
	var h := 2.6
	_box_in(xf, Vector3(0, h / 2.0, 0), Vector3(w, h, d), wall)
	_box_in(xf, Vector3(0, 0.15, 0), Vector3(w + 0.12, 0.3, d + 0.12), wall.darkened(0.25)) # base

	# telhado: duas placas inclinadas que se encontram na cumeeira (ao longo de z)
	var th := deg_to_rad(28.0)
	var ov := 0.5
	var half := w / 2.0 + ov
	var rh := (w / 2.0) * tan(th) # altura da cumeeira acima das paredes
	var slab_len := half / cos(th) + 0.1
	var drop := half * tan(th)
	var cy := h + rh - drop / 2.0
	for sgn in [-1, 1]:
		_box_in(xf, Vector3(sgn * half / 2.0, cy, 0), Vector3(slab_len, 0.16, d + 2.0 * ov), roof, Basis(Vector3.BACK, -th * sgn))
	# empena (o triângulo das pontas), em degraus
	for i in 3: # cada degrau usa a largura do TOPO dele, para ficar sempre dentro do telhado
		var width := w * (1.0 - (i + 1.0) / 4.0)
		for ez in [-1, 1]:
			_box_in(xf, Vector3(0, h + (i + 0.5) * rh / 4.0, ez * (d / 2.0 - 0.06)), Vector3(width, rh / 4.0 + 0.01, 0.12), wall)

	# porta e janelas
	var glass := Color("b9dcef")
	var frame := Color("f2efe9")
	_box_in(xf, Vector3(-w * 0.22, 1.0, d / 2.0 + 0.03), Vector3(0.95, 2.0, 0.06), door)
	_box_in(xf, Vector3(w * 0.25, 1.5, d / 2.0 + 0.02), Vector3(1.4, 1.2, 0.05), frame)
	_box_in(xf, Vector3(w * 0.25, 1.5, d / 2.0 + 0.04), Vector3(1.2, 1.0, 0.05), glass)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box_in(xf, Vector3(sx * (w / 2.0 + 0.03), 1.5, sz * d * 0.22), Vector3(0.06, 1.0, 1.2), glass)
	# chaminé
	_box_in(xf, Vector3(w * 0.22 * (1 if rng.randf() < 0.5 else -1), h + rh + 0.15, -d * 0.15), Vector3(0.6, 1.5, 0.6), Color("9a5a48"))
