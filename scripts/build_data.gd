class_name BuildData
extends RefCounted
## Os DADOS da construção. Não desenha nada e não sabe de mouse ou interface.
## Tudo que muda aqui emite o sinal `changed`.

signal changed
## Itens que ficaram sem apoio (parede demolida, móvel de baixo removido) e saíram junto.
signal items_dropped(count: int)
## Parte do que foi pedido não pôde ser feita (o motivo, para mostrar ao jogador).
signal refused(why: String)
## Móvel colocado pelo jogador (para a animação).
signal placed(o: Dictionary)
## O terreno mudou de tamanho (novo terreno ou save de outro tamanho): o cenário em volta refaz.
signal resized

## Tamanhos de terreno do "Novo terreno" (nome, colunas, linhas).
const LOT_SIZES := [["Pequeno", 20, 15], ["Médio", 30, 20], ["Grande", 40, 28], ["Enorme", 50, 40]]
const LOT_MIN := 8
const LOT_MAX := 64

var cols := 24
var rows := 16
var ground: Array = []   # chão base: grade de String, nunca vazia
var scenario := "bairro" # cenário em volta do terreno (Scenarios): muda o entorno e trava o clima
var floors: Array = []   # pisos por cima do chão ("" = sem piso)
## Paredes ficam nas BORDAS entre células. Uma aresta é Vector3i(x, y, orientação):
##   orientação 0 = horizontal, o lado de CIMA da célula (x, y)  -> hwalls[y][x], y de 0..rows
##   orientação 1 = vertical,   o lado ESQUERDO da célula (x, y) -> vwalls[y][x], x de 0..cols
## Valores: "" (vazio), "wall", "door", "window".
var hwalls: Array = []
var vwalls: Array = []
## Paredes DIAGONAIS atravessam a célula de canto a canto:
##   orientação 2 = "\" do canto superior esquerdo ao inferior direito -> dwalls[y][x]
##   orientação 3 = "/" do canto superior direito ao inferior esquerdo -> awalls[y][x]
## Lado 0 de uma diagonal é o de cima (o que tem o meio da borda de cima da célula).
var dwalls: Array = []
var awalls: Array = []
## Tipos que podem ir na diagonal (porta, janela e portão só nas retas, por enquanto).
## Triângulos de uma célula (cortada pelas duas diagonais): 0 cima, 1 direita, 2 baixo, 3 esquerda.
## Piso em triângulos: "x,y" -> [piso de cada triângulo] (só nas células divididas; nelas
## floors[y][x] fica ""). Dá para ter meia célula de um piso e meia de outro na diagonal.
var tfloors := {}
const NO_EDGE := Vector3i(-1, -1, -1)
## Paredes que seguram itens de parede (quadro, TV...): a parede comum e o muro alto.
const SOLID_WALLS := ["wall", "high_wall"]
## Móveis: lista de {type: String, pos: Vector2i, rot: int}.
## `pos` é o canto superior esquerdo em 1/SUB de tile (SUB=16 -> passos de 1/16 de tile).
## O passo normal continua 1/4 de tile (QUARTER); 1/16 é a colocação livre (Alt).
var objects: Array = []
const SUB := 16
const QUARTER := SUB / 4 # 1/4 de tile, o passo normal dos móveis
## Colocação livre (Alt, como no The Sims): móveis podem se sobrepor. As outras regras
## (parede, piscina, piso no andar de cima) continuam valendo. Quem liga é o main.
var ignore_collisions := false
## Altura ajustável (teclas 9/0, como no The Sims): cada móvel pode ter "dy", o quanto ele
## sobe (ou desce, nos itens de parede) em relação à altura normal. Passo de LIFT_STEP.
const LIFT_STEP := 0.05
const LIFT_MAX := 2.5
## Relevo do terreno (térreo): altura de cada CANTO da grade, theight[y][x] com
## y 0..rows e x 0..cols. Paredes, fundação, plataforma e piscina ficam na altura da
## casa (base_h): ao construir, os cantos delas vão para base_h e o terreno em volta
## faz uma transição suave. A borda do lote fica no nível da rua (0). Pisos e móveis
## fora da casa seguem o relevo.
const TERRAIN_MIN := -2.0
const TERRAIN_MAX := 3.0
var theight: Array = []
## Altura da casa: o térreo inteiro (e tudo em cima/embaixo dele) fica nessa altura.
const BASE_MIN := -1.5
const BASE_MAX := 2.5
const BASE_STEP := 0.05
var base_h := 0.0
## Lagos (térreo): células com água, "x,y" -> nível da água daquela célula. Cada lago
## (células ligadas) guarda o seu nível: um lago novo nasce LAKE_DROP abaixo da margem
## mais baixa; pintado encostado num lago, pega o nível dele; 9/0 sobe e desce.
## O fundo é cavado LAKE_DEPTH abaixo da água.
const LAKE_DROP := 0.22
const LAKE_DEPTH := 0.48
const LAKE_STEP := 0.05
var lakes := {}
## Fundação (só no térreo): células da casa elevada, "x,y" -> true. Chão, paredes e móveis
## em cima dela sobem FOUND_H; portas na borda ganham degraus do lado de fora.
const FOUND_H := 0.5
var found := {}
## Plataformas (por andar): "x,y" -> altura. O chão e os móveis sobem; as paredes não.
const PLAT_STEP := 0.15
const PLAT_MAX := 0.9
var plat := {}
## Teto dos cômodos: "x,y" -> id de Catalog.CEILINGS (ou 4 ids separados por "|", um por
## triângulo, na célula cortada por uma diagonal). Sem nada aqui vale o padrão (branco).
var ceils := {}
const CEIL_DEFAULT := "liso"
const CEIL_OPEN := "aberto"
var build_plat := 0.3 # altura das plataformas que vão ser feitas (9/0 com a ferramenta)
## Janelas também sobem e descem: "x,y,z" -> deslocamento (em unidades do 3D).
var woffsets := {}
## Deslocamento das janelas que vão ser construídas (escolhido com 9/0 na ferramenta).
var build_woff := 0.0

## ---------- Andares ----------
## Cada andar tem pisos, paredes, móveis e pinturas próprios. Os campos acima (floors,
## hwalls, vwalls, objects, paint) são sempre os do andar ATIVO; os outros ficam guardados
## em _stash e trocam de lugar em set_level(). O chão base (ground) é um só.
## Andares: -1 = porão, 0 = térreo, 1..MAX_LEVEL = andares de cima.
const MIN_LEVEL := -1
## O porão e o relevo saíram da interface: casas antigas que têm continuam abrindo com eles,
## mas não dá mais para editar. Andar mais baixo que se pode escolher:
const MIN_EDIT := 0
const MAX_LEVEL := 3
const LEVELS := MAX_LEVEL + 1 # do térreo para cima
const LEVEL_NAMES := {-1: "Porão", 0: "Térreo", 1: "1º andar", 2: "2º andar", 3: "3º andar"}


static func level_name(i: int) -> String:
	return LEVEL_NAMES.get(i, "%dº andar" % i)
const LEVEL_H := 1.6 # altura padrão de um andar (parede média)
## Altura de CADA parede: baixa, média ou alta (índice em WALL_HEIGHTS). Só guarda as que
## não são médias: "x,y,z" -> índice. A porta tem 1,3: cabe em todas.
## O andar de cima começa na altura da parede mais alta do andar de baixo.
const WALL_HEIGHTS := [1.45, 1.6, 2.0]
const WALL_HEIGHT_NAMES := ["Baixas", "Médias", "Altas"]
var wheights := {}
## Altura das paredes que vão ser construídas (escolhida no botão "Altura"; não é salva).
var build_h := 1
var level := 0
var _stash := {} # andar -> {floors, hwalls, vwalls, objects, paint}
## Telhados: [{rect: Rect2i (células), level: andar em cima do qual fica, style, color, e os
## ajustes de ROOF_KEYS: pitch, eave, tex, trim, rot (ver RoofMesh)}]
var roofs: Array = []


func _init(c := 24, r := 16) -> void:
	cols = c
	rows = r
	clear(false)


func _flat_heights() -> Array:
	var g := []
	for y in rows + 1:
		var row := []
		row.resize(cols + 1)
		row.fill(0.0)
		g.append(row)
	return g


# ---------- Relevo ----------

func corner_h(x: int, y: int) -> float:
	if x < 0 or y < 0 or y > rows or x > cols:
		return 0.0
	return theight[y][x]


## Altura do terreno num ponto qualquer (em tiles), interpolando os 4 cantos da célula.
func terrain_at(p: Vector2) -> float:
	var x := clampi(floori(p.x), 0, cols - 1)
	var y := clampi(floori(p.y), 0, rows - 1)
	var u := clampf(p.x - x, 0.0, 1.0)
	var v := clampf(p.y - y, 0.0, 1.0)
	var top := lerpf(theight[y][x], theight[y][x + 1], u)
	var bot := lerpf(theight[y + 1][x], theight[y + 1][x + 1], u)
	return lerpf(top, bot, v)


## A célula sai da altura da casa (algum canto fora de base_h)? Aí piso e chão seguem o relevo.
func cell_sloped(c: Vector2i) -> bool:
	for v in cell_corners(c):
		if not is_equal_approx(corner_h(v.x, v.y), base_h):
			return true
	return false


## Canto na borda do lote: fica no nível da rua (o pincel não mexe).
func corner_border(x: int, y: int) -> bool:
	return x <= 0 or y <= 0 or x >= cols or y >= rows


## Canto preso na altura da casa: encosta em parede (do térreo), fundação, plataforma,
## piscina ou porão construído embaixo.
func corner_locked(x: int, y: int) -> bool:
	var lv0 := level_data(0)
	for e in [Vector3i(x, y, 0), Vector3i(x - 1, y, 0), Vector3i(x, y, 1), Vector3i(x, y - 1, 1)]:
		if _edge_in(lv0, e) != "":
			return true
	var below := level_data(-1)
	for c in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		if not in_bounds(c):
			continue
		var k := _ck(c)
		if found.has(k) or lv0.get("plat", {}).has(k) or Catalog.is_pool(lv0["floors"][c.y][c.x]):
			return true
		for z in [2, 3]:
			if _edge_in(lv0, Vector3i(c.x, c.y, z)) != "":
				return true
		if below["floors"][c.y][c.x] != "":
			return true
	return false


func _edge_in(d: Dictionary, e: Vector3i) -> String:
	if not edge_in_bounds(e):
		return ""
	match e.z:
		0: return d["hwalls"][e.y][e.x]
		1: return d["vwalls"][e.y][e.x]
		2: return d.get("dwalls", [])[e.y][e.x] if d.has("dwalls") else ""
	return d.get("awalls", [])[e.y][e.x] if d.has("awalls") else ""


## Pincel de relevo em volta do ponto p (em tiles), com raio `radius`:
## "raise"/"lower" sobem/descem `amount` (menos nas bordas), "flatten" puxa para
## `target`, "smooth" puxa cada canto para a média dos vizinhos. Cantos presos e a
## borda do lote não mexem. Chamado a cada quadro com amount = força × dt.
## Retorna se algo mudou.
func terrain_brush(p: Vector2, radius: float, mode: String, amount := 0.05, target := 0.0) -> bool:
	var any := false
	var x0 := maxi(0, floori(p.x - radius))
	var x1 := mini(cols, ceili(p.x + radius))
	var y0 := maxi(0, floori(p.y - radius))
	var y1 := mini(rows, ceili(p.y + radius))
	var old := {}
	for y in range(maxi(0, y0 - 1), mini(rows, y1 + 1) + 1): # só a região do pincel (+1 para os vizinhos)
		old[y] = theight[y].duplicate()
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x, y).distance_to(p)
			if d > radius or corner_border(x, y) or corner_locked(x, y):
				continue
			var w := 1.0 - smoothstep(radius * 0.4, radius, d) # mais forte no meio
			var h: float = old[y][x]
			var nh := h
			match mode:
				"raise": nh = h + amount * w
				"lower": nh = h - amount * w
				"flatten": nh = move_toward(h, target, amount * 2.0 * w)
				"smooth":
					var sum := 0.0
					var n := 0
					for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
						var xx: int = x + o.x
						var yy: int = y + o.y
						if xx >= 0 and yy >= 0 and xx <= cols and yy <= rows:
							sum += old[yy][xx]
							n += 1
					nh = lerpf(h, sum / maxf(n, 1), clampf(amount * 4.0, 0.0, 1.0) * w)
			nh = clampf(nh, TERRAIN_MIN, TERRAIN_MAX)
			if absf(nh - h) > 0.0001:
				theight[y][x] = nh
				any = true
	if any:
		_sync_lakes()
		changed.emit()
	return any


## Põe os cantos na altura da casa: usado ao construir parede, fundação, piscina...
## Onde o terreno mudou, os cantos em volta acompanham (transição suave, sem paredão).
func flatten_corners(corners: Array) -> void:
	var moved: Array = []
	for v in corners:
		if v.x >= 0 and v.y >= 0 and v.x <= cols and v.y <= rows:
			if absf(theight[v.y][v.x] - base_h) > 0.01:
				moved.append(v)
			theight[v.y][v.x] = base_h
	if not moved.is_empty():
		_ease_around(moved)


## Transição em volta dos cantos que foram para base_h: até EASE_R cantos de distância,
## o terreno se aproxima de base_h (mais perto = mais). Não mexe em canto preso, borda nem lago.
const EASE_R := 2
func _ease_around(moved: Array) -> void:
	var fixed := {}
	for v in moved:
		fixed[v] = true
	var best := {} # canto -> quanto puxar (0..1)
	for v in moved:
		for dy in range(-EASE_R, EASE_R + 1):
			for dx in range(-EASE_R, EASE_R + 1):
				var w: Vector2i = v + Vector2i(dx, dy)
				if fixed.has(w) or corner_border(w.x, w.y):
					continue
				var f := float(EASE_R + 1 - maxi(absi(dx), absi(dy))) / (EASE_R + 1)
				if f > best.get(w, 0.0):
					best[w] = f
	for w in best:
		if corner_locked(w.x, w.y) or _corner_touches_lake(w):
			continue
		theight[w.y][w.x] = lerpf(theight[w.y][w.x], base_h, best[w])


## Muda a altura da casa: tudo o que está construído sobe/desce junto, os cantos presos
## vão para a nova altura e o terreno em volta faz a transição.
func set_base_h(h: float) -> void:
	h = clampf(snappedf(h, BASE_STEP), BASE_MIN, BASE_MAX)
	if is_equal_approx(h, base_h):
		return
	base_h = h
	var locked: Array = []
	for y in rows + 1:
		for x in cols + 1:
			if corner_locked(x, y):
				locked.append(Vector2i(x, y))
	flatten_corners(locked)
	changed.emit()


static func cell_corners(c: Vector2i) -> Array:
	return [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)]


## Lago (true) ou tira (false) nas células: cavar o fundo é automático (não cava cantos presos).
func set_lakes(cells: Array, on: bool) -> void:
	var any := false
	var removed: Array = []
	var added: Array = []
	var busy := furniture_cells() if on else {}
	if _any_in(cells, busy):
		refused.emit(NO_WATER_HERE)
	for c in cells:
		if not in_bounds(c) or level != 0 or busy.has(c):
			continue
		var k := _ck(c)
		if on and not lakes.has(k):
			if not _lake_ok(c):
				continue # lago não entra em cima de parede, piso, fundação, piscina, nem na borda
			lakes[k] = NAN # o nível vem logo abaixo
			added.append(c)
			any = true
		elif not on and lakes.has(k):
			lakes.erase(k)
			removed.append(c)
			any = true
	if not removed.is_empty():
		_refill_lake_bed(removed)
	if not added.is_empty():
		_level_new_lakes(added)
		_dig_lakes(added)
	if any:
		changed.emit()
		_drop_left_behind(removed)


## A célula pode virar lago? (sem piso, sem canto preso nem na borda do lote)
func _lake_ok(c: Vector2i) -> bool:
	if not in_bounds(c) or get_floor(c) != "":
		return false
	for v in cell_corners(c):
		if corner_locked(v.x, v.y) or corner_border(v.x, v.y):
			return false
	return true


## Células de lago ligadas pelos lados à célula c (o lago inteiro).
func lake_cells(c: Vector2i) -> Array:
	var comp: Array = []
	if not lakes.has(_ck(c)):
		return comp
	var seen := {_ck(c): true}
	var stack: Array = [c]
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		comp.append(cur)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + o
			var nk := _ck(n)
			if lakes.has(nk) and not seen.has(nk):
				seen[nk] = true
				stack.append(n)
	return comp


## Dá nível às células recém-pintadas: se o lago delas já tinha água, o nível dela;
## se é um lago novo, LAKE_DROP abaixo do canto mais baixo da margem.
func _level_new_lakes(added: Array) -> void:
	for c in added:
		if not is_nan(float(lakes.get(_ck(c), 0.0))):
			continue # já resolvida junto com outra do mesmo lago
		var comp := lake_cells(c)
		var lvl := NAN
		for cc in comp:
			var v: float = lakes[_ck(cc)]
			if not is_nan(v):
				lvl = v if is_nan(lvl) else minf(lvl, v)
		if is_nan(lvl):
			var rim := INF
			for cc in comp:
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var n: Vector2i = cc + Vector2i(dx, dy)
						if not in_bounds(n) or lakes.has(_ck(n)):
							continue
						for v in cell_corners(n):
							if not _corner_touches_lake(v):
								rim = minf(rim, theight[v.y][v.x])
			lvl = (base_h if rim == INF else rim) - LAKE_DROP
		lvl = clampf(lvl, TERRAIN_MIN + LAKE_DEPTH, TERRAIN_MAX)
		for cc in comp:
			if is_nan(float(lakes[_ck(cc)])):
				lakes[_ck(cc)] = lvl


## Cava o fundo das células até LAKE_DEPTH abaixo do nível delas (só desce, não cava canto preso).
func _dig_lakes(cells: Array) -> void:
	for c in cells:
		var bed: float = maxf(float(lakes[_ck(c)]) - LAKE_DEPTH, TERRAIN_MIN)
		for v in cell_corners(c):
			if theight[v.y][v.x] > bed and not corner_locked(v.x, v.y) and not corner_border(v.x, v.y):
				theight[v.y][v.x] = bed


## Nível da água do lago da célula c (ou -INF se não for lago).
func lake_level(c: Vector2i) -> float:
	return float(lakes.get(_ck(c), -INF))


## 9/0 com a ferramenta Lago: sobe/desce a água do lago inteiro sob o cursor. Subindo,
## o fundo é cavado de novo onde precisa; a água que passar da margem alaga em volta.
func shift_lake_level(c: Vector2i, dy: float) -> bool:
	var comp := lake_cells(c)
	if comp.is_empty():
		return false
	var lvl := clampf(lake_level(c) + dy, TERRAIN_MIN + LAKE_DEPTH, TERRAIN_MAX)
	for cc in comp:
		lakes[_ck(cc)] = lvl
	_dig_lakes(comp)
	_sync_lakes()
	changed.emit()
	return true


## Depois do pincel: a água segue o relevo, e o nível de cada lago fica. Célula vizinha
## de um lago que ficou toda abaixo da água vira lago (com o nível dele); célula de lago
## que ficou toda acima da água seca.
func _sync_lakes() -> void:
	if lakes.is_empty():
		return
	var add := {}
	var dry: Array = []
	for k in lakes:
		var p := String(k).split(",")
		var c := Vector2i(int(p[0]), int(p[1]))
		var lvl: float = lakes[k]
		var above := true
		for v in cell_corners(c):
			if theight[v.y][v.x] < lvl + 0.02:
				above = false
		if above:
			dry.append(k)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if lakes.has(_ck(n)) or add.has(n) or not _lake_ok(n):
				continue
			var under := true
			for v in cell_corners(n):
				if theight[v.y][v.x] > lvl - 0.05:
					under = false
			if under:
				add[n] = lvl
	for k in dry:
		lakes.erase(k)
	for n in add:
		lakes[_ck(n)] = add[n]


## Tirou a água: o fundo cavado volta a subir até a altura do terreno seco em volta.
## Cantos que ainda encostam em outro lago (ou presos no plano) ficam como estão. Enche
## de fora para dentro: cada canto pega a média dos vizinhos já secos; o que sobrar vai a 0.
func _refill_lake_bed(cells: Array) -> void:
	var pending := {}
	for c in cells:
		for v in cell_corners(c):
			if not _corner_touches_lake(v) and not corner_locked(v.x, v.y):
				pending[v] = true
	var guard := pending.size() + 1
	while not pending.is_empty() and guard > 0:
		guard -= 1
		var done := {}
		for v in pending:
			var sum := 0.0
			var n := 0
			for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var w: Vector2i = v + o
				if w.x < 0 or w.y < 0 or w.x > cols or w.y > rows or pending.has(w) or _corner_touches_lake(w):
					continue
				sum += theight[w.y][w.x]
				n += 1
			if n > 0:
				done[v] = sum / n
		if done.is_empty():
			break
		for v in done:
			theight[v.y][v.x] = maxf(theight[v.y][v.x], snappedf(done[v], 0.01)) # só sobe
			pending.erase(v)
	for v in pending: # ilhado no meio do que saiu (sem vizinho seco): volta à altura da casa
		theight[v.y][v.x] = maxf(theight[v.y][v.x], base_h)


func _corner_touches_lake(v: Vector2i) -> bool:
	for c in [v, v - Vector2i(1, 0), v - Vector2i(0, 1), v - Vector2i(1, 1)]:
		if lakes.has(_ck(c)):
			return true
	return false


func is_lake(c: Vector2i) -> bool:
	return lakes.has(_ck(c))


## Água: piscina ou lago (lago só no térreo).
func is_wet(c: Vector2i) -> bool:
	return Catalog.is_pool(get_floor(c)) or (level == 0 and lakes.has(_ck(c)))


## Terreno novo e vazio de c x r células.
func resize(c: int, r: int) -> void:
	c = clampi(c, LOT_MIN, LOT_MAX)
	r = clampi(r, LOT_MIN, LOT_MAX)
	var changed_size := c != cols or r != rows
	cols = c
	rows = r
	clear(false)
	if changed_size:
		resized.emit()
	changed.emit()


func clear(notify := true) -> void:
	ground = _empty_grid()
	for row in ground:
		row.fill(Catalog.DEFAULT_GROUND)
	theight = _flat_heights()
	base_h = 0.0
	lakes = {}
	floors = _empty_grid()
	hwalls = _empty_grid(cols, rows + 1)
	vwalls = _empty_grid(cols + 1, rows)
	dwalls = _empty_grid()
	awalls = _empty_grid()
	tfloors = {}
	objects = []
	paint = {}
	wheights = {}
	woffsets = {}
	paint_low = {}
	trims = {}
	found = {}
	plat = {}
	ceils = {}
	level = 0
	_stash = {}
	roofs = []
	if notify:
		changed.emit()


func _empty_grid(w := -1, h := -1) -> Array:
	if w < 0:
		w = cols
	if h < 0:
		h = rows
	var g := []
	for y in h:
		var row := []
		row.resize(w)
		row.fill("")
		g.append(row)
	return g


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func get_ground(c: Vector2i) -> String:
	return ground[c.y][c.x] if in_bounds(c) else ""


func get_floor(c: Vector2i) -> String:
	return floors[c.y][c.x] if in_bounds(c) else ""


func edge_in_bounds(e: Vector3i) -> bool:
	if e.z == 0:
		return e.x >= 0 and e.x < cols and e.y >= 0 and e.y <= rows
	if e.z == 1:
		return e.x >= 0 and e.x <= cols and e.y >= 0 and e.y < rows
	if e.z == 2 or e.z == 3:
		return in_bounds(Vector2i(e.x, e.y))
	return false


func get_wall_edge(e: Vector3i) -> String:
	if not edge_in_bounds(e):
		return ""
	match e.z:
		0: return hwalls[e.y][e.x]
		1: return vwalls[e.y][e.x]
		2: return dwalls[e.y][e.x]
	return awalls[e.y][e.x]


static func is_diagonal(e: Vector3i) -> bool:
	return e.z >= 2


## Em qual triângulo da célula o ponto cai (0 cima, 1 direita, 2 baixo, 3 esquerda).
static func tri_at(p: Vector2) -> int:
	var u := p - Vector2(floorf(p.x), floorf(p.y))
	var below_d := u.y > u.x        # abaixo da diagonal "\"
	var below_a := u.y > 1.0 - u.x  # abaixo da diagonal "/"
	if not below_d and not below_a:
		return 0
	if below_d and below_a:
		return 2
	return 3 if below_d else 1


## Parede (já construída) mais perto do ponto, reta ou diagonal, até max_dist.
## Retorna {"edge", "dist"}; edge = NO_EDGE se não houver.
func nearest_built_edge(p: Vector2, max_dist := 0.45) -> Dictionary:
	var best := {"edge": NO_EDGE, "dist": max_dist}
	var ne := nearest_edge(p)
	if get_wall_edge(ne["edge"]) != "" and ne["dist"] < best["dist"]:
		best = ne
	var c := Vector2i(floori(p.x), floori(p.y))
	var u := p - Vector2(c)
	for z in [2, 3]:
		var e := Vector3i(c.x, c.y, z)
		if get_wall_edge(e) == "":
			continue
		var d := absf(u.x - u.y) / sqrt(2.0) if z == 2 else absf(u.x + u.y - 1.0) / sqrt(2.0)
		if d < best["dist"]:
			best = {"edge": e, "dist": d}
	return best


## A aresta em que a ferramenta de parede age: uma diagonal pronta embaixo do cursor ganha da
## linha da grade (é assim que porta e janela entram nela).
func edge_under(p: Vector2) -> Vector3i:
	var c := Vector2i(floori(p.x), floori(p.y))
	var straight := nearest_edge(p)
	var best: Vector3i = straight["edge"]
	var dist: float = straight["dist"]
	for z in [2, 3]:
		var e := Vector3i(c.x, c.y, z)
		if get_wall_edge(e) != "":
			var u := p - Vector2(c)
			var d := absf(u.x - u.y if z == 2 else u.x + u.y - 1.0) / sqrt(2.0)
			if d <= dist or (d < 0.3 and get_wall_edge(straight["edge"]) == ""):
				best = e
				dist = d
	return best


## Lado (0/1) de uma parede em que o ponto está.
static func side_of(e: Vector3i, p: Vector2) -> int:
	match e.z:
		0: return 1 if p.y >= e.y else 0
		1: return 1 if p.x >= e.x else 0
	var u := p - Vector2(e.x, e.y)
	if e.z == 2:
		return 1 if u.y > u.x else 0
	return 1 if u.y > 1.0 - u.x else 0


## A aresta de parede mais próxima de uma posição (em unidades de célula, decimal).
## Retorna {"edge": Vector3i, "dist": float} com a distância em células.
static func nearest_edge(p: Vector2) -> Dictionary:
	var hy := roundf(p.y)
	var hd := absf(p.y - hy)
	var vx := roundf(p.x)
	var vd := absf(p.x - vx)
	if hd <= vd:
		return {"edge": Vector3i(floori(p.x), int(hy), 0), "dist": hd}
	return {"edge": Vector3i(int(vx), floori(p.y), 1), "dist": vd}


# ---------- Edição ----------

func set_ground(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or get_ground(c) == id or not Catalog.GROUNDS.has(id):
		return
	ground[c.y][c.x] = id
	changed.emit()


func set_floor(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or (get_floor(c) == id and not tfloors.has(_ck(c))):
		return
	if Catalog.is_pool(id) and furniture_cells().has(c):
		refused.emit(NO_WATER_HERE)
		return
	if level == 0 and id != "":
		lakes.erase(_ck(c)) # piso em cima de lago: o lago sai
		if Catalog.is_pool(id):
			flatten_corners(cell_corners(c)) # piscina fica no plano
	floors[c.y][c.x] = id
	tfloors.erase(_ck(c))
	changed.emit()
	_drop_left_behind([c])


static func _ck(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]


## Piso de um triângulo da célula (o da célula inteira, se ela não estiver dividida).
func get_tri_floor(c: Vector2i, t: int) -> String:
	var k := _ck(c)
	if tfloors.has(k):
		return tfloors[k][t]
	return get_floor(c)


## Células divididas em triângulos: lista de [célula, [pisos dos 4 triângulos]].
func split_cells() -> Array:
	var out: Array = []
	for k in tfloors:
		var p: PackedStringArray = k.split(",")
		out.append([Vector2i(int(p[0]), int(p[1])), tfloors[k]])
	return out


## Põe (ou tira, com "") piso em triângulos: tris = {Vector3i(x, y, triângulo): true}.
## Se os 4 triângulos de uma célula ficam iguais, ela volta a ser uma célula inteira.
## Piscina não entra em triângulo (só célula inteira).
func set_floor_tris(tris: Dictionary, id: String) -> void:
	var by_cell := {}
	for t in tris:
		var c := Vector2i(t.x, t.y)
		if in_bounds(c):
			if not by_cell.has(c):
				by_cell[c] = []
			by_cell[c].append(t.z)
	var any := false
	for c in by_cell:
		var list: Array = by_cell[c]
		var cur: Array = [get_tri_floor(c, 0), get_tri_floor(c, 1), get_tri_floor(c, 2), get_tri_floor(c, 3)]
		if Catalog.is_pool(id) and list.size() < 4:
			continue
		var nxt := cur.duplicate()
		for t in list:
			if Catalog.is_pool(cur[t]) and list.size() < 4:
				continue # não corta um tile de piscina pela metade
			nxt[t] = id
		if nxt == cur:
			continue
		any = true
		if nxt[0] == nxt[1] and nxt[1] == nxt[2] and nxt[2] == nxt[3]:
			floors[c.y][c.x] = nxt[0]
			tfloors.erase(_ck(c))
		else:
			floors[c.y][c.x] = ""
			tfloors[_ck(c)] = nxt
	if any:
		changed.emit()
		_drop_left_behind(by_cell.keys())


## Triângulos do lado do ponto: com parede diagonal na célula, a metade daquele lado;
## sem diagonal, a célula inteira; `quarter` = só o triângulo sob o ponto.
func tris_at_point(p: Vector2, quarter := false) -> Dictionary:
	var c := Vector2i(floori(p.x), floori(p.y))
	var t := tri_at(p)
	if quarter:
		return {Vector3i(c.x, c.y, t): true}
	var out := {}
	for k in 4:
		if _tri_link(c, t, k):
			out[Vector3i(c.x, c.y, k)] = true
	return out


## Dá para ir do triângulo a ao b da MESMA célula sem atravessar parede diagonal?
func _tri_link(c: Vector2i, a: int, b: int) -> bool:
	return _tri_link_blocks(c, a, b, func(id: String) -> bool: return id != "")


## Triângulos do espaço que contém o triângulo `start`, sem atravessar parede (reta ou
## diagonal) para a qual blocks(id) é true. Vazio se vazar para fora do terreno e
## `closed` for true (não é um cômodo). Com closed = false devolve tudo o que alcançou.
func flood_tris(start: Vector3i, blocks: Callable, closed := true) -> Dictionary:
	var out := {}
	var seen := flood_mask([start], blocks, closed)
	for i in seen.size():
		if seen[i] != 0:
			var ci := i >> 2
			out[Vector3i(ci % cols, ci / cols, i & 3)] = true
	return out


## Triângulos da célula ligados entre si, por diagonais presentes (1 = "\", 2 = "/", 3 = as duas).
const _TRI_LINKS := [
	[[0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 2, 3]],
	[[0, 1], [0, 1], [2, 3], [2, 3]],
	[[0, 3], [1, 2], [1, 2], [0, 3]],
	[[0], [1], [2], [3]],
]


## O preenchimento em si, a partir de vários triângulos: um byte por triângulo, no índice
## (y * cols + x) * 4 + triângulo (1 = alcançado). Vazio se vazar com `closed`.
## Anda de célula em célula (não de triângulo em triângulo) e pergunta blocks() uma vez por tipo.
func flood_mask(starts: Array, blocks: Callable, closed: bool) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(cols * rows * 4)
	var blk := {"": blocks.call("")}
	var stack := PackedInt32Array()
	for s in starts:
		if in_bounds(Vector2i(s.x, s.y)):
			stack.append((s.y * cols + s.x) * 4 + s.z)
	if stack.is_empty():
		return PackedByteArray()
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if seen[i] != 0:
			continue
		var ci := i >> 2
		var x := ci % cols
		var y := ci / cols
		var d: String = dwalls[y][x]
		var a: String = awalls[y][x]
		if not blk.has(d):
			blk[d] = blocks.call(d)
		if not blk.has(a):
			blk[a] = blocks.call(a)
		for t: int in _TRI_LINKS[(1 if blk[d] else 0) + (2 if blk[a] else 0)][i & 3]:
			seen[ci * 4 + t] = 1
			var w: String
			var n: int      # triângulo do outro lado da borda reta
			var out: bool   # essa borda é a do lote
			match t:
				0:
					w = hwalls[y][x]
					n = (ci - cols) * 4 + 2
					out = y == 0
				1:
					w = vwalls[y][x + 1]
					n = (ci + 1) * 4 + 3
					out = x == cols - 1
				2:
					w = hwalls[y + 1][x]
					n = (ci + cols) * 4
					out = y == rows - 1
				_:
					w = vwalls[y][x]
					n = (ci - 1) * 4 + 1
					out = x == 0
			if not blk.has(w):
				blk[w] = blocks.call(w)
			if blk[w]:
				continue
			if out:
				if closed:
					return PackedByteArray()
			elif seen[n] == 0:
				stack.append(n)
	return seen


## "\" separa {cima, direita} de {baixo, esquerda}; "/" separa {cima, esquerda} de {baixo, direita}.
func _tri_link_blocks(c: Vector2i, a: int, b: int, blocks: Callable) -> bool:
	var side_d := func(t: int) -> int: return 0 if t == 0 or t == 1 else 1
	var side_a := func(t: int) -> int: return 0 if t == 0 or t == 3 else 1
	if side_d.call(a) != side_d.call(b) and blocks.call(get_wall_edge(Vector3i(c.x, c.y, 2))):
		return false
	if side_a.call(a) != side_a.call(b) and blocks.call(get_wall_edge(Vector3i(c.x, c.y, 3))):
		return false
	return true


## Cômodo (fechado por qualquer parede, porta, janela ou cerca) que contém o ponto, em triângulos.
func room_tris(p: Vector2) -> Dictionary:
	var c := Vector2i(floori(p.x), floori(p.y))
	return flood_tris(Vector3i(c.x, c.y, tri_at(p)), func(id: String) -> bool: return id != "")


## Motivo (texto) pelo qual `id` não pode ser colocado na aresta `e`, ou "" se pode.
## Regras: porta/janela não entram em meia parede nem cerca; portão só em cerca.
func wall_rule_error(e: Vector3i, raw_id: String) -> String:
	var cur := Catalog.wall_base(get_wall_edge(e))
	var id := Catalog.wall_base(raw_id)
	if (id.begins_with("door") or id.begins_with("window")) and cur in ["half_wall", "fence", "gate", "high_wall", "hedge"]:
		return "Meia parede, muro alto, cerca e cerca viva não aceitam porta nem janela."
	if id == "gate" and not cur in ["fence", "gate", "hedge"]:
		return "O portão só pode ser colocado em uma cerca ou cerca viva."
	if cur == "" and not ignore_collisions and id != "" and blocked_edges().get(e, INF) < wall_top(id, WALL_HEIGHTS[build_h]):
		return "Tem um móvel no caminho da parede: tire o móvel, ou solte o mouse com Alt apertado para passar por ele."
	return ""


# ---------- Paredes x móveis ----------

## Altura de uma parede do tipo `id` (h = altura escolhida, para as que têm altura).
static func wall_top(id: String, h: float) -> float:
	return {"half_wall": 0.8, "high_wall": 2.6, "fence": 0.95, "gate": 0.95, "hedge": 0.95}.get(Catalog.wall_base(id), h)


## O móvel entra nas regras de parede? (tapete passa por baixo, coluna fica dentro da parede)
static func _blocks_walls(type: String) -> bool:
	return Catalog.mount(type) == "floor" and Catalog.OBJECTS[type].get("snap", "") != "vertex"


## Arestas que passam por dentro de um móvel (construídas ou não). Usa o formato girado dele,
## com uma folga: encostar na parede, ou entrar um tiquinho nela, pode.
const WALL_SLACK := 0.1
static func edges_through(type: String, pos: Vector2i, rot: int) -> Array:
	var box := object_rect(type, pos, rot)
	var center := (Vector2(box.position) + Vector2(box.size) / 2.0) / SUB
	var f := Models.low_footprint(type)
	f = f.grow_individual(-minf(WALL_SLACK, f.size.x / 4.0), -minf(WALL_SLACK, f.size.y / 4.0), -minf(WALL_SLACK, f.size.x / 4.0), -minf(WALL_SLACK, f.size.y / 4.0))
	var out: Array = []
	var a := -deg_to_rad(rot)
	for y in range(floori(box.position.y / float(SUB)), ceili(box.end.y / float(SUB)) + 1):
		for x in range(floori(box.position.x / float(SUB)), ceili(box.end.x / float(SUB)) + 1):
			var p := Vector2(x, y)
			for seg in [[0, p, p + Vector2(1, 0)], [1, p, p + Vector2(0, 1)], [2, p, p + Vector2(1, 1)], [3, p + Vector2(1, 0), p + Vector2(0, 1)]]:
				if _segment_hits(f, (seg[1] - center).rotated(a), (seg[2] - center).rotated(a)):
					out.append(Vector3i(x, y, seg[0]))
	return out


## O segmento a-b passa por dentro do retângulo?
static func _segment_hits(r: Rect2, a: Vector2, b: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	for k in 2:
		var d := b[k] - a[k]
		if absf(d) < 0.00001:
			if a[k] <= r.position[k] or a[k] >= r.end[k]:
				return false
			continue
		var u := (r.position[k] - a[k]) / d
		var v := (r.end[k] - a[k]) / d
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	return t1 - t0 > 0.0001


## Arestas do andar ativo com móvel no caminho: aresta -> altura da base do móvel mais baixo
## (móvel suspenso mais alto que a parede não atrapalha). Guardado até os móveis mudarem.
var _blocked := {}
var _blocked_key := 0
func blocked_edges() -> Dictionary:
	var key := hash(objects)
	if key != _blocked_key:
		_blocked_key = key
		_blocked = {}
		for o in objects:
			if _blocks_walls(o["type"]):
				var dy := float(o.get("dy", 0.0))
				for e in edges_through(o["type"], o["pos"], o["rot"]):
					_blocked[e] = minf(dy, _blocked.get(e, INF))
	return _blocked


## O móvel ficaria atravessado numa parede que já existe?
func _crosses_wall(type: String, pos: Vector2i, rot: int, dy: float) -> bool:
	if ignore_collisions or not _blocks_walls(type):
		return false
	for e in edges_through(type, pos, rot):
		var id := get_wall_edge(e)
		if id != "" and dy < wall_top(id, edge_height(e)):
			return true
	return false


func _level_pack() -> Dictionary:
	return {"floors": floors, "hwalls": hwalls, "vwalls": vwalls, "dwalls": dwalls, "awalls": awalls, "tfloors": tfloors,
		"objects": objects, "paint": paint, "wheights": wheights, "woffsets": woffsets, "paint_low": paint_low, "trims": trims, "plat": plat, "ceils": ceils}


func _level_unpack(d: Dictionary) -> void:
	floors = d["floors"]
	hwalls = d["hwalls"]
	vwalls = d["vwalls"]
	dwalls = d.get("dwalls", _empty_grid())
	awalls = d.get("awalls", _empty_grid())
	tfloors = d.get("tfloors", {})
	objects = d["objects"]
	paint = d["paint"]
	paint_low = d.get("paint_low", {})
	trims = d.get("trims", {})
	plat = d.get("plat", {})
	ceils = d.get("ceils", {})
	wheights = d.get("wheights", {})
	woffsets = d.get("woffsets", {})


func _empty_level() -> Dictionary:
	return {"floors": _empty_grid(), "hwalls": _empty_grid(cols, rows + 1), "vwalls": _empty_grid(cols + 1, rows),
		"dwalls": _empty_grid(), "awalls": _empty_grid(), "tfloors": {}, "objects": [], "paint": {}, "wheights": {}, "woffsets": {}, "paint_low": {}, "trims": {}, "plat": {}, "ceils": {}}


## Troca o andar ativo sem avisar ninguém (o 3D usa para montar todos os andares).
func use_level(i: int) -> int:
	var prev := level
	if i == level:
		return prev
	_stash[level] = _level_pack()
	_level_unpack(_stash[i] if _stash.has(i) else _empty_level())
	_stash.erase(i)
	level = i
	return prev


## Troca o andar que está sendo editado.
func set_level(i: int) -> void:
	i = clampi(i, MIN_LEVEL, MAX_LEVEL)
	if i == level:
		return
	use_level(i)
	changed.emit()


## Dados de um andar qualquer (sem trocar o ativo).
## Só para LER: um andar que ainda não existe devolve sempre o mesmo andar vazio.
func level_data(i: int) -> Dictionary:
	if i == level:
		return _level_pack()
	if _stash.has(i):
		return _stash[i]
	if _blank_size != Vector2i(cols, rows): # montar um andar vazio é caro: guarda um por tamanho de lote
		_blank_size = Vector2i(cols, rows)
		_blank = _empty_level()
	return _blank


var _blank := {}
var _blank_size := Vector2i.ZERO


static func _ek(e: Vector3i) -> String:
	return "%d,%d,%d" % [e.x, e.y, e.z]


## Índice da altura (0 baixa, 1 média, 2 alta) da parede `e` do andar ativo.
func wall_h_index(e: Vector3i) -> int:
	return int(wheights.get(_ek(e), 1))


## Altura (em unidades do 3D) da parede `e` do andar ativo.
func edge_height(e: Vector3i) -> float:
	return WALL_HEIGHTS[clampi(wall_h_index(e), 0, WALL_HEIGHTS.size() - 1)]


## Paredes que têm altura (cerca, cerca viva, meia parede e muro têm altura própria).
static func uses_height(raw_id: String) -> bool:
	var b := Catalog.wall_base(raw_id)
	return b == "wall" or b.begins_with("door") or b.begins_with("window")


## Altura do andar `i`: a da parede mais alta dele (média se não houver parede).
func wall_height(i: int) -> float:
	var d := level_data(i)
	var hs: Dictionary = d.get("wheights", {})
	var best := -1
	for k in hs:
		best = maxi(best, int(hs[k]))
	if best < 2 and _has_medium_wall(d):
		best = 1
	if best < 0:
		best = 1
	return WALL_HEIGHTS[best]


## Tem alguma parede média (as médias não ficam guardadas em wheights)?
func _has_medium_wall(d: Dictionary) -> bool:
	var hs: Dictionary = d.get("wheights", {})
	var grids := [[d["hwalls"], 0], [d["vwalls"], 1], [d.get("dwalls", []), 2], [d.get("awalls", []), 3]]
	for g in grids:
		var grid: Array = g[0]
		for y in grid.size():
			for x in grid[y].size():
				if grid[y][x] != "" and uses_height(grid[y][x]) and not hs.has("%d,%d,%d" % [x, y, g[1]]):
					return true
	return false


## Altura do chão do andar `i` (soma das alturas dos andares de baixo).
## O porão fica abaixo do chão: a base dele é negativa (a altura das paredes dele).
func level_base(i: int) -> float:
	var h := 0.0
	if i < 0:
		for k in range(i, 0):
			h -= wall_height(k)
		return h
	if i > 0 and not found.is_empty():
		h += FOUND_H # a casa elevada empurra os andares de cima
	for k in i:
		h += wall_height(k)
	return h


## Altura do topo das paredes do andar `i` (onde ficam os telhados dele).
func level_top(i: int) -> float:
	return level_base(i) + (FOUND_H if i == 0 and not found.is_empty() else 0.0) + wall_height(i)


## Quanto o chão da célula está acima do chão do andar ativo (fundação + plataforma).
func cell_lift(c: Vector2i) -> float:
	var h := float(plat.get(_ck(c), 0.0))
	if level == 0 and found.has(_ck(c)):
		h += FOUND_H
	return h


## A parede sobe com a fundação se encosta numa célula com fundação (só no térreo).
func edge_found(e: Vector3i) -> float:
	if level != 0 or found.is_empty():
		return 0.0
	var cells: Array = []
	match e.z:
		0: cells = [Vector2i(e.x, e.y - 1), Vector2i(e.x, e.y)]
		1: cells = [Vector2i(e.x - 1, e.y), Vector2i(e.x, e.y)]
		_: cells = [Vector2i(e.x, e.y)]
	for c in cells:
		if found.has(_ck(c)):
			return FOUND_H
	return 0.0


## Lado (0/1) da parede reta que fica FORA da fundação quando só um dos lados tem; -1 se não.
func found_outside_side(e: Vector3i) -> int:
	if level != 0 or e.z > 1:
		return -1
	var a := Vector2i(e.x, e.y - 1) if e.z == 0 else Vector2i(e.x - 1, e.y)
	var b := Vector2i(e.x, e.y)
	var fa := found.has(_ck(a))
	var fb := found.has(_ck(b))
	if fa == fb:
		return -1
	return 1 if fa else 0


## Fundação (true) ou tira (false) num retângulo de células (só no térreo; não em piscina).
func set_found(r: Rect2i, on: bool) -> void:
	if level != 0:
		return
	var any := false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if not in_bounds(c) or (on and Catalog.is_pool(get_floor(c))):
				continue
			if on and not found.has(_ck(c)):
				found[_ck(c)] = true
				flatten_corners(cell_corners(c))
				lakes.erase(_ck(c))
				any = true
			elif not on and found.has(_ck(c)):
				found.erase(_ck(c))
				any = true
	if any:
		changed.emit()
		_drop_left_behind(_rect_cells(r)) # fundação em cima de lago: as boias saem


## Plataforma de altura h (0 tira) num retângulo de células do andar ativo.
func set_plat(r: Rect2i, h: float) -> void:
	h = clampf(snappedf(h, PLAT_STEP), 0.0, PLAT_MAX)
	var any := false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if not in_bounds(c) or Catalog.is_pool(get_floor(c)):
				continue
			var cur := float(plat.get(_ck(c), 0.0))
			if absf(cur - h) < 0.001:
				continue
			if h <= 0.001:
				plat.erase(_ck(c))
			else:
				plat[_ck(c)] = h
				if level == 0:
					flatten_corners(cell_corners(c))
			any = true
	if any:
		changed.emit()


## Muda a altura de uma parede que já existe (0 baixa, 1 média, 2 alta).
func set_edge_height(e: Vector3i, i: int) -> void:
	if not uses_height(get_wall_edge(e)) or wall_h_index(e) == i:
		return
	if i == 1:
		wheights.erase(_ek(e))
	else:
		wheights[_ek(e)] = i
	changed.emit()


## Tira a altura guardada (e o ajuste das janelas) das arestas que ficaram sem parede.
func _prune_heights() -> void:
	for dict in [wheights, woffsets, paint, paint_low, trims]: # (as de pintura têm o lado no fim)
		for k in dict.keys():
			var p: PackedStringArray = k.split(",")
			if get_wall_edge(Vector3i(int(p[0]), int(p[1]), int(p[2]))) == "":
				dict.erase(k)


static func is_window(raw_id: String) -> bool:
	return Catalog.wall_base(raw_id).begins_with("window")


## Quanto a janela da aresta está acima (+) ou abaixo (-) da altura normal.
func window_offset(e: Vector3i) -> float:
	return float(woffsets.get(_ek(e), 0.0))


## Sobe/desce uma janela que já existe. Retorna se mudou.
func set_window_offset(e: Vector3i, off: float) -> bool:
	if not is_window(get_wall_edge(e)):
		return false
	off = clamp_woff(off)
	if absf(off - window_offset(e)) < 0.001:
		return false
	if absf(off) < 0.001:
		woffsets.erase(_ek(e))
	else:
		woffsets[_ek(e)] = off
	changed.emit()
	return true


## A janela sobe/desce no máximo 0,4 (sem encostar no chão nem passar do topo da parede).
static func clamp_woff(off: float) -> float:
	return clampf(snappedf(off, LIFT_STEP), -0.4, 0.4)


func _apply_woff(e: Vector3i, id: String) -> void:
	if is_window(id) and absf(build_woff) > 0.001:
		woffsets[_ek(e)] = clamp_woff(build_woff)
	else:
		woffsets.erase(_ek(e))


## Células com escada no andar `i` (o andar de cima fica sem chão ali: é o vão da escada).
func stair_cells(i: int) -> Dictionary:
	var out := {}
	for o in level_data(i)["objects"]:
		if Catalog.OBJECTS.has(o["type"]) and Catalog.OBJECTS[o["type"]].get("stairs", false):
			for c in _cells_in(object_rect(o["type"], o["pos"], o["rot"])):
				out[c] = true
	return out


## Telhado que cobre a célula `c` (do andar `lv`), ou -1.
func roof_at(c: Vector2i, lv: int) -> int:
	for i in range(roofs.size() - 1, -1, -1):
		if roofs[i]["level"] == lv and roofs[i]["rect"].has_point(c):
			return i
	return -1


const ROOF_KEYS := ["pitch", "eave", "tex", "trim", "rot"]


## Telhado completo e com valores válidos: o que faltar em `opts` (saves antigos) vem do estilo.
static func make_roof(r: Rect2i, lv: int, style: String, color_id: String, opts := {}) -> Dictionary:
	var def: Dictionary = Catalog.ROOF_STYLES[style]
	var flat := style == "roof_flat"
	var tex := str(opts.get("tex", "t_colonial"))
	var trim := str(opts.get("trim", ""))
	return {"rect": r, "level": lv, "style": style, "color": color_id if Color.html_is_valid(color_id) else def["color"],
		"pitch": 0.0 if flat else clampf(_num(opts.get("pitch"), def["pitch"]), Catalog.ROOF_PITCH_MIN, Catalog.ROOF_PITCH_MAX),
		"eave": snappedf(clampf(_num(opts.get("eave"), def["eave"]), 0.0, Catalog.ROOF_EAVE_MAX), 0.1),
		"tex": tex if Catalog.ROOF_TEX.any(func(t): return t[0] == tex) else "t_colonial",
		"trim": trim if trim == "" or Color.html_is_valid(trim) else "", "rot": posmod(int(_num(opts.get("rot"))), 4)}


func add_roof(r: Rect2i, style: String, color_id: String, opts := {}) -> void:
	roofs.append(make_roof(r, level, style, color_id, opts))
	changed.emit()


## Troca o telhado `i` (outro estilo, cor, ajuste ou tamanho).
func set_roof(i: int, roof: Dictionary) -> void:
	if roofs[i] != roof:
		roofs[i] = roof
		changed.emit()


## Puxa um lado do telhado (RoofMesh.SIDES: -x, +x, -z, +z) até a linha `line` da grade.
func pull_roof(i: int, side: int, line: int) -> void:
	var r: Rect2i = roofs[i]["rect"]
	var a := r.position
	var b := r.end
	match side:
		0: a.x = clampi(line, 0, b.x - 1)
		1: b.x = clampi(line, a.x + 1, cols)
		2: a.y = clampi(line, 0, b.y - 1)
		3: b.y = clampi(line, a.y + 1, rows)
	var n: Dictionary = roofs[i].duplicate()
	n["rect"] = Rect2i(a, b - a)
	set_roof(i, n)


## Beiral de cada lado do telhado (RoofMesh.SIDES). Encostado num andar de cima ele não tem
## beiral, senão entraria no cômodo de lá.
func roof_eaves(roof: Dictionary) -> Array:
	var r: Rect2i = roof["rect"]
	var ov := [roof["eave"], roof["eave"], roof["eave"], roof["eave"]]
	if int(roof["level"]) >= MAX_LEVEL:
		return ov
	var up := level_data(int(roof["level"]) + 1)
	var lines := [Rect2i(r.position.x - 1, r.position.y, 1, r.size.y), Rect2i(r.end.x, r.position.y, 1, r.size.y),
		Rect2i(r.position.x, r.position.y - 1, r.size.x, 1), Rect2i(r.position.x, r.end.y, r.size.x, 1)]
	for s in 4:
		for c in _rect_cells(lines[s]):
			if in_bounds(c) and _has_floor(up, c):
				ov[s] = 0.0
				break
	return ov


static func _has_floor(d: Dictionary, c: Vector2i) -> bool:
	return d["floors"][c.y][c.x] != "" or d.get("tfloors", {}).has(_ck(c))


## Telhado automático: cobre o que está dentro de casa neste andar (`inside`: célula -> true) e
## ainda não tem telhado nem andar em cima. Retorna quantos telhados pôs.
func auto_roofs(inside: Dictionary, style: String, color_id: String, opts := {}) -> int:
	var area := {}
	var up := level_data(level + 1) if level < MAX_LEVEL else {}
	for c in inside:
		if up.is_empty() or not _has_floor(up, c):
			area[c] = true
	var todo := {}
	for c in area:
		if roof_at(c, level) < 0:
			todo[c] = true
	var joins := not style in ["roof_flat", "roof_shed"] # estes não se cruzam: ficam lado a lado
	var added := 0
	while not todo.is_empty() and added < 60:
		var big := _best_rect(area if joins else todo, todo)
		var r := _bounds_in(todo, big)
		var ridge_x := r.size.x >= r.size.y
		if joins and r != big: # uma ala: entra no telhado maior só até as cumeeiras se encontrarem
			var left := r.position - big.position
			var right := big.end - r.end
			ridge_x = left.x + right.x > 0
			var deep := (r.size.y if ridge_x else r.size.x)
			if not style in ["roof_hip", "roof_mansard"]:
				deep = ceili(deep / 2.0)
			r = r.grow_individual(mini(left.x, deep), mini(left.y, deep), mini(right.x, deep), mini(right.y, deep))
		var o := opts.duplicate()
		if style != "roof_shed": # a cumeeira acompanha o lado comprido
			o["rot"] = (1 if ridge_x else 0) + (1 if style == "roof_gable_side" else 0)
		roofs.append(make_roof(r, level, style, color_id, o))
		added += 1
		for c in _rect_cells(r):
			todo.erase(c)
	if added > 0:
		changed.emit()
	return added


static func _bounds_in(cells: Dictionary, r: Rect2i) -> Rect2i:
	var out := Rect2i()
	for c in cells:
		if r.has_point(c):
			out = Rect2i(c, Vector2i.ONE) if out.size == Vector2i.ZERO else out.merge(Rect2i(c, Vector2i.ONE))
	return out


## Maior retângulo todo dentro de `area`, preferindo o que cobre mais células de `todo`.
func _best_rect(area: Dictionary, todo: Dictionary) -> Rect2i:
	var best := Rect2i()
	var best_n := 0
	var high := PackedInt32Array() # quantas células seguidas para cima, em cada coluna
	high.resize(cols)
	var sum := PackedInt32Array() # soma acumulada de `todo`
	var sw := cols + 1
	sum.resize(sw * (rows + 1))
	for y in rows:
		var line := 0
		for x in cols:
			var c := Vector2i(x, y)
			line += 1 if todo.has(c) else 0
			sum[(y + 1) * sw + x + 1] = sum[y * sw + x + 1] + line
			high[x] = high[x] + 1 if area.has(c) else 0
		for x in cols:
			var h := high[x]
			var x2 := x
			while x2 < cols and high[x2] > 0:
				h = mini(h, high[x2])
				x2 += 1
				var top := y + 1 - h
				var n := sum[(y + 1) * sw + x2] - sum[top * sw + x2] - sum[(y + 1) * sw + x] + sum[top * sw + x]
				if n > best_n or (n == best_n and n > 0 and (x2 - x) * h > best.get_area()):
					best_n = n
					best = Rect2i(x, top, x2 - x, h)
	return best


func remove_roof(i: int) -> void:
	roofs.remove_at(i)
	changed.emit()


## Pintura de um LADO da parede: side 0 = lado de cima/esquerda (-z/-x), 1 = baixo/direita.
var paint := {} # "x,y,z,lado" -> id da pintura (Catalog.PAINTS)
## Meia parede pintada: a parte de baixo (até PAINT_SPLIT de altura) com outra pintura.
var paint_low := {}
const PAINT_SPLIT := 0.75
## Acabamentos por lado: "x,y,z,lado" -> {"rodape" | "friso" | "moldura": cor}.
var trims := {}


static func paint_key(e: Vector3i, side: int) -> String:
	return "%d,%d,%d,%d" % [e.x, e.y, e.z, side]


func get_paint(e: Vector3i, side: int) -> String:
	return paint.get(paint_key(e, side), "")


## Pinta (id "" = tira a pintura) vários lados de uma vez: lista de [aresta, lado].
## part: "full" = o lado inteiro (tira a metade de baixo diferente, se houver),
## "top" = só a parte de cima, "bottom" = só a parte de baixo (abaixo de PAINT_SPLIT).
func set_paints(faces: Array, id: String, part := "full") -> void:
	var any := false
	for f in faces:
		var k := paint_key(f[0], f[1])
		if id != "" and get_wall_edge(f[0]) == "":
			continue
		# [dicionário, o que pôr nele]; "full" põe a pintura em cima e tira a de baixo.
		# (não compara os dicionários com ==: no GDScript isso compara o CONTEÚDO)
		var jobs: Array = [[paint, id]] if part == "top" else ([[paint_low, id]] if part == "bottom" else [[paint, id], [paint_low, ""]])
		for job in jobs:
			var dict: Dictionary = job[0]
			var want: String = job[1]
			if want == "" and dict.has(k):
				dict.erase(k)
				any = true
			elif want != "" and dict.get(k, "") != want:
				dict[k] = want
				any = true
	if any:
		changed.emit()


## Pintura da parte de BAIXO de um lado ("" = igual à de cima).
func get_paint_low(e: Vector3i, side: int) -> String:
	return paint_low.get(paint_key(e, side), "")


## Acabamentos de um lado da parede: {"rodape": cor, "friso": cor, "moldura": cor}.
func get_trims(e: Vector3i, side: int) -> Dictionary:
	return trims.get(paint_key(e, side), {})


## Põe (cor) ou tira ("") um acabamento (rodapé, friso ou moldura) em vários lados.
func set_trims(faces: Array, trim: String, color: String) -> void:
	var any := false
	for f in faces:
		if not uses_height(get_wall_edge(f[0])):
			continue # só em parede de verdade (e porta/janela)
		if trim == "guarnicao" and Catalog.wall_base(get_wall_edge(f[0])) == "wall":
			continue # é a moldura em volta de portas e janelas
		var k := paint_key(f[0], f[1])
		var t: Dictionary = trims.get(k, {}).duplicate()
		if color == "":
			if not t.has(trim):
				continue
			t.erase(trim)
		else:
			if t.get(trim, "") == color:
				continue
			t[trim] = color
		any = true
		if t.is_empty():
			trims.erase(k)
		else:
			trims[k] = t
	if any:
		changed.emit()


## Lados de parede virados para dentro do cômodo que contém `c` (para pintar o cômodo todo).
func room_faces(c: Vector2i, p := Vector2(-1, -1)) -> Array:
	if p.x < 0:
		p = Vector2(c) + Vector2(0.5, 0.5)
	var seen := {}
	for t in room_tris(p):
		var faces: Array = []
		match t.z: # a borda reta de cada triângulo, pelo lado de dentro
			0: faces.append([Vector3i(t.x, t.y, 0), 1])
			1: faces.append([Vector3i(t.x + 1, t.y, 1), 0])
			2: faces.append([Vector3i(t.x, t.y + 1, 0), 0])
			3: faces.append([Vector3i(t.x, t.y, 1), 1])
		faces.append([Vector3i(t.x, t.y, 2), 0 if t.z == 0 or t.z == 1 else 1]) # diagonais da célula
		faces.append([Vector3i(t.x, t.y, 3), 0 if t.z == 0 or t.z == 3 else 1])
		for f in faces:
			if get_wall_edge(f[0]) != "":
				seen[paint_key(f[0], f[1])] = f
	return seen.values()


# ---------- Dentro e fora, teto ----------

## Paredes que fecham um cômodo (cerca, cerca viva, meia parede e muro não fecham:
## um quintal cercado continua sendo "lado de fora").
static func encloses(raw_id: String) -> bool:
	var b := Catalog.wall_base(raw_id)
	return b == "wall" or b.begins_with("door") or b.begins_with("window")


## Triângulos do andar ativo que dão para o lado de fora sem atravessar parede (um byte
## por triângulo, ver flood_mask). Guardado por andar até as paredes mudarem.
var _outside := {}
func outside_mask() -> PackedByteArray:
	var key := hash([hwalls, vwalls, dwalls, awalls])
	var kept: Array = _outside.get(level, [])
	if not kept.is_empty() and kept[0] == key:
		return kept[1]
	var seeds: Array = []
	for x in cols:
		if not encloses(hwalls[0][x]):
			seeds.append(Vector3i(x, 0, 0))
		if not encloses(hwalls[rows][x]):
			seeds.append(Vector3i(x, rows - 1, 2))
	for y in rows:
		if not encloses(vwalls[y][0]):
			seeds.append(Vector3i(0, y, 3))
		if not encloses(vwalls[y][cols]):
			seeds.append(Vector3i(cols - 1, y, 1))
	var mask := flood_mask(seeds, encloses, false)
	if mask.is_empty(): # o terreno inteiro é murado
		mask.resize(cols * rows * 4)
	_outside[level] = [key, mask]
	return mask


func get_ceil(c: Vector2i, t: int) -> String:
	var v: String = ceils.get(_ck(c), CEIL_DEFAULT)
	return v.get_slice("|", t) if "|" in v else v


## Muda o teto de triângulos ({Vector3i(x, y, triângulo): true}); "" volta ao padrão.
func set_ceil_tris(tris: Dictionary, id: String) -> void:
	if id == "":
		id = CEIL_DEFAULT
	var by_cell := {}
	for t in tris:
		var c := Vector2i(t.x, t.y)
		if in_bounds(c):
			if not by_cell.has(c):
				by_cell[c] = [0, 1, 2, 3].map(func(k): return get_ceil(c, k))
			by_cell[c][t.z] = id
	var any := false
	for c in by_cell:
		var four: Array = by_cell[c]
		var v: String = four[0] if four.count(four[0]) == 4 else "|".join(PackedStringArray(four))
		if v == ceils.get(_ck(c), CEIL_DEFAULT):
			continue
		any = true
		if v == CEIL_DEFAULT:
			ceils.erase(_ck(c))
		else:
			ceils[_ck(c)] = v
	if any:
		changed.emit()


## Triângulos do andar ativo que têm teto: dentro de um cômodo fechado ou embaixo do andar de
## cima, menos no vão da escada e onde o jogador deixou aberto. {célula: [4 ids, "" = sem]}.
func ceil_cells() -> Dictionary:
	var ext := outside_mask()
	var holes := stair_cells(level)
	var up := level_data(level + 1) if level < MAX_LEVEL else {}
	var out := {}
	for y in rows:
		for x in cols:
			var c := Vector2i(x, y)
			var i := (y * cols + x) * 4
			var covered := not up.is_empty() and _has_floor(up, c)
			if not covered and ext[i] + ext[i + 1] + ext[i + 2] + ext[i + 3] == 4:
				continue
			if holes.has(c):
				continue
			var four: Array = []
			for t in 4:
				var id := get_ceil(c, t) if covered or ext[i + t] == 0 else ""
				four.append("" if id == CEIL_OPEN else id)
			if four != ["", "", "", ""]:
				out[c] = four
	return out


## Tem teto (do cômodo, do andar de cima ou de um telhado) em cima do ponto?
func has_ceiling(p: Vector2) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	if not in_bounds(c) or stair_cells(level).has(c):
		return false
	var t := tri_at(p)
	if roof_at(c, level) >= 0:
		return true
	return get_ceil(c, t) != CEIL_OPEN and (outside_mask()[(c.y * cols + c.x) * 4 + t] == 0 or (level < MAX_LEVEL and _has_floor(level_data(level + 1), c)))


## Altura do teto da célula, contada do chão do andar. Embaixo do andar de cima ele fica
## colado na laje de lá.
func ceil_y(c: Vector2i, wall_h := -1.0) -> float: # wall_h = wall_height(level), para quem já tem
	var slab := level < MAX_LEVEL and in_bounds(c) and _has_floor(level_data(level + 1), c)
	return (wall_h if wall_h > 0.0 else wall_height(level)) - (0.145 if slab else 0.02) + (FOUND_H if level == 0 and found.has(_ck(c)) else 0.0)


## Constrói (ou derruba, com "") a parede na aresta, na altura escolhida (build_h).
## Traçar por cima de uma parede igual só muda a altura dela.
func set_wall_edge(e: Vector3i, id: String) -> void:
	if not edge_in_bounds(e):
		return
	if get_wall_edge(e) == id:
		if id != "":
			set_edge_height(e, build_h)
			set_window_offset(e, build_woff)
		return
	_apply_woff(e, id)
	if id == "": # parede derrubada: a pintura, os acabamentos e a altura dela somem junto
		for sd in 2:
			paint.erase(paint_key(e, sd))
			paint_low.erase(paint_key(e, sd))
			trims.erase(paint_key(e, sd))
		wheights.erase(_ek(e))
	elif build_h == 1 or not uses_height(id):
		wheights.erase(_ek(e))
	else:
		wheights[_ek(e)] = build_h
	if id != "" and level == 0: # parede no térreo: o terreno embaixo dela fica no plano
		match e.z:
			0: flatten_corners([Vector2i(e.x, e.y), Vector2i(e.x + 1, e.y)])
			1: flatten_corners([Vector2i(e.x, e.y), Vector2i(e.x, e.y + 1)])
			_: flatten_corners(cell_corners(Vector2i(e.x, e.y)))
	match e.z:
		0: hwalls[e.y][e.x] = id
		1: vwalls[e.y][e.x] = id
		2: dwalls[e.y][e.x] = id
		_: awalls[e.y][e.x] = id
	changed.emit()
	drop_unsupported() # itens presos numa parede que deixou de existir


## v = variação de cor (0 = original). Ela não muda tamanho nem regras, só a aparência.
## O que um móvel pode ter além de tipo, lugar, variação e altura: "tint" = {zona: cor} (ver
## Models.zones), "lc" = cor da luz e "le" = força dela (0 = apagada, 1 = normal).
const EXTRAS := ["tint", "lc", "le"]


static func extra_of(o: Dictionary) -> Dictionary:
	var out := {}
	for k in EXTRAS:
		if o.has(k):
			out[k] = o[k].duplicate() if typeof(o[k]) == TYPE_DICTIONARY else o[k]
	return out


## Extras de um save, só os que dá para usar neste tipo de móvel.
static func clean_extra(type: String, src: Dictionary, v := 0) -> Dictionary:
	var out := {}
	if typeof(src.get("tint")) == TYPE_DICTIONARY:
		var n: int = Models.zones(type, v)["rep"].size()
		var t := {}
		for z in src["tint"]:
			if str(z).is_valid_int() and int(str(z)) >= 0 and int(str(z)) < n and Color.html_is_valid(str(src["tint"][z])):
				t[str(int(str(z)))] = str(src["tint"][z])
		if not t.is_empty():
			out["tint"] = t
	if Catalog.is_light(type):
		if typeof(src.get("lc")) == TYPE_STRING and Color.html_is_valid(src["lc"]):
			out["lc"] = src["lc"]
		if _is_num(src.get("le")) and not is_equal_approx(float(src["le"]), 1.0):
			out["le"] = clampf(float(src["le"]), 0.0, 2.0)
	return out


## Troca os extras de móveis: lista de [índice, extras novos]. Um aviso só de mudança.
func set_extras(jobs: Array) -> void:
	var any := false
	for j in jobs:
		var o: Dictionary = objects[j[0]].duplicate()
		for k in EXTRAS:
			o.erase(k)
		o.merge(clean_extra(o["type"], j[1], int(o.get("var", 0))))
		if o != objects[j[0]]:
			objects[j[0]] = o
			any = true
	if any:
		changed.emit()


func place_object(type: String, pos: Vector2i, rot: int, v := 0, dy := 0.0, extra := {}) -> bool:
	dy = minf(clamp_lift(type, dy), wall_lift_limit(type, pos, rot))
	if not can_place_object(type, pos, rot, dy):
		return false
	var o := {"type": type, "pos": pos, "rot": rot, "var": v}
	if absf(dy) > 0.001:
		o["dy"] = dy
	o.merge(extra)
	objects.append(o)
	changed.emit()
	placed.emit(o)
	return true


func can_place_object(type: String, pos: Vector2i, rot: int, dy := 0.0) -> bool:
	var r := object_rect(type, pos, rot)
	if r.position.x < 0 or r.position.y < 0 or r.end.x > cols * SUB or r.end.y > rows * SUB:
		return false
	if _collides(type, pos, rot, clamp_lift(type, dy)):
		return false
	return object_rule_error(type, pos, rot, clamp_lift(type, dy)) == ""


## Limita a altura ajustada: móveis de chão e de cima só sobem; itens de parede sobem e
## descem sem sair da parede (do chão até o topo de uma parede alta).
static func clamp_lift(type: String, dy: float) -> float:
	dy = snappedf(dy, LIFT_STEP)
	if Catalog.mount(type) == "wall":
		var y0 := float(Catalog.OBJECTS[type]["y"])
		return clampf(dy, 0.02 - y0, WALL_HEIGHTS[2] - y0 - Models.height(type))
	if Catalog.mount(type) == "ceiling": # só desce (o fio estica), sem chegar perto do chão
		return clampf(dy, minf(0.0, 0.35 + Models.height(type) - WALL_HEIGHTS[0]), 0.0) if Catalog.OBJECTS[type].has("hang") else 0.0
	return clampf(dy, 0.0, LIFT_MAX)


## Item de parede: o quanto ele pode subir sem passar do topo da parede (a mais baixa
## das que ele cobre). Outros móveis: sem limite extra.
func wall_lift_limit(type: String, pos: Vector2i, rot: int) -> float:
	if Catalog.mount(type) != "wall":
		return INF
	var top := INF
	for e in wall_span(type, pos, rot):
		var id := get_wall_edge(e)
		if id == "":
			continue
		var b := Catalog.wall_base(id)
		var h := edge_height(e) if uses_height(id) else (2.6 if b == "high_wall" else 0.95)
		top = minf(top, h)
	if top == INF:
		return INF
	return top - float(Catalog.OBJECTS[type]["y"]) - Models.height(type)


## Muda a altura de um móvel que já está colocado (se couber). Retorna se mudou.
func set_object_lift(i: int, dy: float) -> bool:
	var o: Dictionary = objects[i]
	dy = minf(clamp_lift(o["type"], dy), wall_lift_limit(o["type"], o["pos"], o["rot"]))
	if absf(dy - float(o.get("dy", 0.0))) < 0.001:
		return false
	objects.remove_at(i)
	var ok := not _collides(o["type"], o["pos"], o["rot"], dy)
	if ok:
		if absf(dy) > 0.001:
			o["dy"] = dy
		else:
			o.erase("dy")
	objects.insert(i, o)
	if ok:
		changed.emit()
		drop_unsupported()
	return ok


## Colisão só entre móveis da mesma camada (chão, parede ou em cima de móveis), pelo
## formato real de cada um (hit_rect). Cadeiras e banquetas ("tuck") podem entrar debaixo
## de mesas e bancadas ("table"), como no The Sims.
## Na parede, dois itens só colidem se as alturas também se cruzam.
func _collides(type: String, pos: Vector2i, rot: int, dy := 0.0) -> bool:
	if ignore_collisions:
		return false
	var r := hit_rect(type, pos, rot)
	var m := Catalog.mount(type)
	for o in objects:
		if Catalog.mount(o["type"]) != m:
			continue
		if not r.intersects(hit_rect(o["type"], o["pos"], o["rot"])):
			continue
		if _tucks(type, o["type"]) or _tucks(o["type"], type):
			continue
		if m == "wall" and (rot % 90 != 0 or int(o["rot"]) % 90 != 0) and not _turned_hit(type, pos, rot, o):
			continue # na diagonal a caixa em volta é bem maior que o quadro
		if m == "wall" or m == "floor":
			# só colide se as alturas também se cruzam (prateleira suspensa em cima do sofá)
			var a0 := (float(Catalog.OBJECTS[type]["y"]) if m == "wall" else 0.0) + dy
			var b0 := (float(Catalog.OBJECTS[o["type"]]["y"]) if m == "wall" else 0.0) + float(o.get("dy", 0.0))
			if a0 + Models.height(type) <= b0 + 0.001 or b0 + Models.height(o["type"]) <= a0 + 0.001:
				continue
		return true
	return false


## Os dois retângulos girados se cruzam de verdade? (com uma folguinha)
static func _turned_hit(type: String, pos: Vector2i, rot: int, o: Dictionary) -> bool:
	var quads: Array = []
	for q in [[type, pos, rot], [o["type"], o["pos"], o["rot"]]]:
		var r := object_rect(q[0], q[1], q[2])
		var f := Models.footprint(q[0]).grow(-0.04)
		var xf := Transform2D(deg_to_rad(q[2]), (Vector2(r.position) + Vector2(r.size) / 2.0) / SUB)
		quads.append(xf * PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)]))
	return not Geometry2D.intersect_polygons(quads[0], quads[1]).is_empty()


## Regras de onde o móvel pode ficar em relação à piscina (campo "place" do catálogo).
## Retorna o motivo em texto, ou "" se pode.
func object_rule_error(type: String, pos: Vector2i, rot: int, dy := 0.0) -> String:
	match Catalog.mount(type):
		"wall":
			return _wall_rule(type, pos, rot)
		"surface":
			if support_index(type, pos, rot) < 0:
				var only: Array = Catalog.OBJECTS[type].get("on", [])
				if not only.is_empty():
					var names := PackedStringArray()
					for t in only:
						names.append(Catalog.OBJECTS[t]["name"].to_lower())
					return "%s só pode ficar inteiro em cima de: %s." % [Catalog.OBJECTS[type]["name"], ", ".join(names)]
				return "Esse item precisa ficar inteiro em cima de uma mesa, balcão ou móvel com tampo."
			return ""
		"ceiling":
			var cr := object_rect(type, pos, rot)
			if not ignore_collisions and not has_ceiling((Vector2(cr.position) + Vector2(cr.size) / 2.0) / SUB):
				return "Luminária de teto precisa de um teto: ponha dentro de um cômodo fechado, embaixo de um telhado ou do andar de cima."
			return ""
	if _crosses_wall(type, pos, rot, dy):
		return "O móvel ficaria atravessado na parede. Com Alt apertado dá para colocar assim mesmo."
	var place: String = Catalog.OBJECTS[type].get("place", "land")
	var r := object_rect(type, pos, rot)
	var cells := _cells_in(r)
	if Catalog.OBJECTS[type].get("stairs", false) and level >= MAX_LEVEL:
		return "A escada liga um andar ao de cima: aqui já é o último andar."
	if Catalog.OBJECTS[type].get("stairs", false) and _any_in(cells, furniture_cells(level + 1)):
		return "Tem um móvel no andar de cima bem onde a escada vai abrir o vão: tire ele antes."
	if level != 0: # outros andares (e o porão): precisa de piso embaixo e não pode ficar no vão da escada
		var holes := stair_cells(level - 1)
		for c in cells:
			if get_floor(c) == "" or holes.has(c):
				return "No andar de cima, o móvel precisa ficar inteiro em cima de piso."
	var wet := 0
	for c in cells:
		if is_wet(c):
			wet += 1
	match place:
		"water":
			if wet < cells.size():
				return "Boias só podem ficar dentro da água (piscina ou lago)."
		"edge":
			var dry_near := false
			for c in _cells_in(r.grow(QUARTER)): # 1/4 de tile em volta
				if not is_wet(c):
					dry_near = true
					break
			if wet == 0 or not dry_near:
				return "A escada precisa ficar na beira da piscina (encostando na borda)."
		_:
			if wet > 0:
				return "Esse móvel não pode ficar na água."
	return ""


## Células (tiles) que um retângulo em 1/SUB de tile toca.
func _cells_in(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(floori(r.position.y / float(SUB)), ceili(r.end.y / float(SUB))):
		for x in range(floori(r.position.x / float(SUB)), ceili(r.end.x / float(SUB))):
			out.append(Vector2i(x, y))
	return out


## Coloca sem checar regras (usado para devolver um móvel ao lugar original).
func force_place(type: String, pos: Vector2i, rot: int, v := 0, dy := 0.0, extra := {}) -> void:
	var o := {"type": type, "pos": pos, "rot": rot, "var": v}
	if absf(dy) > 0.001:
		o["dy"] = dy
	o.merge(extra)
	objects.append(o)
	changed.emit()


## Apaga o que estiver sob o ponto (em unidades de tile, decimal): primeiro o móvel
## naquele ponto, senão o piso da célula. Chão base e paredes não são afetados
## (parede se apaga com set_wall_edge(e, "")).
func erase_at_point(pf: Vector2) -> void:
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not in_bounds(c):
		return
	var oi := best_object_at(pf, ["surface", "floor", "rug"]) # o de cima primeiro, o tapete por último
	if oi >= 0:
		remove_object(oi)
		return
	if get_floor(c) != "" or tfloors.has(_ck(c)):
		clear_floor_at(pf)


## Células do cômodo que contém `c`: tudo o que dá para alcançar sem atravessar parede
## (de qualquer tipo: porta, janela e cerca também fecham). Vazio se o espaço não for
## fechado (vaza para fora do terreno), como no The Sims.
func room_cells(c: Vector2i, p := Vector2(-1, -1)) -> Array:
	if p.x < 0:
		p = Vector2(c) + Vector2(0.5, 0.25)
	var cells := {}
	for t in room_tris(p):
		cells[Vector2i(t.x, t.y)] = true
	return cells.keys()


## Põe (ou tira, com id "") o piso em várias células de uma vez (um aviso só).
func set_floor_cells(cells: Array, id: String) -> void:
	var any := false
	var busy := furniture_cells() if Catalog.is_pool(id) else {}
	if _any_in(cells, busy):
		refused.emit(NO_WATER_HERE)
	for c in cells:
		if busy.has(c):
			continue
		if in_bounds(c) and (get_floor(c) != id or tfloors.has(_ck(c))):
			if level == 0 and id != "":
				lakes.erase(_ck(c))
				if Catalog.is_pool(id):
					flatten_corners(cell_corners(c))
			floors[c.y][c.x] = id
			tfloors.erase(_ck(c))
			any = true
	if any:
		changed.emit()
		_drop_left_behind(cells)


## Demolir em área: tira móveis (com o centro dentro), paredes (dentro e na borda)
## e pisos do retângulo `r` (em células).
func clear_area(r: Rect2i) -> void:
	var area := Rect2(Vector2(r.position), Vector2(r.size))
	for i in range(objects.size() - 1, -1, -1):
		var o: Dictionary = objects[i]
		var orr := object_rect(o["type"], o["pos"], o["rot"])
		var center := (Vector2(orr.position) + Vector2(orr.size) / 2.0) / SUB
		if area.has_point(center):
			objects.remove_at(i)
	for y in range(r.position.y, r.end.y + 1):
		for x in range(r.position.x, r.end.x):
			if edge_in_bounds(Vector3i(x, y, 0)):
				hwalls[y][x] = ""
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x + 1):
			if edge_in_bounds(Vector3i(x, y, 1)):
				vwalls[y][x] = ""
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if in_bounds(Vector2i(x, y)):
				floors[y][x] = ""
				dwalls[y][x] = ""
				awalls[y][x] = ""
				tfloors.erase(_ck(Vector2i(x, y)))
				ceils.erase(_ck(Vector2i(x, y)))
	for i in range(roofs.size() - 1, -1, -1): # telhado deste andar que cabe todo na área sai também
		if roofs[i]["level"] == level and r.encloses(roofs[i]["rect"]):
			roofs.remove_at(i)
	_prune_heights()
	changed.emit()
	_drop_left_behind(_rect_cells(r), true)


## Tira o piso da célula sob o ponto. Retorna true se havia piso.
## Célula dividida (diagonal ou triângulos): tira só a metade/triângulo sob o ponto.
func clear_floor_at(pf: Vector2) -> bool:
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not in_bounds(c):
		return false
	if tfloors.has(_ck(c)) or get_wall_edge(Vector3i(c.x, c.y, 2)) != "" or get_wall_edge(Vector3i(c.x, c.y, 3)) != "":
		var tris := tris_at_point(pf)
		var had := false
		for t in tris:
			if get_tri_floor(c, t.z) != "":
				had = true
		if had:
			set_floor_tris(tris, "")
		return had
	if get_floor(c) == "":
		return false
	floors[c.y][c.x] = ""
	changed.emit()
	_drop_left_behind([c])
	return true


## Remove um móvel; o que dependia dele (itens em cima) sai junto.
func remove_object(i: int) -> void:
	objects.remove_at(i)
	changed.emit()
	drop_unsupported()


const NO_WATER_HERE := "Tem móvel nesse lugar: tire o móvel antes de pôr água embaixo dele."


func _rect_cells(r: Rect2i) -> Array:
	var out: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


static func _any_in(cells: Array, d: Dictionary) -> bool:
	for c in cells:
		if d.has(c):
			return true
	return false


## Células ocupadas por móveis de chão e tapetes que não vão na água (do andar ativo ou do `lv`).
func furniture_cells(lv := level) -> Dictionary:
	var out := {}
	for o in level_data(lv)["objects"]:
		if Catalog.mount(o["type"]) in ["floor", "rug"] and Catalog.OBJECTS[o["type"]].get("place", "land") == "land":
			for c in _cells_in(object_rect(o["type"], o["pos"], o["rot"])):
				out[c] = true
	return out


## O piso ou a água destas células acabou de mudar: tira os móveis que ficariam no ar (andares
## de cima sem piso) e as boias e escadas de piscina que ficaram no seco. Só olha móveis que
## encostam nessas células.
func _drop_left_behind(cells: Array, walls_too := false) -> void:
	var touched := {}
	for c in cells:
		touched[c] = true
	var dropped := 0
	for i in range(objects.size() - 1, -1, -1):
		var type: String = objects[i]["type"]
		if not Catalog.mount(type) in ["floor", "rug"]:
			continue
		var place: String = Catalog.OBJECTS[type].get("place", "land")
		if level == 0 and place == "land":
			continue
		var mine := _cells_in(object_rect(type, objects[i]["pos"], objects[i]["rot"]))
		if not _any_in(mine, touched):
			continue
		var wet := 0
		var gap := false
		for c in mine:
			wet += 1 if is_wet(c) else 0
			if touched.has(c) and get_floor(c) == "" and not tfloors.has(_ck(c)):
				gap = true # ficou sem piso agora
		if (level != 0 and gap) or (place == "water" and wet < mine.size()) or (place == "edge" and wet == 0):
			objects.remove_at(i)
			dropped += 1
	if dropped > 0:
		changed.emit()
	if dropped > 0 or walls_too:
		drop_unsupported(dropped) # e o que estava em cima deles


## Remove itens de parede sem parede atrás e itens "em cima" sem móvel embaixo.
## Retorna quantos saíram (e avisa com items_dropped). `already` = os que já saíram na mesma ação.
func drop_unsupported(already := 0) -> int:
	var dropped := already
	for i in range(objects.size() - 1, -1, -1):
		var o: Dictionary = objects[i]
		var bad := false
		match Catalog.mount(o["type"]):
			"wall":
				bad = _wall_rule(o["type"], o["pos"], o["rot"]) != ""
			"surface":
				bad = support_index(o["type"], o["pos"], o["rot"]) < 0
		if bad:
			objects.remove_at(i)
			dropped += 1
	if dropped > 0:
		changed.emit()
		items_dropped.emit(dropped)
	return dropped


## Item de parede: girado só de 90 em 90, com as costas exatamente sobre uma linha da
## grade em que TODAS as arestas que ele cobre são parede inteira ("wall").
## Em que tipos de aresta um item de parede pode ficar (trepadeiras aceitam muro e cerca).
static func wall_kinds(type: String) -> Array:
	return Catalog.OBJECTS[type].get("walls", SOLID_WALLS)


## A parede `id` serve para um item que aceita `kinds` ("janela" = qualquer janela)?
static func _edge_kind_ok(id: String, kinds: Array) -> bool:
	return id in kinds or ("janela" in kinds and is_window(id)) or ("porta" in kinds and Catalog.wall_base(id).begins_with("door"))


func _wall_rule(type: String, pos: Vector2i, rot: int) -> String:
	var kinds := wall_kinds(type)
	var msg := "Esse item precisa ficar encostado numa parede inteira (sem porta, janela ou cerca)."
	if "porta" in kinds: # toldos e letreiros de loja
		msg = "Esse item precisa de parede, porta ou janela atrás (sem cerca)."
	elif "janela" in kinds: # cortinas
		msg = "A cortina precisa de parede ou janela atrás (sem porta nem cerca)."
	elif kinds != SOLID_WALLS:
		msg = "Essa trepadeira precisa de uma parede, muro ou cerca atrás (sem porta nem janela)."
	var span := wall_span(type, pos, rot)
	if span.is_empty():
		return msg
	for e in span:
		if not _edge_kind_ok(get_wall_edge(e), kinds):
			return msg
	return ""


## Arestas que um item de parede cobre com as costas (construídas ou não); vazio se ele não
## está encostado numa linha da grade nem numa diagonal de célula.
static func wall_span(type: String, pos: Vector2i, rot: int) -> Array:
	var rr := posmod(rot, 360)
	var r := object_rect(type, pos, rot)
	var out: Array = []
	if rr % 90 == 0:
		var horiz := rr == 0 or rr == 180
		# costas: 0 (frente +z) em cima, 180 embaixo, 270 (frente +x) à esquerda, 90 à direita
		var line: int = {0: r.position.y, 180: r.end.y, 270: r.position.x}.get(rr, r.end.x)
		if posmod(line, SUB) != 0:
			return out
		var l := floori(line / float(SUB))
		for a in range(floori((r.position.x if horiz else r.position.y) / float(SUB)), ceili((r.end.x if horiz else r.end.y) / float(SUB))):
			out.append(Vector3i(a, l, 0) if horiz else Vector3i(l, a, 1))
	elif rr % 90 == 45:
		var b := _back_point(type, pos, rot)
		var down := rr == 45 or rr == 225 # encostado numa "\\"; senão, numa "/"
		var k := roundi(b.x - b.y if down else b.x + b.y)
		if absf((b.x - b.y if down else b.x + b.y) - k) > 0.12:
			return out
		var mx := (b.x + b.y + k) / 2.0 if down else (b.x - b.y + k) / 2.0 # meio das costas, em x
		var half := Catalog.size_tiles(type).x * 0.35355
		for x in range(floori(mx - half + 0.06), ceili(mx + half - 0.06)):
			out.append(Vector3i(x, x - k, 2) if down else Vector3i(x, k - 1 - x, 3))
	return out


## Meio das costas de um item de parede (em tiles).
static func _back_point(type: String, pos: Vector2i, rot: int) -> Vector2:
	var r := object_rect(type, pos, rot)
	return (Vector2(r.position) + Vector2(r.size) / 2.0) / SUB - Vector2.DOWN.rotated(deg_to_rad(rot)) * Catalog.size_tiles(type).y / 2.0


## Na diagonal a posição em 1/16 não cai bem em cima da linha: o quanto falta para encostar.
static func wall_nudge(type: String, pos: Vector2i, rot: int) -> Vector2:
	var rr := posmod(rot, 360)
	if rr % 90 != 45:
		return Vector2.ZERO
	var b := _back_point(type, pos, rot)
	if rr == 45 or rr == 225:
		return Vector2(-1, 1) * (b.x - b.y - roundf(b.x - b.y)) / 2.0
	return Vector2(-1, -1) * (b.x + b.y - roundf(b.x + b.y)) / 2.0


## Onde colocar um item de parede para ele encostar na diagonal `e`, do lado do ponto `p`:
## [posição, giro]. `step` em 1/SUB de tile, ao longo da parede.
static func diag_spot(type: String, e: Vector3i, p: Vector2, step: int) -> Array:
	var side := side_of(e, p)
	var rot: int = ([225, 45] if e.z == 2 else [135, 315])[side]
	var mid := Vector2(e.x + 0.5, e.y + 0.5)
	var dir := Vector2(1, 1 if e.z == 2 else -1) / sqrt(2.0)
	var s := float(step) / SUB
	var along := roundf((p - mid).dot(dir) / s) * s
	var c := mid + dir * along + Vector2.DOWN.rotated(deg_to_rad(rot)) * Catalog.size_tiles(type).y / 2.0
	return [Vector2i((c * SUB - Vector2(object_rect(type, Vector2i.ZERO, rot).size) / 2.0).round()), rot]


## A aresta de PAREDE INTEIRA ("wall") mais próxima do ponto, até max_dist tiles;
## NO_EDGE se não houver. Usada para grudar itens de parede (ignora linhas sem parede).
func nearest_wall_edge(p: Vector2, max_dist := 1.0, kinds: Array = SOLID_WALLS) -> Vector3i:
	var best := NO_EDGE
	var best_d := max_dist
	var cx := floori(p.x)
	var cy := floori(p.y)
	for y in range(cy - 1, cy + 3):
		for x in range(cx - 1, cx + 2): # arestas horizontais (linha y, de x a x+1)
			var e := Vector3i(x, y, 0)
			if _edge_kind_ok(get_wall_edge(e), kinds):
				var dd := p.distance_to(Vector2(clampf(p.x, x, x + 1), y))
				if dd < best_d:
					best_d = dd
					best = e
	for y in range(cy - 1, cy + 2):
		for x in range(cx - 1, cx + 3): # arestas verticais (linha x, de y a y+1)
			var e := Vector3i(x, y, 1)
			if _edge_kind_ok(get_wall_edge(e), kinds):
				var dd := p.distance_to(Vector2(x, clampf(p.y, y, y + 1)))
				if dd < best_d:
					best_d = dd
					best = e
	for y in range(cy - 1, cy + 2): # diagonais
		for x in range(cx - 1, cx + 2):
			for z in [2, 3]:
				var e := Vector3i(x, y, z)
				if _edge_kind_ok(get_wall_edge(e), kinds):
					var a := Vector2(x, y if z == 2 else y + 1)
					var dd := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, a + Vector2(1, 1 if z == 2 else -1)))
					if dd < best_d:
						best_d = dd
						best = e
	return best


## Móvel de chão com tampo ("top") que segura inteiro o item; -1 se nenhum.
func support_index(type: String, pos: Vector2i, rot: int) -> int:
	var r := object_rect(type, pos, rot)
	var pts := [Vector2(r.position), Vector2(r.end.x, r.position.y), Vector2(r.end), Vector2(r.position.x, r.end.y)]
	for k in pts.size():
		pts[k] = pts[k] / float(SUB)
	var only: Array = Catalog.OBJECTS[type].get("on", []) # ex.: cooktop só em balcão/pia/ilha
	for i in objects.size():
		var o: Dictionary = objects[i]
		if Catalog.mount(o["type"]) != "floor" or not Catalog.OBJECTS[o["type"]].has("top"):
			continue
		if not only.is_empty() and not o["type"] in only:
			continue
		var inside := true
		for q in pts:
			if not point_on_object(o, q):
				inside = false
				break
		if inside:
			return i
	return -1


## O ponto (em tiles) está dentro do retângulo GIRADO do móvel (não da caixa que o envolve)?
func point_on_object(o: Dictionary, q: Vector2) -> bool:
	var half := Catalog.size_tiles(o["type"]) / 2.0
	var rr := object_rect(o["type"], o["pos"], o["rot"])
	var c := (Vector2(rr.position) + Vector2(rr.size) / 2.0) / SUB
	var l := (q - c).rotated(-deg_to_rad(o["rot"]))
	return absf(l.x) <= half.x + 0.01 and absf(l.y) <= half.y + 0.01


## Altura (em tiles) da base do móvel: 0 no chão, "y" na parede, o tampo do móvel de baixo.
## dy = altura ajustada do próprio móvel (9/0); em cima de um móvel levantado, sobe junto.
func elevation_for(type: String, pos: Vector2i, rot: int, dy := 0.0) -> float:
	match Catalog.mount(type):
		"wall": # sobe junto com a parede (fundação), olhando as duas células da linha
			var rr := object_rect(type, pos, rot)
			var c := (Vector2(rr.position) + Vector2(rr.size) / 2.0) / SUB
			var back := c - Vector2.DOWN.rotated(deg_to_rad(rot)) * 0.5
			var f := 0.0
			if level == 0 and (found.has(_ck(Vector2i(floori(c.x), floori(c.y)))) or found.has(_ck(Vector2i(floori(back.x), floori(back.y))))):
				f = FOUND_H
			return float(Catalog.OBJECTS[type]["y"]) + dy + f
		"ceiling":
			var lr := object_rect(type, pos, rot)
			var lc := (Vector2(lr.position) + Vector2(lr.size) / 2.0) / SUB
			return ceil_y(Vector2i(floori(lc.x), floori(lc.y))) - Models.height(type) + dy
		"surface":
			var i := support_index(type, pos, rot)
			if i >= 0:
				var o: Dictionary = objects[i]
				return elevation_for(o["type"], o["pos"], o["rot"], float(o.get("dy", 0.0))) + float(Catalog.OBJECTS[o["type"]]["top"]) + dy
	var r := object_rect(type, pos, rot) # chão: em cima da fundação/plataforma do centro (e do relevo)
	var cc := (Vector2(r.position) + Vector2(r.size) / 2.0) / SUB
	var th := terrain_at(cc) - base_h if level == 0 else 0.0 # o 3D sobe tudo base_h depois
	var ccell := Vector2i(floori(cc.x), floori(cc.y))
	if level == 0 and lakes.has(_ck(ccell)):
		th = maxf(th, lake_level(ccell) - base_h) # no lago, boia fica na superfície (não no fundo)
	if level != 0 and Catalog.is_pool(get_floor(ccell)):
		th += 0.45 # piscina-tanque fora do térreo: boias ficam na altura da água
	return dy + cell_lift(ccell) + th


# ---------- Consultas ----------

## O móvel que o jogador quer sob o ponto: olha as camadas na ordem dada e, dentro de uma
## camada, usa o FORMATO de verdade de cada móvel (não a caixa que o envolve). Se mais de
## um contém o ponto (cadeira enfiada debaixo da mesa), fica com o menor. -1 se nenhum.
func best_object_at(pf: Vector2, layers: Array) -> int:
	for layer in layers:
		if layer == "wall": # itens de parede: a área já cresce para a frente da parede
			var wi := object_index_at_point(pf, ["wall"])
			if wi >= 0:
				return wi
			continue
		var best := -1
		var best_area := INF
		for i in range(objects.size() - 1, -1, -1): # o mais recente ganha no empate
			var o: Dictionary = objects[i]
			if Catalog.mount(o["type"]) != layer:
				continue
			var f := Models.footprint(o["type"]).grow(0.04)
			var rr := object_rect(o["type"], o["pos"], o["rot"])
			var c := (Vector2(rr.position) + Vector2(rr.size) / 2.0) / SUB
			if not f.has_point((pf - c).rotated(-deg_to_rad(o["rot"]))):
				continue
			var area := f.size.x * f.size.y
			if area < best_area - 0.0001:
				best_area = area
				best = i
		if best >= 0:
			return best
	return -1


## Índice do móvel sob o ponto; `mounts` limita às camadas pedidas (vazio = todas).
func object_index_at_point(pf: Vector2, mounts: Array = []) -> int:
	for i in range(objects.size() - 1, -1, -1): # o mais recente (por cima) primeiro
		var o: Dictionary = objects[i]
		if not mounts.is_empty() and not Catalog.mount(o["type"]) in mounts:
			continue
		var r := object_rect(o["type"], o["pos"], o["rot"])
		var hit := Rect2(Vector2(r.position) / SUB, Vector2(r.size) / SUB)
		if Catalog.mount(o["type"]) == "wall":
			# o desenho fica um pouco à frente da parede: a área de clique cresce só para a
			# frente (para trás está a parede, e do outro lado dela pode haver outro item)
			var front := Vector2.DOWN.rotated(deg_to_rad(o["rot"])).round()
			hit = hit.merge(Rect2(hit.position + front * 0.15, hit.size))
		if hit.has_point(pf):
			return i
	return -1


## Tamanho (em tiles, decimal) da caixa que envolve o móvel girado em `rot` graus.
static func object_extent(type: String, rot: int) -> Vector2:
	var sz := Catalog.size_tiles(type)
	var a := deg_to_rad(rot)
	var c := absf(cos(a))
	var sn := absf(sin(a))
	return Vector2(sz.x * c + sz.y * sn, sz.x * sn + sz.y * c)


## Pode ficar debaixo/por dentro do outro? (cadeira debaixo da mesa, guarda-sol no meio dela)
static func _tucks(a: String, b: String) -> bool:
	return Catalog.OBJECTS[a].get("tuck", false) and Catalog.OBJECTS[b].get("table", false)


## Parte do móvel que colide (1/SUB de tile): o formato real do modelo (Models.footprint),
## girado junto, arredondado para fora. Em ângulos de 45° usa a caixa inteira.
static func hit_rect(type: String, pos: Vector2i, rot: int) -> Rect2i:
	var full := object_rect(type, pos, rot)
	var rr := posmod(rot, 360)
	if rr % 90 != 0:
		return full
	var f := Models.footprint(type)
	var center := (Vector2(full.position) + Vector2(full.size) / 2.0) / SUB
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corner in [f.position, Vector2(f.end.x, f.position.y), Vector2(f.position.x, f.end.y), f.end]:
		var w: Vector2 = center + corner.rotated(deg_to_rad(rr))
		lo = lo.min(w)
		hi = hi.max(w)
	# arredonda com folga de ~1/13 de tile: peças que sobram só um pouquinho da unidade
	# não roubam a unidade inteira (assim duas cadeiras ficam lado a lado de verdade)
	var slack := 0.3 * QUARTER
	var a := Vector2i(floori(lo.x * SUB + slack), floori(lo.y * SUB + slack))
	var b := Vector2i(ceili(hi.x * SUB - slack), ceili(hi.y * SUB - slack))
	# peça mais fina que a folga (quadro, prateleira): fica com pelo menos 1 unidade
	b = Vector2i(maxi(b.x, a.x + 1), maxi(b.y, a.y + 1))
	var r := Rect2i(a, b - a).intersection(full)
	return r if r.size.x > 0 and r.size.y > 0 else full


## Caixa do móvel em unidades de 1/SUB de tile (arredondada para cima).
## Em ângulos de 45° a caixa é maior que o móvel: a colisão é conservadora.
static func object_rect(type: String, pos: Vector2i, rot: int) -> Rect2i:
	var e := object_extent(type, rot) * SUB
	return Rect2i(pos, Vector2i(ceili(e.x - 0.001), ceili(e.y - 0.001)))


# ---------- Salvar / carregar ----------

static func _objs_json(list: Array) -> Array:
	var objs := []
	for o in list:
		var od := {"type": o["type"], "x": o["pos"].x, "y": o["pos"].y, "rot": o["rot"]}
		if int(o.get("var", 0)) > 0:
			od["v"] = int(o["var"]) # variação de cor (só grava quando não é a original)
		if absf(float(o.get("dy", 0.0))) > 0.001:
			od["dy"] = snappedf(float(o["dy"]), 0.01) # altura ajustada (9/0)
		od.merge(extra_of(o))
		objs.append(od)
	return objs


## Relevo para o arquivo: vazio se o terreno for todo plano (save menor).
func _terrain_json() -> Array:
	for row in theight:
		for h in row:
			if not is_zero_approx(h):
				var out := []
				for r in theight:
					out.append(r.map(func(v): return snappedf(v, 0.01)))
				return out
	return []


## Andar sem nada construído?
func _level_empty(d: Dictionary) -> bool:
	if not d["objects"].is_empty() or not d.get("tfloors", {}).is_empty() or not d.get("plat", {}).is_empty():
		return false
	for g in [d["floors"], d["hwalls"], d["vwalls"], d.get("dwalls", []), d.get("awalls", [])]:
		for row in g:
			for v in row:
				if v != "":
					return false
	return true


## O térreo fica nos campos de sempre (saves antigos continuam abrindo); os andares de
## cima vão em "upper", os telhados em "roofs" e o andar que estava ativo em "active".
func to_json() -> String:
	var l0 := level_data(0)
	var upper := []
	var basement := {}
	for i in range(MIN_LEVEL, MAX_LEVEL + 1):
		if i == 0:
			continue
		var d := level_data(i)
		var pack := {"floors": d["floors"], "hwalls": d["hwalls"], "vwalls": d["vwalls"], "objects": _objs_json(d["objects"]), "paint": d["paint"], "wheights": d.get("wheights", {}), "woffsets": d.get("woffsets", {}),
			"paint_low": d.get("paint_low", {}), "trims": d.get("trims", {}), "plat": d.get("plat", {}), "ceils": d.get("ceils", {}),
			"dwalls": d.get("dwalls", []), "awalls": d.get("awalls", []), "tfloors": d.get("tfloors", {})}
		if i < 0:
			basement = {} if _level_empty(d) else pack
		else:
			upper.append(pack)
	while not upper.is_empty() and _level_empty(level_data(upper.size())): # andares vazios no topo não vão para o arquivo
		upper.pop_back()
	var rf := []
	for r in roofs:
		rf.append({"x": r["rect"].position.x, "y": r["rect"].position.y, "w": r["rect"].size.x, "h": r["rect"].size.y,
			"level": r["level"], "style": r["style"], "color": r["color"]})
		for k in ROOF_KEYS:
			rf[-1][k] = r[k]
	return JSON.stringify({
		"version": 6, "cols": cols, "rows": rows, "scenario": scenario, "ground": ground,
		"terrain": _terrain_json(), "lakes": lakes.keys(), "lake_levels": lakes.values().map(func(v): return snappedf(v, 0.01)), "base_h": base_h,
		"floors": l0["floors"], "hwalls": l0["hwalls"], "vwalls": l0["vwalls"], "objects": _objs_json(l0["objects"]), "paint": l0["paint"],
		"upper": upper, "basement": basement, "roofs": rf, "active": level, "found": found.keys(), "wheights": l0.get("wheights", {}), "woffsets": l0.get("woffsets", {}),
		"paint_low": l0.get("paint_low", {}), "trims": l0.get("trims", {}), "plat": l0.get("plat", {}), "ceils": l0.get("ceils", {}),
		"dwalls": l0["dwalls"], "awalls": l0["awalls"], "tfloors": l0["tfloors"],
	})


## Quantos móveis do último load_json não puderam ser lidos (danificados, de um tipo que não
## existe mais ou fora do terreno). O resto da casa abre normalmente.
var load_skipped := 0


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


static func _num(v: Variant, def := 0.0) -> float:
	return float(v) if _is_num(v) else def


## Lê a lista de móveis de um save, pulando só os que não dá para ler.
func _parse_objects(list: Variant, mult: int) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for o in list:
		if typeof(o) != TYPE_DICTIONARY or not Catalog.OBJECTS.has(str(o.get("type", ""))) \
				or not _is_num(o.get("x")) or not _is_num(o.get("y")):
			load_skipped += 1
			continue
		var pos := Vector2i(int(o["x"]), int(o["y"])) * mult
		var rot := int(_num(o.get("rot")))
		var r := object_rect(o["type"], pos, rot)
		if r.position.x < 0 or r.position.y < 0 or r.end.x > cols * SUB or r.end.y > rows * SUB:
			load_skipped += 1
			continue
		var v := int(_num(o.get("v")))
		if v < 0 or v >= Catalog.variants(o["type"]).size():
			v = 0
		var od := {"type": o["type"], "pos": pos, "rot": rot, "var": v}
		var dy := clamp_lift(o["type"], _num(o.get("dy")))
		if absf(dy) > 0.001:
			od["dy"] = dy
		od.merge(clean_extra(o["type"], o, v))
		out.append(od)
	return out


static func _parse_paint(pd: Variant) -> Dictionary:
	var out := {}
	if typeof(pd) == TYPE_DICTIONARY:
		for k in pd:
			if Catalog.PAINTS.has(str(pd[k])):
				out[String(k)] = String(pd[k])
	return out


func load_json(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("floors")) != TYPE_ARRAY or typeof(parsed.get("objects")) != TYPE_ARRAY:
		return false
	load_skipped = 0
	scenario = str(parsed.get("scenario", Scenarios.BAIRRO)) # casas de antes dos cenários: bairro
	if not Scenarios.valid(scenario):
		scenario = Scenarios.BAIRRO
	var sc := int(_num(parsed.get("cols")))
	var sr := int(_num(parsed.get("rows")))
	if sc <= 0 or sr <= 0:
		return false
	# o terreno passa a ter o tamanho do save (antes era cortado/completado para o atual)
	var size_changed := false
	if clampi(sc, LOT_MIN, LOT_MAX) != cols or clampi(sr, LOT_MIN, LOT_MAX) != rows:
		cols = clampi(sc, LOT_MIN, LOT_MAX)
		rows = clampi(sr, LOT_MIN, LOT_MAX)
		size_changed = true
	# o terreno do save pode ter outro tamanho: copia a parte que coincide (canto superior esquerdo)
	var fl := _fit(parsed["floors"], sc, sr, cols, rows, "")
	var hw := _fit(parsed.get("hwalls", []), sc, sr + 1, cols, rows + 1, "")
	var vw := _fit(parsed.get("vwalls", []), sc + 1, sr, cols + 1, rows, "")
	var gr: Array
	if parsed.has("ground"):
		gr = _fit(parsed["ground"], sc, sr, cols, rows, Catalog.DEFAULT_GROUND)
	else:
		# save antigo: grama/cimento eram pisos; viram chão base
		gr = _fit([], sc, sr, cols, rows, Catalog.DEFAULT_GROUND)
		for y in rows:
			for x in cols:
				if Catalog.GROUNDS.has(fl[y][x]):
					gr[y][x] = fl[y][x]
					fl[y][x] = ""
	for y in rows:
		for x in cols:
			if not Catalog.GROUNDS.has(gr[y][x]):
				gr[y][x] = Catalog.DEFAULT_GROUND
			if fl[y][x] != "" and not Catalog.FLOORS.has(fl[y][x]):
				fl[y][x] = ""
	_drop_unknown_walls([hw, vw])
	level = 0
	_stash = {}
	floors = fl
	paint = _parse_paint(parsed.get("paint", {}))
	paint_low = _parse_paint(parsed.get("paint_low", {}))
	trims = _parse_trims(parsed.get("trims", {}))
	plat = _parse_plat(parsed.get("plat", {}))
	ceils = _parse_ceils(parsed.get("ceils", {}))
	found = {}
	if typeof(parsed.get("found", null)) == TYPE_ARRAY:
		for k in parsed["found"]:
			var p := String(k).split(",")
			if p.size() == 2 and in_bounds(Vector2i(int(p[0]), int(p[1]))):
				found[String(k)] = true
	hwalls = hw
	vwalls = vw
	ground = gr
	theight = _flat_heights()
	var tj = parsed.get("terrain", [])
	if typeof(tj) == TYPE_ARRAY:
		for y in mini(tj.size(), rows + 1):
			if typeof(tj[y]) != TYPE_ARRAY:
				continue
			for x in mini(tj[y].size(), cols + 1):
				theight[y][x] = clampf(_num(tj[y][x]), TERRAIN_MIN, TERRAIN_MAX)
	base_h = clampf(_num(parsed.get("base_h")), BASE_MIN, BASE_MAX)
	lakes = {}
	if typeof(parsed.get("lakes", null)) == TYPE_ARRAY:
		var lvls = parsed.get("lake_levels", [])
		var lk: Array = parsed["lakes"]
		for i in lk.size():
			var p := String(lk[i]).split(",")
			if p.size() == 2 and in_bounds(Vector2i(int(p[0]), int(p[1]))):
				# saves antigos não tinham nível: a água ficava sempre em -0,22
				lakes[String(lk[i])] = _num(lvls[i], -0.22) if typeof(lvls) == TYPE_ARRAY and i < lvls.size() else -0.22
	dwalls = _fit(parsed.get("dwalls", []), sc, sr, cols, rows, "")
	awalls = _fit(parsed.get("awalls", []), sc, sr, cols, rows, "")
	_drop_unknown_walls([dwalls, awalls])
	tfloors = _parse_tfloors(parsed.get("tfloors", {}))
	wheights = _parse_heights(parsed.get("wheights", {}))
	woffsets = _parse_woffsets(parsed.get("woffsets", {}))
	# saves antigos (versão < 4) guardavam o móvel em tiles inteiros
	# posições dos móveis: v6+ em 1/16 de tile, v4-5 em 1/4 de tile, antes disso em tiles
	var ver := int(_num(parsed.get("version"), 1.0))
	var mult := 1 if ver >= 6 else (QUARTER if ver >= 4 else SUB)
	objects = _parse_objects(parsed["objects"], mult)
	# andares de cima
	var up = parsed.get("upper", [])
	if typeof(up) != TYPE_ARRAY:
		up = []
	up = up.slice(0, MAX_LEVEL)
	var packs: Array = [] # [andar, dados]
	for i in up.size():
		if typeof(up[i]) == TYPE_DICTIONARY:
			packs.append([i + 1, up[i]])
	if typeof(parsed.get("basement", null)) == TYPE_DICTIONARY and not parsed["basement"].is_empty():
		packs.append([-1, parsed["basement"]])
	for pk in packs:
		var u: Dictionary = pk[1]
		var ufl := _fit(u.get("floors", []), sc, sr, cols, rows, "")
		for y in rows:
			for x in cols:
				if ufl[y][x] != "" and not Catalog.FLOORS.has(ufl[y][x]):
					ufl[y][x] = ""
		_stash[pk[0]] = {"floors": ufl, "hwalls": _fit(u.get("hwalls", []), sc, sr + 1, cols, rows + 1, ""),
			"vwalls": _fit(u.get("vwalls", []), sc + 1, sr, cols + 1, rows, ""),
			"objects": _parse_objects(u.get("objects", []), mult), "paint": _parse_paint(u.get("paint", {})),
			"paint_low": _parse_paint(u.get("paint_low", {})), "trims": _parse_trims(u.get("trims", {})), "plat": _parse_plat(u.get("plat", {})), "ceils": _parse_ceils(u.get("ceils", {})),
			"wheights": _parse_heights(u.get("wheights", {})), "woffsets": _parse_woffsets(u.get("woffsets", {})),
			"dwalls": _fit(u.get("dwalls", []), sc, sr, cols, rows, ""), "awalls": _fit(u.get("awalls", []), sc, sr, cols, rows, ""),
			"tfloors": _parse_tfloors(u.get("tfloors", {}))}
	for lv in _stash:
		_drop_unknown_walls([_stash[lv]["hwalls"], _stash[lv]["vwalls"], _stash[lv]["dwalls"], _stash[lv]["awalls"]])
	roofs = []
	var rf = parsed.get("roofs", [])
	if typeof(rf) == TYPE_ARRAY:
		for r in rf:
			if typeof(r) == TYPE_DICTIONARY and Catalog.ROOF_STYLES.has(str(r.get("style", ""))) \
					and _is_num(r.get("x")) and _is_num(r.get("y")) and _is_num(r.get("w")) and _is_num(r.get("h")):
				var rr := Rect2i(int(r["x"]), int(r["y"]), int(r["w"]), int(r["h"])).intersection(Rect2i(0, 0, cols, rows))
				if rr.has_area():
					roofs.append(make_roof(rr, clampi(int(_num(r.get("level"))), MIN_LEVEL, MAX_LEVEL), str(r["style"]), str(r.get("color", "")), r))
	use_level(clampi(int(_num(parsed.get("active"))), MIN_EDIT, MAX_LEVEL))
	if size_changed:
		resized.emit()
	changed.emit()
	return true


## Tira paredes de um tipo que não existe (versões antigas podiam criar uma sem querer).
static func _drop_unknown_walls(grids: Array) -> void:
	for grid in grids:
		for row in grid:
			for x in row.size():
				if row[x] != "" and not Catalog.WALLS.has(Catalog.wall_base(row[x])):
					row[x] = ""


## Alturas das paredes de um save ("x,y,z" -> 0 baixa / 2 alta; média não é guardada).
static func _parse_heights(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		var i := clampi(int(_num(src[k], 1.0)), 0, WALL_HEIGHTS.size() - 1)
		if String(k).split(",").size() == 3 and i != 1:
			out[String(k)] = i
	return out


func _parse_plat(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		var p := String(k).split(",")
		var h := clampf(snappedf(_num(src[k]), PLAT_STEP), 0.0, PLAT_MAX)
		if p.size() == 2 and h > 0.001 and in_bounds(Vector2i(int(p[0]), int(p[1]))):
			out[String(k)] = h
	return out


func _parse_ceils(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		var p := String(k).split(",")
		var ids := str(src[k]).split("|")
		if p.size() == 2 and ids.size() in [1, 4] and in_bounds(Vector2i(int(p[0]), int(p[1]))) \
				and Array(ids).all(func(id): return Catalog.CEILINGS.has(id)):
			out[_ck(Vector2i(int(p[0]), int(p[1])))] = str(src[k])
	return out


static func _parse_trims(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		if typeof(src[k]) != TYPE_DICTIONARY:
			continue
		var t := {}
		for name in src[k]:
			if String(name) in Catalog.TRIMS:
				t[String(name)] = String(src[k][name])
		if not t.is_empty():
			out[String(k)] = t
	return out


static func _parse_woffsets(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		var off := clamp_woff(_num(src[k]))
		if String(k).split(",").size() == 3 and absf(off) > 0.001:
			out[String(k)] = off
	return out


## Pisos em triângulo de um save (descarta piso que não existe mais ou célula fora do terreno).
func _parse_tfloors(src: Variant) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in src:
		var p := String(k).split(",")
		var v = src[k]
		if p.size() != 2 or typeof(v) != TYPE_ARRAY or v.size() != 4:
			continue
		var c := Vector2i(int(p[0]), int(p[1]))
		if not in_bounds(c):
			continue
		var list: Array = []
		for id in v:
			list.append(String(id) if Catalog.FLOORS.has(String(id)) else "")
		out[_ck(c)] = list
	return out


## Copia a grade `src` (sw x sh) para uma nova (w x h), cortando ou completando com `fill`.
func _fit(src: Variant, sw: int, sh: int, w: int, h: int, fill: String) -> Array:
	var out := _empty_grid(w, h)
	for row in out:
		row.fill(fill)
	if typeof(src) != TYPE_ARRAY:
		return out
	for y in mini(mini(sh, h), src.size()):
		var row = src[y]
		if typeof(row) != TYPE_ARRAY:
			continue
		for x in mini(mini(sw, w), row.size()):
			if typeof(row[x]) == TYPE_STRING:
				out[y][x] = row[x]
	return out
