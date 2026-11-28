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

const HALF_H := 0.8
const HIGH_H := 2.6 # muro alto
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
var _dirty := false
var _scen_geo: Node3D # cenário em volta: feito uma vez só (não muda quando a casa muda)
var _cursor_geo: Node3D # prévias da ferramenta (cursor, parede, retângulo, móvel fantasma)
var _surf := {}   # "floor/id" ou "ground/id" -> caixas com a textura daquele piso
var _glow: Array = [] # partes que acendem à noite (cúpulas, lâmpadas, fogo)
var _lamps: Array = []      # luzes da casa: [posição, cor, alcance, força]
var _scen_lamps: Array = [] # postes da rua
var _scen_glow: Array = []
var _mats := {}

# ---------- Hora do dia ----------
const MAX_LAMPS := 8 # luzes acesas ao mesmo tempo (as mais perto da câmera); mais que isso pesa no PC
var time_of_day := 13.0
var moon: DirectionalLight3D
var lamp_level := 0.0 # 0 = dia (luzes apagadas) .. 1 = noite
var _sky: Node3D      # sol, lua e estrelas (seguem a câmera)
var _sun_disk: MeshInstance3D
var _moon_disk: MeshInstance3D
var _stars: MultiMeshInstance3D
var _lamp_pool: Array = []
var _lamp_timer := 0.0
var _lamp_target := Vector3(INF, 0, 0)


func _ready() -> void:
	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.shadow_enabled = shadows
	light.light_energy = SUN_ENERGY
	light.shadow_normal_bias = 2.5 # sol da manhã/tarde: evita o quadriculado na grama
	add_child(light)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.shadow_enabled = false # sombra da lua gera chuvisco em placas Intel antigas
	moon.visible = false
	add_child(moon)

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
	if not transparent: # miniaturas não têm céu nem hora do dia
		_build_sky()
		for i in MAX_LAMPS:
			var l := OmniLight3D.new()
			l.visible = false
			l.shadow_enabled = false
			l.omni_attenuation = 1.4
			add_child(l)
			_lamp_pool.append(l)
	set_time(time_of_day)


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


## Câmera do 3D. Retorna true se o evento era de câmera (aí as ferramentas não o recebem).
## Botão do meio arrastando = girar (com Shift = mover); Alt+esquerdo também gira (touchpad);
## sem ferramenta selecionada (free_left), o esquerdo sozinho gira. Roda = zoom.
func handle_camera_input(event: InputEvent, free_left: bool) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				dist = maxf(4.0, dist * 0.9) if event.button_index == MOUSE_BUTTON_WHEEL_UP else minf(170.0, dist / 0.9)
				_update_cam()
			return true
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			return true
		if event.button_index == MOUSE_BUTTON_LEFT and (free_left or event.alt_pressed):
			return true
		return false
	if event is InputEventMouseMotion:
		var m: int = event.button_mask
		var cam_drag: bool = (m & MOUSE_BUTTON_MASK_MIDDLE) != 0 or ((m & MOUSE_BUTTON_MASK_LEFT) != 0 and (free_left or event.alt_pressed))
		if not cam_drag:
			return false
		if event.shift_pressed:
			var ax := _ground_axes()
			var k := dist * 0.0016
			target -= ax[0] * event.relative.x * k
			target += ax[1] * event.relative.y * k
		else:
			yaw -= event.relative.x * 0.006
			pitch = clampf(pitch + event.relative.y * 0.006, 0.1, 1.45)
		_update_cam()
		return true
	return false


## Ponto do chão (em tiles, x = coluna, y = linha) sob o mouse. Longe demais = fora do terreno.
func mouse_ground() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if dir.y > -0.0001: # olhando para o céu
		return Vector2(-10000, -10000)
	var hit := o + dir * (-o.y / dir.y)
	return Vector2(hit.x, hit.z)


## Ponto (em tiles) onde o raio do mouse cruza o plano horizontal na altura h.
func mouse_plane(h: float) -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return Vector2(-10000, -10000)
	var t := (h - o.y) / dir.y
	if t <= 0.0:
		return Vector2(-10000, -10000)
	var hit := o + dir * t
	return Vector2(hit.x, hit.z)


## Para itens "em cima de móveis": o tampo mais próximo sob o mouse (ou o chão, se nenhum).
## Assim a mira acerta o tampo da mesa, e não o chão atrás dela.
func mouse_on_surfaces() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var best := mouse_ground()
	var best_t := INF
	if dir.y < -0.0001:
		best_t = -o.y / dir.y
	else:
		return best
	for ob in data.objects:
		if Catalog.mount(ob["type"]) != "floor" or not Catalog.OBJECTS[ob["type"]].has("top"):
			continue
		var t := (float(Catalog.OBJECTS[ob["type"]]["top"]) - o.y) / dir.y
		if t <= 0.0 or t >= best_t:
			continue
		var hit := o + dir * t
		if data.point_on_object(ob, Vector2(hit.x, hit.z)):
			best_t = t
			best = Vector2(hit.x, hit.z)
	return best


## Móvel mais próximo atingido pelo raio do mouse (qualquer camada), ou -1.
func pick_object() -> int:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var best := -1
	var best_t := INF
	for i in data.objects.size():
		var ob: Dictionary = data.objects[i]
		var r := BuildData.object_rect(ob["type"], ob["pos"], ob["rot"])
		var y0 := data.elevation_for(ob["type"], ob["pos"], ob["rot"])
		var lo := Vector3(r.position.x, 0, r.position.y) / BuildData.SUB + Vector3(0, y0, 0)
		var hi := Vector3(r.end.x, 0, r.end.y) / BuildData.SUB + Vector3(0, y0 + Models.height(ob["type"]), 0)
		if Catalog.mount(ob["type"]) == "wall": # o desenho fica um pouco à frente da caixa
			lo -= Vector3(0.12, 0, 0.12)
			hi += Vector3(0.12, 0, 0.12)
		var t := _ray_box(o, dir, lo, hi)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = i
	return best


## Distância ao longo do raio até a caixa alinhada aos eixos, ou -1 se não acerta.
func _ray_box(o: Vector3, d: Vector3, lo: Vector3, hi: Vector3) -> float:
	var tmin := -INF
	var tmax := INF
	for k in 3:
		if absf(d[k]) < 0.000001:
			if o[k] < lo[k] or o[k] > hi[k]:
				return -1.0
			continue
		var t1 := (lo[k] - o[k]) / d[k]
		var t2 := (hi[k] - o[k]) / d[k]
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
	if tmax < maxf(tmin, 0.0):
		return -1.0
	return maxf(tmin, 0.0)


## Pede para refazer a casa no próximo quadro (várias mudanças no mesmo quadro viram uma só).
func mark_dirty() -> void:
	_dirty = true


## Volta a câmera para enquadrar o terreno.
func reframe() -> void:
	_framed = false
	if data != null:
		_framed = true
		target = Vector3(data.cols / 2.0, 0, data.rows / 2.0)
		dist = maxf(data.cols, data.rows) * 1.25
		_update_cam()


func _process(dt: float) -> void:
	if _dirty:
		_dirty = false
		rebuild()
	if _sky != null:
		_sky.position = cam.position
	_lamp_timer -= dt
	if _lamp_timer <= 0.0 and target.distance_to(_lamp_target) > 0.5:
		_lamp_timer = 0.25
		_update_lamps()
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
	_glow.clear()
	_surf.clear()
	_lamps.clear()
	if surroundings and _scen_geo == null:
		_build_surroundings()
		_scen_geo = Node3D.new()
		add_child(_scen_geo)
		_scen_geo.add_child(_make_multimesh(_opaque, "opaque"))
		_scen_geo.add_child(_make_multimesh(_glow, "glow"))
		_scen_glow = _glow.duplicate()
		_scen_lamps = _lamps.duplicate()
		_opaque.clear()
		_glow.clear()
		_lamps.clear()

	if terrain:
		_build_terrain()
	_build_walls()
	_build_objects()

	_geo.add_child(_make_multimesh(_opaque, "opaque"))
	if not _glass.is_empty():
		_geo.add_child(_make_multimesh(_glass, "glass"))
	if not _glow.is_empty():
		_geo.add_child(_make_multimesh(_glow, "glow"))
	for key in _surf:
		_geo.add_child(_make_multimesh(_surf[key], key))
	_lamp_target = Vector3(INF, 0, 0) # escolhe de novo quais luzes acendem
	_update_lamps()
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


const CHUNK := 8.0 # a geometria é dividida em pedaços: cada luz de abajur só pesa nos pedaços perto dela


## Junta as caixas em MultiMesh, em pedaços de CHUNK x CHUNK. `kind`: "opaque", "glass",
## "glow" (acende à noite) ou "floor/id" / "ground/id" (com a textura do piso).
func _make_multimesh(items: Array, kind: String) -> Node3D:
	var root := Node3D.new()
	var groups := {}
	for it in items:
		var o: Vector3 = it[0].origin
		var k := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(it)
	var mat := _material(kind)
	for k in groups:
		var list: Array = groups[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _unit_box()
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		if kind == "glass":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


static var _box_mesh: BoxMesh
static func _unit_box() -> BoxMesh: # caixa unitária; cada instância escala e gira
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh


func _material(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	if kind.begins_with("floor/") or kind.begins_with("ground/"):
		# piso com textura (desenho da família + cores da variação), presa ao mundo:
		# tiles vizinhos continuam o desenho sem emenda
		var parts := kind.split("/")
		_mats[kind] = SurfaceTex.material(parts[0], parts[1])
		return _mats[kind]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	# sem brilho especular: evita ruído no cálculo de luz de algumas placas de vídeo
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	match kind:
		"glass":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"glow":
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.82, 0.5)
			mat.emission_energy_multiplier = lamp_level * 1.3
	_mats[kind] = mat
	return mat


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
			# a cor já vem na textura; o branco da caixa só multiplica
			var f := data.get_floor(c)
			if f == "piscina":
				# sem chão aqui: a água fica um pouco abaixo do nível do terreno
				_surf_box("floor/" + f, Vector3(x + 0.5, -GROUND_T + 0.04, y + 0.5), Vector3(1, 0.08, 1))
				continue
			_surf_box("ground/" + data.get_ground(c), Vector3(x + 0.5, -GROUND_T / 2.0, y + 0.5), Vector3(1, GROUND_T, 1))
			if f != "":
				_surf_box("floor/" + f, Vector3(x + 0.5, FLOOR_T / 2.0, y + 0.5), Vector3(1, FLOOR_T, 1))
	_build_pool_rims()


func _surf_box(key: String, center: Vector3, size: Vector3) -> void:
	if not _surf.has(key):
		_surf[key] = []
	_surf[key].append([Transform3D(Basis.from_scale(size), center), Color.WHITE])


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
	if id == "wall" or id == "half_wall" or id == "high_wall":
		var wh: float = {"wall": WALL_H, "half_wall": HALF_H, "high_wall": HIGH_H}[id]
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
		var xf := object_xf(o["type"], o["pos"], o["rot"])
		_add_parts(o["type"], xf, Models.parts_v(o["type"], int(o.get("var", 0))))


## Peças de um móvel; se ele for uma luz, a peça que acende vai para o grupo "glow"
## e a posição dela vira uma lâmpada.
func _add_parts(type: String, xf: Transform3D, parts: Array) -> void:
	var li: Dictionary = Catalog.OBJECTS[type].get("light", {}) if Catalog.OBJECTS.has(type) else {}
	var gi: int = li.get("part", -1)
	for i in parts.size():
		var part: Array = parts[i]
		if i == gi:
			_glow.append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
			_lamps.append([xf * part[0], Color(li.get("color", "ffd29a")), float(li.get("range", 4.5)), float(li.get("energy", 1.0))])
		else:
			_box_in(xf, part[0], part[1], part[2])


## Onde o móvel fica no 3D: centro da caixa, na altura certa (chão, tampo ou parede),
## girado; itens de parede encostam na face da parede.
func object_xf(type: String, pos: Vector2i, rot: int) -> Transform3D:
	var rect := BuildData.object_rect(type, pos, rot)
	var c2 := (Vector2(rect.position) + Vector2(rect.size) / 2.0) / BuildData.SUB
	# o 2D gira no sentido horário visto de cima; no 3D isso é -ângulo em torno de Y
	var basis := Basis(Vector3.UP, -deg_to_rad(rot))
	var origin := Vector3(c2.x, data.elevation_for(type, pos, rot), c2.y)
	if Catalog.mount(type) == "wall":
		origin += basis * Vector3(0, 0, WALL_T / 2.0)
	return Transform3D(basis, origin)


# ---------- Cenário em volta (rua, casas, árvores, carros) ----------
## O layout vem de Scenery (o mesmo que o 2D desenha); aqui só vira caixas 3D.

func _build_surroundings() -> void:
	var sc := Scenery.generate(data.cols, data.rows)
	var rows_f := float(data.rows)
	var cx: float = sc["cx"]
	var road_z: float = sc["road_z"]
	var far_z: float = sc["far_z"]
	var big := 600.0
	# chão amplo, um pouco abaixo do terreno (não briga com ele e esconde a borda de "ilha")
	_box(Vector3(cx, -0.55, rows_f / 2.0), Vector3(big, 1.0, big), Scenery.GRASS_OUT)
	_box(Vector3(cx, 0.03, rows_f + Scenery.SIDEWALK_W / 2.0), Vector3(big, 0.16, Scenery.SIDEWALK_W), Scenery.SIDEWALK_COL)
	_box(Vector3(cx, 0.0, road_z + Scenery.ROAD_W / 2.0), Vector3(big, 0.1, Scenery.ROAD_W), Scenery.ROAD_COL)
	_box(Vector3(cx, 0.03, far_z + Scenery.SIDEWALK_W / 2.0), Vector3(big, 0.16, Scenery.SIDEWALK_W), Scenery.SIDEWALK_COL)
	var zc := road_z + Scenery.ROAD_W / 2.0
	var x := cx - 110.0
	while x < cx + 110.0: # faixa central tracejada
		_box(Vector3(x, 0.055, zc), Vector3(1.2, 0.01, 0.14), Scenery.LINE_COL)
		x += 2.6
	for car in sc["cars"]:
		var xf := Transform3D(Basis(Vector3.UP, car["yaw"]), Vector3(car["pos"].x, 0.05, car["pos"].y))
		for part in car["parts"]:
			_box_in(xf, part[0], part[1], part[2])
	for p in sc["street_trees"]:
		_decor("arvore", Vector3(p.x, 0.11, p.y), 0.0, 0.85)
	for p in sc["posts"]:
		_decor("poste", Vector3(p.x, 0.11, p.y), 0.0, 1.0)
	for h in sc["houses"]:
		_house(h)
	for t in sc["trees"]:
		_decor(t["type"], Vector3(t["pos"].x, -0.05, t["pos"].y), t["yaw"], t["scale"])


func _decor(type: String, pos: Vector3, yaw: float, scale: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos)
	_add_parts(type, xf, Models.parts(type))


## Casa de vizinho: caixa + telhado de duas águas + porta, janelas e chaminé.
func _house(hd: Dictionary) -> void:
	var w: float = hd["w"]
	var d: float = hd["d"]
	var wall: Color = hd["wall"]
	var roof: Color = hd["roof"]
	var xf := Transform3D(Basis(Vector3.UP, hd["yaw"]), Vector3(hd["pos"].x, 0.0, hd["pos"].y))
	var h := 2.6
	_box_in(xf, Vector3(0, h / 2.0, 0), Vector3(w, h, d), wall)
	_box_in(xf, Vector3(0, 0.15, 0), Vector3(w + 0.12, 0.3, d + 0.12), wall.darkened(0.25)) # base

	# telhado: duas placas inclinadas que se encontram na cumeeira (ao longo de z)
	var th := deg_to_rad(28.0)
	var ov := Scenery.ROOF_OVERHANG
	var half := w / 2.0 + ov
	var rh := (w / 2.0) * tan(th) # altura da cumeeira acima das paredes
	var slab_len := half / cos(th) + 0.1
	var drop := half * tan(th)
	var cy := h + rh - drop / 2.0
	for sgn in [-1, 1]:
		_box_in(xf, Vector3(sgn * half / 2.0, cy, 0), Vector3(slab_len, 0.16, d + 2.0 * ov), roof, Basis(Vector3.BACK, -th * sgn))
	for i in 3: # empena em degraus; cada degrau usa a largura do TOPO dele, para ficar dentro do telhado
		var width := w * (1.0 - (i + 1.0) / 4.0)
		for ez in [-1, 1]:
			_box_in(xf, Vector3(0, h + (i + 0.5) * rh / 4.0, ez * (d / 2.0 - 0.06)), Vector3(width, rh / 4.0 + 0.01, 0.12), wall)

	# porta e janelas
	var glass := Color("b9dcef")
	var frame := Color("f2efe9")
	_box_in(xf, Vector3(-w * 0.22, 1.0, d / 2.0 + 0.03), Vector3(0.95, 2.0, 0.06), hd["door"])
	_box_in(xf, Vector3(w * 0.25, 1.5, d / 2.0 + 0.02), Vector3(1.4, 1.2, 0.05), frame)
	_box_in(xf, Vector3(w * 0.25, 1.5, d / 2.0 + 0.04), Vector3(1.2, 1.0, 0.05), glass)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box_in(xf, Vector3(sx * (w / 2.0 + 0.03), 1.5, sz * d * 0.22), Vector3(0.06, 1.0, 1.2), glass)
	_box_in(xf, Vector3(w * 0.22 * hd["chimney"], h + rh + 0.15, -d * 0.15), Vector3(0.6, 1.5, 0.6), Scenery.CHIMNEY_COL)


# ---------- Prévias da ferramenta no 3D ----------
## Usa o mesmo estado de prévia que o 2D (GridView), desenhado com caixas translúcidas.

func update_cursor(gv: GridView) -> void:
	if _cursor_geo != null:
		remove_child(_cursor_geo)
		_cursor_geo.queue_free()
		_cursor_geo = null
	var items: Array = []
	var acc := Color(0.25, 0.55, 1.0, 0.45)
	var bad := Color(0.95, 0.25, 0.2, 0.5)
	if gv.show_grid: # grade fininha sobre o terreno
		var line := Color(1, 1, 1, 0.28)
		for x in data.cols + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(0.03, 0.01, data.rows)), Vector3(x, 0.07, data.rows / 2.0)), line])
		for y in data.rows + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(data.cols, 0.01, 0.03)), Vector3(data.cols / 2.0, 0.07, y)), line])
	var hv := gv.hover_vertex
	if hv.x >= 0 and hv.x <= data.cols and hv.y >= 0 and hv.y <= data.rows:
		items.append([Transform3D(Basis.from_scale(Vector3(0.14, 0.5, 0.14)), Vector3(hv.x, 0.25, hv.y)), Color(0.25, 0.55, 1.0, 0.9)])
	if gv.preview_rect.size != Vector2i.ZERO:
		var r := gv.preview_rect
		items.append([Transform3D(Basis.from_scale(Vector3(r.size.x, 0.05, r.size.y)), Vector3(r.position.x + r.size.x / 2.0, 0.09, r.position.y + r.size.y / 2.0)), acc])
	elif not gv.preview_edges.is_empty() or data.edge_in_bounds(gv.hover_edge):
		var edges: Array = gv.preview_edges if not gv.preview_edges.is_empty() else [gv.hover_edge]
		for e in edges:
			var horiz: bool = e.z == 0
			var ax := Vector3.RIGHT if horiz else Vector3.BACK
			items.append([Transform3D(Basis.from_scale(_sz(horiz, 1.0 + WALL_T, WALL_H, WALL_T + 0.04)), Vector3(e.x, 0, e.y) + ax * 0.5 + Vector3.UP * WALL_H / 2.0), acc])
	elif gv.preview_type != "":
		var ok := data.can_place_object(gv.preview_type, gv.preview_pos, gv.preview_rot)
		var xf := object_xf(gv.preview_type, gv.preview_pos, gv.preview_rot)
		xf.origin.y += 0.02
		for part in Models.parts(gv.preview_type): # "fantasma" do móvel, azul ou vermelho
			items.append([xf * Transform3D(Basis.from_scale(part[1] * 1.01), part[0]), acc if ok else bad])
	elif data.in_bounds(gv.hover):
		items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), Vector3(gv.hover.x + 0.5, 0.08, gv.hover.y + 0.5)), acc])
	if items.is_empty():
		return
	_cursor_geo = Node3D.new()
	add_child(_cursor_geo)
	_cursor_geo.add_child(_make_multimesh(items, "glass"))


# ---------- Sol, lua, céu e luzes ----------

func _build_sky() -> void:
	_sky = Node3D.new()
	add_child(_sky)
	_sun_disk = _disk(14.0, Color(1.0, 0.95, 0.75))
	_moon_disk = _disk(9.0, Color(0.88, 0.9, 1.0))
	# estrelas: pontinhos espalhados numa cúpula em volta da câmera
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _unit_box()
	mm.instance_count = 260
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in mm.instance_count:
		var d := Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)).normalized()
		d.y = rng.randf_range(0.03, 0.5) # perto do horizonte: é o que a câmera enxerga
		var sz := rng.randf_range(0.8, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), d.normalized() * 380.0))
	_stars = MultiMeshInstance3D.new()
	_stars.multimesh = mm
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1, 1, 1, 0)
	_stars.material_override = sm
	_sky.add_child(_stars)


func _disk(radius: float, col: Color) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 24
	m.rings = 12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.add_child(mi)
	return mi


## Direção (para onde está no céu) de um astro que nasce às `rise` horas e se põe 12h depois:
## nasce no leste (+x), passa alto (~70°) inclinado para +z e se põe no oeste.
static func _sky_dir(h: float, rise: float) -> Vector3:
	var th := fposmod(h - rise, 24.0) / 12.0 * PI
	var tilt := deg_to_rad(20.0)
	# o caminho é girado 35°: luz alinhada com a grade (eixos x/z) gera chuvisco na sombra
	return Basis(Vector3.UP, deg_to_rad(-35.0)) * Vector3(cos(th), sin(th) * cos(tilt), sin(th) * sin(tilt))


## Direção da luz: gira junto com o astro, mas nunca abaixo de 30° de altura
## (luz rasante demais deixa a sombra quadriculada).
static func _light_dir(d: Vector3) -> Vector3:
	var flat := Vector3(d.x, 0.0, d.z).normalized()
	var alt := maxf(asin(clampf(d.y, -1.0, 1.0)), deg_to_rad(30.0))
	return flat * cos(alt) + Vector3.UP * sin(alt)


## Onde desenhar o sol/lua: mais baixo que a posição real (a câmera quase não olha para cima).
static func _sky_pos(d: Vector3) -> Vector3:
	return Vector3(d.x, d.y * 0.4, d.z).normalized() * 300.0


## Muda a hora (0..24): posição e cor do sol, lua, céu, luz ambiente e luzes da casa.
func set_time(h: float) -> void:
	time_of_day = fposmod(h, 24.0)
	if transparent:
		return # miniaturas: luz fixa
	var sun_dir := _sky_dir(time_of_day, 6.0)
	var moon_dir := _sky_dir(time_of_day, 18.0)
	var elev := sun_dir.y # >0 de dia
	var day := smoothstep(-0.12, 0.3, elev)       # 0 noite .. 1 dia pleno
	var low := 1.0 - smoothstep(0.0, 0.45, absf(elev)) # sol perto do horizonte = luz alaranjada
	var night := 1.0 - smoothstep(-0.2, 0.05, elev)

	# sol
	light.visible = elev > -0.05
	if light.visible:
		# a luz nunca fica rasante demais: sol baixo de verdade causa "acne" de sombra (quadriculado)
		light.basis = Basis.looking_at(-_light_dir(sun_dir), Vector3.UP)
	light.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.55, 0.28), low)
	light.light_energy = SUN_ENERGY * smoothstep(-0.05, 0.18, elev) * (1.0 + 0.25 * low)
	# lua
	moon.visible = night > 0.01 and moon_dir.y > 0.0
	if moon.visible:
		moon.basis = Basis.looking_at(-_light_dir(moon_dir), Vector3.UP)
	moon.light_energy = 0.16 * night
	# céu e luz ambiente
	var sky_day := Color(0.62, 0.80, 0.93)
	var sky_night := Color(0.03, 0.05, 0.12)
	var sky_sunset := Color(0.98, 0.58, 0.38)
	env.background_color = sky_night.lerp(sky_day, day).lerp(sky_sunset, low * 0.65 * (1.0 - night * 0.6))
	env.ambient_light_color = Color(0.32, 0.38, 0.62).lerp(Color(0.78, 0.82, 0.88), day).lerp(Color(0.95, 0.75, 0.6), low * 0.3)
	env.ambient_light_energy = lerpf(0.13, AMBIENT_ENERGY, day)
	# sol e lua visíveis no céu
	if _sky != null:
		_sun_disk.visible = elev > -0.06
		_sun_disk.position = _sky_pos(sun_dir)
		(_sun_disk.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.95, 0.75).lerp(Color(1.0, 0.5, 0.2), low)
		_moon_disk.visible = moon_dir.y > -0.04
		_moon_disk.position = _sky_pos(moon_dir)
		(_stars.material_override as StandardMaterial3D).albedo_color.a = night * 0.9
		_stars.visible = night > 0.02
	# luzes da casa: acendem no fim da tarde
	lamp_level = 1.0 - smoothstep(-0.1, 0.06, elev)
	# luzes acesas + sombra do sol geram chuvisco em placas Intel antigas: quando as luzes
	# acendem o sol já está quase sumindo, então a sombra dele sai
	light.shadow_enabled = shadows and lamp_level <= 0.0
	if _mats.has("glow"):
		(_mats["glow"] as StandardMaterial3D).emission_energy_multiplier = lamp_level * 1.3
	_update_lamps()


## Acende as lâmpadas mais perto do centro da câmera (as da casa têm preferência sobre os postes).
func _update_lamps() -> void:
	_lamp_target = target
	if _lamp_pool.is_empty():
		return
	var cands: Array = []
	if lamp_level > 0.01:
		for l in _lamps:
			cands.append([l[0].distance_to(target) * 0.5, l])
		for l in _scen_lamps:
			cands.append([l[0].distance_to(target), l])
		cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in _lamp_pool.size():
		var node: OmniLight3D = _lamp_pool[i]
		node.visible = i < cands.size()
		if node.visible:
			var l: Array = cands[i][1]
			node.position = l[0]
			node.light_color = l[1]
			node.omni_range = l[2]
			node.light_energy = l[3] * lamp_level
