extends Node2D
## Controlador: liga dados, visual, interface e entrada do jogador.

const CELL := 30

var data: BuildData
var view: GridView
var palette: Palette
var history := History.new()

var tool_kind := "wall"
var tool_id := "wall"
var tool_base := "wall" # id do botão escolhido (família, no caso de pisos/chão)
var tool_var := 0        # variação de cor escolhida nas amostras
var rot := 0
var painting := false
var erasing := false
var before := ""
var view3d: View3D
var traffic: Traffic
var save_menu: SaveMenu   # janela própria de salvar/carregar (pasta padrão, com miniaturas)
var start_menu: StartMenu # menu inicial (o bairro gira em 3D ao fundo)
var current_name := ""    # nome da casa aberta (sugestão ao salvar)
var _in_start := false
var mode_3d := false
# traçado de parede em linha reta (clique num canto, arraste, solte)
var wall_active := false
var wall_start := Vector2i.ZERO   # canto da grade onde o traçado começou
var wall_press := Vector2.ZERO    # onde o mouse estava ao apertar (para clique simples)
var wall_preview: Array = []      # arestas (Vector3i) que serão construídas ao soltar
var wall_room := false            # ferramenta Cômodo: o traçado é o contorno de um retângulo
var wall_erase := false           # botão direito arrastando: derruba em vez de construir
# modo do interruptor no canto superior esquerdo: "single", "area" ou "room"
var paint_mode := "single"
var room_preview: Array = []      # células do cômodo sob o cursor (piso: preencher cômodo)
var rect_active := false
var rect_start := Vector2i.ZERO
var rect_cur := Vector2i.ZERO
var panning := false # arrastando o terreno com o botão do meio (2D)
var _rot_tween: Tween # animação do giro do 2D (Q/E)
const PAN_SPEED := 700.0 # pixels por segundo ao andar com WASD no 2D
# Demolir: cada traçado só apaga o mesmo tipo da primeira coisa apagada
# ("wall" = item de parede, "edge" = parede, "surface", "floor" = móvel, "tile" = piso)
var erase_lock := ""
var warned := false # há uma mensagem de regra na barra de status
var held_type := ""   # móvel sendo movido ("" = nenhum)
var held_rot := 0
var held_orig := {}    # posição/rotação originais, para voltar se a nova for inválida
var held_children: Array = [] # itens que estavam em cima do móvel sendo movido (vão junto)
var held_copy := false # Ctrl+arrastar com Mover: leva uma cópia e o original fica
var last_pos := Vector2.ZERO # última posição do mouse (em células) durante o traço


func _ready() -> void:
	data = BuildData.new(40, 28)
	_demo_house()

	traffic = Traffic.new() # carros e pedestres passando na rua (2D e 3D)
	traffic.setup(data.cols, data.rows)
	add_child(traffic)
	view = GridView.new()
	view.data = data
	view.traffic = traffic
	view.cell_size = CELL
	_fit_view()
	add_child(view)
	data.changed.connect(view.redraw_all)
	data.changed.connect(func(): if mode_3d: view3d.mark_dirty())
	data.changed.connect(func(): if palette != null and view3d != null: palette.show_level(data.level, view3d.show_roofs))
	data.items_dropped.connect(_on_items_dropped)

	var layer := CanvasLayer.new()
	add_child(layer)
	palette = Palette.new()
	layer.add_child(palette)
	palette.tool_selected.connect(_on_tool_selected)
	palette.tool_deselected.connect(_on_tool_deselected)
	palette.variant_selected.connect(_on_variant_selected)
	palette.paint_mode_changed.connect(func(m: String):
		paint_mode = m
		_refresh_cursor()
		_update_status())
	palette.action_pressed.connect(_on_action)
	palette.level_selected.connect(_set_level)
	palette.roofs_toggled.connect(_set_roofs)
	SurfaceTex.warm_up() # texturas dos pisos do 3D, em segundo plano
	palette.time_changed.connect(func(h: float): view3d.set_time(h))

	var maker := IconMaker.new()
	add_child(maker)
	maker.icon_ready.connect(palette.set_icon)
	maker.generate(palette.icon_requests()) # miniaturas aparecem aos poucos

	view3d = View3D.new()
	view3d.data = data
	view3d.traffic = traffic
	add_child(view3d)
	view3d.set_active(false)
	_update_status()

	# menus por cima de tudo, com o mesmo visual da barra
	var menus := CanvasLayer.new()
	menus.layer = 5
	add_child(menus)
	start_menu = StartMenu.new()
	start_menu.theme = palette.theme
	menus.add_child(start_menu)
	start_menu.chosen.connect(_on_start_choice)
	save_menu = SaveMenu.new()
	save_menu.theme = palette.theme
	menus.add_child(save_menu)
	save_menu.save_requested.connect(_save_to)
	save_menu.load_requested.connect(_load_from)
	_show_start(false)


# ---------- Entrada ----------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		panning = false
	if event is InputEventKey and event.keycode == KEY_SHIFT:
		_refresh_cursor()
	# garante que o traço termina mesmo se o mouse soltar sobre o painel
	if event is InputEventMouseButton and not event.pressed and painting:
		_end_stroke()


func _unhandled_input(event: InputEvent) -> void:
	if _in_start or save_menu.visible:
		return # menu aberto: o jogo atrás não recebe nada
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_toggle_3d()
		return
	if mode_3d:
		# 3D: botão do meio/roda (ou Alt+esquerdo, ou esquerdo sem ferramenta) mexem na câmera;
		# o resto segue para as mesmas ferramentas do 2D
		if view3d.handle_camera_input(event, tool_kind == "none"):
			return
	elif _handle_2d_camera(event):
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and tool_kind == "pick":
			_pick(_mouse_cellf())
			return
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			painting = true
			erasing = event.button_index == MOUSE_BUTTON_RIGHT
			if warned: # a mensagem de regra fica até o próximo clique
				warned = false
				_update_status()
			before = data.to_json()
			erase_lock = ""
			last_pos = _mouse_cellf()
			if tool_kind == "move" and not erasing:
				_move_begin(last_pos)
			elif tool_kind == "wall" or tool_kind == "room":
				_wall_begin(last_pos)
			elif _room_fill_tool():
				_room_fill(_mouse_cell(), erasing)
				return
			elif tool_kind == "roof" and erasing: # botão direito: tira o telhado daqui
				var ri := data.roof_at(_mouse_cell(), data.level)
				if ri >= 0:
					data.remove_roof(ri)
				return
			elif _rect_tool() and (not erasing or tool_kind == "erase" or tool_kind == "floor"):
				_rect_begin(Vector2i(floori(last_pos.x), floori(last_pos.y)))
			_apply(last_pos)
	elif event is InputEventMouseMotion:
		_refresh_cursor()
		if rect_active:
			_rect_update(_mouse_cellf())
		if wall_active:
			_wall_update(_mouse_cellf())
		if painting:
			_stroke_to(_mouse_cellf())
	elif event is InputEventKey and event.pressed and not event.echo:
		var ctrl: bool = event.ctrl_pressed or event.meta_pressed
		match event.keycode:
			KEY_R:
				_rotate()
			KEY_ESCAPE:
				_escape()
			KEY_DELETE, KEY_BACKSPACE:
				_discard_held()
			KEY_PAGEUP:
				_set_level(data.level + 1)
			KEY_PAGEDOWN:
				_set_level(data.level - 1)
			KEY_T:
				_set_roofs(not view3d.show_roofs)
			KEY_H:
				palette.select_tool("move", "all")
			KEY_I:
				palette.select_tool("pick", "all")
			KEY_J:
				palette.select_tool("erase", "all")
			KEY_Q:
				_rotate_view(-1)
			KEY_E:
				_rotate_view(1)
			KEY_HOME:
				if mode_3d:
					view3d.reframe()
				else:
					_fit_view()
			KEY_Z:
				if ctrl:
					if event.shift_pressed:
						_redo()
					else:
						_undo()
			KEY_Y:
				if ctrl:
					_redo()
			KEY_S:
				if ctrl:
					_save()
			KEY_O:
				if ctrl:
					_load()


func _mouse_cell() -> Vector2i:
	var p := _mouse_cellf()
	return Vector2i(floori(p.x), floori(p.y))


## Demolir/botão direito. Ordem no 2D: item de parede, parede, item em cima de móvel,
## móvel, piso. No 3D: o objeto que o raio do mouse acerta primeiro, depois parede e piso.
## Depois da primeira coisa apagada, o resto do traçado só apaga coisas do mesmo tipo
## (assim um clique no vasinho não leva a mesa embaixo, nem a parede atrás do quadro).
func _erase(pf: Vector2) -> void:
	var order := ["pick", "edge", "tile"] if mode_3d else ["wall", "edge", "surface", "floor", "rug", "tile"]
	for k in order:
		match k:
			"pick":
				var oi := view3d.pick_object()
				if oi >= 0:
					var layer := Catalog.mount(data.objects[oi]["type"])
					if erase_lock == "" or erase_lock == layer:
						erase_lock = layer
						data.remove_object(oi)
						return
			"wall", "surface", "floor", "rug":
				if erase_lock != "" and erase_lock != k:
					continue
				var oi := data.object_index_at_point(pf, [k])
				if oi >= 0:
					erase_lock = k
					data.remove_object(oi)
					return
			"edge":
				if erase_lock != "" and erase_lock != "edge":
					continue
				var ne := BuildData.nearest_edge(pf)
				if ne["dist"] < 0.18 and data.get_wall_edge(ne["edge"]) != "":
					erase_lock = "edge"
					data.set_wall_edge(ne["edge"], "")
					return
			"tile":
				if erase_lock != "" and erase_lock != "tile":
					continue
				if data.clear_floor_at(pf):
					erase_lock = "tile"
					return


## Posição (em 1/SUB de tile) do móvel atual centralizado no ponto pf.
## Normal: encaixa em tiles inteiros. Com Shift: encaixa em 1/4 de tile.
func _object_pos(pf: Vector2, type: String, r: int) -> Vector2i:
	# móveis ficam livres (passos de 1/4 de tile); com Shift, encaixam no grid
	var step := BuildData.SUB if Input.is_key_pressed(KEY_SHIFT) else 1
	var half := Vector2(BuildData.object_rect(type, Vector2i.ZERO, r).size) / BuildData.SUB / 2.0
	var tl := (pf - half) * BuildData.SUB
	return Vector2i(roundi(tl.x / step) * step, roundi(tl.y / step) * step)


## Mover: pega o móvel sob o cursor (ele sai dos dados e vira preview no cursor).
## Se for um móvel com tampo, o que está em cima dele vai junto.
func _move_begin(pf: Vector2) -> void:
	var i := -1
	if mode_3d:
		i = view3d.pick_object()
	else: # no 2D: o que está na parede, depois o que está em cima, depois o chão
		for layer in ["wall", "surface", "floor", "rug"]:
			i = data.object_index_at_point(pf, [layer])
			if i >= 0:
				break
	if i < 0:
		return
	held_orig = data.objects[i].duplicate()
	held_type = held_orig["type"]
	held_rot = held_orig["rot"]
	held_children = []
	held_copy = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	var remove: Array = [i]
	if Catalog.mount(held_type) == "floor" and Catalog.OBJECTS[held_type].has("top"):
		for k in data.objects.size():
			var o: Dictionary = data.objects[k]
			if Catalog.mount(o["type"]) == "surface" and data.support_index(o["type"], o["pos"], o["rot"]) == i:
				held_children.append(o.duplicate())
				remove.append(k)
	if not held_copy: # na cópia o original fica onde está
		remove.sort()
		for k in range(remove.size() - 1, -1, -1):
			data.objects.remove_at(remove[k])
		data.changed.emit()
	_refresh_cursor()


## Solta o móvel na nova posição (e o que estava em cima, deslocado e girado junto).
## Se a posição for inválida, tudo volta para onde estava.
func _move_end(pf: Vector2) -> void:
	var pl := _placement(pf, held_type, held_rot)
	var pos: Vector2i = pl[0]
	var r: int = pl[1]
	if data.place_object(held_type, pos, r, int(held_orig.get("var", 0))):
		var c0 := _rect_center(held_type, held_orig["pos"], held_orig["rot"])
		var c1 := _rect_center(held_type, pos, r)
		var dr: int = r - int(held_orig["rot"])
		for ch in held_children:
			var nc := c1 + (_rect_center(ch["type"], ch["pos"], ch["rot"]) - c0).rotated(deg_to_rad(dr))
			var nrot := posmod(int(ch["rot"]) + dr, 360)
			var sz := Vector2(BuildData.object_rect(ch["type"], Vector2i.ZERO, nrot).size)
			data.force_place(ch["type"], Vector2i((nc * BuildData.SUB - sz / 2.0).round()), nrot, int(ch.get("var", 0)))
		held_type = ""
		held_orig = {}
		held_children = []
	else:
		var why := data.object_rule_error(held_type, pos, r)
		if why != "":
			palette.set_status(why)
			warned = true
		_restore_held()
	_refresh_cursor()


## Devolve o móvel segurado (e o que estava em cima) para onde estava.
## Se era uma cópia (Ctrl), ela só some: o original nunca saiu do lugar.
func _restore_held() -> void:
	if not held_copy:
		data.force_place(held_type, held_orig["pos"], held_orig["rot"], int(held_orig.get("var", 0)))
		for ch in held_children:
			data.force_place(ch["type"], ch["pos"], ch["rot"], int(ch.get("var", 0)))
	held_type = ""
	held_orig = {}
	held_children = []


## Centro (em tiles) da caixa de um móvel.
func _rect_center(type: String, pos: Vector2i, r: int) -> Vector2:
	var rect := BuildData.object_rect(type, pos, r)
	return (Vector2(rect.position) + Vector2(rect.size) / 2.0) / BuildData.SUB


## Posição e giro para colocar um móvel no ponto pf: itens de parede grudam na parede
## mais próxima (virados para fora); os demais ficam livres, centralizados no cursor.
func _placement(pf: Vector2, type: String, r: int) -> Array:
	if Catalog.mount(type) != "wall":
		return [_object_pos(pf, type, r), r]
	var e := data.nearest_wall_edge(pf, 1.0, BuildData.wall_kinds(type)) # só paredes inteiras (trepadeira: muro/cerca também)
	if e == BuildData.NO_EDGE: # sem parede por perto: mostra onde estaria (vermelho)
		e = BuildData.nearest_edge(pf)["edge"]
	var sz := Catalog.size_tiles(type) # x = largura ao longo da parede, y = profundidade
	var dq := roundi(sz.y * BuildData.SUB)
	var step := BuildData.SUB if Input.is_key_pressed(KEY_SHIFT) else 1
	if e.z == 0: # parede horizontal (linha y = e.y)
		var front := pf.y >= e.y # do lado de baixo, virado para baixo
		var x0 := roundi((pf.x - sz.x / 2.0) * BuildData.SUB / step) * step
		return [Vector2i(x0, e.y * BuildData.SUB if front else e.y * BuildData.SUB - dq), 0 if front else 180]
	var right := pf.x >= e.x # parede vertical (linha x = e.x)
	var y0 := roundi((pf.y - sz.x / 2.0) * BuildData.SUB / step) * step
	return [Vector2i(e.x * BuildData.SUB if right else e.x * BuildData.SUB - dq, y0), 270 if right else 90]


## Delete/Backspace com um móvel na mão (ferramenta Mover): joga ele fora, como no The Sims.
func _discard_held() -> void:
	if held_type == "":
		return
	if held_copy: # a cópia nunca existiu nos dados: só some
		held_type = ""
	else:
		held_type = ""
		data.changed.emit()
	held_orig = {}
	held_children = []
	_refresh_cursor()


## Conta-gotas: copia o que está sob o cursor (móvel, parede, piso ou chão), com a mesma
## cor, e já deixa a ferramenta pronta para colocar outro igual.
func _pick(pf: Vector2) -> void:
	var oi := -1
	if mode_3d:
		oi = view3d.pick_object()
	else:
		for layer in ["wall", "surface", "floor", "rug"]:
			oi = data.object_index_at_point(pf, [layer])
			if oi >= 0:
				break
	if oi >= 0:
		var o: Dictionary = data.objects[oi]
		rot = int(o["rot"])
		palette.select_tool("object", o["type"], int(o.get("var", 0)))
		return
	var ne := BuildData.nearest_edge(pf)
	var wid := data.get_wall_edge(ne["edge"])
	var face := _paint_face(pf)
	if not face.is_empty() and Catalog.wall_base(wid) == "wall" and data.get_paint(face[0], face[1]) != "":
		var pid := data.get_paint(face[0], face[1]) # parede pintada: pega a pintura
		palette.select_tool("paint", Catalog.PAINTS[pid]["family"], int(Catalog.PAINTS[pid]["variant"]))
		return
	if ne["dist"] < 0.18 and wid != "":
		palette.select_tool("wall", Catalog.wall_base(wid), int(wid.get_slice(":", 1)) if ":" in wid else 0)
		return
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if not data.in_bounds(c):
		return
	var f := data.get_floor(c)
	if f != "":
		palette.select_tool("floor", Catalog.FLOORS[f]["family"], int(Catalog.FLOORS[f]["variant"]))
	else:
		var g := data.get_ground(c)
		palette.select_tool("ground", Catalog.GROUNDS[g]["family"], int(Catalog.GROUNDS[g]["variant"]))


## Lado de parede sob o cursor (para pintar): [aresta, lado], ou [] se longe de parede.
## O lado é o mesmo em que o cursor está (em cima/embaixo da linha, ou esquerda/direita).
func _paint_face(pf: Vector2) -> Array:
	var ne := BuildData.nearest_edge(pf)
	var e: Vector3i = ne["edge"]
	var wid := Catalog.wall_base(data.get_wall_edge(e))
	if ne["dist"] > 0.45 or wid == "" or wid in ["fence", "gate", "hedge"]:
		return []
	var side := (1 if pf.y >= e.y else 0) if e.z == 0 else (1 if pf.x >= e.x else 0)
	return [e, side]


## Piso (ou pintura) no modo Cômodo, ou Shift+clique: o espaço fechado por paredes todo.
func _room_fill_tool() -> bool:
	return (tool_kind == "floor" or tool_kind == "paint") and (paint_mode == "room" or Input.is_key_pressed(KEY_SHIFT))


func _room_fill(c: Vector2i, clear: bool) -> void:
	painting = false
	var cells := data.room_cells(c)
	if cells.is_empty():
		palette.set_status("Isso não é um cômodo fechado: feche o espaço com paredes (porta e janela também fecham).")
		warned = true
		return
	var snap := data.to_json()
	if tool_kind == "paint": # pinta todas as paredes do cômodo, só do lado de dentro
		data.set_paints(data.room_faces(c), "" if clear else tool_id)
	else:
		data.set_floor_cells(cells, "" if clear else tool_id)
	if data.to_json() != snap:
		history.record(snap)


func _on_items_dropped(count: int) -> void:
	palette.set_status("%d item(ns) que estava(m) na parede ou em cima de um móvel saiu(íram) junto. Ctrl+Z desfaz." % count)
	warned = true


## Piso/chão em retângulo: arrasta de uma célula à outra e preenche ao soltar.
func _rect_tool() -> bool:
	return tool_kind == "roof" or (paint_mode == "area" and (tool_kind == "floor" or tool_kind == "ground" or tool_kind == "erase"))


func _rect_begin(c: Vector2i) -> void:
	rect_active = true
	rect_start = c
	rect_cur = c
	_refresh_cursor()


func _rect_update(pf: Vector2) -> void:
	rect_cur = Vector2i(floori(pf.x), floori(pf.y))
	_refresh_cursor()


## Células do retângulo (inclusive as duas pontas), limitado ao terreno.
func _rect_cells() -> Rect2i:
	var a := Vector2i(mini(rect_start.x, rect_cur.x), mini(rect_start.y, rect_cur.y))
	var b := Vector2i(maxi(rect_start.x, rect_cur.x), maxi(rect_start.y, rect_cur.y))
	a = Vector2i(clampi(a.x, 0, data.cols - 1), clampi(a.y, 0, data.rows - 1))
	b = Vector2i(clampi(b.x, 0, data.cols - 1), clampi(b.y, 0, data.rows - 1))
	return Rect2i(a, b - a + Vector2i.ONE)


func _rect_commit() -> void:
	rect_active = false
	var r := _rect_cells()
	if tool_kind == "erase":
		data.clear_area(r)
		_refresh_cursor()
		return
	if tool_kind == "roof":
		var vs := Catalog.roof_variants(tool_id)
		data.add_roof(r, tool_id, vs[clampi(tool_var, 0, vs.size() - 1)][1])
		_refresh_cursor()
		return
	if tool_kind == "floor" and data.level > 0 and Catalog.is_pool(tool_id):
		palette.set_status("Piscina só no térreo.")
		warned = true
		return
	var cells: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if tool_kind == "floor":
				cells.append(Vector2i(x, y))
			else:
				data.set_ground(Vector2i(x, y), tool_id)
	if not cells.is_empty():
		data.set_floor_cells(cells, "" if erasing else tool_id)
	_refresh_cursor()


## Parede em linha reta: começa no canto da grade mais próximo, trava no eixo
## dominante do arraste e só constrói ao soltar o mouse.
func _wall_begin(pf: Vector2) -> void:
	wall_active = true
	wall_room = tool_kind == "room"
	wall_erase = erasing
	wall_press = pf
	wall_start = Vector2i(roundi(pf.x), roundi(pf.y))
	wall_preview = [BuildData.nearest_edge(pf)["edge"]] # sem arrastar = só a aresta clicada
	_refresh_cursor()


func _wall_update(pf: Vector2) -> void:
	var cur := Vector2i(roundi(pf.x), roundi(pf.y))
	var d := pf - Vector2(wall_start)
	var edges: Array = []
	if wall_room and cur.x != wall_start.x and cur.y != wall_start.y: # contorno do retângulo
		var a := Vector2i(mini(wall_start.x, cur.x), mini(wall_start.y, cur.y))
		var b := Vector2i(maxi(wall_start.x, cur.x), maxi(wall_start.y, cur.y))
		for x in range(a.x, b.x):
			edges.append(Vector3i(x, a.y, 0))
			edges.append(Vector3i(x, b.y, 0))
		for y in range(a.y, b.y):
			edges.append(Vector3i(a.x, y, 1))
			edges.append(Vector3i(b.x, y, 1))
	elif absf(d.x) >= absf(d.y): # linha horizontal
		for x in range(mini(wall_start.x, cur.x), maxi(wall_start.x, cur.x)):
			edges.append(Vector3i(x, wall_start.y, 0))
	else:                      # linha vertical
		for y in range(mini(wall_start.y, cur.y), maxi(wall_start.y, cur.y)):
			edges.append(Vector3i(wall_start.x, y, 1))
	if edges.is_empty():
		edges.append(BuildData.nearest_edge(wall_press)["edge"])
	wall_preview = edges
	_refresh_cursor()


func _wall_commit() -> void:
	wall_active = false
	var refused := ""
	for e in wall_preview:
		if not data.edge_in_bounds(e):
			continue
		if wall_erase:
			data.set_wall_edge(e, "")
			continue
		if wall_room and data.get_wall_edge(e) != "":
			continue # o cômodo não passa por cima de portas e janelas que já existem
		var why := data.wall_rule_error(e, tool_id)
		if why != "":
			refused = why
		else:
			data.set_wall_edge(e, tool_id)
	wall_preview = []
	if refused != "":
		palette.set_status(refused)
		warned = true
	_refresh_cursor()


## 2D: roda = zoom (em torno do mouse), botão do meio arrastando = mover o terreno.
func _handle_2d_camera(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				_zoom_view(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			return true
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
			return true
	if event is InputEventMouseMotion and panning:
		view.position += event.relative
		return true
	return false


## Enquadra o terreno inteiro entre o menu de cima e a barra de baixo.
func _fit_view() -> void:
	if _rot_tween != null:
		_rot_tween.kill()
	view.rotation = 0.0
	var area := Vector2(1280, 720 - Palette.BAR_HEIGHT - Palette.MENU_HEIGHT)
	var z := minf(area.x / (data.cols * CELL), area.y / (data.rows * CELL)) * 0.97
	view.scale = Vector2(z, z)
	view.position = Vector2((area.x - data.cols * CELL * z) / 2.0, Palette.MENU_HEIGHT + (area.y - data.rows * CELL * z) / 2.0)


## Centro da área visível do 2D (entre o menu de cima e a barra de baixo).
func _view_center() -> Vector2:
	return Vector2(640, Palette.MENU_HEIGHT + (720 - Palette.BAR_HEIGHT - Palette.MENU_HEIGHT) / 2.0)


## Q/E: gira o 2D em 90° em volta do centro da tela, com uma animação curta.
func _rotate_view(dir: int) -> void:
	if mode_3d or (_rot_tween != null and _rot_tween.is_running()):
		return
	var pivot := _view_center()
	var start_rot := view.rotation
	var start_pos := view.position
	_rot_tween = create_tween()
	_rot_tween.tween_method(func(t: float):
		view.rotation = start_rot + t
		view.position = pivot + (start_pos - pivot).rotated(t)
		_refresh_cursor(), 0.0, dir * PI / 2.0, 0.18).set_trans(Tween.TRANS_SINE)


## WASD / setas: anda pelo mapa no 2D (o 3D tem a própria câmera).
func _process(dt: float) -> void:
	if _in_start: # menu inicial: a câmera dá a volta no bairro bem devagar
		view3d.yaw += dt * 0.05
		view3d._update_cam()
		return
	if save_menu.visible:
		return
	if mode_3d or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: # digitando um nome de arquivo, por exemplo
		return
	var d := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	if d == Vector2.ZERO:
		return
	view.position -= d.normalized() * PAN_SPEED * dt # a câmera anda; o mapa vai no sentido contrário
	_refresh_cursor()


## Zoom do 2D em torno do cursor (o ponto sob o mouse fica parado).
func _zoom_view(f: float) -> void:
	var mg := get_global_mouse_position()
	var lp := view.to_local(mg)
	var z := clampf(view.scale.x * f, 0.3, 4.0)
	view.scale = Vector2(z, z)
	view.position = mg - (lp * z).rotated(view.rotation)
	_refresh_cursor()


func _mouse_cellf() -> Vector2:
	if mode_3d:
		# no 3D a mira depende do item: na altura da parede, no tampo dos móveis, ou no chão
		var t := held_type if held_type != "" else (tool_id if tool_kind == "object" else "")
		if t != "":
			match Catalog.mount(t):
				"wall":
					return view3d.mouse_plane(float(Catalog.OBJECTS[t]["y"]) + Models.height(t) / 2.0)
				"surface":
					return view3d.mouse_on_surfaces()
		return view3d.mouse_ground()
	return view.get_local_mouse_position() / CELL


## Anda da última posição até a nova em passos curtos, para não pular arestas.
func _stroke_to(p: Vector2) -> void:
	var steps := maxi(1, ceili(last_pos.distance_to(p) / 0.25))
	if mode_3d and (erasing or tool_kind == "erase"):
		steps = 1 # no 3D o apagar mira pelo raio do mouse: um alvo por movimento
	for i in range(1, steps + 1):
		_apply(last_pos.lerp(p, float(i) / steps))
	last_pos = p


func _apply(pf: Vector2) -> void:
	if tool_kind == "move" or tool_kind == "pick":
		return
	if rect_active:
		return # em área retangular o piso é aplicado ao soltar (_rect_commit)
	if wall_active:
		return # o traçado de parede/cômodo é tratado por _wall_begin / _wall_update / _wall_commit
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if erasing or tool_kind == "erase":
		_erase(pf)
	elif tool_kind == "paint":
		var face := _paint_face(pf)
		if not face.is_empty():
			data.set_paints([face], "" if erasing else tool_id)
	elif tool_kind == "ground":
		data.set_ground(c, tool_id)
	elif tool_kind == "floor":
		if data.level > 0 and Catalog.is_pool(tool_id):
			palette.set_status("Piscina só no térreo.")
			warned = true
			return
		data.set_floor(c, tool_id)
	elif tool_kind == "object":
		var pl := _placement(pf, tool_id, rot)
		var opos: Vector2i = pl[0]
		var orot: int = pl[1]
		if not data.place_object(tool_id, opos, orot, tool_var):
			var why := data.object_rule_error(tool_id, opos, orot)
			if why != "":
				palette.set_status(why)
				warned = true


func _end_stroke() -> void:
	painting = false
	if rect_active:
		_rect_commit()
	if wall_active:
		_wall_commit()
	if held_type != "":
		_move_end(_mouse_cellf())
	if data.to_json() != before:
		history.record(before)


func _refresh_cursor() -> void:
	view.hover = _mouse_cell() if tool_kind != "none" else Vector2i(-1, -1)
	var pt := ""
	var pr := rot
	if tool_kind == "object":
		pt = tool_id
	elif held_type != "":
		pt = held_type
		pr = held_rot
	view.preview_type = pt
	view.preview_var = int(held_orig.get("var", 0)) if held_type != "" else tool_var
	view.preview_rot = pr
	if pt != "":
		var pl := _placement(_mouse_cellf(), pt, pr)
		view.preview_pos = pl[0]
		view.preview_rot = pl[1] # itens de parede viram sozinhos para fora da parede
	var mouse := _mouse_cellf()
	var wall_tool := tool_kind == "wall" or tool_kind == "room" or tool_kind == "paint"
	room_preview = data.room_cells(_mouse_cell()) if _room_fill_tool() and not painting else []
	view.preview_cells = room_preview
	view.preview_bad = (wall_active and wall_erase) or (rect_active and (tool_kind == "erase" or erasing))
	view.hover_edge = BuildData.nearest_edge(mouse)["edge"] if wall_tool and not wall_active else BuildData.NO_EDGE
	view.preview_edges = wall_preview if wall_active else []
	view.preview_rect = _rect_cells() if rect_active else Rect2i()
	if wall_active:
		view.hover_vertex = wall_start
	elif wall_tool:
		view.hover_vertex = Vector2i(roundi(mouse.x), roundi(mouse.y))
	else:
		view.hover_vertex = Vector2i(-1, -1)
	view.refresh_cursor()
	if mode_3d:
		view3d.update_cursor(view)


# ---------- Ferramentas e ações ----------

func _on_tool_selected(kind: String, id: String) -> void:
	tool_kind = kind
	tool_id = id
	tool_base = id
	tool_var = 0 # a paleta manda a variação lembrada logo em seguida
	view.show_grid = kind in ["floor", "ground", "wall", "room", "roof"]
	match kind:
		"floor":
			palette.set_paint_modes(["single", "area", "room"])
		"paint":
			palette.set_paint_modes(["single", "room"])
		"ground", "erase":
			palette.set_paint_modes(["single", "area"])
		_:
			palette.set_paint_modes([])
	_refresh_cursor()
	_update_status()


## Amostra de cor escolhida: piso/chão vira o id da variação; móvel guarda o índice.
func _on_variant_selected(i: int) -> void:
	match tool_kind:
		"floor", "ground", "paint", "wall":
			tool_id = Catalog.surface_id(tool_base, i)
		"roof":
			tool_var = i
		"object":
			tool_var = i
	_refresh_cursor()


func _on_tool_deselected() -> void:
	tool_kind = "none"
	tool_id = ""
	view.show_grid = false
	palette.set_paint_modes([])
	_refresh_cursor()
	_update_status()


## Esc: cancela o móvel que está sendo arrastado; senão, tira a seleção da ferramenta.
func _escape() -> void:
	if rect_active:
		rect_active = false
		painting = false
		_refresh_cursor()
		return
	if wall_active: # cancela o traçado de parede em andamento
		wall_active = false
		wall_preview = []
		painting = false
		_refresh_cursor()
		return
	if held_type != "":
		_restore_held()
		painting = false
	else:
		palette.clear_selection()
		_on_tool_deselected()
	_refresh_cursor()


## Alterna entre o editor 2D e a visão 3D (os dados são os mesmos).
func _toggle_3d() -> void:
	if painting:
		return
	if held_type != "": # não deixa um móvel "no ar" ao trocar de visão
		_escape()
	mode_3d = not mode_3d
	view.visible = not mode_3d
	if mode_3d:
		view3d.rebuild()
	view3d.set_active(mode_3d)
	palette.set_3d_mode(mode_3d)
	_refresh_cursor()


func _on_action(action: String) -> void:
	match action:
		"undo":
			_undo()
		"redo":
			_redo()
		"rotate":
			_rotate()
		"save":
			_save()
		"load":
			_load()
		"clear":
			history.record(data.to_json())
			data.clear()
		"view3d":
			_toggle_3d()
		"start":
			_show_start(true)
			return
	if mode_3d and action != "view3d":
		view3d.rebuild() # desfazer/carregar/limpar pelo menu com o 3D aberto


func _rotate() -> void:
	if held_type != "":
		held_rot = (held_rot + 45) % 360
	else:
		rot = (rot + 45) % 360
	_refresh_cursor()
	_update_status()


func _undo() -> void:
	var prev := history.undo(data.to_json())
	if prev != "":
		data.load_json(prev)


func _redo() -> void:
	var nxt := history.redo(data.to_json())
	if nxt != "":
		data.load_json(nxt)


## Abre a janela de salvar (na pasta padrão), já com o nome da casa atual.
func _save() -> void:
	save_menu.open("save", current_name if current_name != "" else "Minha casa")


## Abre a lista das casas salvas na pasta padrão.
func _load() -> void:
	save_menu.open("load")


## Salva a casa e uma miniatura da tela (sem a interface) com o mesmo nome.
func _save_to(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		palette.set_status("Não foi possível salvar em: " + path)
		return
	f.store_string(data.to_json())
	f.close()
	current_name = path.get_file().get_basename()
	# foto: esconde a barra por um quadro e captura a tela
	palette.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	palette.visible = not _in_start
	if img != null and not img.is_empty():
		img.resize(SaveMenu.THUMB.x, SaveMenu.THUMB.y, Image.INTERPOLATE_BILINEAR)
		img.save_png(path.get_basename() + ".png")
	palette.set_status("Casa \"%s\" salva em: %s" % [current_name, path.get_base_dir()])


func _load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		palette.set_status("Arquivo não encontrado: " + path)
		return false
	var snapshot := data.to_json()
	if data.load_json(FileAccess.get_file_as_string(path)):
		history.record(snapshot)
		current_name = path.get_file().get_basename()
		palette.set_status("Casa \"%s\" carregada." % current_name)
		if mode_3d:
			view3d.rebuild()
		if _in_start:
			_leave_start()
		return true
	palette.set_status("Arquivo inválido (ou de outro tamanho de terreno): " + path)
	return false


# ---------- Andares e telhado ----------

## Troca o andar em edição (o 3D mostra do térreo até ele; o 2D mostra o de baixo apagado).
func _set_level(i: int) -> void:
	i = clampi(i, 0, BuildData.LEVELS - 1)
	if held_type != "":
		_escape()
	if i != data.level:
		data.set_level(i)
		palette.set_status("Editando o %s." % ["térreo", "1º andar"][i])
		warned = true
	palette.show_level(data.level, view3d.show_roofs)
	_refresh_cursor()


func _set_roofs(on: bool) -> void:
	view3d.show_roofs = on
	view.show_roofs = on
	view.redraw_all()
	view3d.mark_dirty()
	palette.show_level(data.level, on)


# ---------- Menu inicial ----------

## Mostra o menu inicial com o bairro girando em 3D atrás. from_game = aberto pelo menu ☰
## (aí aparece o "Voltar para a construção", sem perder nada).
func _show_start(from_game: bool) -> void:
	if held_type != "":
		_escape()
	_in_start = true
	palette.visible = false
	view.visible = false
	view3d.rebuild()
	view3d.set_active(true)
	view3d.target = Vector3(data.cols / 2.0, 0, data.rows / 2.0)
	view3d.dist = 46.0
	view3d.pitch = deg_to_rad(28)
	view3d._update_cam()
	view3d.all_levels = true # no menu aparece a casa inteira, com telhado
	view3d.show_roofs = true
	view3d.rebuild()
	view3d.set_time(17.2) # fim de tarde: luz dourada no menu
	view3d.clear_cursor()
	start_menu.refresh(from_game)
	start_menu.visible = true


func _leave_start() -> void:
	_in_start = false
	start_menu.visible = false
	palette.visible = true
	view3d.set_time(palette._time_slider.value) # volta para a hora escolhida no relógio
	view3d.all_levels = false
	view3d.show_roofs = view.show_roofs
	view3d.mark_dirty()
	view3d.set_active(mode_3d)
	view.visible = not mode_3d
	if mode_3d:
		view3d.reframe()
	_fit_view()
	_refresh_cursor()


func _on_start_choice(action: String) -> void:
	match action:
		"resume":
			_leave_start()
		"continue":
			var saves := SaveMenu.list_saves()
			if not saves.is_empty():
				_load_from(saves[0]["path"])
		"new":
			history = History.new()
			data.clear()
			current_name = ""
			_leave_start()
		"demo":
			history = History.new()
			data.clear(false)
			_demo_house()
			data.changed.emit()
			current_name = ""
			_leave_start()
		"load":
			save_menu.open("load")
		"quit":
			get_tree().quit()


## Dica da ferramenta atual (a linha de status à direita das abas).
func _update_status() -> void:
	var tip := ""
	match tool_kind:
		"wall":
			tip = "Arraste para traçar · botão direito arrastando derruba a linha"
		"room":
			tip = "Arraste de um canto ao outro para erguer as 4 paredes · botão direito arrastando derruba"
		"floor":
			tip = {"single": "Clique e arraste para pintar · Shift+clique preenche o cômodo",
				"area": "Arraste um retângulo · botão direito arrastando tira o piso",
				"room": "Clique dentro de um cômodo para cobrir o piso dele todo · botão direito tira"}.get(paint_mode, "")
		"ground":
			tip = "Clique e arraste para pintar o chão" if paint_mode == "single" else "Arraste um retângulo de chão"
		"object":
			tip = "Clique para colocar · R gira (%d°) · Shift = encaixa no grid · botão direito apaga" % rot
		"move":
			tip = "Arraste um móvel para mover · Ctrl+arrastar copia · R gira · Delete joga fora · Esc devolve"
		"pick":
			tip = "Clique em qualquer coisa para pegar igual (com a mesma cor)"
		"roof":
			tip = "Arraste um retângulo em cima das paredes para cobrir com telhado · botão direito no telhado tira · T mostra/esconde"
		"paint":
			tip = "Clique no lado da parede para pintar · Shift+clique pinta o cômodo inteiro · botão direito tira a pintura"
		"erase":
			tip = "Clique ou arraste para demolir" if paint_mode == "single" else "Arraste um retângulo: tudo dentro dele sai"
		_:
			tip = "Escolha algo na barra de baixo · H mover · I conta-gotas · J demolir · PgUp/PgDn troca de andar"
	palette.set_status(tip + " · Ctrl+Z desfaz · Roda = zoom · Q/E = girar")


# ---------- Casa de exemplo ----------

func _demo_house() -> void:
	for y in range(3, 10):
		for x in range(4, 13):
			data.floors[y][x] = "madeira" if x < 9 else "azulejo"
	for x in range(4, 13):
		data.hwalls[3][x] = "wall"
		data.hwalls[10][x] = "wall"
	for y in range(3, 10):
		data.vwalls[y][4] = "wall"
		data.vwalls[y][13] = "wall"
		data.vwalls[y][9] = "wall"
	data.hwalls[10][5] = "door"
	data.hwalls[3][7] = "window"
	data.hwalls[3][11] = "window_linked"
	data.hwalls[3][12] = "window_linked"
	data.vwalls[7][9] = "door"
	data.place_object("sofa", Vector2i(5, 6) * BuildData.SUB, 180)
	data.place_object("tv", Vector2i(6, 4) * BuildData.SUB, 0)
	data.place_object("mesa", Vector2i(6, 8) * BuildData.SUB, 0)
	data.place_object("planta", Vector2i(5, 4) * BuildData.SUB, 0)
	data.place_object("cama", Vector2i(11, 5) * BuildData.SUB, 0)
	data.place_object("vaso", Vector2i(12, 8) * BuildData.SUB, 0)


func _exit_tree() -> void:
	SurfaceTex.finish()
