class_name GridView
extends Node2D
## Só DESENHA os dados. Para trocar o visual (sprites, isométrico), mexa aqui.

const POOL_RIM := Color("e9dfc8") # pedra de borda (atérmica)
const BG := Color(0.98, 0.97, 0.95)
const GRID := Color(0.89, 0.88, 0.83)
const WALL := Color(0.29, 0.31, 0.35)
const DOOR := Color(0.54, 0.35, 0.17)
const GLASS := Color(0.56, 0.83, 1.0)
const ACCENT := Color(0.18, 0.44, 0.93)
const BAD := Color(0.9, 0.2, 0.2)

var data: BuildData
var cell_size := 40
var hover := Vector2i(-1, -1)
var show_grid := true: # a grade só aparece com piso, chão ou parede selecionado
	set(v):
		show_grid = v
		queue_redraw()
## Nó em que os helpers de desenho estão desenhando agora (o terreno ou a camada do cursor).
var ci: CanvasItem = self
var _cursor_layer: Node2D
var hover_edge := Vector3i(-1, -1, -1)
var preview_edges: Array = []            # trecho de parede em traçado (Vector3i)
var preview_rect := Rect2i()               # retângulo de piso em traçado (em células); tamanho 0 = nenhum
var hover_vertex := Vector2i(-1, -1)      # canto da grade sob o cursor (ferramenta de parede)
var preview_type := ""
var preview_pos := Vector2i.ZERO # em 1/SUB de tile
var preview_rot := 0
var preview_var := 0 # variação de cor do móvel em prévia
var preview_dy := 0.0 # altura ajustada do móvel em prévia (9/0)
var preview_cells: Array = []  # células destacadas (piso: preencher cômodo)
var preview_tris: Array = []   # triângulos destacados (Vector3i(x, y, triângulo)), nas células cortadas
var hover_object := -1         # móvel destacado (o que Demolir/Mover/Conta-gotas vai pegar)
var hover_face: Array = []     # [parede, lado] destacado; lado -1 = a parede inteira
var hover_color := Color(0.25, 0.55, 1.0)
var preview_bad := false       # prévia em vermelho (vai apagar/demolir)
var traffic: Traffic           # carros e pedestres da rua (desenhados por TrafficView)
var show_roofs := true         # desenha os telhados (contorno translúcido)
var _water_layer: Node2D       # brilhos andando na água das piscinas
var _pool_cells: Array = []
var _water_t := 0.0


func _ready() -> void:
	# cenário em volta (rua, casas...) numa camada própria, atrás do terreno
	var sv := SceneryView.new()
	sv.data = data
	sv.cell_size = cell_size
	sv.show_behind_parent = true
	add_child(sv)
	var tv := TrafficView.new()
	tv.traffic = traffic
	tv.cell_size = cell_size
	tv.show_behind_parent = true
	add_child(tv)
	_water_layer = Node2D.new()
	add_child(_water_layer)
	_water_layer.draw.connect(_draw_water)
	_scan_pools()
	# cursor e prévias numa camada por cima: mexer o mouse só redesenha ela, não o terreno todo
	_cursor_layer = Node2D.new()
	add_child(_cursor_layer)
	_cursor_layer.draw.connect(_on_cursor_layer_draw)


## Redesenha só o cursor/prévias (barato; chamado a cada movimento do mouse).
func refresh_cursor() -> void:
	if _cursor_layer != null:
		_cursor_layer.queue_redraw()


## Redesenha o terreno e o cursor (quando os dados mudam).
func redraw_all() -> void:
	queue_redraw()
	refresh_cursor()
	_scan_pools()


func _scan_pools() -> void:
	_pool_cells.clear()
	for y in data.rows:
		for x in data.cols:
			if Catalog.is_pool(data.get_floor(Vector2i(x, y))):
				_pool_cells.append(Vector2i(x, y))


## A água das piscinas mexe: redesenha só a camada de brilhos, umas 12 vezes por segundo.
func _process(dt: float) -> void:
	if _pool_cells.is_empty() or not is_visible_in_tree():
		return
	_water_t += dt
	if fmod(_water_t, 0.08) < dt:
		_water_layer.queue_redraw()


func _draw_water() -> void:
	var s := float(cell_size)
	for c in _pool_cells:
		var o := Vector2(c) * s
		var hsh := fmod(float(c.x * 7 + c.y * 13) * 0.137, 1.0)
		for k in 3:
			var ph := fmod(_water_t * 0.22 + hsh + k * 0.33, 1.0)
			var y := fmod(hsh * 0.7 + k * 0.31, 0.85) + 0.05
			var a := sin(ph * PI) * 0.55 # aparece, anda e some
			var p := o + Vector2(ph * 0.75 + 0.05, y) * s
			_water_layer.draw_rect(Rect2(p, Vector2(0.22, 0.06) * s), Color(1, 1, 1, a))
		var tw := 0.5 + 0.5 * sin(_water_t * 3.0 + hsh * 20.0) # cintilar
		_water_layer.draw_rect(Rect2(o + Vector2(hsh, 1.0 - hsh) * s * 0.8, Vector2(0.06, 0.06) * s), Color(1, 1, 1, tw * 0.7))


func _on_cursor_layer_draw() -> void:
	ci = _cursor_layer
	_draw_cursor()
	ci = self


func _draw() -> void:
	ci = self
	if data == null:
		return
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(data.cols, data.rows) * cell_size), BG)
	_draw_layer(true)
	if data.level > 0:
		_draw_lower_level(data.level - 1)
	elif data.level < 0: # porão: fica escuro, com as paredes do térreo de guia
		_draw_lower_level(data.level + 1)
	_draw_layer(false)
	_draw_lifts()
	if data.level > BuildData.MIN_LEVEL: # vão da escada que vem do andar de baixo (ou do porão)
		for c in data.stair_cells(data.level - 1):
			ci.draw_rect(Rect2(Vector2(c) * cell_size, Vector2(cell_size, cell_size)), Color(0, 0, 0, 0.25))
	if show_grid:
		_draw_grid()
	# contorno do terreno, para separar do cenário em volta
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(data.cols, data.rows) * cell_size), Color(0.2, 0.32, 0.16, 0.7), false, 2.0)
	_draw_pool_rims()
	# ordem: móveis de chão, o que está em cima deles, paredes, e o que está preso nas paredes
	for layer in ["rug", "floor", "surface"]: # tapete por baixo de tudo
		for o in data.objects:
			if Catalog.mount(o["type"]) == layer:
				_draw_object(o["type"], o["pos"], o["rot"], 1.0, int(o.get("var", 0)))
	_draw_walls()
	for o in data.objects:
		if Catalog.mount(o["type"]) == "wall":
			_draw_object(o["type"], o["pos"], o["rot"], 1.0, int(o.get("var", 0)))
	if show_roofs:
		_draw_roofs()


## Outro andar aparece apagado (paredes clarinhas e a escada) para servir de guia:
## o de baixo, nos andares de cima; o térreo, no porão.
func _draw_lower_level(src: int) -> void:
	var s := float(cell_size)
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(data.cols, data.rows) * s), Color(0.05, 0.08, 0.12, 0.35 if src < data.level else 0.6))
	var lower := data.level_data(src)
	var ghost := Color(1, 1, 1, 0.35)
	for y in data.rows + 1:
		for x in data.cols:
			if lower["hwalls"][y][x] != "":
				ci.draw_line(Vector2(x, y) * s, Vector2(x + 1, y) * s, ghost, 3.0)
	for y in data.rows:
		for x in data.cols + 1:
			if lower["vwalls"][y][x] != "":
				ci.draw_line(Vector2(x, y) * s, Vector2(x, y + 1) * s, ghost, 3.0)
	for y in data.rows:
		for x in data.cols:
			if lower.get("dwalls", []).size() > y and lower["dwalls"][y][x] != "":
				ci.draw_line(Vector2(x, y) * s, Vector2(x + 1, y + 1) * s, ghost, 3.0)
			if lower.get("awalls", []).size() > y and lower["awalls"][y][x] != "":
				ci.draw_line(Vector2(x + 1, y) * s, Vector2(x, y + 1) * s, ghost, 3.0)
	for o in lower["objects"]:
		if Catalog.OBJECTS[o["type"]].get("stairs", false):
			_draw_object(o["type"], o["pos"], o["rot"], 0.55, int(o.get("var", 0)))


## Telhados vistos de cima: cor translúcida, contorno e cumeeira.
func _draw_roofs() -> void:
	var s := float(cell_size)
	for r in data.roofs:
		if r["level"] > data.level:
			continue
		var rect: Rect2i = r["rect"]
		var rr := Rect2(Vector2(rect.position) * s, Vector2(rect.size) * s).grow(4)
		var col := Color(r["color"])
		ci.draw_rect(rr, Color(col, 0.35))
		ci.draw_rect(rr, col.darkened(0.3), false, 2.0)
		match r["style"]:
			"roof_gable":
				ci.draw_line(Vector2(rr.get_center().x, rr.position.y), Vector2(rr.get_center().x, rr.end.y), col.darkened(0.4), 2.0)
			"roof_gable_side":
				ci.draw_line(Vector2(rr.position.x, rr.get_center().y), Vector2(rr.end.x, rr.get_center().y), col.darkened(0.4), 2.0)
			"roof_hip":
				ci.draw_line(rr.position, rr.end, col.darkened(0.4), 1.5)
				ci.draw_line(Vector2(rr.end.x, rr.position.y), Vector2(rr.position.x, rr.end.y), col.darkened(0.4), 1.5)


## Desenha o chão base (ground=true) ou os pisos (ground=false).
func _draw_layer(ground: bool) -> void:
	var s := float(cell_size)
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			var id := data.get_ground(c) if ground else data.get_floor(c)
			if id == "":
				continue
			var def: Dictionary = Catalog.GROUNDS[id] if ground else Catalog.FLOORS[id]
			var r := Rect2(Vector2(x, y) * s, Vector2(s, s))
			var line := Color.html(def["line"])
			ci.draw_rect(r, Color.html(def["color"]))
			_draw_pattern(def["pattern"], r, s, x, y, line)
	if not ground: # células com piso em triângulos (meia célula de cada piso, na diagonal)
		for sc in data.split_cells():
			var c0: Vector2i = sc[0]
			for t in 4:
				var fid: String = sc[1][t]
				if fid == "" or not Catalog.FLOORS.has(fid):
					continue
				var poly := tri_poly(Vector3i(c0.x, c0.y, t), s)
				var fc := Color.html(Catalog.FLOORS[fid]["color"])
				ci.draw_colored_polygon(poly, fc)
				ci.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[0]]), fc.darkened(0.12), 1.0)


## Fundação (borda grossa de pedra) e plataformas (borda clara e a altura no meio):
## as linhas só aparecem onde a altura do chão muda de uma célula para a outra.
func _draw_lifts() -> void:
	var s := float(cell_size)
	var has_found := data.level == 0 and not data.found.is_empty()
	if not has_found and data.plat.is_empty():
		return
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			var h := data.cell_lift(c)
			if h <= 0.0:
				continue
			var fnd := has_found and data.found.has(BuildData._ck(c))
			var o := Vector2(x, y) * s
			if fnd and data.get_floor(c) == "" and not data.tfloors.has(BuildData._ck(c)):
				ci.draw_rect(Rect2(o, Vector2(s, s)), Color("9a9187")) # fundação sem piso: pedra
			for k in 4: # bordas onde o vizinho é mais baixo
				var n: Vector2i = c + [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][k]
				if data.in_bounds(n) and data.cell_lift(n) >= h - 0.001:
					continue
				var a: Vector2 = o + [Vector2(0, 0), Vector2(s, 0), Vector2(s, s), Vector2(0, s)][k]
				var b: Vector2 = o + [Vector2(s, 0), Vector2(s, s), Vector2(0, s), Vector2(0, 0)][k]
				var nf := has_found and data.found.has(BuildData._ck(n))
				ci.draw_line(a, b, Color("6f665c") if fnd and not nf else Color(1, 1, 1, 0.85), 3.0 if fnd and not nf else 2.0)
			var ph := float(data.plat.get(BuildData._ck(c), 0.0))
			if ph > 0.0 and (x + y) % 3 == 0: # altura da plataforma escrita de vez em quando
				ci.draw_string(ThemeDB.fallback_font, o + Vector2(3, s - 4), String.num(ph, 2).replace(".", ","), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0, 0, 0, 0.55))


## Os 3 cantos (em pixels) do triângulo t de uma célula: 0 cima, 1 direita, 2 baixo, 3 esquerda.
static func tri_poly(t: Vector3i, s: float) -> PackedVector2Array:
	var o := Vector2(t.x, t.y) * s
	var tl := o
	var tr := o + Vector2(s, 0)
	var br := o + Vector2(s, s)
	var bl := o + Vector2(0, s)
	var c := o + Vector2(s, s) / 2.0
	match t.z:
		0: return PackedVector2Array([tl, tr, c])
		1: return PackedVector2Array([tr, br, c])
		2: return PackedVector2Array([br, bl, c])
	return PackedVector2Array([bl, tl, c])


## Onde a aresta começa (pixels), o ângulo e o comprimento dela; diagonais medem s·√2.
static func edge_frame(e: Vector3i, s: float) -> Array:
	match e.z:
		0: return [Vector2(e.x, e.y) * s, 0.0, s]
		1: return [Vector2(e.x, e.y) * s, PI / 2, s]
		2: return [Vector2(e.x, e.y) * s, PI / 4, s * sqrt(2.0)]
	return [Vector2(e.x + 1, e.y) * s, PI * 0.75, s * sqrt(2.0)]


## Desenho de cada tipo de piso/chão dentro de uma célula r (s = tamanho da célula).
func _draw_pattern(pattern: String, r: Rect2, s: float, x: int, y: int, line: Color) -> void:
	var o := r.position
	match pattern:
		"planks": # tábuas, com a emenda alternando de lugar
			ci.draw_line(o + Vector2(0, s * 0.5), o + Vector2(s, s * 0.5), line, 1.0)
			var j := s * (0.3 if (x + y) % 2 == 0 else 0.7)
			ci.draw_line(o + Vector2(j, 0), o + Vector2(j, s * 0.5), line, 1.0)
			ci.draw_line(o + Vector2(s - j, s * 0.5), o + Vector2(s - j, s), line, 1.0)
		"parquet": # tacos: as tirinhas mudam de direção de célula em célula
			for k in [1, 2]:
				if (x + y) % 2 == 0:
					ci.draw_line(o + Vector2(s * k / 3.0, 0), o + Vector2(s * k / 3.0, s), line, 1.0)
				else:
					ci.draw_line(o + Vector2(0, s * k / 3.0), o + Vector2(s, s * k / 3.0), line, 1.0)
			ci.draw_rect(r.grow(-0.5), line, false, 1.0)
		"grid":
			ci.draw_rect(r.grow(-0.5), line, false, 1.0)
		"bigtile": # placas grandes de 2x2 células
			if x % 2 == 0:
				ci.draw_line(o, o + Vector2(0, s), line, 1.0)
			if y % 2 == 0:
				ci.draw_line(o, o + Vector2(s, 0), line, 1.0)
		"marble": # veios que variam de célula para célula
			var a := s * (0.15 + ((x * 7 + y * 3) % 5) * 0.15)
			var b := s * (0.2 + ((x * 3 + y * 5) % 4) * 0.2)
			ci.draw_line(o + Vector2(0, a), o + Vector2(s * 0.5, (a + b) * 0.5 + s * 0.1), line, 1.0)
			ci.draw_line(o + Vector2(s * 0.5, (a + b) * 0.5 + s * 0.1), o + Vector2(s, b), line, 1.0)
		"hydraulic": # ladrilho: losango no meio e cantinhos
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(s * 0.5, s * 0.18), o + Vector2(s * 0.82, s * 0.5),
				o + Vector2(s * 0.5, s * 0.82), o + Vector2(s * 0.18, s * 0.5)]), line)
			for cc in [Vector2.ZERO, Vector2(s, 0), Vector2(0, s), Vector2(s, s)]:
				ci.draw_circle(o + cc, s * 0.14, line)
			ci.draw_rect(r.grow(-0.5), line.lerp(Color.WHITE, 0.5), false, 1.0)
		"mosaic": # pastilhas: grade 3x3
			for k in [1, 2]:
				ci.draw_line(o + Vector2(s * k / 3.0, 0), o + Vector2(s * k / 3.0, s), line, 1.0)
				ci.draw_line(o + Vector2(0, s * k / 3.0), o + Vector2(s, s * k / 3.0), line, 1.0)
			ci.draw_rect(r.grow(-0.5), line, false, 1.0)
		"stones": # pedras irregulares
			ci.draw_polyline(PackedVector2Array([o + Vector2(0, s * 0.42), o + Vector2(s * 0.55, s * 0.36), o + Vector2(s, s * 0.5)]), line, 1.0)
			ci.draw_line(o + Vector2(s * 0.5, 0), o + Vector2(s * 0.46, s * 0.37), line, 1.0)
			ci.draw_line(o + Vector2(s * 0.3, s * 0.4), o + Vector2(s * 0.36, s), line, 1.0)
			ci.draw_line(o + Vector2(s * 0.75, s * 0.45), o + Vector2(s * 0.7, s), line, 1.0)
		"waves": # pedra portuguesa: ondas
			var pts := PackedVector2Array()
			var ph := 0.0 if y % 2 == 0 else PI
			for k in 9:
				var t := k / 8.0
				pts.append(o + Vector2(s * t, s * 0.5 + sin(t * TAU + ph) * s * 0.22))
			ci.draw_polyline(pts, line, 2.0)
		"dots":
			ci.draw_rect(Rect2(o + Vector2(s * 0.27, s * 0.33), Vector2(2, 2)), line)
			ci.draw_rect(Rect2(o + Vector2(s * 0.87, s * 0.93), Vector2(2, 2)), line)
		"gravel": # brita: muitos pontinhos
			for k in 7:
				var px := float((x * 13 + y * 7 + k * 11) % 27 + 2)
				var py := float((x * 5 + y * 17 + k * 19) % 27 + 2)
				ci.draw_rect(Rect2(o + Vector2(px, py) * s / 30.0, Vector2(2, 2)), line)
		"water":
			for k in [0.3, 0.65]:
				ci.draw_line(o + Vector2(s * 0.15, s * k), o + Vector2(s * 0.45, s * k - 3), line, 1.5)
				ci.draw_line(o + Vector2(s * 0.45, s * k - 3), o + Vector2(s * 0.85, s * k), line, 1.5)
		"soil":
			ci.draw_rect(Rect2(o + Vector2(s * 0.3, s * 0.7), Vector2(3, 2)), line)
			ci.draw_rect(Rect2(o + Vector2(s * 0.8, s * 0.27), Vector2(3, 2)), line)
		"sand":
			ci.draw_rect(Rect2(o + Vector2(s * 0.4, s * 0.8), Vector2(2, 2)), line)
			ci.draw_rect(Rect2(o + Vector2(s * 0.83, s * 0.33), Vector2(2, 2)), line)
		"grass":
			ci.draw_rect(Rect2(o + Vector2(s * 0.33, s * 0.4), Vector2(2, 5)), line)
			ci.draw_rect(Rect2(o + Vector2(s * 0.9, s * 0.87), Vector2(2, 5)), line)


## Borda da piscina: aparece sozinha onde um tile de piscina encosta num que não é.
func _draw_pool_rims() -> void:
	var s := float(cell_size)
	for y in data.rows:
		for x in data.cols:
			var c := Vector2i(x, y)
			if not Catalog.is_pool(data.get_floor(c)):
				continue
			var o := Vector2(x, y) * s
			if not Catalog.is_pool(data.get_floor(c + Vector2i.UP)):
				ci.draw_line(o + Vector2(-2, 0), o + Vector2(s + 2, 0), POOL_RIM, 4.0)
			if not Catalog.is_pool(data.get_floor(c + Vector2i.DOWN)):
				ci.draw_line(o + Vector2(-2, s), o + Vector2(s + 2, s), POOL_RIM, 4.0)
			if not Catalog.is_pool(data.get_floor(c + Vector2i.LEFT)):
				ci.draw_line(o + Vector2(0, -2), o + Vector2(0, s + 2), POOL_RIM, 4.0)
			if not Catalog.is_pool(data.get_floor(c + Vector2i.RIGHT)):
				ci.draw_line(o + Vector2(s, -2), o + Vector2(s, s + 2), POOL_RIM, 4.0)


func _draw_grid() -> void:
	var w := data.cols * cell_size
	var h := data.rows * cell_size
	for x in data.cols + 1:
		ci.draw_line(Vector2(x * cell_size, 0), Vector2(x * cell_size, h), GRID, -1.0) # -1 = 1 pixel de tela, mesmo com zoom
	for y in data.rows + 1:
		ci.draw_line(Vector2(0, y * cell_size), Vector2(w, y * cell_size), GRID, -1.0)


const WALL_TH := 8.0


func _draw_walls() -> void:
	for y in data.rows + 1:
		for x in data.cols:
			var id: String = data.hwalls[y][x]
			if id != "":
				_draw_edge_wall(Vector3i(x, y, 0), id)
	for y in data.rows:
		for x in data.cols + 1:
			var id: String = data.vwalls[y][x]
			if id != "":
				_draw_edge_wall(Vector3i(x, y, 1), id)
	for y in data.rows:
		for x in data.cols:
			for z in [2, 3]:
				var id: String = data.get_wall_edge(Vector3i(x, y, z))
				if id != "":
					_draw_diag_wall(Vector3i(x, y, z), id)


## Parede diagonal: o mesmo desenho das retas, girado 45° e com comprimento s·√2.
func _draw_diag_wall(e: Vector3i, raw_id: String) -> void:
	var f := edge_frame(e, float(cell_size))
	var len: float = f[2]
	var th := WALL_TH
	var id := Catalog.wall_base(raw_id)
	ci.draw_set_transform(f[0], f[1], Vector2.ONE)
	match id:
		"wall":
			ci.draw_rect(Rect2(-th / 2, -th / 2, len + th, th), WALL)
			_draw_paint_sides(e, len, th)
		"high_wall":
			var th2 := th * 1.4
			ci.draw_rect(Rect2(-th2 / 2, -th2 / 2, len + th2, th2), HIGH_COL)
			ci.draw_line(Vector2(0, 0), Vector2(len, 0), HIGH_COL.lightened(0.25), 1.5)
			_draw_paint_sides(e, len, th2)
		_:
			_draw_low_edge(id, len, e)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


const HALF_COL := Color(0.55, 0.57, 0.62)
const HIGH_COL := Color(0.2, 0.21, 0.24)
const FENCE_COL := Color(0.63, 0.48, 0.29)
const GATE_COL := Color(0.79, 0.64, 0.42)
const HEDGE_COL := Color("3f7f3a")


## Meia parede, cerca e portão (no espaço local da aresta: x ao longo, y espessura).
func _draw_low_edge(id: String, s: float, e := Vector3i.ZERO) -> void:
	if id == "hedge": # cerca viva: faixa verde grossa com tufos mais claros (e umas florzinhas)
		var th := WALL_TH * 1.5
		ci.draw_rect(Rect2(-th / 2, -th / 2, s + th, th), HEDGE_COL)
		var hsh := (e.x * 73 + e.y * 37 + e.z * 11) % 7
		for k in 3:
			var cx := s * (0.2 + k * 0.3) + float((hsh + k * 3) % 5 - 2)
			ci.draw_circle(Vector2(cx, float((hsh + k) % 3 - 1)), th * 0.38, HEDGE_COL.lightened(0.14))
		if hsh < 2:
			ci.draw_circle(Vector2(s * 0.55, -th * 0.15), 1.6, Color("f48fb1"))
	elif id == "half_wall":
		var th := WALL_TH * 0.7
		ci.draw_rect(Rect2(-th / 2, -th / 2, s + th, th), HALF_COL)
	elif id == "fence":
		ci.draw_line(Vector2(0, 0), Vector2(s, 0), FENCE_COL, 2.0)
		for a in [0.0, s * 0.5, s]:
			ci.draw_rect(Rect2(a - 2, -3, 4, 6), FENCE_COL.darkened(0.25))
	else: # gate
		for a in [0.0, s]:
			ci.draw_rect(Rect2(a - 3, -4, 6, 8), FENCE_COL.darkened(0.25))
		var hinge := Vector2(3, 0)
		ci.draw_line(hinge, hinge + Vector2(0, -(s - 6)), GATE_COL, 2.0)
		ci.draw_arc(hinge, s - 6, -PI / 2, 0.0, 12, GATE_COL, 1.0)


## Faixa fininha na cor da pintura de cada lado da parede (se o lado estiver pintado).
## No espaço local da aresta: y negativo = lado 0 nas horizontais; nas verticais (giradas
## 90°) o y negativo aponta para +x, que é o lado 1.
## Meia parede: a faixa vira duas (fora = parte de cima, dentro = parte de baixo).
## Acabamento: uma linha fininha na cor dele, rente à faixa.
func _draw_paint_sides(e: Vector3i, s: float, th: float) -> void:
	for side in 2:
		# lado "negativo" (y local < 0) de cada orientação, depois de girar o desenho
		var neg := (side == 0) if e.z == 0 or e.z == 2 else (side == 1)
		var pid := data.get_paint(e, side)
		var low := data.get_paint_low(e, side)
		if pid != "" and Catalog.PAINTS.has(pid):
			var y := -th / 2 if neg else th / 2 - 2.5
			if low != "" and Catalog.PAINTS.has(low):
				ci.draw_rect(Rect2(-th / 2, y if neg else y + 1.25, s + th, 1.25), Color.html(Catalog.PAINTS[pid]["color"]))
			else:
				ci.draw_rect(Rect2(-th / 2, y, s + th, 2.5), Color.html(Catalog.PAINTS[pid]["color"]))
		if low != "" and Catalog.PAINTS.has(low):
			var yl := -th / 2 + 1.25 if neg else th / 2 - 2.5
			ci.draw_rect(Rect2(-th / 2, yl, s + th, 1.25), Color.html(Catalog.PAINTS[low]["color"]))
		var tr := data.get_trims(e, side)
		if not tr.is_empty():
			var tc: String = tr.get("moldura", tr.get("friso", tr.get("rodape", "")))
			var yt := -th / 2 - 1.5 if neg else th / 2 + 0.5
			ci.draw_rect(Rect2(0, yt, s, 1.0), Color(tc))




## A aresta vizinha ao longo da mesma linha (dir = -1 anterior, +1 próxima).
func _along(e: Vector3i, dir: int) -> Vector3i:
	return e + (Vector3i(dir, 0, 0) if e.z == 0 else Vector3i(0, dir, 0))


## Desenha uma parede sobre a linha da grade. No espaço local: x vai ao longo da
## aresta e y é a espessura; arestas verticais são só giradas 90°.
func _draw_edge_wall(e: Vector3i, raw_id: String) -> void:
	var s := float(cell_size)
	var th := WALL_TH
	var id := Catalog.wall_base(raw_id)
	var dcol := Catalog.wall_color(raw_id) # cor da porta / moldura da janela
	var linked := Catalog.wall_links(id)
	# em uma sequência conexa, só a primeira aresta desenha (a sequência toda)
	if linked and data.get_wall_edge(_along(e, -1)) == raw_id:
		return
	var n := 1
	while linked and data.get_wall_edge(e + (Vector3i(n, 0, 0) if e.z == 0 else Vector3i(0, n, 0))) == raw_id:
		n += 1
	var length := s * n
	ci.draw_set_transform(Vector2(e.x, e.y) * s, 0.0 if e.z == 0 else PI / 2, Vector2.ONE)
	if id == "half_wall" or id == "fence" or id == "gate" or id == "hedge":
		_draw_low_edge(id, s, e)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if id == "wall":
		ci.draw_rect(Rect2(-th / 2, -th / 2, s + th, th), WALL)
		_draw_paint_sides(e, s, th)
	elif id == "high_wall": # muro alto: mais grosso e mais escuro, com uma linha no meio
		var th2 := th * 1.4
		ci.draw_rect(Rect2(-th2 / 2, -th2 / 2, s + th2, th2), HIGH_COL)
		ci.draw_line(Vector2(0, 0), Vector2(s, 0), HIGH_COL.lightened(0.25), 1.5)
		_draw_paint_sides(e, s, th2)
	else:
		# batentes nas pontas da abertura (também fecham os cantos)
		ci.draw_rect(Rect2(-th / 2, -th / 2, th, th), WALL)
		ci.draw_rect(Rect2(length - th / 2, -th / 2, th, th), WALL)
		_draw_paint_sides(e, s, th)
		if id == "door_opening" or id == "door_archway": # vão sem porta: só uma soleira tracejada
			for k in int(length / 6.0):
				ci.draw_line(Vector2(th / 2 + k * 6.0, 0), Vector2(th / 2 + k * 6.0 + 3.0, 0), WALL.lightened(0.3), 2.0)
			if id == "door_archway":
				for side in [th / 2, length - th / 2 - 4.0]:
					ci.draw_rect(Rect2(side, -th / 2, 4.0, th), WALL.lightened(0.15))
		elif id == "door_barn": # porta de correr: a folha fica ao lado, por fora
			ci.draw_rect(Rect2(length, th / 2, s - th, 3), dcol)
			ci.draw_line(Vector2(0, th / 2 + 1.5), Vector2(length * 2 - th, th / 2 + 1.5), Color(0.15, 0.15, 0.17), 1.0)
		elif id.begins_with("door"):
			if n == 1:
				var hinge := Vector2(th / 2, 0)
				var leaf := s - th
				ci.draw_line(hinge, hinge + Vector2(0, -leaf), dcol, 3.0)
				ci.draw_arc(hinge, leaf, -PI / 2, 0.0, 14, dcol, 1.5)
			else:
				# porta dupla: duas folhas, uma em cada ponta, encontrando-se no meio
				var leaf := length / 2.0 - th / 2
				var h1 := Vector2(th / 2, 0)
				var h2 := Vector2(length - th / 2, 0)
				ci.draw_line(h1, h1 + Vector2(0, -leaf), dcol, 3.0)
				ci.draw_arc(h1, leaf, -PI / 2, 0.0, 14, dcol, 1.5)
				ci.draw_line(h2, h2 + Vector2(0, -leaf), dcol, 3.0)
				ci.draw_arc(h2, leaf, -PI, -PI / 2, 14, dcol, 1.5)
		elif id.begins_with("window"):
			ci.draw_rect(Rect2(th / 2, -th / 2 + 1, length - th, th - 2), GLASS)
			ci.draw_line(Vector2(th / 2, 0), Vector2(length - th / 2, 0), dcol, 2.0)
			if id == "window_shutters":
				for sx in [th / 2 - 6, length - th / 2]:
					ci.draw_rect(Rect2(sx, -th / 2 - 2, 6, th + 4), dcol)
			elif id == "window_round":
				ci.draw_circle(Vector2(length / 2, 0), th * 0.45, dcol)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Contorno no móvel ou no lado da parede que a ferramenta vai pegar.
func _draw_hover_target(s: float) -> void:
	if hover_object >= 0 and hover_object < data.objects.size():
		var o: Dictionary = data.objects[hover_object]
		var box := BuildData.object_rect(o["type"], o["pos"], o["rot"])
		var center := (Vector2(box.position) + Vector2(box.size) / 2.0) * s / BuildData.SUB
		if Catalog.mount(o["type"]) == "wall":
			center += Vector2.DOWN.rotated(deg_to_rad(o["rot"])) * (WALL_TH / 2.0)
		var f := Models.footprint(o["type"])
		if Catalog.mount(o["type"]) == "wall":
			f = Rect2(-Catalog.size_tiles(o["type"]) / 2.0, Catalog.size_tiles(o["type"]))
		var pts := PackedVector2Array()
		for k in [f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)]:
			pts.append(center + (k * s).rotated(deg_to_rad(o["rot"])))
		ci.draw_colored_polygon(pts, Color(hover_color, 0.22))
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(1, 1, 1, 0.9), 4.0)
		ci.draw_polyline(pts, hover_color, 2.0)
	if hover_face.size() == 2 and data.edge_in_bounds(hover_face[0]):
		var e: Vector3i = hover_face[0]
		var side: int = hover_face[1]
		var fr := edge_frame(e, s)
		var th := WALL_TH + 2.0
		ci.draw_set_transform(fr[0], fr[1], Vector2.ONE)
		if side < 0: # a parede toda
			ci.draw_rect(Rect2(-th / 2, -th / 2, fr[2] + th, th), Color(hover_color, 0.6))
		else: # uma faixa só do lado que vai ser pintado
			var neg := (side == 0) if e.z == 0 or e.z == 2 else (side == 1)
			var y := -th / 2 - 4.0 if neg else th / 2
			ci.draw_rect(Rect2(0, y, fr[2], 4.0), hover_color)
			ci.draw_rect(Rect2(-th / 2, -th / 2, fr[2] + th, th), Color(hover_color, 0.25))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Desenha o móvel visto de cima, com as mesmas peças do modelo 3D, para a orientação
## ficar clara (encosto do sofá, travesseiro da cama...). A seta branca aponta a FRENTE.
func _draw_object(type: String, pos: Vector2i, rot: int, alpha: float, v := 0) -> void:
	var def: Dictionary = Catalog.OBJECTS[type]
	var s := float(cell_size)
	var box := BuildData.object_rect(type, pos, rot)
	var center := (Vector2(box.position) + Vector2(box.size) / 2.0) * s / BuildData.SUB
	var base := Catalog.size_tiles(type) * s
	var foot := Rect2(-base / 2.0, base).grow(-1.5 if minf(base.x, base.y) > 12.0 else -0.5)
	if Catalog.mount(type) == "wall": # encosta na face da parede, não no meio dela
		center += Vector2.DOWN.rotated(deg_to_rad(rot)) * (WALL_TH / 2.0)
	ci.draw_set_transform(center, deg_to_rad(rot), Vector2.ONE)
	for part in Models.parts_top_down_v(type, v):
		var c: Color = part[2]
		c.a *= alpha
		var sz := Vector2(part[1].x, part[1].z) * s
		var rr := Rect2(Vector2(part[0].x, part[0].z) * s - sz / 2.0, sz)
		ci.draw_rect(rr, c)
		ci.draw_rect(rr, c.darkened(0.35), false, 1.0)
	var edge := Color.html(def["color"]).darkened(0.55)
	edge.a = alpha
	ci.draw_rect(foot, edge, false, 2.0)
	# seta da frente (a frente é "para baixo" antes de girar); itens pequenos não têm espaço
	if foot.size.x >= 16.0 and foot.size.y >= 14.0:
		var e := Vector2(0, foot.end.y)
		var arrow := PackedVector2Array([e + Vector2(-7, -10), e + Vector2(7, -10), e + Vector2(0, -1)])
		ci.draw_colored_polygon(arrow, Color(1, 1, 1, 0.92 * alpha))
		ci.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), Color(0.1, 0.1, 0.12, alpha), 1.5)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_cursor() -> void:
	var s := float(cell_size)
	_draw_hover_target(s)
	if hover_vertex.x >= 0 and hover_vertex.x <= data.cols and hover_vertex.y >= 0 and hover_vertex.y <= data.rows:
		ci.draw_circle(Vector2(hover_vertex) * s, 4.0, ACCENT) # ponto de início do traçado
	var col := BAD if preview_bad else ACCENT
	for t in preview_tris:
		ci.draw_colored_polygon(tri_poly(t, s), Color(col, 0.32))
	if not preview_cells.is_empty() or not preview_tris.is_empty():
		for c in preview_cells:
			ci.draw_rect(Rect2(Vector2(c) * s, Vector2(s, s)), Color(col, 0.28))
		return
	if preview_rect.size != Vector2i.ZERO:
		var rr := Rect2(Vector2(preview_rect.position) * s, Vector2(preview_rect.size) * s)
		ci.draw_rect(rr, Color(col, 0.25))
		ci.draw_rect(rr, col, false, 2.0)
		return
	if not preview_edges.is_empty():
		for pe in preview_edges:
			var f := edge_frame(pe, s)
			ci.draw_set_transform(f[0], f[1], Vector2.ONE)
			ci.draw_rect(Rect2(-WALL_TH / 2, -WALL_TH / 2, f[2] + WALL_TH, WALL_TH), Color(col, 0.55))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if data.edge_in_bounds(hover_edge):
		var hf := edge_frame(hover_edge, s)
		ci.draw_set_transform(hf[0], hf[1], Vector2.ONE)
		ci.draw_rect(Rect2(-WALL_TH / 2, -WALL_TH / 2, hf[2] + WALL_TH, WALL_TH), Color(ACCENT, 0.45))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if not data.in_bounds(hover):
		return
	var origin := Vector2(hover) * cell_size
	if preview_type != "":
		var ok := data.can_place_object(preview_type, preview_pos, preview_rot, preview_dy)
		_draw_object(preview_type, preview_pos, preview_rot, 0.55, preview_var)
		var fs := Vector2(BuildData.object_rect(preview_type, preview_pos, preview_rot).size) * cell_size / BuildData.SUB
		ci.draw_rect(Rect2(Vector2(preview_pos) * cell_size / BuildData.SUB, fs), ACCENT if ok else BAD, false, 2.0)
	elif hover_object < 0 and hover_face.is_empty(): # com algo destacado, o quadradinho só atrapalha
		ci.draw_rect(Rect2(origin, Vector2(cell_size, cell_size)).grow(-1), ACCENT, false, 2.0)
