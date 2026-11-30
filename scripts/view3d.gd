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
const POOL_RIM := Color("e9dfc8") # pedra de borda (atérmica)

const HALF_H := 0.8
const HIGH_H := 2.6 # muro alto
const FENCE_H := 0.95
const WOOD_COL := Color("a8814f")
const CAP_COL := Color("a9a193")
const SKIRT_COL := Color("b3ab9d")
const FRAME_COL := Color("f2efe9")
const HANDLE_COL := Color("d4b24a")
const HEDGE_COL := Color("3f7f3a")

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
var _water: Array = []       # água animada (piscinas, banheiras, chafariz...)
var _water_glass: Array = [] # água transparente (aquário, cascata)
var _smoke: Array = []       # topo das chaminés que soltam fumaça (cenário)
var traffic: Traffic         # carros e pedestres da rua (o main passa; miniaturas não têm)
var show_roofs := true       # telhados visíveis (botão "Telhado" / tecla T)
var all_levels := false      # mostra todos os andares (menu inicial, miniaturas) em vez de só até o ativo
const CEILING_COL := Color("ece8e0")
var _agents := {}            # id do carro/pedestre -> nó 3D
var _clouds: Array = []      # [nó, velocidade]
var _cloud_mat: StandardMaterial3D
var _last_hour := -1.0 # para as nuvens andarem quando o tempo passa
const CLOUD_TILES_PER_HOUR := 22.0
var _birds: Array = []       # bandos: {node, dir, speed, wings: [[asa esq, asa dir, fase]]}
var _bird_timer := 3.0
var _bird_mat: StandardMaterial3D
var _env_rng := RandomNumberGenerator.new()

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
	var hit := o + dir * ((_level_y() - o.y) / dir.y)
	return Vector2(hit.x, hit.z)


## Altura do chão do andar que está sendo editado.
func _level_y() -> float:
	return data.level * BuildData.LEVEL_H if data != null else 0.0


## Ponto (em tiles) onde o raio do mouse cruza o plano horizontal na altura h.
func mouse_plane(h: float) -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return Vector2(-10000, -10000)
	var t := (h + _level_y() - o.y) / dir.y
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
		best_t = (_level_y() - o.y) / dir.y
	else:
		return best
	for ob in data.objects:
		if Catalog.mount(ob["type"]) != "floor" or not Catalog.OBJECTS[ob["type"]].has("top"):
			continue
		var t := (float(Catalog.OBJECTS[ob["type"]]["top"]) + _level_y() - o.y) / dir.y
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
		var y0 := data.elevation_for(ob["type"], ob["pos"], ob["rot"]) + _level_y()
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
	_animate_environment(dt)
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
	_water.clear()
	_water_glass.clear()
	if surroundings and _scen_geo == null:
		_build_surroundings()
		_scen_geo = Node3D.new()
		add_child(_scen_geo)
		_scen_geo.add_child(_make_multimesh(_opaque, "opaque"))
		_scen_geo.add_child(_make_multimesh(_glow, "glow"))
		if not _water.is_empty():
			_scen_geo.add_child(_make_multimesh(_water, "water"))
		for sp in _smoke:
			_scen_geo.add_child(_smoke_puffs(sp))
		_scen_glow = _glow.duplicate()
		_scen_lamps = _lamps.duplicate()
		_opaque.clear()
		_glow.clear()
		_lamps.clear()
		_water.clear()
		_build_clouds()

	# andares: do térreo até o que está sendo editado (os de cima ficam escondidos, como
	# no The Sims). Cada andar é montado no lugar e depois sobe LEVEL_H * andar.
	var top := BuildData.LEVELS - 1 if all_levels else data.level
	for lv in top + 1:
		var prev := data.use_level(lv)
		var marks := _marks()
		if lv == 0:
			if terrain:
				_build_terrain()
		else:
			_build_upper_floor(lv)
		_build_walls()
		_build_objects()
		if lv > 0:
			_shift_since(marks, lv * BuildData.LEVEL_H)
		data.use_level(prev)
	if show_roofs:
		_build_roofs(top)

	_geo.add_child(_make_multimesh(_opaque, "opaque"))
	if not _glass.is_empty():
		_geo.add_child(_make_multimesh(_glass, "glass"))
	if not _glow.is_empty():
		_geo.add_child(_make_multimesh(_glow, "glow"))
	if not _water.is_empty():
		_geo.add_child(_make_multimesh(_water, "water"))
	if not _water_glass.is_empty():
		_geo.add_child(_make_multimesh(_water_glass, "water_glass"))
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


## Tamanho de cada lista de geometria agora (para depois subir só o que foi adicionado).
func _marks() -> Dictionary:
	var s := {}
	for k in _surf:
		s[k] = _surf[k].size()
	return {"opaque": _opaque.size(), "glass": _glass.size(), "glow": _glow.size(), "water": _water.size(),
		"water_glass": _water_glass.size(), "lamps": _lamps.size(), "surf": s}


## Sobe dy tudo o que foi adicionado depois de `m` (um andar inteiro).
func _shift_since(m: Dictionary, dy: float) -> void:
	var up := Vector3(0, dy, 0)
	for pair in [[_opaque, "opaque"], [_glass, "glass"], [_glow, "glow"], [_water, "water"], [_water_glass, "water_glass"]]:
		var list: Array = pair[0]
		for i in range(m[pair[1]], list.size()):
			list[i][0] = Transform3D(list[i][0].basis, list[i][0].origin + up)
	for i in range(m["lamps"], _lamps.size()):
		_lamps[i][0] += up
	for k in _surf:
		var list2: Array = _surf[k]
		for i in range(m["surf"].get(k, 0), list2.size()):
			list2[i][0] = Transform3D(list2[i][0].basis, list2[i][0].origin + up)


## Piso do andar de cima: cada célula com piso vira uma laje (piso em cima, teto embaixo).
## Onde há escada no andar de baixo fica o vão.
func _build_upper_floor(lv: int) -> void:
	var holes := data.stair_cells(lv - 1)
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			var f := data.get_floor(c)
			if f == "" or holes.has(c) or Catalog.is_pool(f):
				continue
			_surf_box("floor/" + f, Vector3(x + 0.5, FLOOR_T / 2.0, y + 0.5), Vector3(1, FLOOR_T, 1))
			_box(Vector3(x + 0.5, -0.07, y + 0.5), Vector3(1, 0.14, 1), CEILING_COL)


## Telhados: em cima das paredes do andar a que pertencem (só os dos andares visíveis).
func _build_roofs(top: int) -> void:
	for r in data.roofs:
		if r["level"] > top:
			continue
		var rect: Rect2i = r["rect"]
		var w := float(rect.size.x)
		var d := float(rect.size.y)
		var base: float = (int(r["level"]) + 1) * BuildData.LEVEL_H + 0.04
		var xf := Transform3D(Basis.IDENTITY, Vector3(rect.position.x + w / 2.0, 0, rect.position.y + d / 2.0))
		var col := Color(r["color"])
		match r["style"]:
			"roof_gable":
				_roof(xf, w, d, base, 30.0, true, col, WALL_COL)
			"roof_gable_side":
				_roof(xf, w, d, base, 30.0, false, col, WALL_COL)
			"roof_hip": # quatro águas em degraus (pirâmide quadradona)
				var steps := 6
				var rise := minf(w, d) * 0.5 * tan(deg_to_rad(28.0))
				for k in steps:
					var t := float(k) / steps
					var sw := (w + 0.6) * (1.0 - t) + 0.05
					var sd := (d + 0.6) * (1.0 - t) + 0.05
					if w > d:
						sw = maxf(sw, w - d + 0.2)
					else:
						sd = maxf(sd, d - w + 0.2)
					_box_in(xf, Vector3(0, base + rise * (k + 0.5) / steps, 0), Vector3(sw, rise / steps + 0.01, sd), col.lightened(0.03 * (k % 2)))
			_: # laje com mureta
				_box_in(xf, Vector3(0, base + 0.06, 0), Vector3(w + 0.3, 0.12, d + 0.3), col)
				for s in [-1.0, 1.0]:
					_box_in(xf, Vector3(0, base + 0.2, s * (d / 2.0 + 0.1)), Vector3(w + 0.3, 0.2, 0.1), col.darkened(0.12))
					_box_in(xf, Vector3(s * (w / 2.0 + 0.1), base + 0.2, 0), Vector3(0.1, 0.2, d + 0.3), col.darkened(0.12))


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
		if kind == "glass" or kind.begins_with("water"):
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
	if kind.begins_with("paint/"):
		_mats[kind] = SurfaceTex.wall_material(kind.substr(6))
		return _mats[kind]
	if kind == "water" or kind == "water_glass":
		var sm := ShaderMaterial.new()
		sm.shader = _water_shader(kind == "water_glass")
		_mats[kind] = sm
		return sm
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
			if Catalog.is_pool(f):
				# sem chão aqui: a água fica um pouco abaixo do nível do terreno
				_water.append([Transform3D(Basis.from_scale(Vector3(1, 0.08, 1)), Vector3(x + 0.5, -GROUND_T + 0.04, y + 0.5)), Color(Catalog.FLOORS[f]["color"])])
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
			if not Catalog.is_pool(data.get_floor(c)):
				continue
			for dv in dirs:
				if Catalog.is_pool(data.get_floor(c + dv)):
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


func _edge(e: Vector3i, raw_id: String) -> void:
	var id := Catalog.wall_base(raw_id)
	var col := Catalog.wall_color(raw_id)   # cor escolhida (folha da porta / moldura da janela)
	var horiz := e.z == 0
	var ax := Vector3.RIGHT if horiz else Vector3.BACK
	var o := Vector3(e.x, 0, e.y)
	var t := WALL_T
	if id == "wall" or id == "half_wall" or id == "high_wall":
		var wh: float = {"wall": WALL_H, "half_wall": HALF_H, "high_wall": HIGH_H}[id]
		_wbox(e, o + ax * 0.5 + Vector3.UP * wh / 2.0, _sz(horiz, 1.0 + t, wh, t))
		_box(o + ax * 0.5 + Vector3.UP * (wh + 0.02), _sz(horiz, 1.0 + t + 0.02, 0.04, t + 0.05), CAP_COL)   # capa
		_box(o + ax * 0.5 + Vector3.UP * 0.06, _sz(horiz, 1.0 + t + 0.02, 0.12, t + 0.04), SKIRT_COL)       # rodapé
		return
	if id == "fence" or id == "gate":
		_fence_edge(o, ax, horiz, id == "gate")
		return
	if id == "hedge":
		_hedge_edge(e, o, ax, horiz)
		return

	# aberturas: sequências "conexas" viram uma só (igual ao 2D)
	var linked := Catalog.wall_links(id)
	if linked and data.get_wall_edge(_along(e, -1)) == raw_id:
		return
	var n := 1
	while linked and data.get_wall_edge(_along(e, n)) == raw_id:
		n += 1
	var length := float(n)
	var perp := Vector3(0, 0, 1) if horiz else Vector3(1, 0, 0) # para fora da parede (lado 1)

	for a in [0.0, length]: # postes nas pontas (também fecham os cantos)
		_wbox(e, o + ax * a + Vector3.UP * WALL_H / 2.0, Vector3(t, WALL_H, t))

	if id.begins_with("door"):
		var dh := DOOR_H
		var lintel := WALL_H - dh
		_wbox(e, o + ax * length / 2.0 + Vector3.UP * (dh + lintel / 2.0), _sz(horiz, length, lintel, t))
		if id == "door_arch": # cantos do arco em degraus
			for k in 2:
				var stp := 0.1 + k * 0.08
				for side in [0.0, 1.0]:
					var x := t / 2.0 + stp / 2.0 if side == 0.0 else length - t / 2.0 - stp / 2.0
					_wbox(e, o + ax * x + Vector3.UP * (dh - 0.05 - k * 0.08), _sz(horiz, stp, 0.1, t))
		if id == "door_barn": # porta de correr de celeiro: corre por fora, ao lado da abertura
			var bl := length - t
			var c := o + ax * (length + bl / 2.0 - t / 2.0) + perp * (t / 2.0 + 0.04) + Vector3.UP * dh / 2.0
			_box(c, _sz(horiz, bl, dh, 0.05), col)
			for k in 4:
				_box(c + ax * (-bl / 2.0 + bl * (k + 0.5) / 4.0) + perp * 0.027, _sz(horiz, 0.01, dh - 0.06, 0.005), col.darkened(0.25))
			_box(c + perp * 0.03, _sz(horiz, bl - 0.08, 0.08, 0.02), col.darkened(0.3))      # travessa do meio
			_box(o + ax * (length / 2.0 + bl / 2.0) + perp * (t / 2.0 + 0.04) + Vector3.UP * (dh + 0.05), _sz(horiz, length + bl, 0.04, 0.04), Color("2b2b2e")) # trilho
			_box(c + ax * (-bl / 2.0 + 0.1) + perp * 0.05 + Vector3.UP * 0.0, Vector3(0.04, 0.25, 0.04), Color("2b2b2e"))
			return
		var leaf_dir := Vector3(0, 0, -1) if horiz else Vector3(1, 0, 0) # abre para o mesmo lado do 2D
		var hinges: Array = [[t / 2.0, length - t]] if n == 1 else [[t / 2.0, length / 2.0 - t / 2.0], [length - t / 2.0, length / 2.0 - t / 2.0]]
		for h in hinges:
			var leaf_len: float = h[1]
			var base: Vector3 = o + ax * h[0] + leaf_dir * leaf_len / 2.0 + Vector3.UP * dh / 2.0
			var sz := Vector3(0.05, dh, leaf_len) if horiz else Vector3(leaf_len, dh, 0.05)
			var face := ax # a folha aberta fica de lado: as faces dela olham ao longo da parede
			match id:
				"door_glass": # moldura colorida com vidro no meio
					var fs := Vector3(0.06, dh, 0.08) if horiz else Vector3(0.08, dh, 0.06)
					_box(base - leaf_dir * (leaf_len / 2.0 - 0.04), fs, col)
					_box(base + leaf_dir * (leaf_len / 2.0 - 0.04), fs, col)
					for y in [-dh / 2.0 + 0.05, dh / 2.0 - 0.04, -0.1]:
						_box(base + Vector3.UP * y, Vector3(0.06, 0.08, leaf_len) if horiz else Vector3(leaf_len, 0.08, 0.06), col)
					_box(base, Vector3(0.02, dh - 0.12, leaf_len - 0.12) if horiz else Vector3(leaf_len - 0.12, dh - 0.12, 0.02), GLASS_COL, true)
				"door_panel": # folha com 4 almofadas em relevo dos dois lados
					_box(base, sz, col)
					for py in [-0.3, 0.3]:
						for pz in [-0.2, 0.2]:
							for s in [-1.0, 1.0]:
								_box(base + Vector3.UP * py + leaf_dir * pz * leaf_len * 1.6 + face * s * 0.03, Vector3(0.012, 0.42, leaf_len * 0.3) if horiz else Vector3(leaf_len * 0.3, 0.42, 0.012), col.darkened(0.18))
				"door_modern": # lisa, com puxador comprido de metal
					_box(base, sz, col)
					for s in [-1.0, 1.0]:
						_box(base + leaf_dir * (leaf_len / 2.0 - 0.12) + face * s * 0.05, Vector3(0.03, 0.7, 0.03), Color("c7ccd2"))
					continue
				_:
					_box(base, sz, col)
			_box(o + ax * h[0] + leaf_dir * (leaf_len - 0.1) + Vector3.UP * 0.65, Vector3(0.09, 0.05, 0.09), HANDLE_COL) # maçaneta
	elif id.begins_with("window"):
		var sill := SILL_H
		var top := WIN_TOP
		match id:
			"window_tall":
				sill = 0.12
				top = 1.35
			"window_slim":
				sill = 1.0
				top = 1.35
		_wbox(e, o + ax * length / 2.0 + Vector3.UP * sill / 2.0, _sz(horiz, length, sill, t))
		_wbox(e, o + ax * length / 2.0 + Vector3.UP * (top + (WALL_H - top) / 2.0), _sz(horiz, length, WALL_H - top, t))
		var wh := top - sill
		var mid := Vector3.UP * (sill + top) / 2.0
		if id == "window_round": # janela redonda (oitavada): parede em volta e vidro no meio
			var r := minf(wh, length - t) / 2.0 - 0.02
			var ctr := o + ax * length / 2.0 + mid
			var side_w := (length - t) / 2.0 - r
			for s in [-1.0, 1.0]:
				_wbox(e, ctr + ax * s * (r + side_w / 2.0), _sz(horiz, side_w + 0.01, wh, t))
				_wbox(e, ctr + Vector3.UP * s * (r * 0.75 + (wh / 2.0 - r * 0.75) / 2.0) + ax * s * r * 0.7, _sz(horiz, r * 0.62, wh / 2.0 - r * 0.75, t))
				_wbox(e, ctr + Vector3.UP * s * (r * 0.75 + (wh / 2.0 - r * 0.75) / 2.0) - ax * s * r * 0.7, _sz(horiz, r * 0.62, wh / 2.0 - r * 0.75, t))
			_box(ctr, _sz(horiz, r * 2.0, r * 1.2, 0.03), GLASS_COL, true)
			_box(ctr, _sz(horiz, r * 1.2, r * 2.0, 0.03), GLASS_COL, true)
			_box(ctr, _sz(horiz, r * 2.0, 0.04, 0.08), col)
			_box(ctr, _sz(horiz, 0.04, r * 2.0, 0.08), col)
			for s in [-1.0, 1.0]:
				_box(ctr + Vector3.UP * s * r, _sz(horiz, r * 1.2, 0.05, 0.09), col)
				_box(ctr + ax * s * r, _sz(horiz, 0.05, r * 1.2, 0.09), col)
			return
		_box(o + ax * length / 2.0 + mid, _sz(horiz, length - t, wh, 0.03), GLASS_COL, true)
		# moldura, divisórias e o que cada estilo tem a mais
		_box(o + ax * length / 2.0 + Vector3.UP * (sill + 0.02), _sz(horiz, length - t, 0.04, 0.09), col)
		_box(o + ax * length / 2.0 + Vector3.UP * (top - 0.02), _sz(horiz, length - t, 0.04, 0.09), col)
		var rows := 1
		var cols_per := 1
		match id:
			"window_colonial":
				rows = 3
				cols_per = 3
			"window_tall":
				rows = 2
			"window_slim":
				rows = 1
			_:
				rows = 2
		for k in range(1, rows):
			_box(o + ax * length / 2.0 + Vector3.UP * (sill + wh * k / rows), _sz(horiz, length - t, 0.03, 0.07), col)
		var vcount := n * cols_per
		for i in range(vcount + 1):
			var a := t / 2.0 + 0.02 if i == 0 else (length - t / 2.0 - 0.02 if i == vcount else length * i / vcount)
			_box(o + ax * a + mid, _sz(horiz, 0.04 if (i == 0 or i == vcount) else 0.025, wh, 0.09 if (i == 0 or i == vcount) else 0.06), col)
		if id == "window_shutters": # venezianas abertas dos dois lados da parede
			for side in [-1.0, 1.0]:
				for k in 2:
					var x := -0.21 if k == 0 else length + 0.21
					var c2: Vector3 = o + ax * x + mid + perp * side * (t / 2.0 + 0.02)
					_box(c2, _sz(horiz, 0.36, wh + 0.04, 0.03), col)
					for j in 5:
						_box(c2 + Vector3.UP * (-wh / 2.0 + wh * (j + 0.5) / 5.0) + perp * side * 0.018, _sz(horiz, 0.32, 0.02, 0.01), col.darkened(0.2))
		if id == "window_tall": # guarda-corpo baixo dos dois lados (porta-janela)
			for side in [-1.0, 1.0]:
				_box(o + ax * length / 2.0 + Vector3.UP * 0.55 + perp * side * (t / 2.0 + 0.05), _sz(horiz, length - t, 0.03, 0.03), col.darkened(0.3))


## Caixa de parede: a parede em si (cor padrão) + a pintura de cada lado, se houver
## (uma "folha" fininha encostada em cada face, com a textura da pintura escolhida).
func _wbox(e: Vector3i, center: Vector3, size: Vector3) -> void:
	_box(center, size, WALL_COL)
	if data == null:
		return
	var horiz := e.z == 0
	for side in 2:
		var pid := data.get_paint(e, side)
		if pid == "" or not Catalog.PAINTS.has(pid):
			continue
		var sgn := -1.0 if side == 0 else 1.0
		var thick := size.z if horiz else size.x
		var off := Vector3(0, 0, sgn * (thick / 2.0 + 0.004)) if horiz else Vector3(sgn * (thick / 2.0 + 0.004), 0, 0)
		var s2 := Vector3(size.x, size.y, 0.008) if horiz else Vector3(0.008, size.y, size.z)
		_surf_box("paint/" + pid, center + off, s2)


## Cerca viva: arbusto podado em bloco, com tufos de alturas diferentes por cima
## (sorteados pela posição, então cada trecho fica um pouco diferente) e umas florzinhas.
func _hedge_edge(e: Vector3i, o: Vector3, ax: Vector3, horiz: bool) -> void:
	var g := HEDGE_COL
	var t := 0.42
	_box(o + ax * 0.5 + Vector3.UP * 0.42, _sz(horiz, 1.0 + t, 0.84, t), g)              # corpo
	_box(o + ax * 0.5 + Vector3.UP * 0.88, _sz(horiz, 1.0 + t - 0.12, 0.1, t - 0.12), g.lightened(0.08)) # topo arredondado
	var hsh := absi(e.x * 73 + e.y * 37 + e.z * 11)
	for k in 3: # tufos
		var a := 0.18 + k * 0.32
		var hh := 0.06 + float((hsh + k * 5) % 4) * 0.035
		var w := 0.22 + float((hsh + k) % 3) * 0.05
		_box(o + ax * a + Vector3.UP * (0.92 + hh / 2.0), _sz(horiz, w, hh, w), g.lightened(0.12 + 0.04 * (k % 2)))
	_box(o + ax * 0.5 + Vector3.UP * 0.04, _sz(horiz, 1.0 + t + 0.02, 0.08, t + 0.04), Color("5b4636")) # terra
	if hsh % 3 == 0: # florzinhas nas laterais
		for k in 2:
			var side := Vector3(0, 0, 1) if horiz else Vector3(1, 0, 0)
			var sgn := 1.0 if k == 0 else -1.0
			_box(o + ax * (0.3 + 0.4 * k) + Vector3.UP * (0.5 + 0.15 * k) + side * sgn * (t / 2.0 + 0.01), Vector3(0.07, 0.07, 0.07), Color("f48fb1") if hsh % 2 == 0 else Color("fdfdfd"))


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
		elif part.size() > 3 and part[3] == "glow": # neon e painéis de luz: acendem à noite
			_glow.append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
		elif part.size() > 3: # água animada ("water" opaca, "water_glass" transparente)
			(_water if part[3] == "water" else _water_glass).append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
		elif part[2].a < 1.0: # cor transparente: vidro
			_glass.append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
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


# ---------- Cenário em volta (rua, casas, quintais, árvores) ----------
## O layout vem de Scenery (o mesmo que o 2D desenha); aqui só vira caixas 3D.

func _build_surroundings() -> void:
	var sc := Scenery.generate(data.cols, data.rows)
	var rows_f := float(data.rows)
	var cx: float = sc["cx"]
	var big := 600.0
	# chão amplo, um pouco abaixo do terreno (não briga com ele e esconde a borda de "ilha")
	_box(Vector3(cx, -0.55, rows_f / 2.0), Vector3(big, 1.0, big), Scenery.GRASS_OUT)
	var rw := Scenery.ROAD_W
	var sw := Scenery.SIDEWALK_W
	var hz: Array = sc["hroads"]
	var vx: Array = sc["vroads"]
	for z0 in hz: # ruas (bem compridas: somem no horizonte)
		_box(Vector3(cx, 0.0, z0 + rw / 2.0), Vector3(big, 0.1, rw), Scenery.ROAD_COL)
	for x0 in vx:
		_box(Vector3(x0 + rw / 2.0, 0.002, rows_f / 2.0), Vector3(rw, 0.1, big), Scenery.ROAD_COL)
	var x := cx - 200.0
	while x < cx + 200.0: # faixas tracejadas (interrompidas nos cruzamentos)
		var free := true
		for x0 in vx:
			if x > x0 - 0.8 and x < x0 + rw + 0.8:
				free = false
		if free:
			for z0 in hz:
				_box(Vector3(x, 0.055, z0 + rw / 2.0), Vector3(1.2, 0.01, 0.14), Scenery.LINE_COL)
		x += 2.6
	var z := rows_f / 2.0 - 200.0
	while z < rows_f / 2.0 + 200.0:
		var free2 := true
		for z0 in hz:
			if z > z0 - 0.8 and z < z0 + rw + 0.8:
				free2 = false
		if free2:
			for x0 in vx:
				_box(Vector3(x0 + rw / 2.0, 0.057, z), Vector3(0.14, 0.01, 1.2), Scenery.LINE_COL)
		z += 2.6
	for cw in sc["crosswalks"]:
		for i in 7:
			_box(Vector3(cw.position.x + cw.size.x / 2.0, 0.058, cw.position.y + 0.32 + i * 0.66), Vector3(cw.size.x, 0.012, 0.36), Color("eeeeea"))
	for r: Rect2 in sc["blocks"]: # calçada em volta de cada quarteirão, com meio-fio
		var strips := [Rect2(r.position.x, r.position.y, r.size.x, sw), Rect2(r.position.x, r.end.y - sw, r.size.x, sw),
			Rect2(r.position.x, r.position.y + sw, sw, r.size.y - 2.0 * sw), Rect2(r.end.x - sw, r.position.y + sw, sw, r.size.y - 2.0 * sw)]
		for st: Rect2 in strips:
			_box(Vector3(st.get_center().x, 0.03, st.get_center().y), Vector3(st.size.x, 0.16, st.size.y), Scenery.SIDEWALK_COL)
		var curb := Scenery.SIDEWALK_COL.darkened(0.15)
		_box(Vector3(r.get_center().x, 0.06, r.position.y + 0.06), Vector3(r.size.x, 0.12, 0.12), curb)
		_box(Vector3(r.get_center().x, 0.06, r.end.y - 0.06), Vector3(r.size.x, 0.12, 0.12), curb)
		_box(Vector3(r.position.x + 0.06, 0.06, r.get_center().y), Vector3(0.12, 0.12, r.size.y), curb)
		_box(Vector3(r.end.x - 0.06, 0.06, r.get_center().y), Vector3(0.12, 0.12, r.size.y), curb)
	var park: Rect2 = sc["park"]
	if park.size != Vector2.ZERO: # praça: grama, caminhos em cruz e uma pracinha no meio
		var inner := park.grow(-sw)
		var c := park.get_center()
		_box(Vector3(c.x, -0.055, c.y), Vector3(inner.size.x, 0.1, inner.size.y), Color("8cc474"))
		_box(Vector3(c.x, 0.0, c.y), Vector3(inner.size.x, 0.04, 2.2), Color("d9cfb8"))
		_box(Vector3(c.x, 0.002, c.y), Vector3(2.2, 0.04, inner.size.y), Color("d9cfb8"))
		_box(Vector3(c.x, 0.004, c.y), Vector3(9.0, 0.04, 9.0), Color("d9cfb8"))
		_box(Vector3(c.x - park.size.x * 0.4, 0.0, c.y), Vector3(6.0, 0.03, 9.0), Color("6fae5a")) # campinho
		for it in sc["park_items"]:
			_decor(it["type"], Vector3(it["pos"].x, 0.0, it["pos"].y), it["yaw"], it["scale"])
	for p in sc["street_trees"]:
		_decor("arvore", Vector3(p.x, 0.11, p.y), 0.0, 0.85)
	for p in sc["posts"]:
		_decor("poste", Vector3(p.x, 0.11, p.y), 0.0, 1.0)
	for h in sc["houses"]:
		_lot(h)
	for t in sc["trees"]:
		_decor(t["type"], Vector3(t["pos"].x, -0.05, t["pos"].y), t["yaw"], t["scale"])


func _decor(type: String, pos: Vector3, yaw: float, scale: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos)
	_add_parts(type, xf, Models.parts(type))


## Caixa no espaço local `xf` (lote ou casa). glow = acende à noite (janelas).
func _lb(xf: Transform3D, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, glow := false) -> void:
	(_glow if glow else _opaque).append([xf * Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)), col])


## Um lote de vizinho: grama própria, cerca, caminho, casa, garagem, quintal e enfeites.
func _lot(h: Dictionary) -> void:
	var xf := Transform3D(Basis(Vector3.UP, h["yaw"]), Vector3(h["pos"].x, 0.0, h["pos"].y))
	var lw: float = h["lw"]
	var ld: float = h["ld"]
	var front := ld / 2.0
	var hp: Vector2 = h["hpos"]
	var w: float = h["w"]
	var d: float = h["d"]
	var house_front := hp.y + d / 2.0
	var door_x := hp.x - w * 0.22
	_lb(xf, 0, -0.055, 0, lw, 0.1, ld, h["lawn"]) # grama do lote
	if h["style"] == "": # terreno vazio à venda: plaquinha e mato
		_lb(xf, 2.0, 0.6, front - 1.0, 0.08, 1.2, 0.08, Color("6b4a2b"))
		_lb(xf, 2.0, 1.15, front - 0.95, 1.4, 0.7, 0.05, Color("f4f1ea"))
		_lb(xf, 2.0, 1.15, front - 0.92, 1.2, 0.2, 0.02, Color("c0392b"))
		for dc in h["deco"]:
			var wp0 := Scenery.to_world(h, dc["pos"])
			_decor(dc["type"], Vector3(wp0.x, 0.0, wp0.y), float(dc["yaw"]) + float(h["yaw"]), dc["scale"])
		return
	# caminho até a porta e entrada da garagem
	_lb(xf, door_x, -0.0, (house_front + front) / 2.0, 1.0, 0.04, front - house_front, Color("d8d2c4"))
	var gaps: Array = [[door_x, 1.3]]
	if h["garage"]:
		var gp: Vector2 = h["gpos"]
		_lb(xf, gp.x, 0.0, (gp.y + 1.6 + front) / 2.0, 2.8, 0.04, front - gp.y - 1.6, Color("bdb9b1"))
		gaps.append([gp.x, 3.0])
		_garage(xf, h)
		var car: Color = h["car"]
		if car.a > 0.0:
			var cxf := xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.9), Vector3(gp.x, 0.02, front - 1.45))
			for part in Models.parts_colored(h.get("car_model", "carro"), car.to_html(false)):
				_opaque.append([cxf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
	_fence(xf, h, gaps)
	_house_body(xf * Transform3D(Basis.IDENTITY, Vector3(hp.x, 0, hp.y)), h)
	# quintal de trás
	var pool: Vector2 = h["pool"]
	if pool != Vector2.INF:
		_lb(xf, pool.x, 0.0, pool.y, 4.2, 0.1, 2.4, Color("e3e6e8"))
		_water.append([xf * Transform3D(Basis.from_scale(Vector3(3.6, 0.06, 1.8)), Vector3(pool.x, 0.04, pool.y)), Color("4fb3e8")])
		_lb(xf, pool.x + 2.6, 0.1, pool.y, 0.6, 0.2, 1.6, Color("f3e0b0")) # espreguiçadeira
	var tr: Vector2 = h["trampoline"]
	if tr != Vector2.INF:
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				_lb(xf, tr.x + sx * 0.8, 0.3, tr.y + sz * 0.8, 0.06, 0.6, 0.06, Color("7d8590"))
		_lb(xf, tr.x, 0.62, tr.y, 2.0, 0.06, 1.4, Color("1c1c1e"))
		_lb(xf, tr.x, 0.62, tr.y, 1.4, 0.06, 2.0, Color("1c1c1e"))
		for sz in [-1, 1]:
			_lb(xf, tr.x, 0.64, tr.y + sz * 1.0, 1.4, 0.08, 0.12, Color("2e86c1"))
			_lb(xf, tr.x + sz * 1.0, 0.64, tr.y, 0.12, 0.08, 1.4, Color("2e86c1"))
	for dc in h["deco"]:
		var wp := Scenery.to_world(h, dc["pos"])
		if dc["type"] == "flores":
			var fxf := Transform3D(Basis(Vector3.UP, h["yaw"]), Vector3(wp.x, 0.0, wp.y))
			_lb(fxf, 0, 0.06, 0, 1.6, 0.12, 0.6, Color("6b4a2b"))
			for k in 6:
				_lb(fxf, -0.6 + k * 0.24, 0.18, 0.08 * (k % 2 * 2 - 1), 0.14, 0.12, 0.14, Color("4f9a58"))
				_lb(fxf, -0.6 + k * 0.24, 0.27, 0.08 * (k % 2 * 2 - 1), 0.09, 0.08, 0.09, dc["color"])
		else:
			_decor(dc["type"], Vector3(wp.x, 0.0, wp.y), float(dc["yaw"]) + float(h["yaw"]), dc["scale"])


## Cerca em volta do lote; na frente ela abre para o caminho e a entrada de carro.
func _fence(xf: Transform3D, h: Dictionary, gaps: Array) -> void:
	var kind: String = h["fence"]
	if kind == "":
		return
	var hx: float = h["lw"] / 2.0 - 0.1
	var hz: float = h["ld"] / 2.0 - 0.1
	var sides: Array = h.get("fence_sides", [true, true, true, true]) # frente, esquerda, direita, fundo
	# frente: pedaços entre as aberturas
	var cuts: Array = []
	for g in gaps:
		cuts.append([g[0] - g[1] / 2.0, g[0] + g[1] / 2.0])
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var a := -hx
	for c in cuts:
		if c[0] > a:
			_fence_run(xf, kind, h, Vector2(a, hz), Vector2(c[0], hz))
		a = maxf(a, c[1])
	if a < hx:
		_fence_run(xf, kind, h, Vector2(a, hz), Vector2(hx, hz))
	if sides[3]:
		_fence_run(xf, kind, h, Vector2(-hx, -hz), Vector2(hx, -hz))
	if sides[1]:
		_fence_run(xf, kind, h, Vector2(-hx, -hz), Vector2(-hx, hz))
	if sides[2]:
		_fence_run(xf, kind, h, Vector2(hx, -hz), Vector2(hx, hz))


## Um trecho reto de cerca entre p0 e p1 (alinhado a um eixo do lote).
func _fence_run(xf: Transform3D, kind: String, h: Dictionary, p0: Vector2, p1: Vector2) -> void:
	var horiz := absf(p1.x - p0.x) > absf(p1.y - p0.y)
	var length := p0.distance_to(p1)
	if length < 0.05:
		return
	var mid := (p0 + p1) / 2.0
	var along := func(t: float, hgt: float, y: float, col: Color, l := -1.0) -> void:
		var ln := length if l < 0.0 else l
		var sx := ln if horiz else t
		var sz := t if horiz else ln
		_lb(xf, mid.x, y, mid.y, sx, hgt, sz, col)
	match kind:
		"picket": # cerquinha branca de ripas
			var white := Color("f4f1ea")
			along.call(0.04, 0.05, 0.35, white)
			along.call(0.04, 0.05, 0.6, white)
			var n := int(length / 0.45)
			for i in n + 1:
				var t := float(i) / maxf(1.0, n)
				var p := p0.lerp(p1, t)
				_lb(xf, p.x, 0.36, p.y, 0.1, 0.72, 0.1, white)
		"wood": # cerca de madeira com três travessas
			var wood := Color("a8814f")
			for y in [0.25, 0.55, 0.85]:
				along.call(0.05, 0.08, y, wood)
			var n2 := int(length / 1.8)
			for i in n2 + 1:
				var p2 := p0.lerp(p1, float(i) / maxf(1.0, n2))
				_lb(xf, p2.x, 0.5, p2.y, 0.12, 1.0, 0.12, wood.darkened(0.15))
		"hedge": # cerca viva
			var g := Color("4f8f45")
			along.call(0.6, 0.7, 0.35, g)
			along.call(0.45, 0.85, 0.42, g.lightened(0.06), length - 0.15)
		"wall": # muro baixo na cor da casa
			var wc: Color = h["wall"]
			along.call(0.2, 0.7, 0.35, wc.darkened(0.08))
			along.call(0.28, 0.06, 0.73, wc.darkened(0.25))


## Garagem ao lado da casa, com portão basculante.
func _garage(xf: Transform3D, h: Dictionary) -> void:
	var gp: Vector2 = h["gpos"]
	var wall: Color = h["wall"]
	_lb(xf, gp.x, 1.15, gp.y, 3.2, 2.3, 3.2, wall)
	_lb(xf, gp.x, 2.36, gp.y, 3.5, 0.14, 3.5, h["trim"])
	var gd: Color = h["door"].lightened(0.25)
	_lb(xf, gp.x, 0.95, gp.y + 1.62, 2.6, 1.9, 0.05, gd)
	for i in 4:
		_lb(xf, gp.x, 0.4 + i * 0.42, gp.y + 1.65, 2.6, 0.03, 0.02, gd.darkened(0.2))


## A casa em si: paredes, telhado (conforme o estilo), porta, janelas, varanda e chaminé.
func _house_body(xf: Transform3D, hd: Dictionary) -> void:
	var w: float = hd["w"]
	var d: float = hd["d"]
	var wall: Color = hd["wall"]
	var roof: Color = hd["roof"]
	var trim: Color = hd["trim"]
	var style: String = hd["style"]
	var floors: int = hd["floors"]
	var fh := 2.3 # altura de cada andar
	var h := fh * floors + (0.4 if style == "moderna" else 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hd["lit"]
	_lb(xf, 0, h / 2.0, 0, w, h, d, wall)
	_lb(xf, 0, 0.15, 0, w + 0.12, 0.3, d + 0.12, wall.darkened(0.25)) # base
	var roof_top := h
	match style:
		"moderna": # laje reta, volume de cima deslocado e painel de ripas de madeira
			_lb(xf, 0, h + 0.1, 0, w + 0.6, 0.2, d + 0.6, trim)
			if rng.randf() < 0.6:
				var uw := w * 0.6
				_lb(xf, -w * 0.15, h + 1.25, -d * 0.1, uw, 2.1, d * 0.75, wall.lightened(0.08))
				_lb(xf, -w * 0.15, h + 2.4, -d * 0.1, uw + 0.4, 0.18, d * 0.75 + 0.4, trim)
				_lb(xf, -w * 0.15, h + 1.3, -d * 0.1 + d * 0.375 + 0.02, uw * 0.8, 1.2, 0.05, Color("9fcbe0"), rng.randf() < 0.6)
				roof_top = h + 2.5
			for i in 7: # ripas
				_lb(xf, w / 2.0 - 0.3 - i * 0.16, h / 2.0, d / 2.0 + 0.03, 0.09, h - 0.2, 0.05, Color("a8794a"))
			_lb(xf, w * 0.05, 1.3, d / 2.0 + 0.03, w * 0.45, 1.6, 0.05, Color("9fcbe0"), rng.randf() < 0.6)
		"gable_x", "sobrado":
			roof_top = _roof(xf, w, d, h, 26.0, false, roof, wall)
		"chale":
			roof_top = _roof(xf, w, d, h, 45.0, true, roof, wall)
		_:
			roof_top = _roof(xf, w, d, h, 28.0, true, roof, wall)
	# porta (com degrau) e janelas da frente e dos lados, em cada andar
	var glass := Color("b9dcef")
	var door_x := -w * 0.22
	_lb(xf, door_x, 1.0, d / 2.0 + 0.03, 0.95, 2.0, 0.06, hd["door"])
	_lb(xf, door_x, 1.0, d / 2.0 + 0.015, 1.15, 2.15, 0.04, trim)
	_lb(xf, door_x + 0.3, 1.0, d / 2.0 + 0.07, 0.08, 0.08, 0.06, Color("d4b24a"))
	_lb(xf, door_x, 0.08, d / 2.0 + 0.35, 1.4, 0.16, 0.5, Color("bdb9b1"))
	if style != "moderna":
		for f in floors:
			var y := 1.35 + f * fh
			var xs: Array = [w * 0.22] if f == 0 else [-w * 0.22, w * 0.22]
			for wx in xs:
				_lb(xf, wx, y, d / 2.0 + 0.02, 1.4, 1.2, 0.05, trim)
				_lb(xf, wx, y, d / 2.0 + 0.04, 1.2, 1.0, 0.05, glass, rng.randf() < 0.55)
				_lb(xf, wx, y, d / 2.0 + 0.05, 0.05, 1.0, 0.05, trim)
				for sx in [-1, 1]: # venezianas
					_lb(xf, wx + sx * 0.88, y, d / 2.0 + 0.04, 0.32, 1.2, 0.05, hd["door"])
				if f == 0 and (hd["lit"] % 3) == 0: # floreira
					_lb(xf, wx, y - 0.72, d / 2.0 + 0.16, 1.3, 0.18, 0.24, Color("8a5a2b"))
					for k in 5:
						_lb(xf, wx - 0.5 + k * 0.25, y - 0.58, d / 2.0 + 0.16, 0.14, 0.12, 0.14, Color("e57373") if k % 2 == 0 else Color("fdd835"))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_lb(xf, sx * (w / 2.0 + 0.03), y, sz * d * 0.22, 0.06, 1.0, 1.2, glass, rng.randf() < 0.4)
			_lb(xf, 0, y, -d / 2.0 - 0.03, 1.2, 1.0, 0.06, glass, rng.randf() < 0.4)
		if floors == 2 and rng.randf() < 0.6: # sacada
			_lb(xf, w * 0.22, fh + 0.05, d / 2.0 + 0.45, 2.0, 0.12, 0.9, trim)
			_lb(xf, w * 0.22, fh + 0.55, d / 2.0 + 0.88, 2.0, 0.06, 0.05, trim)
			for k in 7:
				_lb(xf, w * 0.22 - 0.9 + k * 0.3, fh + 0.33, d / 2.0 + 0.88, 0.04, 0.5, 0.04, trim)
	else:
		for sx in [-1, 1]:
			_lb(xf, sx * (w / 2.0 + 0.03), 1.4, 0, 0.06, 1.0, d * 0.6, glass, rng.randf() < 0.4)
	if hd["porch"]: # varanda com colunas e telhadinho
		var pw := w * 0.55
		_lb(xf, door_x + pw * 0.25, 0.1, d / 2.0 + 0.8, pw, 0.2, 1.6, Color("bdb9b1").darkened(0.05))
		_lb(xf, door_x + pw * 0.25, 2.25, d / 2.0 + 0.85, pw + 0.3, 0.14, 1.8, roof)
		for sx in [-1, 1]:
			_lb(xf, door_x + pw * 0.25 + sx * (pw / 2.0 - 0.12), 1.15, d / 2.0 + 1.5, 0.16, 2.1, 0.16, trim)
	var ch: int = hd["chimney"]
	if ch != 0:
		var cx := w * 0.22 * ch
		var top := roof_top + 0.6
		_lb(xf, cx, (h + top) / 2.0, -d * 0.15, 0.6, top - h, 0.6, Scenery.CHIMNEY_COL)
		_lb(xf, cx, top + 0.05, -d * 0.15, 0.72, 0.1, 0.72, Scenery.CHIMNEY_COL.darkened(0.2))
		if hd["smoke"]:
			_smoke.append(xf * Vector3(cx, top + 0.2, -d * 0.15))


## Telhado de duas águas. along_z = cumeeira da frente para trás (a empena fica virada
## para a rua); senão a cumeeira corre de lado a lado. Retorna a altura da cumeeira.
func _roof(xf: Transform3D, w: float, d: float, h: float, deg: float, along_z: bool, roof: Color, wall: Color) -> float:
	var th := deg_to_rad(deg)
	var ov := Scenery.ROOF_OVERHANG
	var span := w if along_z else d
	var depth := d if along_z else w
	var half := span / 2.0 + ov
	var rh := (span / 2.0) * tan(th)
	var slab_len := half / cos(th) + 0.1
	var cy := h + rh - half * tan(th) / 2.0
	for sgn in [-1, 1]:
		if along_z:
			_opaque.append([xf * Transform3D(Basis(Vector3.BACK, -th * sgn) * Basis.from_scale(Vector3(slab_len, 0.16, depth + 2.0 * ov)), Vector3(sgn * half / 2.0, cy, 0)), roof])
		else:
			_opaque.append([xf * Transform3D(Basis(Vector3.RIGHT, th * sgn) * Basis.from_scale(Vector3(depth + 2.0 * ov, 0.16, slab_len)), Vector3(0, cy, sgn * half / 2.0)), roof])
	for i in 4: # empena em degraus (cada degrau usa a largura do topo dele)
		var width := span * (1.0 - (i + 1.0) / 5.0)
		for e in [-1, 1]:
			var y := h + (i + 0.5) * rh / 5.0
			if along_z:
				_lb(xf, 0, y, e * (d / 2.0 - 0.06), width, rh / 5.0 + 0.01, 0.12, wall)
			else:
				_lb(xf, e * (w / 2.0 - 0.06), y, 0, 0.12, rh / 5.0 + 0.01, width, wall)
	if along_z: # janelinha redonda no sótão
		_lb(xf, 0, h + rh * 0.35, d / 2.0 + 0.0, 0.5, 0.5, 0.06, Color("b9dcef"))
	return h + rh


# ---------- Prévias da ferramenta no 3D ----------
## Usa o mesmo estado de prévia que o 2D (GridView), desenhado com caixas translúcidas.

## Tira as prévias da ferramenta (usado no menu inicial).
func clear_cursor() -> void:
	if _cursor_geo != null:
		remove_child(_cursor_geo)
		_cursor_geo.queue_free()
		_cursor_geo = null


func update_cursor(gv: GridView) -> void:
	if _cursor_geo != null:
		remove_child(_cursor_geo)
		_cursor_geo.queue_free()
		_cursor_geo = null
	var items: Array = []
	var acc := Color(0.25, 0.55, 1.0, 0.45)
	var bad := Color(0.95, 0.25, 0.2, 0.5)
	var col := bad if gv.preview_bad else acc
	if gv.show_grid: # grade fininha sobre o terreno
		var line := Color(1, 1, 1, 0.28)
		for x in data.cols + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(0.03, 0.01, data.rows)), Vector3(x, 0.07, data.rows / 2.0)), line])
		for y in data.rows + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(data.cols, 0.01, 0.03)), Vector3(data.cols / 2.0, 0.07, y)), line])
	var hv := gv.hover_vertex
	if hv.x >= 0 and hv.x <= data.cols and hv.y >= 0 and hv.y <= data.rows:
		items.append([Transform3D(Basis.from_scale(Vector3(0.14, 0.5, 0.14)), Vector3(hv.x, 0.25, hv.y)), Color(0.25, 0.55, 1.0, 0.9)])
	if not gv.preview_cells.is_empty():
		for c in gv.preview_cells:
			items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), Vector3(c.x + 0.5, 0.09, c.y + 0.5)), col])
	elif gv.preview_rect.size != Vector2i.ZERO:
		var r := gv.preview_rect
		items.append([Transform3D(Basis.from_scale(Vector3(r.size.x, 0.05, r.size.y)), Vector3(r.position.x + r.size.x / 2.0, 0.09, r.position.y + r.size.y / 2.0)), col])
	elif not gv.preview_edges.is_empty() or data.edge_in_bounds(gv.hover_edge):
		var edges: Array = gv.preview_edges if not gv.preview_edges.is_empty() else [gv.hover_edge]
		for e in edges:
			var horiz: bool = e.z == 0
			var ax := Vector3.RIGHT if horiz else Vector3.BACK
			items.append([Transform3D(Basis.from_scale(_sz(horiz, 1.0 + WALL_T, WALL_H, WALL_T + 0.04)), Vector3(e.x, 0, e.y) + ax * 0.5 + Vector3.UP * WALL_H / 2.0), col])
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
	var ly := _level_y() # prévias no andar que está sendo editado
	if ly > 0.0:
		for it in items:
			it[0] = Transform3D(it[0].basis, it[0].origin + Vector3(0, ly, 0))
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
	# as nuvens andam com o tempo: adiantar (ou voltar) o relógio leva o vento junto
	if _last_hour >= 0.0:
		var dh := fposmod(time_of_day - _last_hour + 12.0, 24.0) - 12.0
		for c in _clouds:
			c[0].position.x += dh * CLOUD_TILES_PER_HOUR * c[1]
	_last_hour = time_of_day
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
	if _cloud_mat != null: # nuvens: brancas de dia, rosadas no pôr do sol, cinza-azuladas à noite
		_cloud_mat.albedo_color = Color(0.2, 0.23, 0.32).lerp(Color.WHITE, day).lerp(Color(1.0, 0.72, 0.62), low * 0.6)
		_cloud_mat.emission = _cloud_mat.albedo_color
		_cloud_mat.emission_energy_multiplier = lerpf(0.15, 0.75, day)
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


# ---------- Vida no ambiente: água, nuvens, pássaros, fumaça e trânsito ----------

## Água "quadradinha": reflexos que andam (em blocos de 1/8 de tile, combinando com o
## visual low-poly) por cima da cor da peça; nas faces de lado, faixas descendo (cascata).
static func _water_shader(transparent_water: bool) -> Shader:
	var sh := Shader.new()
	var mode := "blend_mix, depth_draw_opaque, cull_back, " if transparent_water else ""
	sh.code = """
shader_type spatial;
render_mode %sspecular_schlick_ggx;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float ripple(vec2 p, float t) {
	float a = sin(p.x * 2.9 + t * 1.3) + sin(p.y * 2.3 - t * 1.1);
	float b = sin((p.x + p.y) * 1.9 + t * 1.7) + sin((p.x - p.y) * 3.1 - t * 0.9);
	return (a + b) * 0.25;
}
void fragment() {
	vec3 base = COLOR.rgb;
	float t = TIME;
	vec3 col;
	if (abs(wnrm.y) > 0.5) {
		vec2 q = floor(wpos.xz * 8.0) / 8.0; // reflexos em blocos
		float r1 = ripple(q, t);
		float r2 = ripple(q * 1.7 + vec2(4.0, 1.0), t * 1.25);
		float shine = smoothstep(0.45, 0.8, abs(r1)) * 0.6 + smoothstep(0.6, 0.9, abs(r2)) * 0.5;
		col = mix(base * (0.86 + 0.08 * r1), mix(base, vec3(1.0), 0.55), clamp(shine, 0.0, 1.0));
	} else {
		float s = fract((wpos.y + t * 0.9) * 2.5 + sin(floor((wpos.x + wpos.z) * 10.0)) * 0.4);
		col = mix(base, vec3(1.0), smoothstep(0.6, 1.0, s) * 0.6);
	}
	ALBEDO = col;
	ROUGHNESS = 0.2;
	SPECULAR = 0.6;
	%s
}
""" % [mode, "ALPHA = COLOR.a;" if transparent_water else ""]
	return sh


## Nuvens low-poly: bolos de caixas brancas em altitudes diferentes, andando com o vento.
func _build_clouds() -> void:
	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_color = Color.WHITE
	_cloud_mat.roughness = 1.0
	_cloud_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_cloud_mat.emission_enabled = true
	_cloud_mat.emission = Color.WHITE
	_cloud_mat.emission_energy_multiplier = 0.45
	# perto da câmera a nuvem some (pontilhado): ela nunca tampa a construção
	_cloud_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	_cloud_mat.distance_fade_min_distance = 25.0
	_cloud_mat.distance_fade_max_distance = 50.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var cx := data.cols / 2.0
	for i in 34:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _unit_box()
		var n := rng.randi_range(4, 8)
		mm.instance_count = n * 2
		var s := rng.randf_range(0.8, 1.6)
		for k in n:
			var c := Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-0.8, 1.2), rng.randf_range(-3.5, 3.5)) * s
			var sz := Vector3(rng.randf_range(4.0, 8.0), rng.randf_range(1.8, 3.0), rng.randf_range(3.0, 6.0)) * s
			mm.set_instance_transform(k * 2, Transform3D(Basis.from_scale(sz), c))
			# segunda caixa um pouco mais estreita e alta: arredonda o contorno
			mm.set_instance_transform(k * 2 + 1, Transform3D(Basis.from_scale(sz * Vector3(0.8, 1.25, 0.8)), c))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _cloud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cx + rng.randf_range(-170.0, 170.0), rng.randf_range(42.0, 58.0), rng.randf_range(-110.0, data.rows + 110.0))
		add_child(mi)
		_clouds.append([mi, rng.randf_range(0.6, 1.4)])


## Fumacinha saindo da chaminé: cubinhos que sobem, crescem e somem.
func _smoke_puffs(at: Vector3) -> Node3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = 10
	p.lifetime = 4.0
	p.preprocess = 4.0
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.35
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.86, 0.88, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.material = mat
	p.mesh = m
	p.direction = Vector3(0.3, 1, 0)
	p.spread = 12.0
	p.gravity = Vector3(0.25, 0.35, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.8
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.2))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.8))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = grad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Um bando de pássaros em V atravessando o céu (só de dia), batendo as asas.
func _spawn_birds() -> void:
	if _bird_mat == null:
		_bird_mat = StandardMaterial3D.new()
		_bird_mat.albedo_color = Color("2b2b33")
	var node := Node3D.new()
	add_child(node)
	var ang := _env_rng.randf() * TAU
	var dir := Vector3(cos(ang), 0, sin(ang))
	var center := Vector3(data.cols / 2.0, 0, data.rows / 2.0)
	node.position = center - dir * 90.0 + Vector3(dir.z, 0, -dir.x) * _env_rng.randf_range(-30.0, 30.0)
	node.position.y = _env_rng.randf_range(10.0, 16.0)
	node.basis = Basis.looking_at(dir, Vector3.UP)
	var wings: Array = []
	var n := _env_rng.randi_range(3, 7)
	for i in n:
		var side := 1.0 if i % 2 == 1 else -1.0
		var row := float((i + 1) / 2)
		var b := Node3D.new()
		b.position = Vector3(side * row * 0.9, _env_rng.randf_range(-0.2, 0.2), row * 0.9)
		node.add_child(b)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.1, 0.4)
		body.mesh = bm
		body.material_override = _bird_mat
		b.add_child(body)
		var pair: Array = []
		for s in [-1.0, 1.0]:
			var pivot := Node3D.new()
			b.add_child(pivot)
			var wing := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.45, 0.03, 0.18)
			wing.mesh = wm
			wing.material_override = _bird_mat
			wing.position = Vector3(s * 0.25, 0, 0)
			pivot.add_child(wing)
			pair.append(pivot)
		pair.append(_env_rng.randf() * TAU)
		wings.append(pair)
	_birds.append({"node": node, "dir": dir, "speed": _env_rng.randf_range(6.0, 9.0), "wings": wings, "life": 200.0 / 7.0})


## Chamado todo quadro: vento nas nuvens, pássaros e o trânsito da rua.
func _animate_environment(dt: float) -> void:
	var cx := data.cols / 2.0 if data != null else 0.0
	for c in _clouds:
		var node: Node3D = c[0]
		node.position.x += c[1] * dt * 1.5 # brisa: anda devagar mesmo com o relógio parado
		node.position.x = cx - 180.0 + fposmod(node.position.x - (cx - 180.0), 360.0)
		node.visible = cam.position.y < node.position.y - 3.0 # câmera lá no alto: a nuvem não tampa
	if surroundings and not transparent:
		_bird_timer -= dt
		if _bird_timer <= 0.0:
			_bird_timer = _env_rng.randf_range(18.0, 40.0)
			if lamp_level < 0.5:
				_spawn_birds()
	var t := Time.get_ticks_msec() / 1000.0
	for i in range(_birds.size() - 1, -1, -1):
		var f: Dictionary = _birds[i]
		var node2: Node3D = f["node"]
		node2.position += f["dir"] * f["speed"] * dt
		f["life"] -= dt
		for wp in f["wings"]:
			var flap := sin(t * 9.0 + wp[2]) * 0.7
			wp[0].rotation.z = -flap
			wp[1].rotation.z = flap
		if f["life"] <= 0.0:
			node2.queue_free()
			_birds.remove_at(i)
	_sync_traffic()


## Deixa um nó 3D para cada carro/pedestre da simulação, na posição atual.
func _sync_traffic() -> void:
	if traffic == null:
		return
	var alive := {}
	for a in traffic.agents:
		alive[a["id"]] = true
		var node: Node3D = _agents.get(a["id"])
		if node == null:
			node = _make_agent(a)
			add_child(node)
			_agents[a["id"]] = node
		var y := 0.05 if a["kind"] == "car" else 0.11
		node.position = Vector3(a["pos"].x, y, a["pos"].y)
		if a.get("axis", "x") == "z":
			node.rotation.y = 0.0 if a["dir"] > 0 else PI
		else:
			node.rotation.y = PI / 2.0 if a["dir"] > 0 else -PI / 2.0
		if a["kind"] != "car" or a.has("shirt"): # balanço de braços e pernas (e o pedalar)
			var sw := sin(a["phase"]) * 0.6
			for k in node.get_child_count():
				var ch := node.get_child(k)
				if ch.has_meta("swing"):
					ch.rotation.x = sw * float(ch.get_meta("swing"))
	for id in _agents.keys():
		if not alive.has(id):
			_agents[id].queue_free()
			_agents.erase(id)


func _make_agent(a: Dictionary) -> Node3D:
	var root := Node3D.new()
	match a["kind"]:
		"car":
			var opaque: Array = []
			var lights: Array = []
			for part in Models.parts_colored(a.get("model", "carro"), a["color"]):
				var item := [Transform3D(Basis.from_scale(part[1]), part[0]), part[2]]
				(lights if part[2] == Color("fff3c4") else opaque).append(item)
			root.add_child(_make_multimesh(opaque, "opaque"))
			if not lights.is_empty():
				root.add_child(_make_multimesh(lights, "glow"))
			if a.has("shirt"): # moto ou bicicleta: o piloto vai em cima
				_add_person(root, Traffic.rider_parts(a))
		"ped", "dog":
			_add_person(root, Traffic.person_parts(a) if a["kind"] == "ped" else Traffic.dog_parts(a))
	return root


## Bonequinho feito de pivôs (braços e pernas balançam em volta do ombro/quadril).
func _add_person(root: Node3D, parts: Array) -> void:
	for part in parts: # [centro, tamanho, cor, balanço (0 = parado; ±1 = perna/braço)]
		var pivot := Node3D.new()
		var top: Vector3 = part[0] + Vector3(0, part[1].y / 2.0, 0)
		pivot.position = top # gira em volta do "ombro/quadril"
		if part[3] != 0.0:
			pivot.set_meta("swing", part[3])
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.position = part[0] - top
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mi.material_override = mat
		pivot.add_child(mi)
		root.add_child(pivot)
