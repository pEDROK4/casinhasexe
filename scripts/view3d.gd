class_name View3D
extends Node3D
## Visão 3D da casa/terreno. Lê o BuildData e gera a geometria; não altera nada.
## 1 tile = 1 unidade. Eixos: x = coluna, z = linha y = altura.
## A geometria são caixas, desenhadas com MultiMesh (poucas chamadas de desenho). Os móveis com
## modelo próprio (ver Models.mesh_of) são juntados numa malha só por bloco.

# Exposição: se a cena ficar clara demais, diminua; se ficar escura, aumente.
const SUN_ENERGY := 0.33
const AMBIENT_ENERGY := 0.25
const FILL_ENERGY := 0.1

var WALL_H := 1.6 # altura da parede sendo montada (cada parede tem a sua)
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
const FOUND_COL := Color("9a9187") # pedra da fundação
const PLAT_COL := Color("b9ad9c")  # lateral da plataforma sem piso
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
var fill: DirectionalLight3D # claridade suave do lado oposto ao sol, sem sombra: o lado escuro dos móveis não fica preto
var env: Environment
# Configurações do jogo (GameSettings.apply_view muda e chama refresh_lights)
var fill_on := true      # luz de preenchimento
var lamp_limit := 8      # lâmpadas acesas ao mesmo tempo (até MAX_LAMPS)
var show_traffic := true # carros e pedestres na rua
var show_birds := true
var cam_speed := 1.0     # câmera no teclado
var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(50.0)
var dist := 26.0
var target := Vector3.ZERO

var _geo: Node3D
## A casa é montada em seções (o chão em blocos de CHUNK x CHUNK, e as paredes, o piso e os
## móveis de cada andar). Cada uma guarda o hash dos dados que ela desenha: num rebuild() só
## são refeitas as seções cujos dados mudaram. nome -> {key, node, fixed, lamps, used}
var ceil_tool := false: # ferramenta Teto: o teto aparece por cima, meio transparente
	set(v):
		if v != ceil_tool:
			ceil_tool = v
			mark_dirty()
var _sections := {}
var _sections_size := Vector2i.ZERO # tamanho do lote em que elas foram montadas
var _layouts := {}         # andar -> {key, chunks}: onde está cada móvel (ver _object_sections)
var _rebuild_n := 0
var _fixed: Array = []     # nós que a seção sendo montada põe na altura absoluta (relevo, lago)
var _cut_kept := {}
var _cut_hash := 0         # dados com que o recorte atual (_cut) foi calculado
var _pick_objects: Array = [] # caixas dos móveis para a mira do mouse (ver _pick_object_t)
var _pick_walls: Array = []
var _pick_objects_ok := false
var _pick_walls_ok := false
var _opaque: Array = [] # [Transform3D, Color]
var _labels: Array = [] # [Transform3D, texto, cor]: letreiros das lojas dos cenários
var _tex: Dictionary = {} # "tex:família:escala:força" -> caixas com a cor nos vértices e o desenho da textura por cima (cenários)
var _soft: Array = []   # caixas de móvel: iguais, com as quinas arredondadas
var _sway: Array = []   # plantas do entorno dos cenários (malha própria): balançam com o vento
var _glass: Array = []
var _framed := false
var _dirty := false
var _scen_geo: Node3D # cenário em volta: feito uma vez só (não muda quando a casa muda)
var _scen_id := ""   # de que cenário (Scenarios) é o _scen_geo
var _live: Array = [] # [kind, nó] dos elementos vivos do cenário (vagalumes só à noite...)
var _scen_cut: Array = [] # [nó, direção do lote até ele]: andares de cima dos prédios vizinhos (somem com a câmera do lado)
var _cut_pending: Array = [] # montados em _build_scenario, viram nós no rebuild
var _cursor_geo: Node3D # prévias da ferramenta (cursor, parede, retângulo, móvel fantasma)
var _meshes: Array = [] # malhas prontas que sobem com a casa (telhados)
var _pick_roofs: Array = [] # triângulos de cada telhado, para a mira do mouse
var _pick_roofs_key := 0
var roof_tool := false: # ferramenta de telhado: paredes inteiras e telhados à mostra
	set(v):
		if roof_tool != v:
			roof_tool = v
			mark_dirty()
var _surf := {}   # "floor/id" ou "ground/id" -> caixas com a textura daquele piso
var _tris := {}   # "floor/id" ou "ceil" -> prismas triangulares [Transform3D da célula, triângulo]
var _slopes := {} # "ground/id" ou "floor/id" -> células do térreo que seguem o relevo [célula, off, espessura]
var _glow_tint := {} # "cor:força" -> partes que acendem de luzes com cor trocada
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

## Paredes do andar ativo, como no The Sims: altas, recortadas (as que tampam a visão
## abaixam) ou baixas (todas abaixam). Os andares de baixo ficam sempre inteiros.
enum WallMode { UP, CUT, DOWN }
const WALL_MODE_NAMES := ["Altas", "Recortadas", "Baixas"]
const CUT_H := 0.22 # altura da parede abaixada
var wall_mode := WallMode.CUT
var _cut := {}                     # arestas abaixadas na última montagem (Vector3i -> true)
var _building_top := false         # montando o andar de cima de tudo (o que abaixa as paredes)
var _cut_key := Vector2i(99, 99)   # de que lado a câmera estava quando o recorte foi feito
const CEIL_GLOW := 0.3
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
const MAX_LAMPS := 16 # máximo de luzes acesas ao mesmo tempo (as mais perto da câmera); quantas de fato: lamp_limit
var time_of_day := 13.0
var moon: DirectionalLight3D
var season := "verao"  # Catalog.SEASONS
var weather := "limpo" # Catalog.WEATHERS
var free_cam := false  # modo foto: a câmera chega mais perto e mais baixo
var _falling: MultiMeshInstance3D # chuva ou neve
var _cover_key := 0    # de que paredes e telhados saiu a máscara "aqui não chove"
var _pops: Array = []  # móveis recém-colocados, em animação: {o, node, xf, t}
const POP_TIME := 0.26
var lamp_level := 0.0 # 0 = dia (luzes apagadas) .. 1 = noite
var _sky: Node3D      # sol, lua e estrelas (seguem a câmera)
var _sun_disk: MeshInstance3D
var _moon_disk: MeshInstance3D
var _stars: MultiMeshInstance3D
var _lamp_pool: Array = []
var _lamp_timer := 0.0
var _scen_ridges := false # o cenário aberto tem serras (névoa mais longe)
var _relief_tex: ImageTexture # relevo do cenário aberto (alturas, 1 texel por tile)
var _relief_area := Vector4() # origem x, z e tamanho em tiles do relevo, para os shaders
var _lamp_target := Vector3(INF, 0, 0)


func _ready() -> void:
	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.shadow_enabled = shadows
	light.light_energy = SUN_ENERGY
	light.shadow_bias = 0.18
	light.shadow_normal_bias = 2.5 # sol da manhã/tarde: evita o quadriculado na grama
	add_child(light)
	fill = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 145, 0)
	fill.light_color = Color(0.86, 0.9, 1.0)
	fill.light_energy = FILL_ENERGY
	fill.shadow_enabled = false
	add_child(fill)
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


## Reaplica a hora do dia e as lâmpadas (depois de mudar uma configuração).
func refresh_lights() -> void:
	set_time(time_of_day)
	_lamp_target = Vector3(INF, 0, 0)
	_lamp_timer = 0.0


func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	if on:
		cam.make_current()


# ---------- Câmera ----------

func _update_cam() -> void:
	if data != null and not free_cam: # o centro da câmera não sai do bairro (lá fora é só mata)
		var town: Rect2 = ScenarioScenery.generate(data.scenario, data.cols, data.rows)["bounds"] if Scenarios.fixed(data.scenario) \
			else Scenery.generate(data.cols, data.rows)["town"]
		target.x = clampf(target.x, town.position.x + 10.0, town.end.x - 10.0)
		target.z = clampf(target.z, town.position.y + 10.0, town.end.y - 10.0)
	if env != null: # a névoa de distância começa depois do que a câmera está olhando
		_fog_range()
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)
	# no recorte, as paredes que abaixam dependem de onde a câmera está: só refaz
	# quando ela passa para outro lado da casa (não a cada pixel girado)
	if wall_mode == WallMode.CUT and data != null:
		var k := _cam_side()
		if k != _cut_key:
			_cut_key = k
			_dirty = true


func _ground_axes() -> Array:
	return [Vector3(cos(yaw), 0, -sin(yaw)), Vector3(-sin(yaw), 0, -cos(yaw))] # direita, frente


## Câmera do 3D. Retorna true se o evento era de câmera (aí as ferramentas não o recebem).
## Zoom máximo (afastando). Nos cenários ele é curto: de mais longe a câmera via, por cima, o fim
## da mata e o descampado até as serras. Lote grande pode afastar um pouco mais, até 70.
func max_zoom() -> float:
	if data == null or not Scenarios.fixed(data.scenario):
		return 170.0
	return clampf(maxf(data.cols, data.rows) * 1.6, 60.0, 70.0)


## Botão do meio arrastando = girar (com Shift = mover); Alt+esquerdo também gira (touchpad);
## sem ferramenta selecionada (free_left), o esquerdo sozinho gira. Roda = zoom.
## alt_cam = false: Alt fica para a colocação livre de móveis (o botão do meio continua girando).
func handle_camera_input(event: InputEvent, free_left: bool, alt_cam := true) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				dist = maxf(1.5 if free_cam else 4.0, dist * 0.9) if event.button_index == MOUSE_BUTTON_WHEEL_UP else minf(max_zoom(), dist / 0.9)
				_update_cam()
			return true
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			return true
		if event.button_index == MOUSE_BUTTON_LEFT and (free_left or (alt_cam and event.alt_pressed)):
			return true
		return false
	if event is InputEventMouseMotion:
		var m: int = event.button_mask
		var cam_drag: bool = (m & MOUSE_BUTTON_MASK_MIDDLE) != 0 or ((m & MOUSE_BUTTON_MASK_LEFT) != 0 and (free_left or (alt_cam and event.alt_pressed)))
		if not cam_drag:
			return false
		if event.shift_pressed:
			var ax := _ground_axes()
			var k := dist * 0.0016
			target -= ax[0] * event.relative.x * k
			target += ax[1] * event.relative.y * k
		else:
			yaw -= event.relative.x * 0.006
			pitch = clampf(pitch + event.relative.y * 0.006, -0.15 if free_cam else 0.1, 1.45)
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
	if data != null and data.level == 0: # relevo: chega mais perto em algumas voltas
		for i in 4:
			var th := data.terrain_at(Vector2(hit.x, hit.z))
			hit = o + dir * ((th - o.y) / dir.y)
	# chão elevado (fundação/plataforma): mira de novo na altura dele
	var c := Vector2i(floori(hit.x), floori(hit.z))
	if data != null and data.in_bounds(c):
		var lift := data.cell_lift(c)
		if lift > 0.0:
			var hit2 := o + dir * ((_level_y() + lift - o.y) / dir.y)
			if absf(data.cell_lift(Vector2i(floori(hit2.x), floori(hit2.z))) - lift) < 0.001:
				hit = hit2
	return Vector2(hit.x, hit.z)


## Altura do chão do andar que está sendo editado.
func _level_y() -> float:
	return data.level_base(data.level) + data.base_h if data != null else 0.0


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
		var t := (float(Catalog.OBJECTS[ob["type"]]["top"]) + float(ob.get("dy", 0.0)) + _level_y() - o.y) / dir.y
		if t <= 0.0 or t >= best_t:
			continue
		var hit := o + dir * t
		if data.point_on_object(ob, Vector2(hit.x, hit.z)):
			best_t = t
			best = Vector2(hit.x, hit.z)
	return best


## Móvel mais próximo atingido pelo raio do mouse (qualquer camada), ou -1.
## Testa PEÇA por peça (tampo, pés, assento...), então acerta o computador em cima da
## mesa ou a cadeira encostada nela, e não a caixa que envolve o móvel inteiro.
func pick_object() -> int:
	return int(_pick_object_t()[0])


func _pick_object_t() -> Array:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var best := -1
	var best_t := INF
	if not _pick_objects_ok:
		_pick_objects_ok = true
		_pick_objects = _object_pick_boxes()
	for pb in _pick_objects:
		var to: Vector3 = pb[1] - o
		if to.length_squared() - pow(to.dot(dir), 2) > pb[2]:
			continue # o raio nem passa perto deste móvel
		for k in pb[3].size():
			var t := _ray_part(pb, k, o, dir)
			if t >= 0.0 and t < best_t:
				best_t = t
				best = pb[0]
	return [best, best_t]


## Distância até a peça k do móvel `pb` (ver _object_pick_boxes), ou -1. As que têm malha só
## contam se o raio acertar um triângulo: dá para clicar no que está embaixo da mesa.
func _ray_part(pb: Array, k: int, o: Vector3, dir: Vector3) -> float:
	var inv: Transform3D = pb[3][k]
	var lo := inv * o
	var ld := inv.basis * dir
	var t := _ray_box(lo, ld, Vector3(-0.5, -0.5, -0.5), Vector3(0.5, 0.5, 0.5))
	var part: Array = pb[4][k]
	if t < 0.0 or Models.mesh_of(part) == null:
		return t
	var v: PackedVector3Array = part[4]["v"]
	var size: Vector3 = part[1]
	lo *= size # da caixa unitária para o tamanho da malha; `t` continua o mesmo
	ld *= size
	var best := INF
	for i in range(0, v.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(lo, ld, v[i], v[i + 1], v[i + 2])
		if hit != null:
			best = minf(best, lo.distance_to(hit) / ld.length())
	return best if best < INF else -1.0


## Móveis à vista, prontos para a mira: [índice, centro, raio² da esfera em volta, inversa de
## cada peça, peças]. Vale até os dados ou o desenho mudarem (mark_dirty / rebuild).
func _object_pick_boxes() -> Array:
	var out: Array = []
	var up := Vector3(0, _level_y(), 0)
	for i in data.objects.size():
		var ob: Dictionary = data.objects[i]
		if _object_hidden(ob):
			continue
		var xf := object_xf(ob["type"], ob["pos"], ob["rot"], float(ob.get("dy", 0.0)))
		xf.origin += up
		var box := AABB()
		var invs: Array = []
		var parts := Models.parts_v(ob["type"], int(ob.get("var", 0)))
		for part in parts:
			var size: Vector3 = part[1].max(Vector3.ONE * 0.001) # peça sem espessura não tem inversa
			var pxf := xf * Transform3D(Basis.from_scale(size), part[0])
			var pbox := pxf * AABB(Vector3.ONE * -0.5, Vector3.ONE)
			box = pbox if invs.is_empty() else box.merge(pbox)
			invs.append(pxf.affine_inverse())
		if not invs.is_empty():
			out.append([i, box.get_center(), box.size.length_squared() / 4.0, invs, parts])
	return out


## Peça do móvel `i` que o mouse acerta primeiro (índice em Models.parts), ou -1.
func pick_part(i: int) -> int:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var best := -1
	var best_t := INF
	for pb in _pick_objects:
		if pb[0] != i:
			continue
		for k in pb[3].size():
			var t := _ray_part(pb, k, o, dir)
			if t >= 0.0 and t < best_t:
				best_t = t
				best = k
	return best


## Parede (do andar ativo) atingida pelo raio do mouse: {"edge", "side", "t"}, ou edge =
## NO_EDGE. O lado é o que está virado para a câmera: pinta-se a face que você está vendo.
func pick_wall() -> Dictionary:
	var out := {"edge": BuildData.NO_EDGE, "side": 0, "t": INF}
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if not _pick_walls_ok:
		_pick_walls_ok = true
		_pick_walls = []
		var ly := _level_y()
		for e in _wall_edges():
			var xf := _wall_xf(e)
			xf.origin.y += ly
			_pick_walls.append([e, xf.affine_inverse()])
	for pw in _pick_walls:
		var inv: Transform3D = pw[1]
		var t := _ray_box(inv * o, inv.basis * dir, Vector3(-0.5, -0.5, -0.5), Vector3(0.5, 0.5, 0.5))
		if t >= 0.0 and t < out["t"]:
			out = {"edge": pw[0], "t": t, "side": BuildData.side_of(pw[0], Vector2(o.x, o.z))}
	return out


## Todas as arestas com parede do andar ativo.
func _wall_edges() -> Array:
	var edges: Array = []
	for y in data.rows + 1:
		for x in data.cols:
			if data.hwalls[y][x] != "":
				edges.append(Vector3i(x, y, 0))
	for y in data.rows:
		for x in data.cols + 1:
			if data.vwalls[y][x] != "":
				edges.append(Vector3i(x, y, 1))
	for y in data.rows:
		for x in data.cols:
			if data.dwalls[y][x] != "":
				edges.append(Vector3i(x, y, 2))
			if data.awalls[y][x] != "":
				edges.append(Vector3i(x, y, 3))
	return edges


## Caixa (centro, tamanho, giro) de uma parede como ela está desenhada agora.
func _wall_xf(e: Vector3i) -> Transform3D:
	var xf := _wall_xf_flat(e)
	xf.origin.y += data.edge_found(e)
	return xf


func _wall_xf_flat(e: Vector3i) -> Transform3D:
	var id := Catalog.wall_base(data.get_wall_edge(e))
	var h := data.edge_height(e)
	match id:
		"half_wall": h = HALF_H
		"high_wall": h = HIGH_H
		"fence", "gate": h = FENCE_H
		"hedge": h = 0.9
	if _cut.has(e):
		h = minf(h, CUT_H)
	var th := maxf(WALL_T, 0.2)
	if BuildData.is_diagonal(e):
		return diag_xf(e) * Transform3D(Basis.from_scale(Vector3(sqrt(2.0), h, th)), Vector3(0, h / 2.0, 0))
	var horiz := e.z == 0
	var ax := Vector3.RIGHT if horiz else Vector3.BACK
	return Transform3D(Basis.from_scale(_sz(horiz, 1.0, h, th)), Vector3(e.x, 0, e.y) + ax * 0.5 + Vector3.UP * h / 2.0)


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
## Terreno de outro tamanho: joga fora o bairro 3D (ele é refeito na próxima montagem).
func reset_scenery() -> void:
	if _scen_geo != null:
		_scen_geo.queue_free()
		_scen_geo = null
	_scen_ridges = false
	for cl in _clouds:
		cl[0].queue_free()
	_clouds.clear()
	_framed = false
	mark_dirty()


func mark_dirty() -> void:
	_dirty = true
	_pick_objects_ok = false
	_pick_walls_ok = false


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
	_animate_pops(dt)
	for l in _live: # revoada: os pássaros dão voltas devagar
		if l[0] == "aves":
			(l[1] as Node3D).rotate_y(l[1].get_meta("speed") * dt)
		elif l[0] == "varal":
			_swing_clothes(l[1])
		elif l[0] == "pombos":
			_peck(l[1], dt)
	if not _scen_cut.is_empty():
		_update_cut_scenery()
	if _falling != null:
		_place_falling()
	_lamp_timer -= dt
	if _lamp_timer <= 0.0 and target.distance_to(_lamp_target) > 0.5:
		_lamp_timer = 0.25
		_update_lamps()
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: # digitando na busca: WASD/QE não mexem na câmera
		return
	var d := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)))
	var rot := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	if d == Vector2.ZERO and rot == 0.0:
		return
	var ax := _ground_axes()
	target += (ax[0] * d.x + ax[1] * d.y) * dist * 0.6 * cam_speed * dt
	yaw -= rot * 1.6 * cam_speed * dt
	_update_cam()


# ---------- Geração da geometria ----------

func rebuild() -> void:
	_pick_objects_ok = false
	_pick_walls_ok = false
	if _geo == null:
		_geo = Node3D.new()
		add_child(_geo)
	if _sections_size != Vector2i(data.cols, data.rows):
		_sections_size = Vector2i(data.cols, data.rows)
		for k in _sections:
			_free_section(_sections[k])
		_sections.clear()
		_layouts.clear()
	_clear_lists()
	if _scen_geo != null and _scen_id != data.scenario: # abriu casa de outro cenário
		reset_scenery()
		_dirty = false
	if surroundings and _scen_geo == null:
		_scen_id = data.scenario
		_live.clear()
		_scen_cut.clear()
		_cut_pending.clear()
		_smoke.clear() # chaminés do bairro anterior não podem soltar fumaça no cenário
		_build_surroundings()
		if season != "verao":
			for it in _opaque + _soft + _sway:
				it[1] = _season_scenery(it[1])
		_scen_geo = Node3D.new()
		add_child(_scen_geo)
		_scen_geo.add_child(_make_multimesh(_opaque, "opaque"))
		for tk in _tex:
			_scen_geo.add_child(_make_multimesh(_tex[tk], tk))
		if not _glass.is_empty(): # vidro das vitrines
			_scen_geo.add_child(_make_multimesh(_glass, "glass"))
		for lb in _labels: # letreiros escritos
			var l3 := Label3D.new()
			l3.text = lb[1]
			l3.font = preload("res://fonts/Fredoka.ttf")
			l3.font_size = 64
			l3.pixel_size = 0.006
			l3.modulate = lb[2]
			l3.outline_size = 0
			l3.double_sided = false
			l3.transform = lb[0]
			_scen_geo.add_child(l3)
		_labels.clear()
		_scen_geo.add_child(_make_multimesh(_soft, "soft"))
		if not _sway.is_empty():
			_scen_geo.add_child(_make_multimesh(_sway, "sway"))
		_scen_geo.add_child(_make_multimesh(_glow, "glow"))
		for cg in _cut_pending:
			var cut_node := Node3D.new()
			var body := _make_multimesh(cg["opaque"], "opaque")
			var ghost := StandardMaterial3D.new() # material próprio: o alfa muda com a câmera
			ghost.vertex_color_use_as_albedo = true
			ghost.roughness = 0.9
			ghost.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			for ch in body.get_children():
				(ch as GeometryInstance3D).material_override = ghost
			cut_node.add_child(body)
			var ghosts: Array = [ghost]
			for tk in cg["tex"]:
				if cg["tex"][tk].is_empty():
					continue
				var tm := _make_multimesh(cg["tex"][tk], tk)
				var gm := _tex_material(tk, true)
				for ch in tm.get_children():
					(ch as GeometryInstance3D).material_override = gm
				cut_node.add_child(tm)
				ghosts.append(gm)
			var lit := _make_multimesh(cg["glow"], "glow")
			cut_node.add_child(lit)
			_scen_geo.add_child(cut_node)
			_scen_cut.append([cut_node, cg["n"], ghosts, lit, cg["rect"]])
		_cut_pending.clear()
		if not _water.is_empty():
			_scen_geo.add_child(_make_multimesh(_water, "water"))
		for sp in _smoke:
			_scen_geo.add_child(_smoke_puffs(sp))
		if Scenarios.fixed(data.scenario):
			var g := ScenarioScenery.generate(data.scenario, data.cols, data.rows)
			if not g["hills"].is_empty():
				_scen_geo.add_child(_hills_mesh(g["hills"], g["hill_color"]))
			_scen_ridges = not g["ridges"].is_empty()
			if _scen_ridges:
				_scen_geo.add_child(_ridges_mesh(g["ridges"]))
			var gc: Color = g["ground"]
			gc = _season_scenery(gc) if season != "verao" else gc
			_relief_tex = null if g["relief"].is_empty() else _relief_texture(g["relief"])
			if _relief_tex != null:
				_scen_geo.add_child(_relief_mesh(g["relief"], gc))
			if not g["blots"].is_empty():
				_scen_geo.add_child(_blots_mesh(g["blots"], gc))
			if not g["shade"].is_empty():
				_scen_geo.add_child(_blots_mesh(g["shade"], Color.BLACK, true))
			for l in g["live"]:
				var node := _live_fx(l)
				if node != null:
					_scen_geo.add_child(node)
					_live.append([l["kind"], node])
		else:
			_scen_geo.add_child(_hills_mesh(Scenery.generate(data.cols, data.rows)["hills"]))
		_scen_glow = _glow.duplicate()
		_scen_lamps = _lamps.duplicate()
		_clear_lists()
		_build_clouds()
		set_time(time_of_day) # as nuvens novas pegam a cor da hora e do tempo

	# andares: do porão até o que está sendo editado (os de cima ficam escondidos, como
	# no The Sims). Cada andar é montado no lugar e depois sobe (ou desce, o porão) até a
	# altura dele (level_base). Editando o porão, o terreno e o bairro somem para ele aparecer.
	_rebuild_n += 1
	var top := BuildData.MAX_LEVEL if all_levels else data.level
	if _scen_geo != null:
		_scen_geo.visible = top >= 0
	for lv in range(BuildData.MIN_LEVEL, top + 1):
		var prev := data.use_level(lv)
		_compute_cut(lv == top)
		_building_top = lv == top
		var dy := data.level_base(lv) + data.base_h # a casa inteira fica na altura da casa
		if lv == 0:
			if terrain:
				_terrain_sections(dy)
		else:
			var floor_key := [data.floors, data.tfloors, data.plat, data.stair_cells(lv - 1)]
			_section("floor%d" % lv, floor_key, dy, _build_upper_floor.bind(lv))
		var wall_key := [data.hwalls, data.vwalls, data.dwalls, data.awalls, data.wheights, data.woffsets,
			data.paint, data.paint_low, data.trims, data.found if lv == 0 else {}, _cut]
		_section("walls%d" % lv, wall_key, dy, _build_walls)
		_object_sections(lv, dy)
		if lv >= 0:
			_ceiling_section(lv, lv == top, dy)
		data.use_level(prev)
	WALL_H = BuildData.WALL_HEIGHTS[data.build_h] # prévias do cursor: a altura escolhida no botão
	if show_roofs and not ceil_tool and (wall_mode == WallMode.UP or _cut_disabled()): # recortado/baixo: telhado sai, senão tampa
		var tops := data.roofs.map(func(r): return data.level_top(int(r["level"])))
		_section("roofs", [data.roofs, _roof_eaves_all(), tops, top], data.base_h, _build_roofs.bind(top))

	_lamps.clear()
	for k in _sections:
		var sec: Dictionary = _sections[k]
		var on: bool = sec["used"] == _rebuild_n # andar escondido: fica guardado para quando voltar
		sec["node"].visible = on
		sec["fixed"].visible = on
		if on:
			for l in sec["lamps"]:
				_lamps.append([l[0] + sec["node"].position] + l.slice(1))
	if _falling != null:
		_update_cover()
	_lamp_target = Vector3(INF, 0, 0) # escolhe de novo quais luzes acendem
	_update_lamps()
	if not _framed:
		_framed = true
		target = Vector3(data.cols / 2.0, 0, data.rows / 2.0)
		dist = maxf(data.cols, data.rows) * 1.25 # enquadra o terreno todo
		_update_cam()


func _clear_lists() -> void:
	for list in [_opaque, _soft, _sway, _glass, _glow, _surf, _tris, _slopes, _lamps, _water, _water_glass, _fixed, _meshes, _glow_tint, _tex]:
		list.clear()


func _free_section(sec: Dictionary) -> void:
	for n in [sec["node"], sec["fixed"]]:
		n.visible = false # o nó só sai de verdade no fim do quadro
		n.queue_free()


## Monta (ou reaproveita) uma seção da casa. `inputs` é TUDO de que o desenho dela depende:
## se build() passar a ler um dado novo, ele precisa entrar em `inputs`, senão a tela não
## atualiza quando ele mudar. A seção inteira fica na altura y (mudar só y não refaz nada).
func _section(id: String, inputs: Array, y: float, build: Callable) -> void:
	var key := hash(inputs)
	var sec: Dictionary = _sections.get(id, {})
	if sec.is_empty() or sec["key"] != key:
		if not sec.is_empty():
			_free_section(sec)
		_clear_lists()
		build.call()
		var node := Node3D.new()
		var fixed := Node3D.new()
		for pair in [[_opaque, "opaque"], [_soft, "soft"], [_glass, "glass"], [_glow, "glow"], [_water, "water"], [_water_glass, "water_glass"]]:
			if not pair[0].is_empty():
				node.add_child(_make_multimesh(pair[0], pair[1]))
		for k in _glow_tint:
			node.add_child(_make_multimesh(_glow_tint[k], "glow:" + k))
		for k in _surf:
			node.add_child(_make_multimesh(_surf[k], k))
		for k in _tris:
			node.add_child(_tri_mesh(_tris[k], k))
		for k in _slopes:
			fixed.add_child(_slope_mesh(_slopes[k], k))
		for n in _fixed:
			fixed.add_child(n)
		for n in _meshes:
			node.add_child(n)
		_geo.add_child(node)
		_geo.add_child(fixed)
		sec = {"key": key, "node": node, "fixed": fixed, "lamps": _lamps.duplicate()}
		_sections[id] = sec
	sec["node"].position.y = y
	sec["used"] = _rebuild_n


## De que depende o desenho dos móveis do andar ativo. Do relevo, só a altura embaixo de cada
## um: mexer no terreno longe dos móveis não refaz os móveis.
func _objects_key() -> Array:
	var hidden := PackedInt32Array() # itens presos em parede abaixada
	var heights := PackedFloat32Array()
	for i in data.objects.size():
		var o: Dictionary = data.objects[i]
		if Catalog.mount(o["type"]) == "wall":
			if _object_hidden(o):
				hidden.append(i)
		elif Catalog.mount(o["type"]) == "ceiling": # acompanha o teto da célula
			heights.append(object_xf(o["type"], o["pos"], o["rot"]).origin.y)
		elif data.level == 0:
			var r := BuildData.object_rect(o["type"], o["pos"], o["rot"])
			heights.append(data.terrain_at((Vector2(r.position) + Vector2(r.size) / 2.0) / BuildData.SUB) - data.base_h)
	var ground := [data.found, data.lakes, data.base_h] if data.level == 0 else [data.floors]
	var low := _building_top and wall_mode != WallMode.UP and not _cut_disabled() # colunas abaixadas
	return [data.objects, _pops.map(func(p): return p["o"]), hidden, heights, ground, data.plat, data.wall_height(data.level), low]


## Móveis do andar ativo, em blocos pelo lugar onde estão. O hash de cada bloco é o próprio
## resultado (peça, cor e posição final), então só o bloco em que algo mudou é refeito.
func _object_sections(lv: int, dy: float) -> void:
	var key := hash(_objects_key())
	var lay: Dictionary = _layouts.get(lv, {})
	if lay.is_empty() or lay["key"] != key:
		lay = {"key": key, "chunks": _object_layout()}
		_layouts[lv] = lay
	for ck in lay["chunks"]:
		var list: Array = lay["chunks"][ck]
		_section("objects%d:%d,%d" % [lv, ck.x, ck.y], list, dy, _build_objects.bind(list))


## O térreo: chão e pisos em blocos de CHUNK x CHUNK (o pincel de relevo e o de piso só
## refazem os blocos em que encostam), mais o que não dá para dividir.
func _terrain_sections(dy: float) -> void:
	var holes := data.stair_cells(-1) # escada do porão: o chão fica aberto em cima dela
	var n := int(CHUNK)
	var per_cell := {} # bloco -> o que os dicionários "x,y" têm dentro dele
	for d in [data.lakes, data.tfloors, data.plat, data.found]:
		for k in d:
			var p: PackedStringArray = k.split(",")
			var ck := Vector2i(int(p[0]) / n, int(p[1]) / n)
			if not per_cell.has(ck):
				per_cell[ck] = []
			per_cell[ck].append([k, d[k]])
		for ck in per_cell:
			per_cell[ck].append("|") # separa um dicionário do outro
	for cy in ceili(data.rows / CHUNK):
		for cx in ceili(data.cols / CHUNK):
			var r := Rect2i(cx * n, cy * n, n, n).intersection(Rect2i(0, 0, data.cols, data.rows))
			var key := [holes, data.base_h, per_cell.get(Vector2i(cx, cy), [])]
			for y in range(r.position.y, r.end.y):
				key.append(data.ground[y].slice(r.position.x, r.end.x))
				key.append(data.floors[y].slice(r.position.x, r.end.x))
			for y in range(r.position.y, r.end.y + 1): # cantos: um a mais de cada lado
				key.append(data.theight[y].slice(r.position.x, r.end.x + 1))
			_section("ground%d,%d" % [cx, cy], key, dy, _build_terrain.bind(r, holes))
	_section("rims", [data.floors], dy, _build_pool_rims)
	# base de terra (fica sempre abaixo do ponto mais fundo do relevo)
	var lowest := 0.0
	for row in data.theight:
		lowest = minf(lowest, row.min())
	_section("soil", [lowest, data.base_h], dy, func():
		_box(Vector3(data.cols / 2.0, lowest - data.base_h - GROUND_T - 0.17, data.rows / 2.0), Vector3(data.cols, 0.3, data.rows), SOIL_COL)) # (sobe base_h com a casa)
	if not data.lakes.is_empty():
		_section("lakes", [data.lakes, data.theight, data.floors, holes], dy, _build_lakes.bind(holes))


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
	var tr := {}
	for k in _tris:
		tr[k] = _tris[k].size()
	return {"opaque": _opaque.size(), "soft": _soft.size(), "glass": _glass.size(), "glow": _glow.size(), "water": _water.size(),
		"water_glass": _water_glass.size(), "lamps": _lamps.size(), "surf": s, "tris": tr}


## Sobe dy tudo o que foi adicionado depois de `m` (um andar inteiro).
func _shift_since(m: Dictionary, dy: float) -> void:
	_turn_since(m, Transform3D(Basis.IDENTITY, Vector3(0, dy, 0)))


## Aplica `xf` em tudo o que foi adicionado depois de `m`.
func _turn_since(m: Dictionary, xf: Transform3D) -> void:
	for pair in [[_opaque, "opaque"], [_soft, "soft"], [_glass, "glass"], [_glow, "glow"], [_water, "water"], [_water_glass, "water_glass"]]:
		for i in range(m[pair[1]], pair[0].size()):
			pair[0][i][0] = xf * pair[0][i][0]
	for i in range(m["lamps"], _lamps.size()):
		_lamps[i][0] = xf * _lamps[i][0]
	for pair in [[_tris, "tris"], [_surf, "surf"]]:
		for k in pair[0]:
			var list: Array = pair[0][k]
			for i in range(m[pair[1]].get(k, 0), list.size()):
				list[i][0] = xf * list[i][0]


## Piso do andar de cima: cada célula com piso vira uma laje (piso em cima, teto embaixo).
## Onde há escada no andar de baixo fica o vão.
func _build_upper_floor(lv: int) -> void:
	var holes := data.stair_cells(lv - 1)
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			var f := data.get_floor(c)
			if f == "" or holes.has(c):
				continue
			if Catalog.is_pool(f):
				_pool_tank(c, f)
			else:
				_cell_floor(c, f)
			_box(Vector3(x + 0.5, -0.07, y + 0.5), Vector3(1, 0.14, 1), CEILING_COL)
	for sc in data.split_cells():
		if holes.has(sc[0]):
			continue
		for t in 4:
			if sc[1][t] != "":
				_tri("floor/" + sc[1][t], sc[0], t, data.cell_lift(sc[0]), FLOOR_T)
				_tri("ceil", sc[0], t, -0.14, 0.14)


## Piscina fora do térreo (cobertura, porão): um tanque elevado com borda de pedra em
## volta (só onde o vizinho não é piscina), fundo de azulejo e a água a POOL_TANK_H.
const POOL_TANK_H := 0.45
func _pool_tank(c: Vector2i, f: String) -> void:
	var ctr := Vector3(c.x + 0.5, 0, c.y + 0.5)
	var col := Color(Catalog.FLOORS[f]["color"])
	_box(ctr + Vector3.UP * 0.03, Vector3(1, 0.06, 1), col.darkened(0.25)) # fundo
	_water.append([Transform3D(Basis.from_scale(Vector3(1, 0.06, 1)), ctr + Vector3.UP * (POOL_TANK_H - 0.03)), col])
	for dv in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		if Catalog.is_pool(data.get_floor(c + dv)):
			continue
		var mid := ctr + Vector3(dv.x * 0.5, 0, dv.y * 0.5)
		var size := Vector3(0.14, POOL_TANK_H + 0.1, 1.14) if dv.x != 0 else Vector3(1.14, POOL_TANK_H + 0.1, 0.14)
		_box(mid + Vector3.UP * (POOL_TANK_H + 0.1) / 2.0, size, POOL_RIM)


## O teto dos cômodos é uma folha virada para BAIXO: a câmera de cima enxerga através dele, e
## ele só aparece para quem olha de dentro (câmera baixa e modo foto). Com as paredes
## recortadas ou baixas, o do andar ativo some junto com elas.
func _ceiling_section(lv: int, is_top: bool, dy: float) -> void:
	if is_top and wall_mode != WallMode.UP and not _cut_disabled():
		return
	var up: Dictionary = data.level_data(lv + 1) if lv < BuildData.MAX_LEVEL else {}
	var see := ceil_tool and is_top
	_section("ceil%d" % lv, [data.hwalls, data.vwalls, data.dwalls, data.awalls, data.ceils, up.get("floors"), up.get("tfloors"),
		data.stair_cells(lv), data.wall_height(lv), data.found if lv == 0 else {}, see], dy, _build_ceiling.bind(see))


func _build_ceiling(see: bool) -> void:
	var groups := {} # teto -> vértices
	var cells := data.ceil_cells()
	var wh := data.wall_height(data.level)
	for c: Vector2i in cells:
		var y := data.ceil_y(c, wh)
		var four: Array = cells[c]
		var p := [Vector3(c.x, y, c.y), Vector3(c.x + 1, y, c.y), Vector3(c.x + 1, y, c.y + 1), Vector3(c.x, y, c.y + 1)]
		if four[0] != "" and four.count(four[0]) == 4:
			_ceil_verts(groups, four[0]).append_array([p[0], p[1], p[2], p[0], p[2], p[3]]) # horário visto de cima
			continue
		for t in 4:
			if four[t] != "":
				_ceil_verts(groups, four[t]).append_array([p[t], p[(t + 1) % 4], Vector3(c.x + 0.5, y, c.y + 0.5)])
	for id in groups:
		var verts := PackedVector3Array(groups[id])
		var norms := PackedVector3Array()
		norms.resize(verts.size())
		norms.fill(Vector3.DOWN)
		if not see: # frente = sentido horário para quem olha: vira os triângulos para baixo
			for i in range(0, verts.size(), 3):
				var keep := verts[i + 1]
				verts[i + 1] = verts[i + 2]
				verts[i + 2] = keep
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # senão a casa sem telhado escureceria
		mi.material_override = _ceil_material(id, see)
		_meshes.append(mi)


func _ceil_verts(groups: Dictionary, id: String) -> Array:
	if not groups.has(id):
		groups[id] = []
	return groups[id]


func _ceil_material(id: String, see: bool) -> Material:
	var def: Dictionary = Catalog.CEILINGS[id]
	if def["family"] == "forro" and not see: # as mesmas tábuas do piso de madeira
		return SurfaceTex.material("floor", Catalog.surface_id("madeira", def["variant"]))
	var key := "ceil/%s/%s" % [id, see]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(Color.html(def["color"]), 0.72 if see else 1.0)
		m.roughness = 0.95
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if not see: # de baixo só chega a luz ambiente: de dia clareia um pouco (ver set_time)
			m.emission_enabled = true
			m.emission = m.albedo_color
			m.emission_energy_multiplier = CEIL_GLOW * (1.0 - lamp_level)
		if see:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


## Telhados: em cima das paredes do andar a que pertencem (só os dos andares visíveis).
func _build_roofs(top: int) -> void:
	for r in data.roofs:
		if r["level"] > top:
			continue
		var b := RoofMesh.build(r, data.roof_eaves(r))
		var up := Transform3D(Basis.IDENTITY, Vector3(0, data.level_top(int(r["level"])), 0))
		for it in b["boxes"]: # cumeeira e laje também ganham neve
			_opaque.append([up * it[0], (it[1] as Color).lerp(Color("e6ecf2"), 0.7) if season == "inverno" else it[1]])
		if b["kinds"].is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = b["mesh"]
		mi.transform = up * b["xf"]
		for i in b["kinds"].size():
			var mat: Material
			match b["kinds"][i]:
				"tile": mat = SurfaceTex.roof_material(r["tex"], r["color"], 0.85 if season == "inverno" else 0.0)
				"trim": mat = _plain(RoofMesh.trim_color(r))
				_: # empena: a mesma pintura de fora das paredes embaixo (toras, tijolo...), senão a cor lisa
					var gp := _gable_paint(r)
					mat = SurfaceTex.wall_material(gp) if gp != "" else _plain(WALL_COL)
			mi.set_surface_override_material(i, mat)
		_meshes.append(mi)


## Pintura mais usada do lado de FORA das paredes na borda do telhado (vazio = nenhuma).
func _gable_paint(r: Dictionary) -> String:
	var rect: Rect2i = r["rect"]
	var paints: Dictionary = data.level_data(int(r["level"]))["paint"]
	var count := {}
	var faces: Array = []
	for x in range(rect.position.x, rect.end.x):
		faces.append([Vector3i(x, rect.position.y, 0), 0])
		faces.append([Vector3i(x, rect.end.y, 0), 1])
	for y in range(rect.position.y, rect.end.y):
		faces.append([Vector3i(rect.position.x, y, 1), 0])
		faces.append([Vector3i(rect.end.x, y, 1), 1])
	var best := ""
	for f in faces:
		var id: String = paints.get(BuildData.paint_key(f[0], f[1]), "")
		if id == "" or not Catalog.PAINTS.has(id):
			continue
		count[id] = count.get(id, 0) + 1
		if best == "" or count[id] > count[best]:
			best = id
	return best


## Material liso de uma cor só (malhas que não são caixas).
func _plain(c: Color) -> Material:
	var key := "plain/" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_mats[key] = m
	return _mats[key]


## Telhado do andar ativo sob o mouse (o raio contra a telha), ou -1.
func pick_roof() -> int:
	var mp := get_viewport().get_mouse_position()
	var up := Vector3(0, data.level_top(data.level) + data.base_h, 0)
	var o := cam.project_ray_origin(mp) - up
	var dir := cam.project_ray_normal(mp)
	var key := hash([data.roofs, _roof_eaves_all()])
	if key != _pick_roofs_key:
		_pick_roofs_key = key
		_pick_roofs = data.roofs.map(func(r): return RoofMesh.build(r, data.roof_eaves(r))["tris"])
	var best := -1
	var best_d := INF
	for i in data.roofs.size():
		if data.roofs[i]["level"] != data.level:
			continue
		var t: PackedVector3Array = _pick_roofs[i]
		for k in range(0, t.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(o, dir, t[k], t[k + 1], t[k + 2])
			if hit != null and o.distance_squared_to(hit) < best_d:
				best_d = o.distance_squared_to(hit)
				best = i
	return best


func _roof_eaves_all() -> Array:
	return data.roofs.map(func(r): return data.roof_eaves(r))


## Borda de telhado perto do mouse na tela: {"i", "side", "y": altura dela}, ou {}.
func pick_roof_edge() -> Dictionary:
	var mp := get_viewport().get_mouse_position()
	var top := data.level_top(data.level) + data.base_h
	var out := {}
	var best := 14.0 # pixels
	for i in data.roofs.size():
		if data.roofs[i]["level"] != data.level:
			continue
		var es := RoofMesh.edges(data.roofs[i], data.roof_eaves(data.roofs[i]))
		for s in 4:
			var a: Vector3 = es[s][0] + Vector3.UP * top
			var b: Vector3 = es[s][1] + Vector3.UP * top
			if cam.is_position_behind(a) or cam.is_position_behind(b):
				continue
			var d := mp.distance_to(Geometry2D.get_closest_point_to_segment(mp, cam.unproject_position(a), cam.unproject_position(b)))
			if d < best:
				best = d
				out = {"i": i, "side": s, "y": a.y - _level_y()}
	return out


## Células do andar ativo que ficam dentro de casa (cercadas por paredes).
func inside_cells() -> Dictionary:
	var ext := data.outside_mask()
	var out := {}
	for y in data.rows:
		for x in data.cols:
			for t in 4:
				if ext[(y * data.cols + x) * 4 + t] == 0:
					out[Vector2i(x, y)] = true
	return out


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
		var list: Array = groups[k].filter(func(it): return it.size() < 3)
		if list.size() < groups[k].size():
			var joined := _joined_mesh(groups[k].filter(func(it): return it.size() > 2), kind == "sway")
			joined.material_override = mat
			if kind == "glass" or kind.begins_with("water"):
				joined.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(joined)
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _soft_box() if kind == "soft" else (_ball_mesh() if kind == "ball" else _unit_box())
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


## Peças com malha própria ([posição, cor, malha]) numa malha só, com a cor nos vértices.
## sway = guarda em UV a altura de cada vértice acima do pé da planta (x) e uma fase (y), para o
## shader do vento.
func _joined_mesh(list: Array, sway := false) -> MeshInstance3D:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	for it in list:
		var xf: Transform3D = it[0]
		var wv: PackedVector3Array = xf * (it[2]["v"] as PackedVector3Array)
		if sway:
			var base: Vector3 = it[3] if it.size() > 3 else xf.origin
			var phase := fposmod(base.x * 0.37 + base.z * 0.61, 1.0)
			for p in wv:
				uv.append(Vector2(maxf(p.y - base.y, 0.0), phase))
		v.append_array(wv)
		# as normais com a inversa transposta: continuam certas se a peça estiver achatada
		n.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (it[2]["n"] as PackedVector3Array))
		var col := PackedColorArray()
		col.resize(it[2]["v"].size())
		col.fill(it[1])
		c.append_array(col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	if sway:
		arr[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


## Peça de móvel pronta para a lista de desenho; k e grow aumentam um pouco (destaques e fantasmas).
static func _item(xf: Transform3D, part: Array, col: Color, k := 1.0, grow := 0.0) -> Array:
	var size: Vector3 = part[1] * k + Vector3.ONE * grow
	var mesh: Variant = Models.mesh_of(part)
	if mesh == null:
		return [xf * Transform3D(Basis.from_scale(size), part[0]), col]
	return [xf * Transform3D(Basis.from_scale(size / part[1]), part[0]), col, mesh]


static var _box_mesh: BoxMesh
static func _unit_box() -> BoxMesh: # caixa unitária; cada instância escala e gira
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh


static var _soft_mesh: ArrayMesh
## Caixa unitária chanfrada: cada quina tem um vértice por face, e o SOFT_SHADER recua os vértices
## pelo tamanho de cada instância. As normais são as das faces, então o chanfro parece redondo.
static func _soft_box() -> ArrayMesh:
	if _soft_mesh != null:
		return _soft_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := func(pts: Array, out: Vector3) -> void: # pts: [quina, eixo da face]
		var pos := pts.map(func(q): return q[0] - q[0] * 0.2 * (Vector3.ONE - _axis(q[1])))
		if (pos[1] - pos[0]).cross(pos[2] - pos[0]).dot(out) > 0.0:
			pts.reverse() # a frente é no sentido horário
		for k in range(1, pts.size() - 1):
			for q in [pts[0], pts[k], pts[k + 1]]:
				st.set_normal(_axis(q[1]) * q[0].sign())
				st.add_vertex(q[0])
	for a in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		for s in [-0.5, 0.5]:
			var quad: Array = []
			for uv in [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]]:
				quad.append([_axis(a) * s + _axis(b) * uv[0] + _axis(c) * uv[1], a])
			face.call(quad, _axis(a) * s)
			for t in [-0.5, 0.5]: # aresta entre as faces a e b, ao longo de c
				var e0: Vector3 = _axis(a) * s + _axis(b) * t - _axis(c) * 0.5
				var e1 := e0 + _axis(c)
				face.call([[e0, a], [e1, a], [e1, b], [e0, b]], _axis(a) * s + _axis(b) * t)
	for x in [-0.5, 0.5]:
		for y in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				var q := Vector3(x, y, z)
				face.call([[q, 0], [q, 1], [q, 2]], q)
	st.index()
	_soft_mesh = st.commit()
	return _soft_mesh


static func _axis(i: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]


const SOFT_SHADER := """
shader_type spatial;
render_mode specular_disabled;
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float r = min(0.03, min(size.x, min(size.y, size.z)) * 0.3);
	VERTEX -= sign(VERTEX) * (r / max(size, vec3(0.001))) * (1.0 - abs(NORMAL));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
"""


## Vento nas plantas do entorno: o deslocamento cresce com a altura acima do pé (UV.x): capim e
## samambaia mexem uns 3 cm na ponta, a copa de uma árvore alta uns 8 cm. Rajadas lentas que
## andam pelo mapa (a fase depende do lugar).
const SWAY_SHADER := """
shader_type spatial;
render_mode specular_disabled;
void vertex() {
	float h = UV.x;
	float amp = 0.035 * smoothstep(0.0, 0.5, h) + 0.012 * max(h - 0.5, 0.0);
	float t = TIME * 1.2 + VERTEX.x * 0.08 + VERTEX.z * 0.05 + UV.y * 6.283;
	float gust = 0.65 + 0.35 * sin(TIME * 0.31 + VERTEX.x * 0.02);
	VERTEX.x += (sin(t) + 0.3 * sin(t * 2.7 + 1.3)) * amp * gust;
	VERTEX.z += 0.5 * cos(t * 0.8 + 0.7) * amp * gust;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
"""


func _material(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	if kind == "sway":
		var sw := ShaderMaterial.new()
		sw.shader = Shader.new()
		sw.shader.code = SWAY_SHADER
		_mats[kind] = sw
		return sw
	if kind == "soft":
		var soft := ShaderMaterial.new()
		soft.shader = Shader.new()
		soft.shader.code = SOFT_SHADER
		_mats[kind] = soft
		return soft
	if kind.begins_with("floor/") or kind.begins_with("ground/"):
		# piso com textura (desenho da família + cores da variação), presa ao mundo:
		# tiles vizinhos continuam o desenho sem emenda
		var parts := kind.split("/")
		_mats[kind] = SurfaceTex.material(parts[0], parts[1], season)
		return _mats[kind]
	if kind.begins_with("paint/"):
		_mats[kind] = SurfaceTex.wall_material(kind.substr(6))
		return _mats[kind]
	if kind.begins_with("tex:"):
		_mats[kind] = _tex_material(kind, false)
		return _mats[kind]
	if kind == "beam": # luz do farol no chão: mancha somada, que só aparece de noite
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.vertex_color_use_as_albedo = true
		bm.albedo_color = Color(1, 1, 1, 0.0)
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[kind] = bm
		return bm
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
	if kind.begins_with("glow:"): # "glow:cor:força"
		mat.emission_enabled = true
		mat.emission = Color(kind.get_slice(":", 1))
		mat.emission_energy_multiplier = lamp_level * 1.3 * float(kind.get_slice(":", 2))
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


## Chão e pisos do térreo nas células de `r`.
func _build_terrain(r: Rect2i, holes: Dictionary) -> void:
	var lake_bed := "ground/areia" if Catalog.GROUNDS.has("areia") else ""
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if holes.has(c):
				continue
			# a cor já vem na textura; o branco da caixa só multiplica
			var f := data.get_floor(c)
			if Catalog.is_pool(f):
				# sem chão aqui: a água fica um pouco abaixo do nível do terreno
				_water.append([Transform3D(Basis.from_scale(Vector3(1, 0.08, 1)), Vector3(x + 0.5, -GROUND_T + 0.04, y + 0.5)), Color(Catalog.FLOORS[f]["color"])])
				continue
			var lake := data.is_lake(c)
			# chão: uma malha que segue o relevo (cantos com alturas diferentes)
			_slope("ground/" + data.get_ground(c) if not lake or lake_bed == "" else lake_bed, c, -GROUND_T, GROUND_T)
			if lake:
				pass # a água vem numa malha só (_build_lakes)
			elif data.cell_sloped(c):
				if f != "": # piso no morro (caminho): acompanha o terreno
					_slope("floor/" + f, c, 0.0, FLOOR_T)
			else:
				_cell_floor(c, f)
	for sc in data.split_cells(): # pisos em triângulo (célula cortada na diagonal)
		if not r.has_point(sc[0]):
			continue
		var tl := data.cell_lift(sc[0]) + data.terrain_at(Vector2(sc[0]) + Vector2(0.5, 0.5)) - data.base_h
		for t in 4:
			if sc[1][t] != "":
				_tri("floor/" + sc[1][t], sc[0], t, tl, FLOOR_T)


func _build_lakes(holes: Dictionary) -> void:
	var cells: Array = []
	for k in data.lakes:
		var p: PackedStringArray = k.split(",")
		var c := Vector2i(int(p[0]), int(p[1]))
		if not holes.has(c) and not Catalog.is_pool(data.get_floor(c)):
			cells.append(c)
	if not cells.is_empty():
		_fixed.append(_lake_mesh(cells))


## Água dos lagos: superfícies lisas, cada lago no nível dele, cobrindo o lago e uma
## célula em volta. O shader lê o relevo (numa textura) e só mostra a água onde o chão
## está abaixo dela (o nível é o y do próprio vértice): a margem segue o terreno, com
## espuma na beirada e mais escura onde é fundo.
func _lake_mesh(cells: Array) -> MeshInstance3D:
	var cover := {} # "célula|nível" -> [célula, nível] (uma célula de margem pode ser de dois lagos)
	for c in cells:
		var lvl := data.lake_level(c)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n: Vector2i = c + Vector2i(dx, dy)
				if data.in_bounds(n) and not Catalog.is_pool(data.get_floor(n)):
					cover["%d,%d|%.3f" % [n.x, n.y, lvl]] = [n, lvl]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for key in cover:
		var c: Vector2i = cover[key][0]
		var y: float = cover[key][1]
		var tl := Vector3(c.x, y, c.y)
		var tr := Vector3(c.x + 1, y, c.y)
		var br := Vector3(c.x + 1, y, c.y + 1)
		var bl := Vector3(c.x, y, c.y + 1)
		_tri_face(st, tl, bl, tr)
		_tri_face(st, tr, bl, br)
	# relevo numa textura (cantos da grade): R = altura de -2 a 3 em 0..1
	var img := Image.create(data.cols + 1, data.rows + 1, false, Image.FORMAT_RGBA8)
	for gy in data.rows + 1:
		for gx in data.cols + 1:
			var h := inverse_lerp(BuildData.TERRAIN_MIN, BuildData.TERRAIN_MAX, data.corner_h(gx, gy))
			img.set_pixel(gx, gy, Color(h, 0, 0, 1))
	var mat := ShaderMaterial.new()
	mat.shader = _lake_shader()
	mat.set_shader_parameter("hmap", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("grid", Vector2(data.cols + 1, data.rows + 1))
	mat.set_shader_parameter("hmin", BuildData.TERRAIN_MIN)
	mat.set_shader_parameter("hmax", BuildData.TERRAIN_MAX)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static var _lake_sh: Shader
static func _lake_shader() -> Shader:
	if _lake_sh != null:
		return _lake_sh
	_lake_sh = Shader.new()
	_lake_sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec2 grid;
uniform float hmin;
uniform float hmax;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// ondinhas: soma de senos em direções diferentes (liso, sem pixel)
float waves(vec2 p, float t) {
	return sin(p.x * 2.1 + t * 0.9) * 0.5 + sin(p.y * 1.7 - t * 0.7) * 0.5
		+ sin((p.x + p.y) * 3.7 + t * 1.6) * 0.25 + sin((p.x - p.y) * 5.3 - t * 1.9) * 0.15;
}
void fragment() {
	// altura do chão aqui (a textura tem um ponto por canto da grade)
	float h = mix(hmin, hmax, texture(hmap, (wpos.xz + 0.5) / grid).r);
	float depth = wpos.y - h; // o vértice está no nível da água do lago dele
	if (depth <= 0.0) {
		discard; // chão acima da água: aqui é margem
	}
	float t = TIME;
	float d = smoothstep(0.0, 0.55, depth);
	vec3 shallow = vec3(0.36, 0.72, 0.74);
	vec3 deep = vec3(0.06, 0.30, 0.42);
	vec3 col = mix(shallow, deep, d);
	// espuma na beirada (oscila um pouco com as ondas)
	float w = waves(wpos.xz, t);
	float foam = 1.0 - smoothstep(0.0, 0.07 + 0.025 * w, depth);
	// brilhos suaves onde as ondas se cruzam
	float sparkle = smoothstep(1.12, 1.3, waves(wpos.xz * 2.4 + vec2(3.0, 7.0), t * 1.3)) * 0.45;
	ALBEDO = mix(col, vec3(1.0), clamp(foam * 0.85 + sparkle, 0.0, 1.0));
	// normal com as ondinhas, para a luz e o reflexo do céu mexerem
	float e = 0.08;
	float dx = waves(wpos.xz + vec2(e, 0.0), t) - waves(wpos.xz - vec2(e, 0.0), t);
	float dz = waves(wpos.xz + vec2(0.0, e), t) - waves(wpos.xz - vec2(0.0, e), t);
	vec3 n = normalize(vec3(-dx * 0.35, 1.0, -dz * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	ALPHA = clamp(mix(0.45, 0.88, d) + foam * 0.4, 0.0, 0.95);
}
"""
	return _lake_sh


## Pedaço de chão/piso que segue o relevo na célula c: de (altura do canto + off) até
## (altura + off + thick). As células da borda do lote ganham uma "saia" de terra até embaixo.
func _slope(key: String, c: Vector2i, off: float, thick: float) -> void:
	if not _slopes.has(key):
		_slopes[key] = []
	_slopes[key].append([c, off, thick])


func _slope_mesh(items: Array, key: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ground := key.begins_with("ground/")
	var skirt_y := -2.6
	for it in items:
		var c: Vector2i = it[0]
		var off: float = it[1]
		var th: float = it[2]
		var xy := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)] # TL, TR, BR, BL
		var top: Array = []
		var bot: Array = []
		for k in 4:
			var v: Vector2i = c + xy[k]
			var h := data.corner_h(v.x, v.y)
			top.append(Vector3(v.x, h + off + th, v.y))
			bot.append(Vector3(v.x, h + off, v.y))
		_tri_face(st, top[0], top[3], top[1]) # TL, BL, TR (virado para cima)
		_tri_face(st, top[1], top[3], top[2]) # TR, BL, BR
		if not ground:
			_tri_face(st, bot[0], bot[1], bot[3])
			_tri_face(st, bot[1], bot[2], bot[3])
		var nbr := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for k in 4: # laterais: TL->TR (cima), TR->BR (direita), BR->BL (baixo), BL->TL (esquerda)
			var border := not data.in_bounds(c + nbr[k])
			if ground and not border:
				continue
			var p0: Vector3 = bot[k]
			var p1: Vector3 = bot[(k + 1) % 4]
			if ground: # saia até bem embaixo, para não se ver o "vão" na borda do lote
				p0 = Vector3(p0.x, skirt_y, p0.z)
				p1 = Vector3(p1.x, skirt_y, p1.z)
			var q0: Vector3 = top[k]
			var q1: Vector3 = top[(k + 1) % 4]
			_tri_face(st, p0, q0, p1)
			_tri_face(st, p1, q0, q1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material(key)
	return mi


## Piso de uma célula, com o bloco da fundação/plataforma por baixo se ela estiver elevada.
func _cell_floor(c: Vector2i, f: String) -> void:
	var lift := data.cell_lift(c)
	var ctr := Vector3(c.x + 0.5, 0, c.y + 0.5)
	if lift > 0.0:
		var fnd := BuildData.FOUND_H if data.level == 0 and data.found.has(BuildData._ck(c)) else 0.0
		if fnd > 0.0: # bloco de pedra da fundação
			_box(ctr + Vector3.UP * (fnd / 2.0), Vector3(1, fnd, 1), FOUND_COL)
		var ph := lift - fnd
		if ph > 0.0: # plataforma: com piso, o bloco todo leva a textura dele
			if f != "":
				_surf_box("floor/" + f, ctr + Vector3.UP * (fnd + (ph + FLOOR_T) / 2.0), Vector3(1, ph + FLOOR_T, 1))
				return
			_box(ctr + Vector3.UP * (fnd + ph / 2.0), Vector3(1, ph, 1), PLAT_COL)
	if f != "":
		_surf_box("floor/" + f, ctr + Vector3.UP * (lift + FLOOR_T / 2.0), Vector3(1, FLOOR_T, 1))


## Prisma triangular (triângulo t da célula c), de y0 até y0 + h.
func _tri(key: String, c: Vector2i, t: int, y0: float, h: float) -> void:
	if not _tris.has(key):
		_tris[key] = []
	_tris[key].append([Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(c.x, y0, c.y)), t])


## Junta os prismas triangulares de um piso numa malha só (a textura do piso é presa ao
## mundo, então não precisa de UV). "ceil" = teto do andar de baixo.
func _tri_mesh(items: Array, key: String) -> MeshInstance3D:
	var corners := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)]
	var ctr := Vector3(0.5, 0, 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for it in items:
		var xf: Transform3D = it[0]
		var t: int = it[1]
		var a: Vector3 = corners[t]
		var b: Vector3 = corners[(t + 1) % 4]
		var up := Vector3.UP
		var pts := [a, b, ctr]
		var top: Array = []
		var bot: Array = []
		for p in pts:
			top.append(xf * (p + up))
			bot.append(xf * p)
		_tri_face(st, top[0], top[2], top[1]) # de cima (sentido horário visto de cima = frente)
		_tri_face(st, bot[0], bot[1], bot[2])
		for k in 3: # laterais
			var p0: Vector3 = bot[k]
			var p1: Vector3 = bot[(k + 1) % 3]
			var q0: Vector3 = top[k]
			var q1: Vector3 = top[(k + 1) % 3]
			_tri_face(st, p0, q0, p1)
			_tri_face(st, p1, q0, q1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if key == "ceil":
		var m := StandardMaterial3D.new()
		m.albedo_color = CEILING_COL
		m.roughness = 0.9
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mi.material_override = m
	else:
		mi.material_override = _material(key)
	return mi


## Triângulo com a, b, c em sentido anti-horário visto de fora (normal pela regra da mão
## direita). A Godot considera frente o sentido HORÁRIO, então os vértices saem a, c, b.
func _tri_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)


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
	for e in _wall_edges():
		var id := data.get_wall_edge(e)
		var fh := data.edge_found(e)
		var marks := _marks() if fh > 0.0 else {}
		if BuildData.is_diagonal(e):
			_diag_edge(e, id)
		else:
			_edge(e, id)
		if fh > 0.0:
			_shift_since(marks, fh) # parede em cima da fundação sobe junto
			if Catalog.wall_base(id).begins_with("door"):
				_found_steps(e)


## Degraus automáticos: porta na borda da fundação ganha uma escadinha do lado de fora.
func _found_steps(e: Vector3i) -> void:
	var side := data.found_outside_side(e)
	if side < 0:
		return
	var horiz := e.z == 0
	var ax := Vector3.RIGHT if horiz else Vector3.BACK
	var out := (Vector3(0, 0, 1) if horiz else Vector3(1, 0, 0)) * (1.0 if side == 1 else -1.0)
	var n := 3
	var rise := BuildData.FOUND_H / (n + 1)
	for k in n:
		var top := BuildData.FOUND_H - rise * (k + 1)
		var c := Vector3(e.x, top / 2.0, e.y) + ax * 0.5 + out * (WALL_T / 2.0 + 0.13 + 0.24 * k)
		_box(c, _sz(horiz, 0.95, top, 0.24), FOUND_COL.lightened(0.1 + 0.05 * k))


## Onde fica uma parede diagonal: transformação com o eixo x ao longo dela (centro da célula).
static func diag_xf(e: Vector3i) -> Transform3D:
	var a := -PI / 4 if e.z == 2 else PI / 4
	return Transform3D(Basis(Vector3.UP, a), Vector3(e.x + 0.5, 0, e.y + 0.5))


## Parede diagonal (de qualquer tipo): a mesma coisa, girada 45°.
func _diag_edge(e: Vector3i, raw_id: String) -> void:
	WALL_H = data.edge_height(e)
	var id := Catalog.wall_base(raw_id)
	var xf := diag_xf(e)
	var len := sqrt(2.0)
	var t := WALL_T
	var low := _cut.has(e)
	match id:
		"wall", "half_wall", "high_wall":
			var wh: float = {"wall": WALL_H, "half_wall": HALF_H, "high_wall": HIGH_H}[id]
			if low:
				wh = minf(wh, CUT_H)
			var ext := len + t * 0.6 # um pouco além: fecha o canto com as paredes retas
			_box_in(xf, Vector3(0, wh / 2.0, 0), Vector3(ext, wh, t), WALL_COL)
			_box_in(xf, Vector3(0, wh + 0.02, 0), Vector3(ext + 0.02, 0.04, t + 0.05), CAP_COL)
			_box_in(xf, Vector3(0, 0.06, 0), Vector3(ext + 0.02, 0.12, t + 0.04), SKIRT_COL)
			for side in 2: # pintura de cada lado (lado 0 = local -z nas duas diagonais)
				var sgn := -1.0 if side == 0 else 1.0
				for seg in _paint_segments(e, side, 0.0, wh):
					var sh: float = seg[2] - seg[1]
					var px := xf * Transform3D(Basis.from_scale(Vector3(ext, sh, 0.008)), Vector3(0, (seg[1] + seg[2]) / 2.0, sgn * (t / 2.0 + 0.004)))
					if not _surf.has("paint/" + seg[0]):
						_surf["paint/" + seg[0]] = []
					_surf["paint/" + seg[0]].append([px, Color.WHITE])
				if id == "wall":
					_trims_on(e, side, xf, ext, wh, t / 2.0, low)
		"fence":
			for a in [-len / 2.0, 0.0, len / 2.0]:
				_box_in(xf, Vector3(a, FENCE_H / 2.0, 0), Vector3(0.08, FENCE_H, 0.08), WOOD_COL)
			for yy in [0.35, 0.7]:
				_box_in(xf, Vector3(0, yy, 0), Vector3(len, 0.07, 0.04), WOOD_COL)
		"hedge":
			_box_in(xf, Vector3(0, 0.42, 0), Vector3(len + 0.3, 0.84, 0.42), HEDGE_COL)
			_box_in(xf, Vector3(0, 0.88, 0), Vector3(len + 0.18, 0.1, 0.3), HEDGE_COL.lightened(0.08))
			_box_in(xf, Vector3(0, 0.04, 0), Vector3(len + 0.32, 0.08, 0.46), Color("5b4636"))
		"gate": # portão no meio, com um pedaço de cerca de cada lado
			var gm := _marks()
			_fence_edge(Vector3(-0.5, 0, 0), Vector3.RIGHT, true, true)
			for sx in [-1.0, 1.0]:
				_box(Vector3(sx * len / 2.0, FENCE_H / 2.0, 0), Vector3(0.08, FENCE_H, 0.08), WOOD_COL)
				for yy in [0.35, 0.7]:
					_box(Vector3(sx * (0.5 + len / 2.0) / 2.0, yy, 0), Vector3(len / 2.0 - 0.5, 0.07, 0.04), WOOD_COL)
			_turn_since(gm, xf)
		_: # porta ou janela
			var m := _marks()
			_opening(e, raw_id, Vector3(-len / 2.0, 0, 0), Vector3.RIGHT, true, len)
			_turn_since(m, xf)


# ---------- Paredes recortadas / baixas ----------

## Troca o modo das paredes (altas, recortadas, baixas) e refaz a casa.
func set_wall_mode(m: int) -> void:
	wall_mode = m as WallMode
	_cut_key = _cam_side()
	mark_dirty()


## Menu inicial e miniaturas mostram tudo inteiro.
func _cut_disabled() -> bool:
	return all_levels or transparent or data == null or roof_tool or ceil_tool


## De que lado da casa a câmera está: x e y em -1, 0 ou 1 (0 = quase de lado, olhando ao
## longo das paredes daquela direção, que então não precisam abaixar).
func _cam_side() -> Vector2i:
	var sx := sin(yaw)
	var sz := cos(yaw)
	return Vector2i(0 if absf(sx) < 0.2 else int(signf(sx)), 0 if absf(sz) < 0.2 else int(signf(sz)))


## Paredes que podem abaixar (as altas; meia parede e cercas já são baixas).
static func _lowerable(raw_id: String) -> bool:
	var b := Catalog.wall_base(raw_id)
	return BuildData.encloses(raw_id) or b == "high_wall"


## Decide quais paredes do andar abaixam. Recortado: abaixa a parede quando o lado de LÁ
## (o oposto à câmera) é dentro de casa, ou seja, ela está entre a câmera e um cômodo.
## As paredes do fundo (com o lado de fora atrás) continuam de pé.
func _compute_cut(active: bool) -> void:
	if not active or wall_mode == WallMode.UP or _cut_disabled():
		_cut = {}
		return
	var k := _cam_side()
	var key := hash([data.hwalls, data.vwalls, data.dwalls, data.awalls, wall_mode, k])
	if key == _cut_hash:
		_cut = _cut_kept # as paredes e o lado da câmera são os mesmos: o recorte também
		return
	_cut_hash = key
	_cut = {}
	_cut_kept = _cut
	var ext := PackedByteArray() if wall_mode == WallMode.DOWN else data.outside_mask()
	var inside := func(t: Vector3i) -> bool:
		return data.in_bounds(Vector2i(t.x, t.y)) and (ext.is_empty() or ext[(t.y * data.cols + t.x) * 4 + t.z] == 0)
	var lowers := {} # tipo de parede -> pode abaixar?
	for e: Vector3i in _wall_edges():
		var id := data.get_wall_edge(e)
		if not lowers.has(id):
			lowers[id] = _lowerable(id)
		if not lowers[id]:
			continue
		if wall_mode == WallMode.DOWN:
			_cut[e] = true
			continue
		var far: Vector3i # triângulo do lado de lá (o oposto à câmera)
		match e.z:
			0:
				if k.y == 0:
					continue
				far = Vector3i(e.x, e.y - 1, 2) if k.y > 0 else Vector3i(e.x, e.y, 0)
			1:
				if k.x == 0:
					continue
				far = Vector3i(e.x - 1, e.y, 1) if k.x > 0 else Vector3i(e.x, e.y, 3)
			_: # diagonais: o lado 0 aponta para nordeste na "\" e para noroeste na "/"
				var dot := (k.x - k.y) if e.z == 2 else (-k.x - k.y)
				if dot == 0:
					continue
				far = Vector3i(e.x, e.y, 2 if dot > 0 else 0) # câmera do lado 0: o de lá é o de baixo
		if inside.call(far):
			_cut[e] = true


## Item de parede (quadro, TV...) pendurado numa parede abaixada: some junto com ela.
func _object_hidden(o: Dictionary) -> bool:
	if _cut.is_empty() or Catalog.mount(o["type"]) != "wall":
		return false
	var r := BuildData.object_rect(o["type"], o["pos"], o["rot"])
	var c2 := (Vector2(r.position) + Vector2(r.size) / 2.0) / BuildData.SUB
	if posmod(o["rot"], 90) == 45:
		return BuildData.wall_span(o["type"], o["pos"], o["rot"]).any(func(e): return _cut.has(e))
	return _cut.has(BuildData.nearest_edge(c2)["edge"])


func _along(e: Vector3i, n: int) -> Vector3i:
	return e + [Vector3i(n, 0, 0), Vector3i(0, n, 0), Vector3i(n, n, 0), Vector3i(n, -n, 0)][e.z]


## Tamanho de uma caixa alinhada à aresta: `along` ao longo dela, `thick` na espessura.
func _sz(horiz: bool, along: float, h: float, thick: float) -> Vector3:
	return Vector3(along, h, thick) if horiz else Vector3(thick, h, along)


func _edge(e: Vector3i, raw_id: String) -> void:
	WALL_H = data.edge_height(e)
	var id := Catalog.wall_base(raw_id)
	var horiz := e.z == 0
	var ax := Vector3.RIGHT if horiz else Vector3.BACK
	var o := Vector3(e.x, 0, e.y)
	var t := WALL_T
	var low := _cut.has(e)
	if id == "wall" or id == "half_wall" or id == "high_wall":
		var wh: float = {"wall": WALL_H, "half_wall": HALF_H, "high_wall": HIGH_H}[id]
		if low:
			wh = minf(wh, CUT_H)
		_wbox(e, o + ax * 0.5 + Vector3.UP * wh / 2.0, _sz(horiz, 1.0 + t, wh, t))
		_box(o + ax * 0.5 + Vector3.UP * (wh + 0.02), _sz(horiz, 1.0 + t + 0.02, 0.04, t + 0.05), CAP_COL)   # capa
		_box(o + ax * 0.5 + Vector3.UP * 0.06, _sz(horiz, 1.0 + t + 0.02, 0.12, t + 0.04), SKIRT_COL)       # rodapé
		if id != "half_wall":
			# eixo x ao longo da parede, z para o lado 1 (+z na horizontal, +x na vertical)
			# (na vertical: x local = -z do mundo, z local = +x; é uma rotação de verdade, sem espelhar)
			var tb := Basis.IDENTITY if horiz else Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0))
			var txf := Transform3D(tb, o + ax * 0.5)
			for sd in 2:
				_trims_on(e, sd, txf, 1.0 + t, wh, t / 2.0, low)
		return
	if id == "fence" or id == "gate":
		_fence_edge(o, ax, horiz, id == "gate")
		return
	if id == "hedge":
		_hedge_edge(e, o, ax, horiz)
		return

	_opening(e, raw_id, o, ax, horiz)


## Porta ou janela da aresta `e`, começando em `o` e seguindo `ax`. Sequências "conexas" viram
## uma só. Na diagonal é montada deitada na horizontal (ver _diag_edge) com `cell` = o
## comprimento da parede em cada célula; a porta fica no tamanho normal, com parede dos lados.
func _opening(e: Vector3i, raw_id: String, o: Vector3, ax: Vector3, horiz: bool, cell := 1.0) -> void:
	WALL_H = data.edge_height(e)
	var id := Catalog.wall_base(raw_id)
	var col := Catalog.wall_color(raw_id)   # cor escolhida (folha da porta / moldura da janela)
	var t := WALL_T
	var low := _cut.has(e)
	var linked := Catalog.wall_links(id)
	# (no 3D só junta se a altura também for igual)
	var same := func(o: Vector3i) -> bool: # mesma altura de parede e mesmo ajuste da janela
		return data.get_wall_edge(o) == raw_id and data.wall_h_index(o) == data.wall_h_index(e) \
			and absf(data.window_offset(o) - data.window_offset(e)) < 0.001
	if linked and same.call(_along(e, -1)):
		return
	var n := 1
	while linked and same.call(_along(e, n)):
		n += 1
	var full := n * cell
	var length := float(n) if id.begins_with("door") else full
	var pad := (full - length) / 2.0
	var perp := Vector3(0, 0, 1) if horiz else Vector3(1, 0, 0) # para fora da parede (lado 1)
	_opening_trims(e, id, n, o, ax, horiz, cell, length, low)
	if pad > 0.01: # parede dos dois lados da porta
		var ph := CUT_H if low else WALL_H
		for k in [pad / 2.0 - t * 0.15, full - pad / 2.0 + t * 0.15]:
			_wbox(e, o + ax * k + Vector3.UP * ph / 2.0, _sz(horiz, pad + t * 0.3, ph, t))
			if low:
				_box(o + ax * k + Vector3.UP * (ph + 0.02), _sz(horiz, pad + t * 0.3, 0.04, t + 0.05), CAP_COL)
		o += ax * pad

	if low: # abaixada: janela vira um murinho; porta fica só com os batentes, sem a folha
		if id.begins_with("door"):
			for a in [0.0, length]:
				_wbox(e, o + ax * a + Vector3.UP * CUT_H / 2.0, Vector3(t, CUT_H, t))
				_box(o + ax * a + Vector3.UP * (CUT_H + 0.02), Vector3(t + 0.05, 0.04, t + 0.05), CAP_COL)
		else:
			_wbox(e, o + ax * length / 2.0 + Vector3.UP * CUT_H / 2.0, _sz(horiz, length + t, CUT_H, t))
			_box(o + ax * length / 2.0 + Vector3.UP * (CUT_H + 0.02), _sz(horiz, length + t + 0.02, 0.04, t + 0.05), CAP_COL)
		return

	for a in [0.0, length]: # postes nas pontas (também fecham os cantos)
		_wbox(e, o + ax * a + Vector3.UP * WALL_H / 2.0, Vector3(t, WALL_H, t))

	if id.begins_with("door"):
		var dh := DOOR_H
		var lintel := WALL_H - dh
		if id == "door_shop" and lintel > 0.2: # porta de loja: bandeira de vidro em cima, no lugar da verga
			var tc := o + ax * length / 2.0 + Vector3.UP * (dh + lintel / 2.0)
			_wbox(e, o + ax * length / 2.0 + Vector3.UP * (WALL_H - 0.04), _sz(horiz, length, 0.08, t))
			_box(tc + Vector3.UP * 0.0, _sz(horiz, length - t, lintel - 0.08, 0.03), GLASS_COL, true)
			_box(o + ax * length / 2.0 + Vector3.UP * (dh + 0.03), _sz(horiz, length - t, 0.06, t + 0.04), col)
			_box(o + ax * length / 2.0 + Vector3.UP * (WALL_H - 0.1), _sz(horiz, length - t, 0.05, t + 0.02), col)
			for a in [t / 2.0 + 0.03, length - t / 2.0 - 0.03]:
				_box(o + ax * a + Vector3.UP * (dh + lintel / 2.0 - 0.02), _sz(horiz, 0.06, lintel - 0.06, t + 0.02), col)
		else:
			_wbox(e, o + ax * length / 2.0 + Vector3.UP * (dh + lintel / 2.0), _sz(horiz, length, lintel, t))
		if id == "door_archway": # arco sem porta: curva maior, em 4 degraus de cada lado
			for k in 4:
				var stp := 0.06 + k * 0.07
				for side in [0.0, 1.0]:
					var x := t / 2.0 + stp / 2.0 if side == 0.0 else length - t / 2.0 - stp / 2.0
					_wbox(e, o + ax * x + Vector3.UP * (dh - 0.04 - k * 0.07), _sz(horiz, stp, 0.09, t))
		if id == "door_opening" or id == "door_archway":
			return # sem folha: só o vão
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
		var leaf_dir := Vector3(0, 0, -1) if horiz else Vector3(1, 0, 0) # abre para o mesmo lado de sempre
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
				"door_rustic": # tábuas em pé, travessas em Z dos dois lados, dobradiças compridas de ferro e tranca
					_box(base, sz, col)
					var thin := func(along: float, up: float, out: float) -> Vector3:
						return Vector3(out, up, along) if horiz else Vector3(along, up, out)
					for k in range(1, 5): # frestas entre as tábuas
						for s in [-1.0, 1.0]:
							_box(base + leaf_dir * (-leaf_len / 2.0 + leaf_len * k / 5.0) + face * s * 0.026, thin.call(0.018, dh - 0.03, 0.006), col.darkened(0.4))
					var bh := dh / 2.0 - 0.28
					var span_h := leaf_len - 0.16
					var ang := atan2(2.0 * bh, span_h)
					var diag := sqrt(4.0 * bh * bh + span_h * span_h) - 0.08
					for s in [-1.0, 1.0]:
						for y in [-bh, bh]:
							_box(base + Vector3.UP * y + face * s * 0.04, thin.call(leaf_len - 0.06, 0.13, 0.03), col.darkened(0.12))
							_box(base + Vector3.UP * y - leaf_dir * (leaf_len * 0.29) + face * s * 0.058, thin.call(leaf_len * 0.42, 0.045, 0.01), Color("2b2b2e"))
						var b := Basis(Vector3.RIGHT, ang) * Basis.from_scale(Vector3(0.03, 0.11, diag)) if horiz else Basis(Vector3.BACK, ang) * Basis.from_scale(Vector3(diag, 0.11, 0.03))
						_opaque.append([Transform3D(b, base + face * s * 0.04), col.darkened(0.12)])
						var latch: Vector3 = o + ax * h[0] + leaf_dir * (leaf_len - 0.13) + Vector3.UP * 0.95 + face * s * 0.05
						_box(latch, thin.call(0.07, 0.16, 0.012), Color("2b2b2e"))
						_box(latch + Vector3.UP * -0.11 + face * s * 0.02, thin.call(0.025, 0.08, 0.025), Color("2b2b2e"))
					continue
				"door_shop": # de loja: moldura grossa colorida, vidro grande, almofada embaixo, puxador de latão e plaquinha
					var fs := Vector3(0.06, dh, 0.1) if horiz else Vector3(0.1, dh, 0.06)
					var across := func(h2: float) -> Vector3:
						return Vector3(0.06, h2, leaf_len) if horiz else Vector3(leaf_len, h2, 0.06)
					_box(base - leaf_dir * (leaf_len / 2.0 - 0.05), fs, col)
					_box(base + leaf_dir * (leaf_len / 2.0 - 0.05), fs, col)
					_box(base + Vector3.UP * (dh / 2.0 - 0.05), across.call(0.1), col)
					_box(base + Vector3.UP * (-dh / 2.0 + 0.17), across.call(0.34), col)
					_box(base + Vector3.UP * (-dh / 2.0 + 0.17), Vector3(0.07, 0.24, leaf_len - 0.2) if horiz else Vector3(leaf_len - 0.2, 0.24, 0.07), col.darkened(0.18))
					_box(base + Vector3.UP * 0.12, Vector3(0.02, dh - 0.44, leaf_len - 0.12) if horiz else Vector3(leaf_len - 0.12, dh - 0.44, 0.02), GLASS_COL, true)
					for s in [-1.0, 1.0]:
						_box(base + leaf_dir * (leaf_len / 2.0 - 0.15) + face * s * 0.055, Vector3(0.025, 0.42, 0.025), Color("d4b24a"))
						_box(base + Vector3.UP * 0.32 + face * s * 0.02, Vector3(0.008, 0.1, 0.2) if horiz else Vector3(0.2, 0.1, 0.008), Color("f4ecd8"))
					continue
				"door_modern": # lisa, com puxador comprido de metal
					_box(base, sz, col)
					for s in [-1.0, 1.0]:
						_box(base + leaf_dir * (leaf_len / 2.0 - 0.12) + face * s * 0.05, Vector3(0.03, 0.7, 0.03), Color("c7ccd2"))
					continue
				_:
					_box(base, sz, col)
			_box(o + ax * h[0] + leaf_dir * (leaf_len - 0.1) + Vector3.UP * 0.65, Vector3(0.09, 0.05, 0.09), HANDLE_COL) # maçaneta
	elif id.begins_with("window"):
		var span := _window_span(id, data.window_offset(e)) # 9/0: janela mais alta ou mais baixa
		var sill: float = span[0]
		var top: float = span[1]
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
		if id == "window_small": # janelinha quadrada no meio da parede, com peitoril e cruzeta
			var gw := minf(0.46, length - t - 0.1)
			var ctr := o + ax * length / 2.0 + mid
			var side_w := (length - t - gw) / 2.0
			for s in [-1.0, 1.0]:
				_wbox(e, ctr + ax * s * (gw / 2.0 + side_w / 2.0), _sz(horiz, side_w + 0.01, wh, t))
			_box(ctr, _sz(horiz, gw, wh, 0.03), GLASS_COL, true)
			for s in [-1.0, 1.0]:
				_box(ctr + ax * s * (gw / 2.0 - 0.02), _sz(horiz, 0.04, wh, 0.09), col)
				_box(ctr + Vector3.UP * s * (wh / 2.0 - 0.02), _sz(horiz, gw, 0.04, 0.09), col)
			_box(ctr, _sz(horiz, 0.025, wh, 0.06), col)
			_box(ctr, _sz(horiz, gw, 0.025, 0.06), col)
			_box(ctr - Vector3.UP * (wh / 2.0 + 0.02), _sz(horiz, gw + 0.12, 0.04, t + 0.1), Color("e8e4da"))
			return
		if id == "window_shop": # vitrine: rodapé almofadado na cor da fachada, peitoril e bandeira em cima
			_box(o + ax * length / 2.0 + Vector3.UP * sill / 2.0, _sz(horiz, length - t, sill, t + 0.05), col)
			_box(o + ax * length / 2.0 + Vector3.UP * (sill + 0.015), _sz(horiz, length - t + 0.02, 0.03, t + 0.12), col.lightened(0.12))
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
			"window_shop":
				rows = 1
				_box(o + ax * length / 2.0 + Vector3.UP * (top - 0.26), _sz(horiz, length - t, 0.05, 0.1), col) # travessa da bandeira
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
		if id == "window_arched": # cantos do alto em degraus, fechando um arco, e a pedra-chave
			for k in 3:
				var stp := 0.1 + k * 0.07
				for s2 in [0.0, 1.0]:
					var x := t / 2.0 + stp / 2.0 if s2 == 0.0 else length - t / 2.0 - stp / 2.0
					_wbox(e, o + ax * x + Vector3.UP * (top - 0.045 - k * 0.07), _sz(horiz, stp, 0.09, t))
			_box(o + ax * length / 2.0 + Vector3.UP * (top + 0.02), _sz(horiz, 0.1, 0.1, t + 0.04), Color("e8e4da"))
		if id == "window_tall": # guarda-corpo baixo dos dois lados (porta-janela)
			for side in [-1.0, 1.0]:
				_box(o + ax * length / 2.0 + Vector3.UP * 0.55 + perp * side * (t / 2.0 + 0.05), _sz(horiz, length - t, 0.03, 0.03), col.darkened(0.3))


## Caixa de parede: a parede em si (cor padrão) + a pintura de cada lado, se houver
## (uma "folha" fininha encostada em cada face, com a textura da pintura escolhida).
func _wbox(e: Vector3i, center: Vector3, size: Vector3) -> void:
	_box(center, size, WALL_COL)
	if data == null:
		return
	var horiz := e.z != 1 # a diagonal é montada na horizontal e girada depois
	for side in 2:
		var sgn := -1.0 if side == 0 else 1.0
		var thick := size.z if horiz else size.x
		var off := Vector3(0, 0, sgn * (thick / 2.0 + 0.004)) if horiz else Vector3(sgn * (thick / 2.0 + 0.004), 0, 0)
		# meia parede: a parte de baixo pode ter outra pintura (cada trecho pinta o pedaço dele)
		for seg in _paint_segments(e, side, center.y - size.y / 2.0, center.y + size.y / 2.0):
			var h: float = seg[2] - seg[1]
			var ends := _paint_ends(e, side, seg, center.x if horiz else center.z, size.x if horiz else size.z)
			var mid := (ends.x + ends.y) / 2.0
			var s2 := Vector3(ends.y - ends.x, h, 0.008) if horiz else Vector3(0.008, h, ends.y - ends.x)
			_surf_box("paint/" + seg[0], Vector3(mid if horiz else center.x, (seg[1] + seg[2]) / 2.0, center.z if horiz else mid) + off, s2)


## De onde até onde vai a pintura `seg` numa caixa de parede (centro `c`, comprimento `len`). A caixa
## passa um pouco da célula para fechar os cantos; se a vizinha em linha tem outra pintura, esta para
## na divisa, senão as duas disputariam a mesma faixa.
func _paint_ends(e: Vector3i, side: int, seg: Array, c: float, len: float) -> Vector2:
	var out := Vector2(c - len / 2.0, c + len / 2.0)
	if e.z > 1:
		return out
	var dir := Vector3i(1, 0, 0) if e.z == 0 else Vector3i(0, 1, 0)
	var from := float(e.x if e.z == 0 else e.y)
	if out.x < from and _other_paint(e - dir, side, seg):
		out.x = from
	if out.y > from + 1.0 and out.y < from + 1.0 + WALL_T and _other_paint(e + dir, side, seg):
		out.y = from + 1.0
	return out


func _other_paint(e: Vector3i, side: int, seg: Array) -> bool:
	var there := _paint_segments(e, side, seg[1], seg[2])
	return not there.is_empty() and there[0][0] != seg[0]


## Trechos pintados de um lado entre as alturas y0 e y1: [[pintura, de, até], ...].
## Com pintura de baixo diferente, divide na altura BuildData.PAINT_SPLIT.
func _paint_segments(e: Vector3i, side: int, y0: float, y1: float) -> Array:
	var top := data.get_paint(e, side)
	var low := data.get_paint_low(e, side)
	if not Catalog.PAINTS.has(top):
		top = ""
	if not Catalog.PAINTS.has(low):
		low = ""
	var out: Array = []
	var sp := BuildData.PAINT_SPLIT
	if low == "":
		if top != "":
			out.append([top, y0, y1])
		return out
	if y0 < sp:
		out.append([low, y0, minf(y1, sp)])
	if y1 > sp and top != "":
		out.append([top, maxf(y0, sp), y1])
	return out


## Rodapé, friso e moldura de um lado da parede. `xf` põe o eixo x ao longo da parede
## (comprimento `len`) e o z para o lado 1; sgn = -1 lado 0, +1 lado 1.
func _trims_on(e: Vector3i, side: int, xf: Transform3D, len: float, wall_h: float, half_t: float, low: bool) -> void:
	var tr := data.get_trims(e, side)
	if tr.is_empty():
		return
	var sgn := -1.0 if side == 0 else 1.0
	if tr.has("rodape"):
		_box_in(xf, Vector3(0, 0.09, sgn * (half_t + 0.018)), Vector3(len, 0.18, 0.036), Color(tr["rodape"]))
	if low:
		return # parede abaixada: só o rodapé aparece
	if tr.has("friso"):
		_box_in(xf, Vector3(0, BuildData.PAINT_SPLIT, sgn * (half_t + 0.018)), Vector3(len, 0.055, 0.036), Color(tr["friso"]))
	if tr.has("moldura"):
		_box_in(xf, Vector3(0, wall_h - 0.06, sgn * (half_t + 0.025)), Vector3(len, 0.1, 0.05), Color(tr["moldura"]))
		_box_in(xf, Vector3(0, wall_h - 0.13, sgn * (half_t + 0.012)), Vector3(len, 0.04, 0.024), Color(tr["moldura"]).darkened(0.08))


## Acabamentos de uma porta ou janela (as `n` células da sequência a partir de `e`): rodapé,
## friso e moldura de teto seguem por onde há parede, e a guarnição contorna a abertura.
func _opening_trims(e: Vector3i, id: String, n: int, o: Vector3, ax: Vector3, horiz: bool, cell: float, length: float, low: bool) -> void:
	var t := WALL_T
	var full := n * cell
	var pad := (full - length) / 2.0
	var door := id.begins_with("door")
	var y0 := 0.0
	var y1 := DOOR_H
	if not door:
		var span := _window_span(id, data.window_offset(e))
		y0 = span[0]
		y1 = span[1]
	var hole := Vector2(pad + t / 2.0, full - pad - t / 2.0) # o vão, ao longo da parede
	var perp := Vector3(0, 0, 1) if horiz else Vector3(1, 0, 0)
	for side in 2:
		var out := perp * (-1.0 if side == 0 else 1.0)
		# peça de a0 até a1 (ao longo da parede), de altura h centrada em y
		var bar := func(a0: float, a1: float, y: float, h: float, thick: float, c: Color) -> void:
			if a1 - a0 > 0.005:
				_box(o + ax * (a0 + a1) / 2.0 + Vector3.UP * y + out * (t / 2.0 + thick / 2.0), _sz(horiz, a1 - a0, h, thick), c)
		var cased := ""
		for k in n:
			var tr := data.get_trims(_along(e, k), side)
			if tr.is_empty():
				continue
			if cased == "":
				cased = tr.get("guarnicao", "")
			var a0 := k * cell - (t / 2.0 if k == 0 else 0.0)
			var a1 := (k + 1) * cell + (t / 2.0 if k == n - 1 else 0.0)
			var beside := [[a0, minf(a1, hole.x)], [maxf(a0, hole.y), a1]] # só dos lados do vão
			for name in ["rodape", "friso", "moldura"]:
				if not tr.has(name) or (low and name != "rodape"):
					continue
				var c := Color(tr[name])
				var y: float = {"rodape": 0.09, "friso": BuildData.PAINT_SPLIT, "moldura": WALL_H - 0.06}[name]
				var cut: bool = name != "moldura" and (door or (not low and y + 0.03 > y0 and y - 0.03 < y1))
				for r in beside if cut else [[a0, a1]]:
					match name:
						"rodape":
							bar.call(r[0], r[1], y, 0.18, 0.036, c)
						"friso":
							bar.call(r[0], r[1], y, 0.055, 0.036, c)
						"moldura":
							bar.call(r[0], r[1], y, 0.1, 0.05, c)
							bar.call(r[0], r[1], WALL_H - 0.13, 0.04, 0.024, c.darkened(0.08))
		if cased != "" and not low:
			var c := Color(cased)
			var w := 0.085
			for a in [hole.x - w / 2.0, hole.y + w / 2.0]:
				bar.call(a - w / 2.0, a + w / 2.0, (y0 + y1) / 2.0, y1 - y0, 0.045, c)
			bar.call(hole.x - w, hole.y + w, y1 + w / 2.0, w, 0.05, c)
			if not door: # peitoril, um pouco mais saliente
				bar.call(hole.x - w - 0.03, hole.y + w + 0.03, y0 - 0.03, 0.06, 0.07, c)


## De que altura até que altura vai o vão da janela (já com o ajuste de 9/0).
func _window_span(id: String, woff: float) -> Array:
	var sill: float = {"window_tall": 0.12, "window_slim": 1.0, "window_shop": 0.16, "window_small": 0.72}.get(id, SILL_H)
	var top: float = {"window_tall": 1.35, "window_slim": 1.35, "window_shop": 1.42, "window_small": 1.18}.get(id, WIN_TOP)
	return [maxf(0.04, sill + woff), minf(WALL_H - 0.06, top + woff)]


## Cerca viva: arbusto podado em bloco, com tufos de alturas diferentes por cima
## (sorteados pela posição, então cada trecho fica um pouco diferente) e umas florzinhas.
func _hedge_edge(e: Vector3i, o: Vector3, ax: Vector3, horiz: bool) -> void:
	var g := SurfaceTex.season_grass(HEDGE_COL, season) if season == "inverno" else _leaf(HEDGE_COL, Vector3(floorf(o.x / 3.0), 0, floorf(o.z / 3.0)))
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


## Móveis à vista do andar ativo: bloco -> [[tipo, cor, posição final], ...].
func _object_layout() -> Dictionary:
	var out := {}
	for o in data.objects:
		if _object_hidden(o):
			continue
		if not _pops.is_empty() and _pops.any(func(p): return is_same(p["o"], o)):
			continue # ainda está "caindo" no lugar: a animação o desenha
		var xf := _stretched_xf(o, _building_top)
		var ck := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		if not out.has(ck):
			out[ck] = []
		out[ck].append([o["type"], int(o.get("var", 0)), xf, BuildData.extra_of(o), _drop_of(o)])
	return out


## Quanto a luminária de teto foi descida (9): o fio estica isso.
static func _drop_of(o: Dictionary) -> float:
	return maxf(0.0, -float(o.get("dy", 0.0))) if Catalog.mount(o["type"]) == "ceiling" else 0.0


## object_xf, com escadas e colunas esticadas até a altura do andar.
func _stretched_xf(o: Dictionary, top_level: bool) -> Transform3D:
	var xf := object_xf(o["type"], o["pos"], o["rot"], float(o.get("dy", 0.0)))
	var def: Dictionary = Catalog.OBJECTS[o["type"]]
	if def.get("stairs", false) or def.get("full_h", false):
		var hh := data.wall_height(data.level)
		if def.get("full_h", false) and top_level and wall_mode != WallMode.UP and not _cut_disabled():
			hh = CUT_H # paredes abaixadas: a coluna do andar ativo abaixa junto (senão tampa a visão)
		xf.basis = xf.basis * Basis.from_scale(Vector3(1, hh / BuildData.LEVEL_H, 1))
	return xf


# ---------- Animação ao colocar ----------

## O móvel `o` (que já está nos dados) cai no lugar com um quique.
func pop(o: Dictionary) -> void:
	if transparent or not is_processing() or _object_hidden(o):
		return
	var lamps := _lamps.duplicate() # as listas são as da montagem: devolve as luzes depois
	_clear_lists()
	_add_parts(o["type"], Transform3D.IDENTITY, Models.hung(o["type"], Models.parts_tint(o["type"], int(o.get("var", 0)), o.get("tint", {})), _drop_of(o)), BuildData.extra_of(o))
	var node := Node3D.new()
	for pair in [[_opaque, "opaque"], [_soft, "soft"], [_glass, "glass"], [_glow, "glow"], [_water, "water"], [_water_glass, "water_glass"]]:
		if not pair[0].is_empty():
			node.add_child(_make_multimesh(pair[0], pair[1]))
	for k in _glow_tint:
		node.add_child(_make_multimesh(_glow_tint[k], "glow:" + k))
	_clear_lists()
	_lamps.append_array(lamps)
	add_child(node)
	var xf := _stretched_xf(o, true)
	xf.origin.y += _level_y()
	_pops.append({"o": o, "node": node, "xf": xf, "t": 0.0})
	_animate_pops(0.0)
	mark_dirty()


func _animate_pops(dt: float) -> void:
	for i in range(_pops.size() - 1, -1, -1):
		var p: Dictionary = _pops[i]
		p["t"] += dt
		var k: float = p["t"] / POP_TIME
		if k >= 1.0 or not data.objects.any(func(o): return is_same(o, p["o"])): # terminou, ou saiu da casa
			p["node"].queue_free()
			_pops.remove_at(i)
			mark_dirty()
			continue
		var q := k - 1.0
		var ease_k := 1.0 + 2.7 * q * q * q + 1.7 * q * q # passa um pouco do ponto e volta
		var squash := lerpf(0.55, 1.0, ease_k)
		var wide := lerpf(1.18, 1.0, ease_k)
		var xf: Transform3D = p["xf"]
		var up := Vector3.UP * 0.35 * maxf(1.0 - ease_k, 0.0)
		if Catalog.mount(p["o"]["type"]) in ["wall", "ceiling"]: # quadro e luminária não caem: só crescem
			up = Vector3.ZERO
			wide = squash
		p["node"].transform = Transform3D(xf.basis * Basis.from_scale(Vector3(wide, squash, wide)), xf.origin + up)


# ---------- Estações ----------

## Troca a estação e o tempo. Só a estação refaz o desenho (muda as cores de tudo lá fora).
func set_climate(new_season: String, new_weather: String) -> void:
	if new_season != season:
		season = new_season
		for k in _mats.keys():
			if k.begins_with("ground/"):
				_mats.erase(k)
		for k in _sections:
			_free_section(_sections[k])
		_sections.clear()
		_layouts.clear()
		var framed := _framed
		reset_scenery()
		_framed = framed # a câmera fica onde está
	if new_weather != weather:
		weather = new_weather
		_build_falling()
	set_time(time_of_day)


## Folha na estação: no outono e na primavera cada pé tem a sua cor.
func _leaf(c: Color, at: Vector3, type := "") -> Color:
	if season == "verao" or transparent or not SurfaceTex.is_leaf(c):
		return c
	var h := absi(int(at.x * 8.0) * 73 + int(at.z * 8.0) * 151)
	match season:
		"outono":
			if type in Catalog.TROPICAL:
				return c
			return SurfaceTex.autumn_leaf(at.x, at.z) * clampf(c.v * 1.45, 0.75, 1.1)
		"primavera":
			if type in ["arvore", "macieira", "jabuticabeira"] and h % 3 == 0:
				return Color(["f0a9c4", "f6d3e0"][h % 2]).darkened(clampf(0.6 - c.v, 0.0, 0.3))
			return c.lerp(Color("86cf57"), 0.3)
		"inverno":
			return c.lerp(Color("e6ecf2"), 0.7)
	return c


## Cores do bairro: grama e copas mudam; no inverno os telhados ganham neve. Portas e carros não.
func _season_scenery(c: Color) -> Color:
	var hex := c.to_html(false)
	if hex in Scenery.ROOF_COLORS:
		return c.lerp(Color("e6ecf2"), 0.75) if season == "inverno" else c
	if hex in Scenery.DOOR_COLORS or hex in Scenery.CAR_COLORS or hex in Scenery.WALL_COLORS:
		return c
	return SurfaceTex.season_grass(c, season)


# ---------- Chuva e neve ----------

## As gotas são uma nuvem de caixinhas que o shader faz cair em volta da câmera; o processador
## não move nenhuma. `cover` marca onde é dentro de casa: ali não cai nada.
const FALL_SHADER := """
shader_type spatial;
render_mode unshaded, skip_vertex_transform, shadows_disabled, cull_disabled, fog_disabled;
uniform vec3 center;
uniform float span = 50.0;
uniform bool snow = false;
uniform vec4 col : source_color;
uniform sampler2D cover : filter_nearest, repeat_disable;
uniform vec2 lot = vec2(1.0);
varying float fade;
const float H = 24.0;
void vertex() {
	vec3 seed = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float speed = (snow ? 1.6 : 17.0) * (0.8 + 0.4 * fract(seed.x * 13.7));
	vec3 p;
	p.y = mod(seed.y * H - TIME * speed, H) - 1.0;
	vec2 drift = snow ? vec2(sin(TIME * 0.7 + seed.x * 40.0), cos(TIME * 0.6 + seed.z * 40.0)) * 0.6 : vec2(p.y * 0.07, 0.0);
	p.xz = center.xz - span * 0.5 + mod(seed.xz * span - center.xz, vec2(span)) + drift;
	float s = clamp(span / 45.0, 0.6, 2.2);
	vec3 size = snow ? vec3(0.075) * s : vec3(0.022 * s, 0.6, 0.022 * s);
	vec2 q = p.xz / lot;
	if (q.x >= 0.0 && q.y >= 0.0 && q.x < 1.0 && q.y < 1.0 && texture(cover, q).r > 0.5) {
		size = vec3(0.0);
	}
	VERTEX = (VIEW_MATRIX * vec4(p + VERTEX * size, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	fade = smoothstep(1.0, 5.0, -VERTEX.z);
}
void fragment() {
	ALBEDO = col.rgb;
	ALPHA = col.a * fade;
}
"""


func _build_falling() -> void:
	if _falling != null:
		_falling.queue_free()
		_falling = null
	if transparent or not weather in ["chuva", "neve"]:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _unit_box()
	mm.instance_count = 1800 if weather == "chuva" else 1500
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	_falling = MultiMeshInstance3D.new()
	_falling.multimesh = mm
	_falling.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0) # quem põe no lugar é o shader
	_falling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = FALL_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("snow", weather == "neve")
	_falling.material_override = m
	add_child(_falling)
	_cover_key = 0
	_place_falling()
	if data != null:
		_update_cover()


func _place_falling() -> void:
	var m := _falling.material_override as ShaderMaterial
	m.set_shader_parameter("center", target)
	m.set_shader_parameter("span", clampf(dist * 1.9, 24.0, 110.0))


## Onde é dentro de casa (em qualquer andar à mostra): não chove na sala quando o telhado está escondido.
func _update_cover() -> void:
	var top := BuildData.MAX_LEVEL if all_levels else data.level
	var key := [data.cols, data.rows, top]
	for lv in range(0, top + 1):
		var d := data.level_data(lv)
		key.append([d["hwalls"], d["vwalls"], d.get("dwalls", []), d.get("awalls", [])])
	if hash(key) == _cover_key:
		return
	_cover_key = hash(key)
	var img := Image.create(data.cols, data.rows, false, Image.FORMAT_L8)
	for lv in range(0, top + 1):
		var prev := data.use_level(lv)
		for c in inside_cells():
			img.set_pixel(c.x, c.y, Color.WHITE)
		data.use_level(prev)
	var m := _falling.material_override as ShaderMaterial
	m.set_shader_parameter("cover", ImageTexture.create_from_image(img))
	m.set_shader_parameter("lot", Vector2(data.cols, data.rows))


## Onde a névoa de distância começa e termina. Nos cenários com serras ela vai mais longe: as
## serras já fecham o horizonte, e a névoa só clareia as camadas de trás.
func _fog_range() -> void:
	var far := _scen_ridges
	env.fog_depth_begin = dist + (150.0 if far else 60.0)
	env.fog_depth_end = dist + (520.0 if far else 290.0)


## Luz própria do cenário aberto (ver Scenarios.light); vazio no bairro e nas miniaturas.
func _scen_light() -> Dictionary:
	if data == null or not surroundings or transparent:
		return {}
	return Scenarios.light(data.scenario)


## O tempo por cima da hora do dia: céu cinza, sol fraco, neblina.
func _apply_weather(day: float) -> void:
	var gray: float = {"nublado": 0.8, "chuva": 1.0, "neve": 0.75, "neblina": 0.85}.get(weather, 0.0)
	# névoa: com chuva, neve e neblina ela fecha tudo; nos outros dias é só a de distância,
	# que apaga o fim do mundo (mata e morros somem no azul do céu)
	var thick: bool = weather in ["chuva", "neve", "neblina"]
	env.fog_enabled = surroundings
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL if thick else Environment.FOG_MODE_DEPTH
	_fog_range()
	env.fog_depth_curve = 1.6
	light.shadow_opacity = 0.85 - gray * 0.5
	if gray > 0.0:
		var lum := lerpf(0.05, 0.56 if weather == "chuva" else 0.72, day)
		env.background_color = env.background_color.lerp(Color(lum * 0.94, lum * 0.98, lum * 1.05), gray)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.72, 0.78, 0.88), gray * 0.6 * day)
		env.ambient_light_energy *= 1.0 + 0.1 * gray * day
		light.light_energy *= 1.0 - 0.6 * gray
		moon.light_energy *= 1.0 - 0.5 * gray
		_sun_disk.visible = _sun_disk.visible and gray < 0.5
		_moon_disk.visible = _moon_disk.visible and gray < 0.5
		_stars.visible = _stars.visible and gray < 0.5
		if _cloud_mat != null:
			_cloud_mat.albedo_color = _cloud_mat.albedo_color.lerp(Color(lum * 0.85, lum * 0.89, lum * 0.97), gray)
			_cloud_mat.emission = _cloud_mat.albedo_color
	env.fog_light_color = env.background_color
	var sl := _scen_light()
	if sl.has("fog") and not thick: # névoa de distância na cor do cenário (pêssego no outono)
		env.fog_light_color = env.background_color.lerp(Color(sl["fog"]), 0.55 * day) # meio céu, meio pêssego
		env.ambient_light_color = env.ambient_light_color.lerp(Color(sl["fog"]), day * 0.2)
	if sl.has("shadow") and not thick: # sombras azuladas: contraste de tarde de sol
		env.ambient_light_color = env.ambient_light_color.lerp(Color(sl["shadow"]), day * 0.55)
		light.light_energy *= 1.0 + 0.12 * day
	env.fog_sky_affect = 0.2 if sl.has("fog") and not thick else 1.0 # céu fica azul; só a terra some no pêssego
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = {"neblina": 0.016, "neve": 0.005, "chuva": 0.004}.get(weather, 1.0)
	if _falling != null:
		var b := lerpf(0.35, 1.0, day)
		(_falling.material_override as ShaderMaterial).set_shader_parameter("col",
			Color(b, b, b, 0.95) if weather == "neve" else Color(0.75 * b, 0.84 * b, 0.95 * b, 0.42))


func _build_objects(list: Array) -> void:
	for it in list:
		_add_parts(it[0], it[2], Models.hung(it[0], Models.parts_tint(it[0], it[1], it[3].get("tint", {})), it[4]), it[3])


## Peças de um móvel; se ele for uma luz, a peça que acende vai para o grupo "glow"
## e a posição dela vira uma lâmpada.
func _add_parts(type: String, xf: Transform3D, parts: Array, extra := {}) -> void:
	var li: Dictionary = Catalog.OBJECTS[type].get("light", {}) if Catalog.OBJECTS.has(type) else {}
	var gi: int = li.get("part", -1)
	var power: float = extra.get("le", 1.0)
	var tinted: bool = extra.has("lc") or extra.has("le")
	var leafy := season != "verao" and type in Catalog.SEASON_PLANTS
	for i in parts.size():
		var part: Array = parts[i]
		if (i == gi) if Models.mesh_of(part) == null else part[3] == "lamp":
			var lit := Color(extra.get("lc", li.get("color", "ffd29a")))
			var item := _item(xf, part, part[2].lerp(lit, 0.55) if extra.has("lc") else part[2])
			if power <= 0.0: # apagada: uma peça comum
				item[1] = (item[1] as Color).darkened(0.25)
				_opaque.append(item)
				continue
			if tinted:
				var gk := "%s:%.1f" % [lit.to_html(false), power]
				if not _glow_tint.has(gk):
					_glow_tint[gk] = []
				_glow_tint[gk].append(item)
			else:
				_glow.append(item)
			_lamps.append([xf * part[0], lit, float(li.get("range", 4.5)) * (1.15 if power > 1.0 else 1.0), float(li.get("energy", 1.0)) * power])
		elif Models.mesh_of(part) != null:
			var to: Array = {"water": _water, "water_glass": _water_glass}.get(part[3], _glass if part[2].a < 1.0 else _opaque)
			if part[3] == "glow": # luzinha: acende na própria cor
				to = _glow_tint.get_or_add("%s:1.0" % part[2].to_html(false), [])
			to.append(_item(xf, part, _leaf(part[2], xf.origin, type) if leafy else part[2]))
		elif part.size() > 3 and part[3] == "glow": # neon e painéis de luz: acendem à noite
			_glow.append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
		elif part.size() > 3: # água animada ("water" opaca, "water_glass" transparente)
			(_water if part[3] == "water" else _water_glass).append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
		elif part[2].a < 1.0: # cor transparente: vidro
			_glass.append([xf * Transform3D(Basis.from_scale(part[1]), part[0]), part[2]])
		else:
			# detalhe fininho não tem quina que apareça: fica na caixa simples, que é mais leve
			(_soft if part[1][part[1].min_axis_index()] > 0.035 else _opaque).append(_item(xf, part, _leaf(part[2], xf.origin, type) if leafy else part[2]))


## Onde o móvel fica no 3D: centro da caixa, na altura certa (chão, tampo ou parede),
## girado; itens de parede encostam na face da parede.
func object_xf(type: String, pos: Vector2i, rot: int, dy := 0.0) -> Transform3D:
	var rect := BuildData.object_rect(type, pos, rot)
	var c2 := (Vector2(rect.position) + Vector2(rect.size) / 2.0) / BuildData.SUB
	# a rotação dos dados é no sentido horário visto de cima; no 3D isso é -ângulo em torno de Y
	var basis := Basis(Vector3.UP, -deg_to_rad(rot))
	var origin := Vector3(c2.x, data.elevation_for(type, pos, rot, dy), c2.y)
	if Catalog.mount(type) == "wall":
		var fix := BuildData.wall_nudge(type, pos, rot)
		origin += basis * Vector3(0, 0, WALL_T / 2.0) + Vector3(fix.x, 0, fix.y)
	return Transform3D(basis, origin)


# ---------- Cenário em volta (rua, casas, quintais, árvores) ----------
## O layout vem de Scenery (o mesmo que o trânsito usa); aqui só vira caixas 3D.

func _build_surroundings() -> void:
	if Scenarios.fixed(data.scenario):
		_build_scenario(ScenarioScenery.generate(data.scenario, data.cols, data.rows))
		return
	var sc := Scenery.generate(data.cols, data.rows)
	var rows_f := float(data.rows)
	var cx: float = sc["cx"]
	var big := 600.0
	# chão amplo, um pouco abaixo do terreno (não briga com ele e esconde a borda de "ilha").
	# É uma moldura em volta do lote, não uma placa por baixo dele: assim o porão aparece
	# pelo vão da escada (e quando você edita o porão).
	var cols_f := float(data.cols)
	var gx0 := cx - big / 2.0
	var gx1 := cx + big / 2.0
	var gz0 := rows_f / 2.0 - big / 2.0
	var gz1 := rows_f / 2.0 + big / 2.0
	_box(Vector3((gx0 + 0.0) / 2.0, -0.55, rows_f / 2.0), Vector3(0.0 - gx0, 1.0, big), Scenery.GRASS_OUT)        # à esquerda
	_box(Vector3((cols_f + gx1) / 2.0, -0.55, rows_f / 2.0), Vector3(gx1 - cols_f, 1.0, big), Scenery.GRASS_OUT)  # à direita
	_box(Vector3(cols_f / 2.0, -0.55, (gz0 + 0.0) / 2.0), Vector3(cols_f, 1.0, 0.0 - gz0), Scenery.GRASS_OUT)     # atrás
	_box(Vector3(cols_f / 2.0, -0.55, (rows_f + gz1) / 2.0), Vector3(cols_f, 1.0, gz1 - rows_f), Scenery.GRASS_OUT) # na frente
	var rw := Scenery.ROAD_W
	var sw := Scenery.SIDEWALK_W
	var hz: Array = sc["hroads"]
	var vx: Array = sc["vroads"]
	# ruas: atravessam o bairro e seguem pela mata até sumir na névoa, antes dos morros
	var town: Rect2 = sc["town"]
	var reach := Scenery.WOODS_W + 25.0
	var tc := town.get_center()
	for z0 in hz:
		_box(Vector3(tc.x, 0.0, z0 + rw / 2.0), Vector3(town.size.x + reach * 2.0, 0.1, rw), Scenery.ROAD_COL)
	for x0 in vx:
		_box(Vector3(x0 + rw / 2.0, 0.002, tc.y), Vector3(rw, 0.1, town.size.y + reach * 2.0), Scenery.ROAD_COL)
	var x := town.position.x - reach
	while x < town.end.x + reach: # faixas tracejadas (interrompidas nos cruzamentos)
		var free := true
		for x0 in vx:
			if x > x0 - 0.8 and x < x0 + rw + 0.8:
				free = false
		if free:
			for z0 in hz:
				_box(Vector3(x, 0.055, z0 + rw / 2.0), Vector3(1.2, 0.01, 0.14), Scenery.LINE_COL)
		x += 2.6
	var z := town.position.y - reach
	while z < town.end.y + reach:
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


## Plantas do entorno que balançam com o vento.
const SWAY_TYPES := ["arvore", "pinheiro", "macieira", "arbusto", "capim", "samambaia", "juncos", "flores_campo"]


## Entorno de um cenário pronto (ScenarioScenery): chão em volta, manchas, água e itens.
func _build_scenario(g: Dictionary) -> void:
	var cols_f := float(data.cols)
	var rows_f := float(data.rows)
	var big := 700.0
	var gc: Color = g["ground"]
	# moldura de chão em volta do lote (não por baixo dele), como no bairro; com relevo, a moldura
	# fica em volta da área do relevo, e o relevo (_relief_mesh) cobre o resto
	var hole := Rect2(0, 0, cols_f, rows_f)
	var rf: Dictionary = g["relief"]
	if not rf.is_empty():
		hole = Rect2(rf["origin"], Vector2(rf["nx"] - 1, rf["nz"] - 1))
	var hx := hole.position.x
	var hz := hole.position.y
	var hw := hole.size.x
	var hd := hole.size.y
	_box(Vector3(hx - big / 4.0, -0.55, hz + hd / 2.0), Vector3(big / 2.0, 1.0, big), gc)
	_box(Vector3(hx + hw + big / 4.0, -0.55, hz + hd / 2.0), Vector3(big / 2.0, 1.0, big), gc)
	_box(Vector3(hx + hw / 2.0, -0.55, hz - big / 4.0), Vector3(hw, 1.0, big / 2.0), gc)
	_box(Vector3(hx + hw / 2.0, -0.55, hz + hd + big / 4.0), Vector3(hw, 1.0, big / 2.0), gc)
	for pt in g["patches"]:
		var sz: Vector2 = pt["size"]
		var item := [Transform3D(Basis(Vector3.UP, pt["yaw"]) * Basis.from_scale(Vector3(sz.x, 0.1, sz.y)), Vector3(pt["pos"].x, pt["y"], pt["pos"].y)), pt["color"]]
		if pt.has("tex"): # chão com desenho (paralelepípedo, pedra portuguesa, cimento...)
			_tex_list("tex:" + pt["tex"]).append(item)
		else:
			_opaque.append(item)
	for w in g["water"]:
		var sz: Vector2 = w["size"]
		_water.append([Transform3D(Basis(Vector3.UP, w["yaw"]) * Basis.from_scale(Vector3(sz.x, 0.06, sz.y)), Vector3(w["pos"].x, w["y"], w["pos"].y)), w["color"]])
	for d in g["decor"]:
		var y: float = d["y"] if d.get("abs", false) else d["y"] + ScenarioScenery.height_at(g, d["pos"])
		var swaying: bool = d["type"] in SWAY_TYPES and not d.get("abs", false) # as das serras estão longe demais
		if d.has("color"): # carro do cenário: cor de cenário, retrovisores, lanternas e farol
			_scen_car(d, Vector3(d["pos"].x, y, d["pos"].y))
			continue
		var mark := _opaque.size()
		_decor(d["type"], Vector3(d["pos"].x, y, d["pos"].y), d["yaw"], d["scale"], d.get("tilt", Vector2.ZERO))
		if swaying: # peças com malha própria vão para o grupo que balança (com o pé da planta)
			var tail: Array = _opaque.slice(mark)
			_opaque.resize(mark)
			for it in tail:
				if it.size() > 2:
					_sway.append(it + [Vector3(d["pos"].x, y, d["pos"].y)])
				else:
					_opaque.append(it)
	_smoke.append_array(g["smoke"])
	for w in g["glows"]: # janelas acesas: vidro escuro de dia, luz quente quando escurece
		var at: Vector3 = w["pos"]
		_glow.append([Transform3D(Basis(Vector3.UP, w["yaw"]) * Basis.from_scale(w["size"]), at), Color("2b3a4a")])
		_lamps.append([w["light"], Color("ffc070"), 4.5, 0.9])
	for lp in g["lamps"]:
		_lamps.append([lp + Vector3(0.0, ScenarioScenery.height_at(g, Vector2(lp.x, lp.z)), 0.0), Color("ffd9a0"), 7.0, 1.3])
	for w in g["walls"]:
		_scen_wall(w)
	for pr in g["props"]:
		_scen_prop(pr)
	# prédios. Os vizinhos colados no lote ("cut") têm os andares de cima à parte, que ficam
	# translúcidos aos poucos quando a câmera vai para o lado deles (não tampam o terreno)
	for t in g["towers"]:
		var cut: Vector2 = t["cut"]
		var r: Rect2 = t["rect"]
		var top: float = t["floors"] * t["fh"] + (3.5 if t["roof"] == "tile" else 1.0)
		if cut == Vector2.ZERO:
			_tower_lifted(t)
			continue
		_tower(t, 0, 1)
		var mo := _opaque.size()
		var mg := _glow.size()
		var mt := {}
		for tk in _tex:
			mt[tk] = _tex[tk].size()
		_tower(t, 1, t["floors"])
		var tex_part := {}
		for tk in _tex:
			var from: int = mt.get(tk, 0)
			tex_part[tk] = _tex[tk].slice(from)
			_tex[tk].resize(from)
		_cut_pending.append({"n": cut, "rect": r, "top": top, "opaque": _opaque.slice(mo), "glow": _glow.slice(mg), "tex": tex_part})
		_opaque.resize(mo)
		_glow.resize(mg)


## Manchas no chão dos cenários (folhas caídas, musgo, terra batida e folhinhas soltas): polígonos
## chatos de borda irregular, todos numa malha só. mix = quanto da cor entra sobre o chão; soft =
## três camadas, mais fraca na borda e forte no meio (a mancha "esfuma" no chão).
## shade = sombras de contato: cor escura translúcida (alpha) por cima do que já está no chão.
func _blots_mesh(blots: Array, ground: Color, shade := false) -> MeshInstance3D:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for i in blots.size():
		var b: Dictionary = blots[i]
		var sides: int = b.get("sides", 16)
		var layers: Array = [[1.0, 0.4, 0.0], [0.74, 0.7, 0.0012], [0.46, 1.0, 0.0024]] if b.get("soft", false) else [[1.0, 1.0, 0.0]]
		for ly in layers:
			var r: Vector2 = b["r"] * float(ly[0])
			var ctr := Vector3(b["pos"].x, b["y"] + ly[2], b["pos"].y)
			var ring: Array = []
			for k in sides:
				var a := TAU * k / sides
				var j := 1.0 if sides < 6 else 0.84 + 0.14 * sin(a * 2.0 + i * 1.7 + ly[0] * 3.0) + 0.08 * sin(a * 3.0 + i * 0.9)
				ring.append(ctr + Vector3(cos(a) * r.x * j, 0.0, sin(a) * r.y * j).rotated(Vector3.UP, b["yaw"]))
			var col: Color = Color(b["color"], float(b["alpha"]) * float(ly[1])) if shade \
				else ground.lerp(b["color"], float(b.get("mix", 1.0)) * float(ly[1]))
			for k in sides:
				v.append_array([ctr, ring[k], ring[(k + 1) % sides]]) # face para cima
				c.append_array([col, col, col])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat: Material
	if _relief_tex != null: # com relevo, as manchas sobem com o chão no shader
		mat = _relief_material(BLOTS_SHADER_SHADE if shade else BLOTS_SHADER)
	else:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 1.0
		if shade:
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat = sm
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Elemento vivo de um cenário: partículas leves em volta do terreno.
func _live_fx(l: Dictionary) -> Node3D:
	var kind: String = l["kind"]
	if kind == "aves":
		return _circling_birds(l)
	if kind == "varal":
		return _clothesline(l)
	if kind == "pombos":
		return _pigeons(l)
	var cfg: Dictionary = {
		"folhas": {"n": 46, "life": 9.0, "size": Vector2(0.17, 0.22), "grav": -0.35, "vel": 0.5, "cols": ["d98a32", "c65a2e", "dcae3c", "a8592d"], "glow": false, "alpha": false},
		"petalas": {"n": 70, "life": 8.0, "size": Vector2(0.12, 0.09), "grav": -0.25, "vel": 0.6, "cols": ["f8bbd0", "f4a6c0", "ffffff"], "glow": false, "alpha": false},
		"vagalumes": {"n": 60, "life": 7.0, "size": Vector2(0.07, 0.07), "grav": 0.0, "vel": 0.25, "cols": ["fff3a0", "ffe27a"], "glow": true, "alpha": false},
		"borboletas": {"n": 10, "life": 7.0, "size": Vector2(0.3, 0.22), "grav": 0.0, "vel": 0.45, "cols": ["fff6d8", "f4c430", "e8873a", "ffffff"], "glow": false, "alpha": false},
		"vapor": {"n": 40, "life": 5.0, "size": Vector2(1.2, 1.2), "grav": 0.25, "vel": 0.15, "cols": ["ffffff"], "glow": false, "alpha": true},
	}.get(kind, {})
	if cfg.is_empty():
		return null
	var p := CPUParticles3D.new()
	p.amount = cfg["n"]
	p.lifetime = cfg["life"]
	p.preprocess = cfg["life"]
	p.position = l["pos"]
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = l["size"] / 2.0
	p.direction = Vector3(0.4, -0.2, 0.2)
	p.spread = 180.0
	p.initial_velocity_min = cfg["vel"] * 0.4
	p.initial_velocity_max = cfg["vel"]
	p.gravity = Vector3(0.15, cfg["grav"], 0.05)
	p.angular_velocity_min = -90.0
	p.angular_velocity_max = 90.0
	p.angle_max = 360.0
	var grad := Gradient.new()
	grad.remove_point(1)
	grad.set_color(0, Color(cfg["cols"][0]))
	for i in range(1, cfg["cols"].size()):
		grad.add_point(float(i) / (cfg["cols"].size() - 1), Color(cfg["cols"][i]))
	p.color_initial_ramp = grad
	if cfg["alpha"]: # vapor: aparece, cresce e some
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0.0))
		fade.set_color(1, Color(1, 1, 1, 0.0))
		fade.add_point(0.25, Color(1, 1, 1, 0.35))
		p.color_ramp = fade
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.4))
		grow.add_point(Vector2(1, 1.6))
		p.scale_amount_curve = grow
	var quad := QuadMesh.new()
	quad.size = cfg["size"]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if cfg["glow"] or cfg["alpha"] else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if cfg["alpha"]:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if kind == "borboletas": # vagam devagar perto do chão, batendo as asas
		p.gravity = Vector3.ZERO
		p.damping_min = 0.0
		p.damping_max = 0.1
		p.angular_velocity_min = -30.0
		p.angular_velocity_max = 30.0
	if kind in ["folhas", "borboletas"]: # folha que vira no ar / asas que batem (o shader achata e desachata a largura)
		p.scale_amount_min = 0.6 if kind == "folhas" else 0.85
		p.scale_amount_max = 1.4 if kind == "folhas" else 1.15
		var sm := ShaderMaterial.new()
		sm.shader = _leaf_fall_shader()
		sm.set_shader_parameter("speed", 1.0 if kind == "folhas" else 7.0)
		var leaf := _leaf_mesh(cfg["size"]) if kind == "folhas" else _butterfly_mesh(cfg["size"])
		leaf.surface_set_material(0, sm)
		p.mesh = leaf
	elif cfg["glow"]:
		var sphere := SphereMesh.new()
		sphere.radius = cfg["size"].x
		sphere.height = cfg["size"].x * 2.0
		sphere.radial_segments = 6
		sphere.rings = 3
		sphere.material = mat
		p.mesh = sphere
	else:
		quad.material = mat
		p.mesh = quad
	return p


## Folha chata em gota (ponta em cima, base embaixo), plano XY, para as partículas.
static func _leaf_mesh(size: Vector2) -> ArrayMesh:
	var w := size.x * 0.5
	var h := size.y * 0.75
	var ring := [Vector3(0, h, 0), Vector3(w * 0.75, h * 0.35, 0), Vector3(w, -h * 0.15, 0), Vector3(w * 0.55, -h * 0.65, 0),
		Vector3(0, -h, 0), Vector3(-w * 0.55, -h * 0.65, 0), Vector3(-w, -h * 0.15, 0), Vector3(-w * 0.75, h * 0.35, 0)]
	var v := PackedVector3Array()
	for k in ring.size():
		v.append_array([Vector3(0, -h * 0.1, 0), ring[k], ring[(k + 1) % ring.size()]])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3(0, 0, 1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Borboleta: duas asas (cada uma um losango) abertas no plano XY, para as partículas.
static func _butterfly_mesh(size: Vector2) -> ArrayMesh:
	var w := size.x * 0.5
	var h := size.y * 0.5
	var v := PackedVector3Array()
	for sx in [-1.0, 1.0]:
		var a := Vector3(0, h * 0.2, 0)
		var b := Vector3(sx * w, h, 0)
		var c := Vector3(sx * w * 0.9, -h * 0.2, 0)
		var d := Vector3(sx * w * 0.5, -h, 0)
		var e := Vector3(0, -h * 0.4, 0)
		v.append_array([a, b, c, a, c, e, e, c, d])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3(0, 0, 1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Revoada (além dos bandos que atravessam o céu): uns pássaros dando voltas lá no alto, cada um num raio e numa altura, batendo as asas
## de vez em quando e planando no resto. O nó gira inteiro (ver _process).
func _circling_birds(l: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = l["pos"]
	root.set_meta("speed", 0.16)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float phase = 0.0;
void vertex() {
	float flap = sin(TIME * 9.0 + phase) * smoothstep(0.1, 0.5, sin(TIME * 0.6 + phase));
	VERTEX.y += abs(VERTEX.x) * (flap * 0.9 + 0.15);
}
void fragment() {
	ALBEDO = vec3(0.17, 0.15, 0.14);
	ROUGHNESS = 1.0;
}
"""
	var v := PackedVector3Array([Vector3(0, 0, -0.22), Vector3(-0.55, 0, 0.05), Vector3(0, 0, 0.12),
		Vector3(0, 0, -0.22), Vector3(0, 0, 0.12), Vector3(0.55, 0, 0.05),
		Vector3(0, 0, 0.1), Vector3(-0.1, 0, 0.32), Vector3(0.1, 0, 0.32)]) # asas e rabo; frente em -z
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var nn := PackedVector3Array()
	nn.resize(v.size())
	nn.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = nn
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in int(l.get("n", 4)):
		var b := MeshInstance3D.new()
		b.mesh = mesh
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("phase", rng.randf() * TAU)
		b.material_override = m
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a: float = TAU * k / float(l.get("n", 4)) + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(9.0, 14.0)
		b.position = Vector3(cos(a) * r, rng.randf_range(-1.5, 1.5), sin(a) * r)
		b.rotation.y = -a # de lado para o centro: voa na tangente do círculo
		b.rotation.z = 0.25 # inclinado para dentro da curva
		root.add_child(b)
	return root


## Partícula de folha: sempre de frente para a câmera (como o billboard da Godot), girando no
## plano dela pelo ângulo da partícula, e virando (largura vai e volta) cada uma no seu ritmo.
static func _leaf_fall_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float speed = 1.0;
varying float flip;
void vertex() {
	float ph = float(INSTANCE_ID) * 2.39;
	flip = cos(TIME * speed * (1.6 + fract(ph) * 1.4) + ph);
	VERTEX.x *= max(abs(flip), 0.15);
	mat4 w = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x;
	w = w * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * w * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	ALBEDO = COLOR.rgb * (0.82 + 0.18 * abs(flip)); // de lado ela escurece um pouco
	ROUGHNESS = 1.0;
}
"""
	return sh


func _decor(type: String, pos: Vector3, yaw: float, scale: float, tilt := Vector2.ZERO) -> void:
	var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
	if tilt != Vector2.ZERO: # inclinação leve (árvores da mata)
		b = Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y)) * b
	var xf := Transform3D(b, pos)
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
				_opaque.append(_item(cxf, part, part[2])) # caixa ou malha do modelo
	if h.get("pad_car", false) and lw / 2.0 - absf(hp.x) - w / 2.0 > 3.2: # carro na entrada, ao lado da casa (se couber)
		var px: float = hp.x + (w / 2.0 + 1.7) * (1.0 if hp.x <= 0.0 else -1.0)
		px = clampf(px, -lw / 2.0 + 1.6, lw / 2.0 - 1.6)
		_lb(xf, px, 0.0, front - 2.6, 2.8, 0.04, 5.2, Color("bdb9b1"))
		gaps.append([px, 3.0])
		var pxf := xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.9), Vector3(px, 0.02, front - 2.4))
		for part in Models.parts_colored(h.get("car_model", "carro"), Color(Scenery.CAR_COLORS[int(h["lit"]) % Scenery.CAR_COLORS.size()]).to_html(false)):
			_opaque.append(_item(pxf, part, part[2]))
	_fence(xf, h, gaps)
	_house_body(xf * Transform3D(Basis.IDENTITY, Vector3(hp.x, 0, hp.y)), h)
	# quintal de trás
	var pool: Vector2 = h["pool"]
	if pool != Vector2.INF:
		_lb(xf, pool.x, 0.0, pool.y, 4.2, 0.1, 2.4, Color("e3e6e8"))
		_water.append([xf * Transform3D(Basis.from_scale(Vector3(3.6, 0.06, 1.8)), Vector3(pool.x, 0.04, pool.y)), Color("4fb3e8")])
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
	if style == "loja":
		_shop_body(xf, hd)
		return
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


## Padaria ou café da esquina: platibanda, vitrine acesa, toldo listrado, letreiro e mesinhas.
func _shop_body(xf: Transform3D, hd: Dictionary) -> void:
	var w: float = hd["w"]
	var d: float = hd["d"]
	var cafe: bool = hd.get("shop", "") == "cafe"
	var wall := Color("f1e4c8") if not cafe else Color("e6c9a8")
	var accent := Color("c0504d") if not cafe else Color("3d6b4a")
	var h := 3.4
	var f := d / 2.0
	_lb(xf, 0, h / 2.0, 0, w, h, d, wall)
	_lb(xf, 0, 0.15, 0, w + 0.12, 0.3, d + 0.12, wall.darkened(0.25))
	_lb(xf, 0, h + 0.25, 0, w + 0.2, 0.5, d + 0.2, wall.darkened(0.08))     # platibanda
	_lb(xf, 0, h - 0.05, f + 0.05, w + 0.1, 0.12, 0.1, accent.darkened(0.2))
	_lb(xf, w * 0.18, 1.35, f + 0.03, w * 0.5, 1.9, 0.06, Color("2b2b2e"))   # vitrine
	_lb(xf, w * 0.18, 1.35, f + 0.06, w * 0.5 - 0.15, 1.75, 0.04, Color("ffe3a8"), true)
	_lb(xf, -w * 0.3, 1.1, f + 0.04, 1.0, 2.2, 0.06, Color("6b4a2b"))         # porta
	_lb(xf, -w * 0.3, 1.25, f + 0.08, 0.6, 1.0, 0.03, Color("ffe3a8"), true)
	for k in 8: # toldo listrado, inclinado
		var sx := -w / 2.0 + w * (k + 0.5) / 8.0
		var c := accent if k % 2 == 0 else Color("f4f1ea")
		var axf := xf * Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(sx, 2.75, f + 0.55))
		_lb(axf, 0, 0, 0, w / 8.0, 0.05, 1.2, c)
	_lb(xf, 0, 2.38, f + 1.08, w, 0.18, 0.04, accent)
	_lb(xf, 0, h + 0.2, f + 0.17, w * 0.55, 0.45, 0.06, accent)              # letreiro
	_lb(xf, 0, h + 0.2, f + 0.21, w * 0.45, 0.22, 0.03, Color("fff3c4"), true)
	for k in 2: # mesinhas na calçadinha
		var tx := w * 0.05 + k * 1.6
		_decor("mesa_bistro", xf * Vector3(tx, 0.0, f + 1.6), hd["yaw"], 1.0)


## Morros baixos em volta (low-poly, facetados), na cor da grama da estação.
# ---------- Relevo dos cenários ----------

## Altura do relevo lida da textura (filtro linear = a mesma conta de ScenarioScenery.height_at).
const RELIEF_GLSL := """
uniform sampler2D relief : filter_linear, repeat_disable;
uniform vec4 area; // origem x, z; tamanho x, z (tiles)
uniform vec2 texels;
float relief_h(vec2 p) {
	vec2 uv = ((p - area.xy) + 0.5) / texels;
	if (any(lessThan(p, area.xy)) || any(greaterThan(p, area.xy + area.zw))) return 0.0;
	return textureLod(relief, uv, 0.0).r;
}
"""

const RELIEF_SHADER := """
shader_type spatial;
render_mode specular_disabled;
%s
uniform vec3 ground : source_color;
uniform vec3 bed : source_color;
uniform vec4 hole; // o terreno de construir (lá o relevo não desenha)
varying float h;
varying vec2 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	h = relief_h(wp);
	VERTEX.y += h;
	float dx = relief_h(wp + vec2(1.0, 0.0)) - relief_h(wp - vec2(1.0, 0.0));
	float dz = relief_h(wp + vec2(0.0, 1.0)) - relief_h(wp - vec2(0.0, 1.0));
	NORMAL = normalize(vec3(-dx, 2.0, -dz));
}
void fragment() {
	if (wp.x > hole.x && wp.y > hole.y && wp.x < hole.z && wp.y < hole.w) discard;
	// leito do riacho cor de terra molhada; topo das colinas um pouco mais claro
	ALBEDO = mix(ground * (1.0 + clamp(h, 0.0, 4.0) * 0.025), bed, smoothstep(-0.04, -0.3, h));
	ROUGHNESS = 1.0;
}
"""

const BLOTS_SHADER := """
shader_type spatial;
render_mode specular_disabled;
%s
void vertex() {
	VERTEX.y += relief_h((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""

const BLOTS_SHADER_SHADE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
%s
void vertex() {
	VERTEX.y += relief_h((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
"""


## As alturas do relevo numa textura de meio float (filtro linear funciona em toda placa GLES3).
func _relief_texture(r: Dictionary) -> ImageTexture:
	var img := Image.create_from_data(r["nx"], r["nz"], false, Image.FORMAT_RF, (r["h"] as PackedFloat32Array).to_byte_array())
	img.convert(Image.FORMAT_RH)
	_relief_area = Vector4(r["origin"].x, r["origin"].y, r["nx"] - 1, r["nz"] - 1)
	return ImageTexture.create_from_image(img)


func _relief_material(code: String) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = code % RELIEF_GLSL
	sm.set_shader_parameter("relief", _relief_tex)
	sm.set_shader_parameter("area", _relief_area)
	sm.set_shader_parameter("texels", Vector2(_relief_area.z + 1.0, _relief_area.w + 1.0))
	return sm


## Chão com relevo: um plano subdividido (1 vértice por tile) que o shader levanta; o terreno de
## construir fica de fora (discard), e a moldura plana de _build_scenario continua depois dele.
func _relief_mesh(r: Dictionary, ground: Color) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(r["nx"] - 1, r["nz"] - 1)
	pm.subdivide_width = r["nx"] - 2
	pm.subdivide_depth = r["nz"] - 2
	var mat := _relief_material(RELIEF_SHADER)
	mat.set_shader_parameter("ground", ground)
	mat.set_shader_parameter("bed", Color("6e5a40"))
	mat.set_shader_parameter("hole", Vector4(0.02, 0.02, data.cols - 0.02, data.rows - 0.02))
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(r["origin"].x + (r["nx"] - 1) / 2.0, -0.05, r["origin"].y + (r["nz"] - 1) / 2.0)
	mi.custom_aabb = AABB(Vector3(-pm.size.x / 2.0, -2.0, -pm.size.y / 2.0), Vector3(pm.size.x, 8.0, pm.size.y))
	return mi


## Serras dos cenários (ScenarioScenery.ridges): cada camada é um anel com encosta de dentro
## (a que a câmera vê, mais clara em cima), crista irregular e encosta de fora descendo.
func _ridges_mesh(ridges: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 180
	for r in ridges:
		var col: Color = r["color"]
		var rows: Array = [] # u: pé de dentro, meio, crista, pé de fora
		for k in n + 1:
			var a := TAU * k / n
			var crest := ScenarioScenery.ridge_point(r, a, 1.0)
			var outside := crest + Vector3(cos(a) * r["depth"] * 0.4, 0.0, sin(a) * r["depth"] * 0.4)
			outside.y = -1.5
			rows.append([ScenarioScenery.ridge_point(r, a, 0.0), ScenarioScenery.ridge_point(r, a, 0.55), crest, outside])
		var tones := [col.darkened(0.12), col, col.lightened(0.1), col.darkened(0.05)]
		var pal: Array = r.get("palette", [])
		for k in n:
			for j in 3:
				var a0: Vector3 = rows[k][j]
				var a1: Vector3 = rows[k + 1][j]
				var b0: Vector3 = rows[k][j + 1]
				var b1: Vector3 = rows[k + 1][j + 1]
				# encosta com mata: cada triângulo pega uma cor da paleta (retalhos de copas)
				for v in [[a0, j, k], [b0, j + 1, k], [a1, j, k + 1], [a1, j, k + 1], [b0, j + 1, k], [b1, j + 1, k + 1]]:
					st.set_color(tones[v[1]] if pal.is_empty() else _ridge_tone(pal, r["seed"], v[2], v[1]))
					st.add_vertex(v[0])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Cor de um ponto da encosta com mata: manchas largas que passam de uma cor da paleta para a
## outra ao longo da serra (coluna k), mais escuras no pé (linha j = 0).
static func _ridge_tone(pal: Array, seed: float, k: int, j: int) -> Color:
	var x := 0.5 + 0.3 * sin(k * 0.21 + seed) + 0.2 * sin(k * 0.53 + seed * 2.0 + j)
	var f := clampf(x, 0.0, 0.999) * (pal.size() - 1)
	var c := Color(pal[int(f)]).lerp(Color(pal[mini(int(f) + 1, pal.size() - 1)]), f - int(f))
	return c.darkened(0.12 if j == 0 else 0.0)


func _hills_mesh(hills: Array, color := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var base := SurfaceTex.season_grass(Scenery.GRASS_OUT if color.a == 0.0 else color, season)
	var rings := [[1.0, 0.0], [0.86, 0.3], [0.6, 0.66], [0.3, 0.9], [0.0, 1.0]]
	var sides := 10
	for hl in hills:
		var c := base.darkened(0.06 + hl["tone"] * 0.14) if season != "inverno" else base.lerp(Color("e8eef4"), 0.4 + hl["tone"] * 0.3)
		st.set_color(c)
		var sz: Vector3 = hl["size"]
		var b := Basis(Vector3.UP, hl["yaw"])
		var o := Vector3(hl["pos"].x, -1.5, hl["pos"].y)
		var pts: Array = []
		for ri in rings.size():
			var row: Array = []
			for k in sides:
				var a := TAU * k / sides
				var j := 1.0 + 0.18 * sin(a * 3.0 + hl["tone"] * 9.0) if ri < rings.size() - 1 else 1.0
				var r: float = rings[ri][0] * 0.5 * j
				row.append(o + b * Vector3(cos(a) * r * sz.x, rings[ri][1] * sz.y, sin(a) * r * sz.z))
			pts.append(row)
		for ri in rings.size() - 1:
			for k in sides:
				var k2 := (k + 1) % sides
				var a0: Vector3 = pts[ri][k]
				var a1: Vector3 = pts[ri][k2]
				var b0: Vector3 = pts[ri + 1][k]
				var b1: Vector3 = pts[ri + 1][k2]
				for v in [a0, a1, b0, a1, b1, b0]: # face para fora
					st.add_vertex(v)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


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
## Lê o estado de prévia (ToolPreview) e desenha com caixas translúcidas.

## Tira as prévias da ferramenta (usado no menu inicial).
func clear_cursor() -> void:
	if _cursor_geo != null:
		remove_child(_cursor_geo)
		_cursor_geo.queue_free()
		_cursor_geo = null


func update_cursor(gv: ToolPreview) -> void:
	WALL_H = BuildData.WALL_HEIGHTS[data.build_h] # fantasma da parede na altura escolhida
	if _cursor_geo != null:
		remove_child(_cursor_geo)
		_cursor_geo.queue_free()
		_cursor_geo = null
	var items: Array = []
	var acc := Color(1.0, 0.62, 0.22, 0.5) # mel: combina com a interface e aparece na grama
	var bad := Color(0.95, 0.25, 0.2, 0.5)
	var col := bad if gv.preview_bad else acc
	if gv.show_grid: # grade fininha sobre o terreno
		var line := Color(1, 1, 1, 0.28)
		for x in data.cols + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(0.03, 0.01, data.rows)), Vector3(x, 0.07 + gv.preview_lift, data.rows / 2.0)), line])
		for y in data.rows + 1:
			items.append([Transform3D(Basis.from_scale(Vector3(data.cols, 0.01, 0.03)), Vector3(data.cols / 2.0, 0.07 + gv.preview_lift, y)), line])
	# destaque do que a ferramenta vai pegar (móvel inteiro, parede, ou um lado da parede)
	var hcol := Color(gv.hover_color, 0.5)
	if gv.hover_object >= 0 and gv.hover_object < data.objects.size():
		var ob: Dictionary = data.objects[gv.hover_object]
		var oxf := object_xf(ob["type"], ob["pos"], ob["rot"], float(ob.get("dy", 0.0)))
		var hp := Models.parts_v(ob["type"], int(ob.get("var", 0)))
		for pi in hp.size():
			if not gv.hover_parts.is_empty() and not pi in gv.hover_parts:
				continue
			var part: Array = hp[pi]
			items.append(_item(oxf, part, hcol, 1.06, 0.02))
	if gv.hover_face.size() == 2 and data.get_wall_edge(gv.hover_face[0]) != "":
		var he: Vector3i = gv.hover_face[0]
		var bxf := _wall_xf(he)
		if gv.hover_face[1] < 0:
			items.append([bxf * Transform3D(Basis.from_scale(Vector3(1.02, 1.03, 1.3)) if he.z != 1 else Basis.from_scale(Vector3(1.3, 1.03, 1.02)), Vector3.ZERO), hcol])
		else:
			var sg := 1.0 if gv.hover_face[1] == 1 else -1.0
			var thin := Vector3(1.0, 1.0, 0.25) if he.z != 1 else Vector3(0.25, 1.0, 1.0)
			var off := Vector3(0, 0, sg * 0.65) if he.z != 1 else Vector3(sg * 0.65, 0, 0)
			items.append([bxf * Transform3D(Basis.from_scale(thin), off), Color(gv.hover_color, 0.7)])
	var hv := gv.hover_vertex
	if hv.x >= 0 and hv.x <= data.cols and hv.y >= 0 and hv.y <= data.rows:
		items.append([Transform3D(Basis.from_scale(Vector3(0.14, 0.5, 0.14)), Vector3(hv.x, 0.25, hv.y)), Color(0.25, 0.55, 1.0, 0.9)])
	if not gv.preview_cells.is_empty() or not gv.preview_tris.is_empty():
		for c in gv.preview_cells:
			items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), Vector3(c.x + 0.5, 0.09 + gv.preview_lift, c.y + 0.5)), col])
		for t in gv.preview_tris: # triângulo: um quadradinho girado no meio dele (aproximado)
			var ctr: Vector2 = Vector2(t.x, t.y) + [Vector2(0.5, 0.2), Vector2(0.8, 0.5), Vector2(0.5, 0.8), Vector2(0.2, 0.5)][t.z]
			items.append([Transform3D(Basis(Vector3.UP, PI / 4) * Basis.from_scale(Vector3(0.36, 0.04, 0.36)), Vector3(ctr.x, 0.09 + gv.preview_lift, ctr.y)), col])
	elif gv.preview_rect.size != Vector2i.ZERO:
		var r := gv.preview_rect
		items.append([Transform3D(Basis.from_scale(Vector3(r.size.x, 0.05, r.size.y)), Vector3(r.position.x + r.size.x / 2.0, 0.09 + gv.preview_lift, r.position.y + r.size.y / 2.0)), col])
	elif not gv.preview_edges.is_empty() or data.edge_in_bounds(gv.hover_edge):
		var edges: Array = gv.preview_edges if not gv.preview_edges.is_empty() else [gv.hover_edge]
		for e in edges:
			var ecol := bad if gv.preview_blocked.has(e) else col
			if BuildData.is_diagonal(e):
				var dx := diag_xf(e)
				items.append([dx * Transform3D(Basis.from_scale(Vector3(sqrt(2.0) + WALL_T, WALL_H, WALL_T + 0.04)), Vector3(0, WALL_H / 2.0, 0)), ecol])
				continue
			var horiz: bool = e.z == 0
			var ax := Vector3.RIGHT if horiz else Vector3.BACK
			items.append([Transform3D(Basis.from_scale(_sz(horiz, 1.0 + WALL_T, WALL_H, WALL_T + 0.04)), Vector3(e.x, 0, e.y) + ax * 0.5 + Vector3.UP * WALL_H / 2.0), ecol])
	elif gv.preview_type != "":
		var ok := data.can_place_object(gv.preview_type, gv.preview_pos, gv.preview_rot, gv.preview_dy)
		var xf := object_xf(gv.preview_type, gv.preview_pos, gv.preview_rot, BuildData.clamp_lift(gv.preview_type, gv.preview_dy))
		xf.origin.y += 0.02
		var drop := _drop_of({"type": gv.preview_type, "dy": BuildData.clamp_lift(gv.preview_type, gv.preview_dy)})
		if Catalog.mount(gv.preview_type) == "ceiling": # no chão, embaixo dela: ajuda a centralizar
			var fy := data.cell_lift(Vector2i(floori(xf.origin.x), floori(xf.origin.z))) + 0.08
			items.append([Transform3D(Basis.from_scale(Vector3(0.5, 0.02, 0.5)), Vector3(xf.origin.x, fy, xf.origin.z)), acc if ok else bad])
			items.append([Transform3D(Basis.from_scale(Vector3(0.025, maxf(xf.origin.y - fy, 0.01), 0.025)), Vector3(xf.origin.x, (xf.origin.y + fy) / 2.0, xf.origin.z)), Color(1, 1, 1, 0.45)])
		for part in Models.hung(gv.preview_type, Models.parts(gv.preview_type), drop): # "fantasma" do móvel, mel ou vermelho
			items.append(_item(xf, part, acc if ok else bad, 1.01))
	elif data.in_bounds(gv.hover) and gv.hover_object < 0 and gv.hover_face.is_empty():
		var hy := 0.08
		if gv.preview_lift > 0.0:
			hy += gv.preview_lift
		elif data.level == 0: # no relevo, a marca acompanha o chão
			hy += data.terrain_at(Vector2(gv.hover) + Vector2(0.5, 0.5)) - data.base_h
		items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), Vector3(gv.hover.x + 0.5, hy, gv.hover.y + 0.5)), acc])
	for c in gv.preview_strip:
		items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), Vector3(c.x + 0.5, data.cell_lift(c) + 0.09, c.y + 0.5)), Color(acc, 0.4)])
	for o in gv.selected: # móveis selecionados
		var sxf := object_xf(o["type"], o["pos"], o["rot"], float(o.get("dy", 0.0)))
		_ghost_parts(items, o["type"], int(o.get("var", 0)), sxf, Color(acc, 0.42), gv.selected.size() > 40, 1.05)
	for g in gv.preview_group: # vários móveis na mão
		_ghost_parts(items, g[0], g[1], g[2], acc if g[3] else bad, gv.preview_group.size() > 40, 1.01)
	if not gv.preview_kit.is_empty():
		_kit_ghost(items, gv, acc if gv.preview_kit_ok else bad)
	for h in gv.roof_handles: # bordas que dá para puxar (a que vai ser pega, mais forte)
		var ha: Vector3 = h[0]
		var hb: Vector3 = h[1]
		var along := hb - ha
		var thick := 0.16 if h[2] else 0.07
		var size := Vector3(along.length(), thick, thick) if absf(along.x) > absf(along.z) else Vector3(thick, thick, along.length())
		items.append([Transform3D(Basis.from_scale(size), (ha + hb) / 2.0 + Vector3.UP * (gv.preview_lift + 0.04)), Color(1.0, 0.75, 0.2, 0.95) if h[2] else Color(1, 1, 1, 0.75)])
	var ghost: MeshInstance3D = null
	if not gv.preview_roof.is_empty():
		var rb := RoofMesh.build(gv.preview_roof, data.roof_eaves(gv.preview_roof))
		for it in rb["boxes"]:
			items.append([Transform3D(it[0].basis, it[0].origin + Vector3.UP * gv.preview_lift), acc])
		if not rb["kinds"].is_empty():
			ghost = MeshInstance3D.new()
			ghost.mesh = rb["mesh"]
			ghost.transform = Transform3D(Basis.IDENTITY, Vector3.UP * gv.preview_lift) * rb["xf"]
			ghost.material_override = _ghost_material(acc)
			ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if items.is_empty() and ghost == null:
		return
	var ly := maxf(data.level_base(data.level), 0.0) + data.base_h # prévias no andar que está sendo editado
	if not is_zero_approx(ly):
		for it in items:
			it[0] = Transform3D(it[0].basis, it[0].origin + Vector3(0, ly, 0))
	_cursor_geo = Node3D.new()
	add_child(_cursor_geo)
	_cursor_geo.add_child(_make_multimesh(items, "glass"))
	if ghost != null:
		ghost.position.y += ly
		_cursor_geo.add_child(ghost)


## Peças de um móvel em fantasma; `rough` = só a caixa em volta (muitos de uma vez).
func _ghost_parts(items: Array, type: String, v: int, xf: Transform3D, col: Color, rough: bool, k: float) -> void:
	if rough:
		var f := Models.footprint(type)
		var h := Models.height(type)
		items.append([xf * Transform3D(Basis.from_scale(Vector3(f.size.x, h, f.size.y) * k), Vector3(f.get_center().x, h / 2.0, f.get_center().y)), col])
		return
	for part in Models.parts_v(type, v):
		items.append(_item(xf, part, col, k, 0.01))


## Cômodo pronto sob o cursor: piso, paredes (baixinhas, para ver dentro) e móveis.
func _kit_ghost(items: Array, gv: ToolPreview, col: Color) -> void:
	var at := Vector3(gv.preview_kit_at.x, 0, gv.preview_kit_at.y)
	for c in gv.preview_kit["cells"]:
		items.append([Transform3D(Basis.from_scale(Vector3(1, 0.04, 1)), at + Vector3(c[0] + 0.5, 0.09, c[1] + 0.5)), Color(col, 0.35)])
	for e in gv.preview_kit["edges"]:
		var wide: bool = Catalog.wall_base(e["id"]).begins_with("door") # vão da porta: só um risco no chão
		var h := 0.12 if wide else 0.7
		var p := at + Vector3(e["x"], h / 2.0, e["y"])
		match int(e["z"]):
			0: items.append([Transform3D(Basis.from_scale(Vector3(1.0, h, WALL_T)), p + Vector3(0.5, 0, 0)), col])
			1: items.append([Transform3D(Basis.from_scale(Vector3(WALL_T, h, 1.0)), p + Vector3(0, 0, 0.5)), col])
			_: items.append([Transform3D(Basis(Vector3.UP, -PI / 4.0 if int(e["z"]) == 2 else PI / 4.0) * Basis.from_scale(Vector3(sqrt(2.0), h, WALL_T)), p + Vector3(0.5, 0, 0.5)), col])
	for o in gv.preview_kit["objects"]:
		if Catalog.mount(o["type"]) != "floor":
			continue
		var xf := Transform3D(Basis(Vector3.UP, -deg_to_rad(o["rot"])), at + Vector3(o["cx"], 0.1, o["cy"]))
		for part in Models.parts(o["type"]):
			items.append(_item(xf, part, Color(1, 1, 1, 0.4) if gv.preview_kit_ok else col))


func _ghost_material(c: Color) -> Material:
	if not _mats.has("ghost"):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_mats["ghost"] = m
	return _mats["ghost"]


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
static func _light_dir(d: Vector3, drop := 0.0) -> Vector3:
	var flat := Vector3(d.x, 0.0, d.z).normalized()
	var alt := maxf(asin(clampf(d.y, -1.0, 1.0)) - deg_to_rad(drop), deg_to_rad(30.0))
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
	var sl := _scen_light()
	var moon_dir := _sky_dir(time_of_day, 18.0)
	var elev := sun_dir.y # >0 de dia
	var day := smoothstep(-0.12, 0.3, elev)       # 0 noite .. 1 dia pleno
	var low := 1.0 - smoothstep(0.0, 0.45, absf(elev)) # sol perto do horizonte = luz alaranjada
	var night := 1.0 - smoothstep(-0.2, 0.05, elev)

	# sol
	light.visible = elev > -0.05
	if light.visible:
		# a luz nunca fica rasante demais: sol baixo de verdade causa "acne" de sombra (quadriculado)
		light.basis = Basis.looking_at(-_light_dir(sun_dir, float(sl.get("drop", 0.0))), Vector3.UP)
	light.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.55, 0.28), low)
	if sl.has("sun"): # cenário com luz própria (a tarde de outono puxa para o âmbar)
		light.light_color = light.light_color.lerp(Color(sl["sun"]), 0.65 * day * (1.0 - low))
	light.light_energy = SUN_ENERGY * smoothstep(-0.05, 0.18, elev) * (1.0 + 0.25 * low)
	fill.visible = fill_on and light.visible and day > 0.0
	if fill.visible:
		fill.basis = Basis.looking_at(Vector3(sun_dir.x, -0.45, sun_dir.z - 0.4), Vector3.UP)
	fill.light_energy = FILL_ENERGY * day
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
	for k in _mats:
		if k.begins_with("ceil/") and k.ends_with("false"):
			(_mats[k] as StandardMaterial3D).emission_energy_multiplier = CEIL_GLOW * (1.0 - lamp_level)
		if k == "glow" or k.begins_with("glow:"):
			var f := float(k.get_slice(":", 2)) if ":" in k else 1.0
			(_mats[k] as StandardMaterial3D).emission_energy_multiplier = lamp_level * 1.3 * f
		if k == "beam":
			(_mats[k] as StandardMaterial3D).albedo_color = Color(1, 1, 1, lamp_level)
	if _cloud_mat != null: # nuvens: brancas de dia, rosadas no pôr do sol, cinza-azuladas à noite
		_cloud_mat.albedo_color = Color(0.2, 0.23, 0.32).lerp(Color.WHITE, day).lerp(Color(1.0, 0.72, 0.62), low * 0.6)
		_cloud_mat.emission = _cloud_mat.albedo_color
		_cloud_mat.emission_energy_multiplier = lerpf(0.15, 0.75, day)
	_apply_weather(day)
	_update_lamps()
	for l in _live: # vagalumes só aparecem quando escurece
		if l[0] == "vagalumes":
			l[1].visible = lamp_level > 0.3
		elif l[0] == "aves": # de noite (ou com os pássaros desligados) somem
			l[1].visible = lamp_level < 0.5 and show_birds
		elif l[0] == "borboletas" or l[0] == "pombos":
			l[1].visible = lamp_level < 0.5
		elif l[0] == "varal" and l[1].has_meta("bulb"): # lampadinhas acendem quando escurece
			(l[1].get_meta("bulb") as StandardMaterial3D).emission_energy_multiplier = 0.2 + lamp_level * 2.5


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
		node.visible = i < cands.size() and i < lamp_limit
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
		mm.mesh = _cloud_puff()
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
			if show_birds and lamp_level < 0.5 and not weather in ["chuva", "neve"]:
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
	if not show_traffic or Scenarios.fixed(data.scenario): # desligado, ou cenário sem rua: some todo mundo
		for id in _agents:
			_agents[id].queue_free()
		_agents.clear()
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
				var item := _item(Transform3D.IDENTITY, part, part[2]) # caixa ou malha do modelo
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


# ---------- Cidade dos cenários (prédios, muros, varal) ----------

## Número de 0 a 1 sempre igual para a mesma combinação (janela acesa, persiana fechada...).
static func _hrand(seed: int, a: int, b: int, c: int) -> float:
	return float(hash([seed, a, b, c]) % 10007) / 10007.0


## Posição local (x ao longo da face) de um ponto a `a` tiles do canto do retângulo, na face `side`.
static func _face_x(side: int, a: float, L: float) -> float:
	return a - L / 2.0 if side == 0 or side == 3 else L / 2.0 - a


const SHOP_COLORS := {"padaria": "c0504d", "cafe": "3d6b4a", "flores": "d0708a", "quitanda": "e08a2e", "livraria": "2e5a8a", "barbearia": "a83232"}


## Um prédio da cidade (ScenarioScenery.tower), dos andares f0 até f1 (o telhado vem com o último).
func _tower(t: Dictionary, f0: int, f1: int) -> void:
	var r: Rect2 = t["rect"]
	var fh: float = t["fh"]
	var floors: int = t["floors"]
	var wall: Color = t["wall"]
	var trim: Color = t["trim"]
	var seed: int = t["seed"]
	var lod: int = t["lod"]
	var c := r.get_center()
	var y0 := f0 * fh
	var y1 := f1 * fh
	var plaster := _tex_list(PLASTER)
	plaster.append([Transform3D(Basis.from_scale(Vector3(r.size.x, y1 - y0, r.size.y)), Vector3(c.x, (y0 + y1) / 2.0, c.y)), wall])
	if f0 == 0:
		plaster.append([Transform3D(Basis.from_scale(Vector3(r.size.x + 0.08, 0.6, r.size.y + 0.08)), Vector3(c.x, 0.3, c.y)), wall.darkened(0.22)])
		if floors > 1: # friso entre o térreo e o primeiro andar (só a volta: com os de cima escondidos, não vira tampa)
			for e in [-1, 1]:
				_box(Vector3(c.x, fh, c.y + e * r.size.y / 2.0), Vector3(r.size.x + 0.1, 0.16, 0.1), trim)
				_box(Vector3(c.x + e * r.size.x / 2.0, fh, c.y), Vector3(0.1, 0.16, r.size.y + 0.1), trim)
	for side in 4:
		var n: Vector2 = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)][side]
		var fc := c + n * (r.size / 2.0)
		var L: float = r.size.x if side < 2 else r.size.y
		var xf := Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(fc.x, 0.0, fc.y))
		if t["win"][side]:
			var cols := maxi(1, int(L / 2.6))
			for f in range(f0, f1):
				if f == 0 and side == t["front"]:
					_storefront(xf, L, t)
					continue
				for i in cols:
					_city_window(xf, -L / 2.0 + (i + 0.5) * L / cols, f, t, side, i)
			continue
		if lod > 0 or t.get("plain", false):
			continue
		# empena: janelinhas soltas, cano de descida, manchas de umidade e hera subindo
		for sw in t["small"]:
			if sw[0] == side and sw[1] >= f0 and sw[1] < f1:
				var lx := _face_x(side, sw[2], L)
				var y: float = sw[1] * fh + 1.7
				_lb(xf, lx, y, 0.03, 0.85, 0.95, 0.06, trim)
				_lb(xf, lx, y, 0.05, 0.65, 0.75, 0.05, Color("8fb3c8"), _hrand(seed, side, sw[1], 7) < 0.6)
				_lb(xf, lx, y - 0.52, 0.09, 0.95, 0.07, 0.18, trim)
				_lb(xf, lx - 0.18, y - 0.4, 0.2, 0.22, 0.2, 0.22, Color("b5653f")) # vasinho no parapeito
				_lb(xf, lx - 0.18, y - 0.22, 0.2, 0.32, 0.22, 0.3, Color("5f9a4a"))
		_lb(xf, L / 2.0 - 0.45, (y0 + y1) / 2.0, 0.08, 0.12, y1 - y0, 0.12, Color("8a8780"))
		for sw in t["small"]: # escorrido de chuva embaixo das janelinhas
			if sw[0] == side and sw[1] >= f0 and sw[1] < f1:
				var lx := _face_x(side, sw[2], L)
				var y: float = sw[1] * fh + 1.7
				for q in 3:
					_lb(xf, lx - 0.25 + q * 0.25, y - 0.9 - q * 0.15, 0.011, 0.14, 0.7 + q * 0.3, 0.02, wall.darkened(0.04))
		for iv in t["ivy"]: # hera: ramos que sobem e folhas soltas, viradas para todo lado
			if iv[0] != side:
				continue
			var a0: float = iv[1]
			var a1: float = iv[2]
			var top := 5.5
			for k in int((a1 - a0) * 1.6) + 2: # ramos
				var u := (k + 0.5) / (int((a1 - a0) * 1.6) + 2)
				var rh := top * (1.0 - absf(u - 0.5) * 0.9) * (0.6 + 0.4 * _hrand(seed, side, k, 16))
				var lx := _face_x(side, lerpf(a0, a1, u), L)
				var yy := 0.0
				while yy < rh:
					var seg := 0.5
					if yy + seg / 2.0 >= y0 and yy + seg / 2.0 < y1:
						var bend := sin(yy * 1.7 + k) * 0.12
						var sxf := xf * Transform3D(Basis(Vector3.BACK, bend), Vector3(lx + sin(yy * 0.9 + k * 2.0) * 0.25, yy + seg / 2.0, 0.04))
						_opaque.append([sxf * Transform3D(Basis.from_scale(Vector3(0.035, seg + 0.04, 0.03)), Vector3.ZERO), Color("5a5a32")])
					yy += seg
			for k in int((a1 - a0) * 70.0): # folhas
				var u := _hrand(seed, side, k, 11)
				var hy := pow(_hrand(seed, side, k, 12), 1.4) * top * (1.0 - absf(u - 0.5) * 0.9)
				if hy < y0 or hy >= y1:
					continue
				var sz := 0.13 + _hrand(seed, side, k, 13) * 0.12
				var g := Color("3f6f30").lerp(Color("86ad55"), _hrand(seed, side, k, 14))
				var spin := _hrand(seed, side, k, 15) * TAU
				var lean := 0.25 + _hrand(seed, side, k, 17) * 0.6 # a folha se solta da parede
				var lxf := xf * Transform3D(Basis(Vector3.BACK, spin) * Basis(Vector3.RIGHT, -lean), Vector3(_face_x(side, lerpf(a0, a1, u), L), hy, 0.05 + _hrand(seed, side, k, 18) * 0.1))
				_opaque.append([lxf * Transform3D(Basis.from_scale(Vector3(sz, sz * 1.15, 0.02)), Vector3.ZERO), g])
		if t["cut"] != Vector2.ZERO or t["small"].size() > 0: # empena do lado do lote: a vida pendurada na parede
			_wall_life(xf, t, side, L, f0, f1)
	if f1 < floors:
		return
	# cornija e telhado
	_box(Vector3(c.x, y1 + 0.12, c.y), Vector3(r.size.x + 0.3, 0.24, r.size.y + 0.3), trim)
	if t.has("chimney"): # chaminé do forno (padaria, café): a fumaça sai de ScenarioScenery
		var ch: Dictionary = t["chimney"]
		var cp: Vector2 = ch["pos"]
		var ctop: float = ch["top"]
		_box(Vector3(cp.x, (y1 + ctop) / 2.0, cp.y), Vector3(0.7, ctop - y1, 0.7), Color("a85a44"))
		_box(Vector3(cp.x, ctop + 0.06, cp.y), Vector3(0.85, 0.12, 0.85), Color("8a4a38"))
	if t["roof"] == "tile":
		var mark := _opaque.size()
		_roof(Transform3D(Basis(), Vector3(c.x, 0.0, c.y)), r.size.x, r.size.y, y1 + 0.24, 24.0, t["front"] >= 2, t["roof_col"], wall)
		_tex_list(TILES).append_array(_opaque.slice(mark, mark + 2)) # as duas águas com desenho de telha
		_opaque.remove_at(mark) # tira do lugar (outras listas guardam este mesmo array)
		_opaque.remove_at(mark)
		return
	for e in [-1, 1]: # platibanda
		_box(Vector3(c.x, y1 + 0.55, c.y + e * (r.size.y / 2.0 - 0.1)), Vector3(r.size.x, 0.7, 0.2), wall)
		_box(Vector3(c.x + e * (r.size.x / 2.0 - 0.1), y1 + 0.55, c.y), Vector3(0.2, 0.7, r.size.y), wall)
	_tex_list(SLAB).append([Transform3D(Basis.from_scale(Vector3(r.size.x - 0.3, 0.05, r.size.y - 0.3)), Vector3(c.x, y1 + 0.26, c.y)), Color("a39d92")])
	if lod == 0 and not t.get("plain", false):
		_roof_clutter(t, c, r, y1 + 0.29)


## Laje vista de cima: caixa d'água, antena, chaminé, claraboia, placas solares, varalzinho,
## vasos e condensadoras, cada um num lugar livre (grade de 2,4 tiles, sorteada pela semente).
func _roof_clutter(t: Dictionary, c: Vector2, r: Rect2, y: float) -> void:
	var seed: int = t["seed"]
	var cells: Array = []
	var nx := int((r.size.x - 1.2) / 2.4)
	var nz := int((r.size.y - 1.2) / 2.4)
	for i in nx:
		for j in nz:
			cells.append(Vector2(r.position.x + 0.6 + (i + 0.5) * (r.size.x - 1.2) / nx, r.position.y + 0.6 + (j + 0.5) * (r.size.y - 1.2) / nz))
	cells.sort_custom(func(a, b): return _hrand(seed, int(a.x * 10.0), int(a.y * 10.0), 1) < _hrand(seed, int(b.x * 10.0), int(b.y * 10.0), 1))
	var kinds := ["caixa", "solar", "chamine", "vasos", "claraboia", "condensadora", "varal", "antena", "vasos", "solar"]
	var start := int(_hrand(seed, 2, 2, 2) * kinds.size())
	var count := mini(cells.size(), 2 + int(_hrand(seed, 3, 3, 3) * 4.0))
	for k in count:
		var p: Vector2 = cells[k]
		match kinds[(start + k) % kinds.size()]:
			"caixa":
				_box(Vector3(p.x, y + 0.75, p.y), Vector3(1.5, 1.4, 1.5), Color("dfe3e2"))
				_box(Vector3(p.x, y + 1.5, p.y), Vector3(1.6, 0.12, 1.6), Color("c4c9c8"))
				for e in [-1, 1]:
					_box(Vector3(p.x + e * 0.6, y + 0.02, p.y), Vector3(0.15, 0.1, 1.5), Color("8a8780"))
			"solar": # duas placas inclinadas para o sol
				for e in [-1, 1]:
					var sxf := Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(p.x + e * 0.55, y + 0.45, p.y))
					_opaque.append([sxf * Transform3D(Basis.from_scale(Vector3(1.0, 0.06, 1.6)), Vector3.ZERO), Color("2c3e5c")])
					_opaque.append([sxf * Transform3D(Basis.from_scale(Vector3(1.04, 0.04, 1.64)), Vector3(0, -0.03, 0)), Color("c9ccd0")])
				_box(Vector3(p.x, y + 0.2, p.y + 0.5), Vector3(2.0, 0.4, 0.08), Color("9a9a9a"))
			"chamine":
				_box(Vector3(p.x, y + 0.7, p.y), Vector3(0.6, 1.4, 0.6), Color("a85a44"))
				_box(Vector3(p.x, y + 1.45, p.y), Vector3(0.75, 0.12, 0.75), Color("8a4a38"))
			"vasos": # vasinhos e um banquinho: alguém cuida dessa laje
				for k2 in 4:
					var q := p + Vector2(-0.9 + k2 * 0.6, (_hrand(seed, k2, k, 5) - 0.5) * 0.6)
					var hgt := 0.25 + _hrand(seed, k2, k, 6) * 0.2
					_box(Vector3(q.x, y + hgt / 2.0, q.y), Vector3(0.32, hgt, 0.32), Color("b5653f"))
					_box(Vector3(q.x, y + hgt + 0.2, q.y), Vector3(0.45, 0.4, 0.45), Color("5f9a4a").lerp(Color("88b85a"), _hrand(seed, k2, k, 7)))
				_box(Vector3(p.x + 0.3, y + 0.22, p.y + 0.8), Vector3(0.9, 0.08, 0.35), Color("8a6a48"))
			"claraboia":
				_box(Vector3(p.x, y + 0.2, p.y), Vector3(1.4, 0.4, 1.0), Color("d8d2c4"))
				_box(Vector3(p.x, y + 0.42, p.y), Vector3(1.2, 0.06, 0.8), Color("8fb3c8"))
			"condensadora":
				for e in [-1, 1]:
					_box(Vector3(p.x + e * 0.55, y + 0.3, p.y), Vector3(0.8, 0.6, 0.35), Color("e4e4de"))
					_box(Vector3(p.x + e * 0.55, y + 0.3, p.y + 0.18), Vector3(0.45, 0.45, 0.02), Color("6b6b6b"))
			"varal":
				for e in [-1, 1]:
					_box(Vector3(p.x + e * 1.0, y + 0.8, p.y), Vector3(0.06, 1.6, 0.06), Color("8a8780"))
				_box(Vector3(p.x, y + 1.55, p.y), Vector3(2.0, 0.02, 0.02), Color("ddd8cc"))
				for k2 in 3:
					_box(Vector3(p.x - 0.6 + k2 * 0.6, y + 1.25, p.y), Vector3(0.4, 0.55, 0.03), Color(["f4f1ea", "81b4d8", "f2d16b"][k2]))
			"antena":
				_box(Vector3(p.x, y + 1.3, p.y), Vector3(0.06, 2.6, 0.06), Color("6b6b6b"))
				_box(Vector3(p.x, y + 2.2, p.y), Vector3(1.2, 0.05, 0.05), Color("6b6b6b"))
				_box(Vector3(p.x, y + 1.8, p.y), Vector3(0.8, 0.05, 0.05), Color("6b6b6b"))


## Janela de prédio: moldura, vidro (às vezes aceso à noite), persianas, parapeito, floreira ou sacada.
func _city_window(xf: Transform3D, lx: float, f: int, t: Dictionary, side: int, i: int) -> void:
	var seed: int = t["seed"]
	var trim: Color = t["trim"]
	var fh: float = t["fh"]
	var y := f * fh + 1.55
	var glass := Color("8fb3c8")
	var lit := _hrand(seed, side, f, i) < 0.4
	if t["lod"] > 0:
		_lb(xf, lx, y, 0.03, 1.05, 1.5, 0.05, trim)
		_lb(xf, lx, y, 0.05, 0.8, 1.3, 0.05, glass, lit)
		return
	var balcony: bool = t["balcony"] and side == t["front"] and f >= 1 and _hrand(seed, f, i, 21) < 0.5
	if balcony: # porta-janela com sacada de ferro
		var by := f * fh
		_lb(xf, lx, by + 1.15, 0.03, 1.05, 2.3, 0.06, trim)
		_lb(xf, lx, by + 1.1, 0.05, 0.85, 2.1, 0.05, glass, lit)
		_lb(xf, lx, by + 0.06, 0.36, 1.6, 0.12, 0.72, trim)
		var iron := Color("2f3236")
		_lb(xf, lx, by + 1.0, 0.7, 1.6, 0.05, 0.05, iron)
		for k in 7:
			_lb(xf, lx - 0.75 + k * 0.25, by + 0.55, 0.7, 0.035, 0.9, 0.035, iron)
		for e in [-1, 1]:
			_lb(xf, lx + e * 0.78, by + 0.55, 0.38, 0.035, 0.9, 0.66, iron)
		if _hrand(seed, f, i, 22) < 0.6: # vaso na sacada
			var px := lx + (0.45 if _hrand(seed, f, i, 23) < 0.5 else -0.45)
			_lb(xf, px, by + 0.27, 0.42, 0.26, 0.3, 0.26, Color("b5653f"))
			_lb(xf, px, by + 0.6, 0.42, 0.42, 0.42, 0.4, Color("5f9a4a").lerp(Color("3f7a3a"), _hrand(seed, f, i, 24)))
	else:
		_lb(xf, lx, y, 0.03, 1.05, 1.55, 0.06, trim)
		_lb(xf, lx, y, 0.05, 0.85, 1.35, 0.05, glass, lit)
		_lb(xf, lx, y, 0.07, 0.05, 1.35, 0.04, trim)
		_lb(xf, lx, y - 0.82, 0.1, 1.2, 0.08, 0.22, trim)
		if _hrand(seed, f, i, 25) < 0.22: # floreira
			_lb(xf, lx, y - 0.68, 0.2, 0.95, 0.2, 0.24, Color("8a5a2b"))
			for k in 4:
				var fc := Color(["e57373", "f48fb1", "fdd835", "ffffff"][(k + i) % 4])
				_lb(xf, lx - 0.33 + k * 0.22, y - 0.5, 0.2, 0.18, 0.16, 0.18, fc if k % 2 == 0 else Color("5f9a4a"))
		elif side != t["front"] and _hrand(seed, f, i, 26) < 0.15: # ar-condicionado
			_lb(xf, lx + 0.9, y - 0.5, 0.22, 0.75, 0.5, 0.4, Color("dcdcd6"))
	if t["shutters"]:
		var sh: Color = t["shutter"]
		var sy := y if not balcony else f * fh + 1.15
		var shh := 1.5 if not balcony else 2.25
		if not balcony and _hrand(seed, f, i, 27) < 0.15: # persiana fechada
			_lb(xf, lx, y, 0.08, 0.9, 1.42, 0.05, sh)
		else:
			for e in [-1, 1]:
				_lb(xf, lx + e * 0.76, sy, 0.05, 0.45, shh, 0.05, sh)


## Térreo da fachada: porta e janelas, ou uma loja de frente de madeira saliente (como as lojas
## antigas): pilastras, letreiro escrito, vitrine de vidro com o interior aparecendo (parede clara
## que acende de noite, prateleiras, luminárias e o que a loja vende), toldo, placa de bandeira
## e a banca na calçada.
func _storefront(xf: Transform3D, L: float, t: Dictionary) -> void:
	var shop: String = t["shop"]
	var trim: Color = t["trim"]
	var dx := -L / 2.0 + 1.0
	_lb(xf, dx, 1.2, 0.03, 1.2, 2.45, 0.06, trim) # porta
	_lb(xf, dx, 1.15, 0.05, 0.95, 2.3, 0.05, Color("6b4a2b") if shop == "" else Color("3a3a3a"))
	_lb(xf, dx + 0.3, 1.1, 0.09, 0.07, 0.07, 0.05, Color("d4b24a"))
	_lb(xf, dx, 0.06, 0.25, 1.4, 0.12, 0.5, Color("bdb9b1"))
	if shop == "":
		var cols := maxi(1, int((L - 2.2) / 2.6))
		for i in cols:
			_city_window(xf, dx + 1.4 + (i + 0.5) * (L - 2.4) / cols, 0, t, t["front"], 90 + i)
		return
	var acc := Color(SHOP_COLORS.get(shop, "c0504d"))
	var wood := acc.darkened(0.25)
	var x0 := dx + 0.75
	var x1 := L / 2.0 - 0.2
	var vw := x1 - x0
	var vx := (x0 + x1) / 2.0
	var D := 0.5 # quanto a frente de madeira sai da parede
	if t["lod"] > 0:
		_lb(xf, vx, 1.4, 0.06, vw, 1.7, 0.04, Color("f1e2c0"), true)
		_lb(xf, 0, 2.7, 0.4, L - 0.4, 0.1, 0.8, acc)
		return
	var seed: int = t["seed"]
	# interior: parede clara (acende à noite), prateleiras, balcão da vitrine e luminárias
	_lb(xf, vx, 1.45, 0.03, vw - 0.2, 2.1, 0.03, Color("efe0bf"), true)
	for sy in [1.15, 1.75]:
		_lb(xf, vx, sy, 0.16, vw - 0.3, 0.05, 0.24, Color("8a6a48"))
	_lb(xf, vx, 0.6, D * 0.5, vw - 0.1, 0.06, D - 0.05, Color("e8dcc4"))
	for k in maxi(2, int(vw / 1.6)):
		var lx := x0 + (k + 0.5) * vw / maxi(2, int(vw / 1.6))
		_lb(xf, lx, 2.42, 0.3, 0.015, 0.3, 0.015, Color("2b2b2e"))
		_lb(xf, lx, 2.24, 0.3, 0.22, 0.1, 0.22, Color("ffe2a8"), true)
	_shop_goods(xf, shop, x0, x1, D, seed)
	# a frente de madeira: rodapé, pilastras, vidro com caixilhos, bandeira, letreiro e cornija
	_lb(xf, vx, 0.3, D / 2.0, vw, 0.6, D, wood)
	_lb(xf, vx, 0.3, D + 0.01, vw - 0.2, 0.4, 0.02, wood.lightened(0.12)) # almofada do rodapé
	for px in [-L / 2.0 + 0.12, x0 - 0.06, x1 + 0.06]:
		_lb(xf, px, 1.45, D / 2.0 + 0.02, 0.24, 2.9, D + 0.08, wood)
		_lb(xf, px, 0.12, D / 2.0 + 0.02, 0.3, 0.24, D + 0.12, wood.darkened(0.15))
	_glass.append([xf * Transform3D(Basis.from_scale(Vector3(vw, 1.65, 0.02)), Vector3(vx, 1.45, D)), Color(0.8, 0.9, 0.96, 0.18)])
	var panes := maxi(2, int(vw / 1.4))
	for k in range(1, panes):
		_lb(xf, x0 + vw * k / panes, 1.45, D, 0.05, 1.65, 0.05, wood)
	_lb(xf, vx, 2.33, D, vw, 0.06, 0.06, wood) # travessa da bandeira
	_lb(xf, vx, 0.62, D + 0.02, vw, 0.05, 0.08, wood.lightened(0.1))
	_lb(xf, 0, 2.92, D / 2.0 + 0.04, L - 0.04, 0.6, D + 0.16, acc)
	_lb(xf, 0, 2.92, D + 0.13, L - 0.6, 0.42, 0.02, acc.darkened(0.3))
	_lb(xf, 0, 3.27, D / 2.0 + 0.06, L + 0.06, 0.1, D + 0.24, trim)
	_labels.append([xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.92, D + 0.15)), SHOP_NAMES.get(shop, shop), Color("f6ecd2")])
	# toldo listrado, abaixo do letreiro
	var n := maxi(4, int(vw / 0.7))
	for k in n:
		var sx := x0 + vw * (k + 0.5) / n
		var axf := xf * Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(sx, 2.45, D + 0.55))
		_lb(axf, 0, 0, 0, vw / n, 0.04, 1.1, acc if k % 2 == 0 else Color("f4f1ea"))
	for k in n: # sanefa recortada
		var sx := x0 + vw * (k + 0.5) / n
		_lb(xf, sx, 2.12, D + 1.06, vw / n - 0.04, 0.2 if k % 2 == 0 else 0.14, 0.03, acc if k % 2 == 0 else Color("f4f1ea"))
	# placa de bandeira, de lado, para quem vem pela calçada
	var bxf := xf * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x1 + 0.06, 3.7, 0.0))
	_lb(bxf, -0.45, 0.3, 0, 0.9, 0.05, 0.05, Color("2b2b2e"))
	_lb(bxf, -0.5, -0.08, 0, 0.7, 0.6, 0.06, acc)
	_lb(bxf, -0.5, -0.08, 0, 0.58, 0.48, 0.08, Color("f4ecd8"))
	_shop_icon(bxf * Transform3D(Basis.IDENTITY, Vector3(-0.5, -0.08, 0.0)), shop, acc)
	# na calçada
	match shop:
		"flores": # escadinha de madeira com baldes de flores
			for st in 3:
				var sz := D + 0.35 + st * 0.4
				_lb(xf, vx, 0.18 + st * 0.3, sz, vw * 0.8, 0.06, 0.38, Color("9a7048"))
				_lb(xf, vx - vw * 0.4, 0.18 + st * 0.15, sz, 0.06, 0.36 + st * 0.3, 0.36, Color("7a5a38"))
				_lb(xf, vx + vw * 0.4, 0.18 + st * 0.15, sz, 0.06, 0.36 + st * 0.3, 0.36, Color("7a5a38"))
			for st in 3:
				var sz := D + 1.15 - st * 0.4
				var by := 0.21 + (2 - st) * 0.3
				for k in int(vw * 0.8 / 0.42):
					var fx := vx - vw * 0.38 + 0.2 + k * 0.42
					_lb(xf, fx, by + 0.14, sz, 0.26, 0.26, 0.26, Color("8d959a"))
					_bouquet(xf, Vector3(fx, by + 0.3, sz), seed + st * 31 + k)
		"quitanda": # bancada inclinada com caixotes cheios
			_lb(xf, vx, 0.35, D + 0.75, vw * 0.85, 0.7, 0.9, Color("8a6a48"))
			for k in int(vw * 0.85 / 0.75):
				var fx := vx - vw * 0.42 + 0.38 + k * 0.75
				var cxf := xf * Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(fx, 0.82, D + 0.75))
				_lb(cxf, 0, 0, 0, 0.68, 0.18, 0.8, Color("b08a5a"))
				var fruit: String = ["e8873a", "c0392b", "7cb342", "f4c430", "8e3a59"][(seed + k) % 5]
				for q in 12:
					var fp := Vector3(-0.24 + (q % 4) * 0.16, 0.12, -0.25 + (q / 4) * 0.25)
					_ball(cxf, fp, Vector3(0.15, 0.14, 0.15), Color(fruit).lightened(_hrand(seed, k, q, 9) * 0.12))
		"livraria": # carrinho de livros
			_lb(xf, vx, 0.55, D + 0.6, 1.4, 0.08, 0.6, Color("6b4a2b"))
			for e in [-1, 1]:
				_lb(xf, vx + e * 0.62, 0.28, D + 0.6, 0.06, 0.56, 0.56, Color("4a3222"))
			for k in 14:
				var bh := 0.2 + _hrand(seed, k, 5, 1) * 0.1
				_lb(xf, vx - 0.62 + k * 0.09, 0.6 + bh / 2.0, D + 0.6, 0.07, bh, 0.42, Color(["2e5a8a", "c0504d", "e6c27a", "3d6b4a", "6b4a6b", "f4f1ea"][k % 6]))
		"barbearia": # o poste listrado ao lado da porta
			for k in 10:
				var c := Color(["c0392b", "f4f1ea", "2e5a8a"][k % 3])
				var pxf := xf * Transform3D(Basis(Vector3.UP, k * 0.5), Vector3(dx + 0.85, 1.4 + k * 0.08, 0.2))
				_lb(pxf, 0, 0, 0, 0.16, 0.08, 0.16, c)
			_ball(xf, Vector3(dx + 0.85, 2.3, 0.2), Vector3(0.2, 0.2, 0.2), Color("e0e4e8"))
			_lb(xf, dx + 0.85, 1.25, 0.2, 0.2, 0.1, 0.2, Color("e0e4e8"))
	if shop in ["livraria", "barbearia", "cafe", "padaria"]: # cavalete com o cardápio/as ofertas escritos a giz
		var cx := x1 - 0.5
		for e in [-1, 1]:
			var cxf := xf * Transform3D(Basis(Vector3.RIGHT, e * 0.18), Vector3(cx, 0.5, D + 0.55 + e * 0.12))
			_lb(cxf, 0, 0, 0, 0.62, 1.0, 0.05, Color("6b4a2b"))
			_lb(cxf, 0, 0.04, e * 0.03, 0.5, 0.75, 0.02, Color("2f3a33"))
			for k in 3:
				_lb(cxf, 0, 0.25 - k * 0.18, e * 0.045, 0.36 - k * 0.06, 0.04, 0.01, Color("e8e4da"))


const SHOP_NAMES := {"padaria": "Padaria", "cafe": "Café", "flores": "Flores", "quitanda": "Quitanda", "livraria": "Livraria", "barbearia": "Barbearia"}


## O que cada loja mostra atrás do vidro (no balcão da vitrine e nas prateleiras).
func _shop_goods(xf: Transform3D, shop: String, x0: float, x1: float, D: float, seed: int) -> void:
	var vw := x1 - x0
	var n := int((vw - 0.3) / 0.4)
	for k in n:
		var gx := x0 + 0.3 + k * 0.4
		var r := _hrand(seed, k, 50, 0)
		match shop:
			"padaria":
				if k % 3 == 2: # bolo com cereja
					_lb(xf, gx, 0.72, D * 0.55, 0.3, 0.18, 0.3, Color("f2d6b0"))
					_lb(xf, gx, 0.83, D * 0.55, 0.32, 0.05, 0.32, Color("f8bbd0"))
					_ball(xf, Vector3(gx, 0.88, D * 0.55), Vector3(0.06, 0.06, 0.06), Color("c0392b"))
				else: # pães
					_ball(xf, Vector3(gx, 0.7, D * 0.55), Vector3(0.3, 0.15, 0.17), Color("c98a42").lerp(Color("e0b070"), r))
				_ball(xf, Vector3(gx, 1.24, 0.16), Vector3(0.2, 0.13, 0.2), Color("d9a35a").lerp(Color("b07030"), r))
				if k % 4 == 0: # cesto de baguetes
					_lb(xf, gx, 1.87, 0.16, 0.3, 0.2, 0.2, Color("a8794a"))
					for q in 3:
						var bxf := xf * Transform3D(Basis(Vector3.BACK, (q - 1) * 0.2), Vector3(gx + (q - 1) * 0.06, 2.0, 0.16))
						_ball(bxf, Vector3.ZERO, Vector3(0.07, 0.42, 0.07), Color("d9a35a"))
			"cafe":
				if k % 3 == 0: # cúpula de bolo
					_lb(xf, gx, 0.7, D * 0.55, 0.3, 0.14, 0.3, Color("6b4a2b"))
					_ball(xf, Vector3(gx, 0.82, D * 0.55), Vector3(0.34, 0.3, 0.34), Color("f2e6d0"))
				else: # xícaras com pires
					_lb(xf, gx, 0.645, D * 0.55, 0.18, 0.02, 0.18, Color("f4f1ea"))
					_lb(xf, gx, 0.71, D * 0.55, 0.11, 0.11, 0.11, Color("f4f1ea"))
				_lb(xf, gx, 1.29, 0.16, 0.14, 0.24, 0.14, Color(["6b4a2b", "c4853f", "3a2a1e"][k % 3])) # potes de café
				_lb(xf, gx, 1.43, 0.16, 0.16, 0.04, 0.16, Color("d4b24a"))
			"flores":
				_lb(xf, gx, 0.73, D * 0.55, 0.22, 0.22, 0.22, Color("8d959a"))
				_bouquet(xf, Vector3(gx, 0.86, D * 0.55), seed + k)
				_lb(xf, gx, 1.27, 0.16, 0.18, 0.18, 0.18, Color("b5653f"))
				_ball(xf, Vector3(gx, 1.46, 0.16), Vector3(0.3, 0.26, 0.26), Color("4f8a3a").lerp(Color("7aa34e"), r))
			"quitanda":
				_lb(xf, gx, 0.7, D * 0.55, 0.36, 0.12, 0.3, Color("b08a5a"))
				for q in 3:
					_ball(xf, Vector3(gx - 0.1 + q * 0.1, 0.8, D * 0.55), Vector3(0.12, 0.11, 0.12), Color(["e8873a", "c0392b", "7cb342", "f4c430"][(k + q) % 4]))
				_ball(xf, Vector3(gx, 1.25, 0.16), Vector3(0.24, 0.18, 0.2), Color(["7cb342", "f4c430", "2f6a3a"][k % 3]))
			"livraria":
				for q in 4: # lombadas
					var bh := 0.22 + _hrand(seed, k, q, 2) * 0.12
					for sy in [1.18, 1.78]:
						_lb(xf, gx - 0.13 + q * 0.085, sy + bh / 2.0, 0.16, 0.075, bh, 0.2, Color(["2e5a8a", "c0504d", "e6c27a", "3d6b4a", "6b4a6b", "f4f1ea"][(k * 4 + q + int(sy)) % 6]))
				_lb(xf, gx, 0.69, D * 0.55, 0.28, 0.12 + r * 0.1, 0.2, Color(["c0504d", "2e5a8a", "e6c27a"][k % 3])) # pilhas de livros
			"barbearia":
				if k % 3 == 1: # cadeira de barbeiro diante do espelho
					_lb(xf, gx, 0.9, 0.3, 0.36, 0.1, 0.36, Color("8a2a2a"))
					_lb(xf, gx, 1.15, 0.14, 0.36, 0.45, 0.08, Color("8a2a2a"))
					_lb(xf, gx, 0.5, 0.3, 0.1, 0.7, 0.1, Color("c8ccd0"))
				_lb(xf, gx, 1.6, 0.05, 0.34, 0.5, 0.02, Color("b8d4e0"))


## Maço de flores: folhagem e cabecinhas coloridas.
func _bouquet(xf: Transform3D, at: Vector3, seed: int) -> void:
	_ball(xf, at + Vector3(0, 0.05, 0), Vector3(0.3, 0.22, 0.3), Color("4f8a3a"))
	var c := Color(["e57373", "f8bbd0", "fdd835", "ba68c8", "ffffff", "ff8a65", "f06292"][absi(seed) % 7])
	for q in 5:
		var a := q * TAU / 5.0 + seed
		_ball(xf, at + Vector3(cos(a) * 0.08, 0.15 + (q % 2) * 0.04, sin(a) * 0.08), Vector3(0.1, 0.09, 0.1), c.lightened((q % 3) * 0.08))


## Desenhinho da placa de bandeira de cada loja.
func _shop_icon(xf: Transform3D, shop: String, acc: Color) -> void:
	match shop:
		"padaria":
			_ball(xf, Vector3(0, 0, 0), Vector3(0.12, 0.2, 0.4), Color("c98a42"))
		"cafe":
			_lb(xf, 0, -0.03, 0, 0.12, 0.2, 0.2, acc.darkened(0.2))
			_lb(xf, 0, 0.0, 0.14, 0.12, 0.08, 0.06, acc.darkened(0.2))
			_lb(xf, 0, -0.14, 0, 0.12, 0.03, 0.32, acc.darkened(0.2))
		"flores":
			_ball(xf, Vector3(0, 0.03, 0), Vector3(0.12, 0.22, 0.22), Color("e57373"))
			_lb(xf, 0, -0.13, 0, 0.11, 0.18, 0.03, Color("4f8a3a"))
		"quitanda":
			_ball(xf, Vector3(0, -0.02, 0), Vector3(0.12, 0.24, 0.24), Color("c0392b"))
			_lb(xf, 0, 0.13, 0.04, 0.11, 0.06, 0.08, Color("4f8a3a"))
		"livraria":
			_lb(xf, 0, 0, 0, 0.12, 0.24, 0.32, Color("2e5a8a"))
			_lb(xf, 0, 0, 0, 0.13, 0.2, 0.02, Color("f4f1ea"))
		"barbearia":
			for k in 4:
				_lb(xf, 0, -0.12 + k * 0.08, 0, 0.12, 0.07, 0.1, Color(["c0392b", "f4f1ea"][k % 2]))


## Bolinha (pão, fruta, flor): esfera facetada esticada na escala dada.
func _ball(xf: Transform3D, at: Vector3, size: Vector3, col: Color) -> void:
	_tex_list("ball").append([xf * Transform3D(Basis.from_scale(size), at), col])


## Muro solto de cenário (tijolo à vista ou rebocado), com chapim por cima e pilares a cada 3 tiles.
func _scen_wall(w: Dictionary) -> void:
	var a: Vector2 = w["a"]
	var b: Vector2 = w["b"]
	var h: float = w["h"]
	var brick: bool = w["kind"] == "tijolo"
	var col := Color("a85a44") if brick else Color("e3d8c4")
	var d := b - a
	var len := d.length()
	var yaw := atan2(d.x, d.y) - PI / 2.0
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3((a.x + b.x) / 2.0, 0.0, (a.y + b.y) / 2.0))
	_lb(xf, 0, h / 2.0, 0, len, h, 0.25, col)
	_lb(xf, 0, h + 0.06, 0, len + 0.1, 0.12, 0.36, Color("c9c2b4"))
	for k in int(len / 3.0) + 1:
		_lb(xf, -len / 2.0 + minf(k * 3.0, len), h / 2.0, 0, 0.4, h, 0.34, col.darkened(0.06))
	var seed := hash(a)
	if brick: # fiadas mais escuras e o reboco que sobrou em alguns pontos
		for row in int(h / 0.25):
			for e in [-1, 1]:
				_lb(xf, 0, 0.12 + row * 0.25, e * 0.126, len, 0.03, 0.01, col.darkened(0.18))
		for k in 5:
			var px := (_hrand(seed, k, 1, 0) - 0.5) * (len - 2.0)
			_lb(xf, px, 0.5 + _hrand(seed, k, 2, 0) * (h - 1.0), 0.13, 0.8 + _hrand(seed, k, 3, 0) * 1.2, 0.5 + _hrand(seed, k, 4, 0) * 0.6, 0.02, Color("d8cbb5"))
	for k in int(len * float(w.get("weeds", 4.0))): # mato no pé do muro
		var px := (_hrand(seed, k, 5, 0) - 0.5) * len
		var e := -1.0 if _hrand(seed, k, 6, 0) < 0.5 else 1.0
		var s := 0.15 + _hrand(seed, k, 7, 0) * 0.25
		_lb(xf, px, s / 2.0, e * (0.16 + s * 0.3), s * 1.4, s, s, Color("6f9a4a").lerp(Color("9aa85a"), _hrand(seed, k, 8, 0)))


## Varais cruzando o vão entre dois prédios: fios com um pouco de barriga e roupas que balançam.
func _clothesline(l: Dictionary) -> Node3D:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var pivots: Array = []
	var mats := {}
	var cols := ["f4f1ea", "e57373", "81b4d8", "f2d16b", "9ccc65", "f48fb1", "ffffff", "b39ddb", "ffb74d", "4fc3f7", "ececec", "3d5a80"]
	for ln in l["lines"]:
		var a: Vector3 = ln[0]
		var b: Vector3 = ln[1]
		var sag: float = l.get("sag", 0.45)
		var pt := func(u: float) -> Vector3: return a.lerp(b, u) - Vector3(0, sag * 4.0 * u * (1.0 - u), 0)
		if l.get("poles", false): # varal de quintal: dois postes de madeira com travessa
			for e in [a, b]:
				for pc in [[Vector3(e.x, e.y / 2.0, e.z), Vector3(0.1, e.y + 0.1, 0.1)], [Vector3(e.x, e.y, e.z), Vector3(0.12, 0.08, 0.7)]]:
					var po := MeshInstance3D.new()
					var pbm := BoxMesh.new()
					pbm.size = pc[1]
					po.mesh = pbm
					po.position = pc[0]
					po.material_override = _cloth_mat(mats, Color("8a6a48"))
					root.add_child(po)
		for k in 12: # fio
			var p0: Vector3 = pt.call(k / 12.0)
			var p1: Vector3 = pt.call((k + 1) / 12.0)
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(p0.distance_to(p1) + 0.02, 0.025, 0.025)
			seg.mesh = bm
			seg.material_override = _cloth_mat(mats, Color("ddd8cc"))
			var xdir := (p1 - p0).normalized()
			var zdir := xdir.cross(Vector3.UP).normalized()
			seg.transform = Transform3D(Basis(xdir, zdir.cross(xdir), zdir), (p0 + p1) / 2.0)
			root.add_child(seg)
		var dir := (b - a)
		var base := Basis(Vector3.UP, atan2(-dir.z, dir.x))
		if l.get("bulbs", false): # lampadinhas de festa penduradas
			var bm := StandardMaterial3D.new()
			bm.albedo_color = Color("fff1c4")
			bm.emission_enabled = true
			bm.emission = Color("ffd27a")
			bm.emission_energy_multiplier = 0.2 + lamp_level * 2.5
			root.set_meta("bulb", bm)
			for k in int(dir.length() / 0.55):
				var bulb := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.06
				sm.height = 0.14
				sm.radial_segments = 6
				sm.rings = 3
				bulb.mesh = sm
				bulb.material_override = bm
				bulb.position = pt.call((k + 0.5) * 0.55 / dir.length()) - Vector3(0, 0.1, 0)
				root.add_child(bulb)
			_lamps.append([a.lerp(b, 0.5) - Vector3(0, 0.4, 0), Color("ffc27a"), 5.0, 0.8]) # vira lâmpada do cenário no rebuild
		if l.get("bare", false) or l.get("bulbs", false):
			continue
		var u := 0.07
		while u < 0.93:
			var kind := rng.randi() % 6
			var col := Color(cols[rng.randi() % cols.size()])
			var w: float = [0.55, 0.5, 0.45, 1.3, 0.14, 0.5][kind] * rng.randf_range(0.9, 1.1)
			var h: float = [0.6, 0.85, 0.9, 1.0, 0.28, 0.95][kind] * rng.randf_range(0.9, 1.1)
			if kind == 3 and rng.randf() < 0.6: # lençol é mais raro
				kind = 1
				w = 0.5
				h = 0.85
			var pv := Node3D.new()
			pv.position = pt.call(u) - Vector3(0, 0.02, 0)
			pv.basis = base
			var pieces: Array = []
			match kind:
				0: # camiseta: corpo e mangas
					pieces = [[Vector3(0, -h * 0.5, 0), Vector3(w, h * 0.85, 0.03)], [Vector3(0, -h * 0.16, 0), Vector3(w * 1.6, h * 0.24, 0.03)]]
				2: # calça: cós e pernas
					pieces = [[Vector3(0, -0.07, 0), Vector3(w, 0.14, 0.03)], [Vector3(-w * 0.26, -h / 2.0, 0), Vector3(w * 0.44, h, 0.03)],
						[Vector3(w * 0.26, -h / 2.0, 0), Vector3(w * 0.44, h, 0.03)]]
				4: # par de meias
					pieces = [[Vector3(-0.1, -h / 2.0, 0), Vector3(w, h, 0.03)], [Vector3(0.1, -h / 2.0, 0), Vector3(w, h, 0.03)]]
				_: # toalha, lençol, vestido
					pieces = [[Vector3(0, -h / 2.0, 0), Vector3(w, h, 0.03)]]
			for pc in pieces:
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = pc[1]
				mi.mesh = bm
				mi.position = pc[0]
				mi.material_override = _cloth_mat(mats, col)
				pv.add_child(mi)
			for e in [-1, 1]: # prendedores
				var pg := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.03, 0.1, 0.05)
				pg.mesh = pm
				pg.position = Vector3(e * w * 0.4, 0.0, 0)
				pg.material_override = _cloth_mat(mats, Color("c8a070"))
				pv.add_child(pg)
			pv.set_meta("b", base)
			pv.set_meta("ph", rng.randf() * TAU)
			pv.set_meta("f", rng.randf_range(1.1, 1.8))
			pv.set_meta("amp", rng.randf_range(0.12, 0.25) * (0.6 if kind == 3 else 1.0))
			root.add_child(pv)
			pivots.append(pv)
			u += (w * 1.1 + rng.randf_range(0.15, 0.5)) / dir.length()
	root.set_meta("pivots", pivots)
	return root


func _cloth_mat(cache: Dictionary, c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		cache[key] = m
	return cache[key]


## As roupas do varal balançam com a brisa (cada peça no seu ritmo).
func _swing_clothes(node: Node3D) -> void:
	if not node.visible:
		return
	var tt := Time.get_ticks_msec() * 0.001
	for pv: Node3D in node.get_meta("pivots"):
		var gust := 0.75 + 0.25 * sin(tt * 0.37 + pv.position.x * 0.2)
		pv.basis = (pv.get_meta("b") as Basis) * Basis(Vector3.RIGHT, sin(tt * float(pv.get_meta("f")) + float(pv.get_meta("ph"))) * float(pv.get_meta("amp")) * gust)


## Vizinhos colados ao lote: com a câmera do lado de um deles, os andares de cima somem (como as
## paredes recortadas da casa) para ele não tampar o terreno. O varal, preso neles, some junto.
func _update_cut_scenery() -> void:
	var off := cam.position - target
	var hv := Vector2(off.x, off.z)
	var dir := hv.normalized() if hv.length() > 0.01 else Vector2.ZERO
	var high := smoothstep(deg_to_rad(58.0), deg_to_rad(78.0), pitch) # olhando de cima, nada tampa
	for cn in _scen_cut: # o alfa acompanha o ângulo da câmera, sem pular
		# só tampa quem está ao lado da câmera: da rua, olhando o prédio de frente, ele fica sólido
		var n: Vector2 = cn[1]
		var rr: Rect2 = cn[4]
		var along := Vector2(absf(n.y), absf(n.x)) # eixo da parede encostada no lote
		var c := Vector2(cam.position.x, cam.position.z).dot(along)
		var lo := rr.position.dot(along)
		var hi := rr.end.dot(along)
		var beside := 1.0 - smoothstep(0.0, 12.0, maxf(lo - c, c - hi))
		var fade := smoothstep(0.1, 0.55, dir.dot(n)) * (1.0 - high) * beside
		var a := 1.0 - 0.72 * fade
		var m: StandardMaterial3D = cn[2][0]
		if absf(m.albedo_color.a - a) > 0.005:
			m.albedo_color = Color(1, 1, 1, a)
			for k in range(1, cn[2].size()):
				(cn[2][k] as ShaderMaterial).set_shader_parameter("alpha", a)
			(cn[0] as Node3D).visible = a > 0.02
		(cn[3] as Node3D).visible = a > 0.7 # janelas acesas: só com a parede quase sólida


## Pombos pousados (muros, fios, platibandas) e ciscando no chão. Cada um é um nó com a cabeça à
## parte: os do chão bicam o chão, os pousados viram a cabeça de vez em quando.
func _pigeons(l: Dictionary) -> Node3D:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var mats := {}
	var birds: Array = []
	for sp in l["spots"]:
		var b := Node3D.new()
		b.position = sp["pos"]
		b.rotation.y = sp["yaw"]
		var tone := Color("8a8f99").lerp(Color("6f7480"), rng.randf())
		if rng.randf() < 0.15:
			tone = Color("c9c4bc") # um mais claro
		for pc in [[Vector3(0, 0.1, 0), Vector3(0.15, 0.13, 0.25), tone], [Vector3(0, 0.12, -0.17), Vector3(0.09, 0.03, 0.13), tone.darkened(0.3)],
				[Vector3(0, 0.11, -0.02), Vector3(0.16, 0.08, 0.18), tone.darkened(0.12)], # asas
				[Vector3(-0.03, 0.02, 0.02), Vector3(0.02, 0.05, 0.02), Color("c0605a")], [Vector3(0.03, 0.02, 0.02), Vector3(0.02, 0.05, 0.02), Color("c0605a")]]:
			b.add_child(_bird_box(mats, pc[0], pc[1], pc[2]))
		var head := Node3D.new()
		head.position = Vector3(0, 0.17, 0.1)
		head.add_child(_bird_box(mats, Vector3(0, 0.0, 0.02), Vector3(0.085, 0.09, 0.1), tone.darkened(0.15)))
		head.add_child(_bird_box(mats, Vector3(0, -0.05, 0.0), Vector3(0.1, 0.05, 0.08), Color("5f7a72"))) # pescoço furta-cor
		head.add_child(_bird_box(mats, Vector3(0, -0.005, 0.085), Vector3(0.025, 0.02, 0.04), Color("d8b48a")))
		b.add_child(head)
		b.set_meta("head", head)
		b.set_meta("ground", sp.get("ground", false))
		b.set_meta("home", b.position)
		b.set_meta("t", rng.randf() * 3.0)
		b.set_meta("phase", 0.0)
		root.add_child(b)
		birds.append(b)
	root.set_meta("birds", birds)
	return root


func _bird_box(cache: Dictionary, at: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = _cloth_mat(cache, c)
	return mi


## Bicadas no chão (e passinhos), olhadas para os lados nos pousados.
func _peck(node: Node3D, dt: float) -> void:
	if not node.visible:
		return
	for b: Node3D in node.get_meta("birds"):
		var t: float = b.get_meta("t") - dt
		var head: Node3D = b.get_meta("head")
		var ground: bool = b.get_meta("ground")
		var ph: float = b.get_meta("phase")
		if ph > 0.0: # no meio de um gesto
			ph = maxf(0.0, ph - dt * 3.0)
			var k := sin(ph * PI)
			if ground:
				head.rotation.x = k * 0.9
				head.position.z = 0.1 + k * 0.04
			else:
				head.rotation.y = k * (0.8 if int(b.get_meta("t") * 10.0) % 2 == 0 else -0.8)
			b.set_meta("phase", ph)
		if t <= 0.0:
			b.set_meta("phase", 1.0)
			t = randf_range(0.6, 2.5) if ground else randf_range(2.0, 6.0)
			if ground and randf() < 0.35: # passinho e meia-volta
				var home: Vector3 = b.get_meta("home")
				b.rotation.y += randf_range(-0.9, 0.9)
				if b.position.distance_to(home) > 1.2: # não se afasta do lugar dele
					b.rotation.y = atan2(home.x - b.position.x, home.z - b.position.z)
				b.position += Vector3(sin(b.rotation.y), 0, cos(b.rotation.y)) * 0.12
		b.set_meta("t", t)


# ---------- Texturas com a cor nos vértices (cidade dos cenários) ----------

const PLASTER := "tex:w_cimento:0.5:0.35" # reboco das fachadas
const TILES := "tex:t_colonial:0.5:0.8"    # telhas
const SLAB := "tex:cimento:0.3:0.7"        # lajes

## O desenho (claro/escuro e relevo) de uma textura do jogo por cima da cor de cada caixa, projetado
## no mundo: de cima nas faces deitadas, de frente nas de pé. kind = "tex:família:escala:força".
const TEXVC_SHADER := """
shader_type spatial;
render_mode specular_disabled%s;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.25;
uniform float strength = 1.0;
uniform float alpha = 1.0;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 u = vec3(0.0, 0.0, -1.0);
	vec2 uv;
	if (abs(n.y) > 0.5) {
		uv = wpos.xz * scale;
	} else {
		t = normalize(vec3(-n.z, 0.0, n.x));
		u = vec3(0.0, 1.0, 0.0);
		uv = vec2(dot(wpos, t), -wpos.y) * scale;
	}
	vec3 m = texture(mask, uv).rgb;
	vec3 c = COLOR.rgb * mix(1.0, m.r * 2.0, strength) * (1.0 - m.g * 0.22 * strength);
	ALBEDO = c;
	ROUGHNESS = mix(0.95, m.b, 0.5);
	vec2 b = (texture(bumps, uv).rg * 2.0 - 1.0) * strength;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n * sqrt(max(1.0 - dot(b, b), 0.05)) + t * b.x + u * b.y), 0.0)).xyz);
	%s
}
"""

static var _texvc := {} # opaco/translúcido -> Shader


func _tex_list(kind: String) -> Array:
	if not _tex.has(kind):
		_tex[kind] = []
	return _tex[kind]


func _tex_material(kind: String, ghost: bool) -> ShaderMaterial:
	if not _texvc.has(ghost):
		var sh := Shader.new()
		sh.code = TEXVC_SHADER % ([", blend_mix, depth_prepass_alpha", "ALPHA = alpha;"] if ghost else ["", ""])
		_texvc[ghost] = sh
	var parts := kind.split(":")
	var m := ShaderMaterial.new()
	m.shader = _texvc[ghost]
	m.set_shader_parameter("mask", SurfaceTex._texture(parts[1]))
	m.set_shader_parameter("bumps", SurfaceTex._texture(parts[1] + "_n"))
	m.set_shader_parameter("scale", float(parts[2]) if parts.size() > 2 else 0.25)
	m.set_shader_parameter("strength", float(parts[3]) if parts.size() > 3 else 1.0)
	return m


## Miudezas da rua feitas de caixas (o que não tem modelo no catálogo).
func _scen_prop(pr: Dictionary) -> void:
	var p: Vector2 = pr["pos"]
	var y: float = pr.get("y", 0.0)
	var xf := Transform3D(Basis(Vector3.UP, pr.get("yaw", 0.0)), Vector3(p.x, y, p.y))
	match pr["kind"]:
		"hidrante": # coluna vermelha com tampa e as duas bocas
			var red := Color("b8423a")
			_lb(xf, 0, 0.05, 0, 0.36, 0.1, 0.36, Color("8a8780"))
			_lb(xf, 0, 0.38, 0, 0.24, 0.6, 0.24, red)
			_lb(xf, 0, 0.7, 0, 0.3, 0.06, 0.3, red.darkened(0.2))
			_lb(xf, 0, 0.8, 0, 0.18, 0.14, 0.18, red)
			_lb(xf, 0, 0.9, 0, 0.06, 0.06, 0.06, Color("d4b24a"))
			for e in [-1, 1]:
				_lb(xf, e * 0.17, 0.45, 0, 0.12, 0.1, 0.1, red.darkened(0.1))
		"caixotes": # feira: caixotes de madeira empilhados, com frutas por cima
			for k in 3:
				var cx := -0.45 + k * 0.45
				_lb(xf, cx, 0.17, 0, 0.42, 0.34, 0.34, Color("a8794a").darkened(0.05 * k))
				_lb(xf, cx, 0.36, 0, 0.36, 0.06, 0.28, Color(["e8873a", "c0392b", "7cb342"][k]))
			_lb(xf, -0.22, 0.52, 0, 0.42, 0.34, 0.34, Color("9a6a3e"))
			_lb(xf, -0.22, 0.71, 0, 0.36, 0.06, 0.28, Color("f4c430"))
		"bueiro": # grelha de ferro rente ao chão
			_lb(xf, 0, 0.0, 0, 0.8, 0.02, 0.45, Color("3a3834"))
			for k in 5:
				_lb(xf, -0.28 + k * 0.14, 0.012, 0, 0.05, 0.01, 0.38, Color("57534c"))


## Empena voltada para o lote: calha no alto, condensadoras de ar com o escorrido embaixo e a
## fiação da rua correndo pela parede até a caixa do medidor.
func _wall_life(xf: Transform3D, t: Dictionary, side: int, L: float, f0: int, f1: int) -> void:
	var seed: int = t["seed"]
	var fh: float = t["fh"]
	var wall: Color = t["wall"]
	if f1 == t["floors"]: # calha
		_lb(xf, 0, f1 * fh - 0.12, 0.1, L - 0.2, 0.14, 0.16, Color("8a8780"))
	for f in range(maxi(f0, 1), f1):
		for k in 2:
			if _hrand(seed, side, f * 3 + k, 40) > 0.45:
				continue
			var lx := (_hrand(seed, side, f * 3 + k, 41) - 0.5) * (L - 3.0)
			var y := f * fh + 0.9
			_lb(xf, lx, y, 0.22, 0.82, 0.56, 0.38, Color("e2e2dc"))
			_lb(xf, lx + 0.12, y, 0.42, 0.48, 0.42, 0.02, Color("8a8a86")) # grade do ventilador
			for e in [-1, 1]:
				_lb(xf, lx + e * 0.3, y - 0.32, 0.2, 0.05, 0.05, 0.42, Color("6b6b6b")) # mão-francesa
			_lb(xf, lx - 0.25, y - 0.9, 0.011, 0.12, 1.2, 0.02, wall.darkened(0.05)) # escorrido
			_lb(xf, lx - 0.3, y + 0.25, 0.08, 0.03, 0.03, 0.2, Color("dcdcd6")) # cano até a janela
	if f0 == 0: # fiação: corre pela parede, desce até o medidor
		var wy := 2.55
		_lb(xf, 0, wy, 0.04, L - 0.6, 0.03, 0.03, Color("2b2b2e"))
		_lb(xf, 0, wy - 0.18, 0.04, L * 0.7, 0.025, 0.025, Color("3a3a3a"))
		for k in int(L / 2.0): # grampos
			_lb(xf, -L / 2.0 + 0.6 + k * 2.0, wy, 0.05, 0.06, 0.08, 0.04, Color("bdb9b1"))
		var mx := L / 2.0 - 1.3
		_lb(xf, mx, (wy + 1.4) / 2.0, 0.04, 0.035, wy - 1.4, 0.03, Color("2b2b2e"))
		_lb(xf, mx, 1.3, 0.08, 0.45, 0.55, 0.16, Color("c9c4b8")) # caixa do medidor
		_lb(xf, mx, 1.35, 0.17, 0.25, 0.2, 0.02, Color("8fb3c8"))


static var _puff: Mesh


## Bola achatada e facetada para as nuvens (as caixas deixavam o contorno quadrado).
static func _cloud_puff() -> Mesh:
	if _puff == null:
		var sm := SphereMesh.new()
		sm.radius = 0.62
		sm.height = 1.0
		sm.radial_segments = 12
		sm.rings = 6
		_puff = sm
	return _puff


## Tamanho (largura, altura, comprimento) dos carros do kit, para pôr os retrovisores e as lanternas.
const CAR_DIMS := {"carro": Vector3(1.8, 1.3, 3.0), "hatch": Vector3(1.7, 1.2, 2.8), "van": Vector3(1.85, 1.5, 3.0),
	"carro_antigo": Vector3(1.5, 1.25, 2.9), "suv": Vector3(1.85, 1.45, 3.0), "picape": Vector3(1.8, 1.4, 3.0), "esportivo": Vector3(1.75, 1.1, 2.9)}


## Carro parado num cenário: na cor dada (tons foscos), com retrovisores e lanternas traseiras;
## os "lit" estão com o farol aceso (acende de noite e joga uma mancha de luz no chão à frente).
func _scen_car(d: Dictionary, at: Vector3) -> void:
	var type: String = d["type"]
	var col: Color = d["color"]
	var lit: bool = d.get("lit", false)
	var xf := Transform3D(Basis(Vector3.UP, d["yaw"]).scaled(Vector3.ONE * float(d["scale"])), at)
	for part in Models.parts_colored(type, col.to_html(false)):
		var item := _item(xf, part, part[2])
		(_glow if lit and part[2] == Color("fff3c4") else _opaque).append(item)
	if not CAR_DIMS.has(type):
		return
	var dm: Vector3 = CAR_DIMS[type]
	for e in [-1, 1]:
		_lb(xf, e * (dm.x / 2.0 + 0.02), dm.y * 0.58, dm.z * 0.16, 0.1, 0.04, 0.04, Color("2b2b2e"))   # haste
		_lb(xf, e * (dm.x / 2.0 + 0.09), dm.y * 0.6, dm.z * 0.15, 0.06, 0.1, 0.13, col.darkened(0.15)) # retrovisor
		var tail := [xf * Transform3D(Basis.from_scale(Vector3(0.24, 0.1, 0.04)), Vector3(e * dm.x * 0.34, dm.y * 0.42, -dm.z / 2.0 + 0.02)), Color("c0392b")]
		_tex_list("glow:ff3a2a:0.9").append(tail)
	if lit:
		for ly in [[1.3, 2.0, 0.5], [2.0, 3.4, 0.28], [2.8, 4.8, 0.16]]: # camadas somadas: forte perto do carro, some longe
			var bw: float = ly[0]
			var bl: float = ly[1]
			var bc := Color(1.0, 0.86, 0.62) * float(ly[2])
			_tex_list("beam").append([xf * Transform3D(Basis.from_scale(Vector3(bw, 0.01, bl)), Vector3(0, 0.04 / float(d["scale"]), dm.z / 2.0 + 0.1 + bl / 2.0)), Color(bc, 1.0)])
		_lamps.append([xf * Vector3(0, 0.6, dm.z / 2.0 + 1.5), Color("ffe6b0"), 5.0, 0.7])


## Prédio com o pé fora do chão (casinhas na encosta das serras): desenha e sobe tudo o que entrou.
func _tower_lifted(t: Dictionary) -> void:
	var lift: float = t.get("y0", 0.0)
	if lift == 0.0:
		_tower(t, 0, t["floors"])
		return
	var lists: Array = [_opaque, _glow]
	for tk in _tex:
		lists.append(_tex[tk])
	var marks := lists.map(func(l): return l.size())
	_tower(t, 0, t["floors"])
	for tk in _tex: # listas novas (a primeira telha, por exemplo)
		if not lists.has(_tex[tk]):
			lists.append(_tex[tk])
			marks.append(0)
	for i in lists.size():
		var l: Array = lists[i]
		for k in range(marks[i], l.size()):
			var xf: Transform3D = l[k][0]
			xf.origin.y += lift
			l[k][0] = xf


static var _ball_m: Mesh


## Esfera facetada de diâmetro 1 (pães, frutas, flores das lojas).
static func _ball_mesh() -> Mesh:
	if _ball_m == null:
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 8
		sm.rings = 4
		_ball_m = sm
	return _ball_m
