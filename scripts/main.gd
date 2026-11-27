extends Node2D
## Controlador: liga dados, visual, interface e entrada do jogador.

const CELL := 30

var data: BuildData
var view: GridView
var palette: Palette
var history := History.new()

var tool_kind := "wall"
var tool_id := "wall"
var rot := 0
var painting := false
var erasing := false
var before := ""
var view3d: View3D
var _save_dialog: FileDialog
var _load_dialog: FileDialog
var last_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS) if OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS) != "" else OS.get_environment("HOME")
var last_file := "minha_casa.json"
var mode_3d := false
# traçado de parede em linha reta (clique num canto, arraste, solte)
var wall_active := false
var wall_start := Vector2i.ZERO   # canto da grade onde o traçado começou
var wall_press := Vector2.ZERO    # onde o mouse estava ao apertar (para clique simples)
var wall_preview: Array = []      # arestas (Vector3i) que serão construídas ao soltar
# piso/chão em área retangular (botão no canto superior esquerdo)
var rect_mode := false
var rect_active := false
var rect_start := Vector2i.ZERO
var rect_cur := Vector2i.ZERO
var panning := false # arrastando o terreno com o botão do meio (2D)
var warned := false # há uma mensagem de regra na barra de status
var held_type := ""   # móvel sendo movido ("" = nenhum)
var held_rot := 0
var held_orig := {}    # posição/rotação originais, para voltar se a nova for inválida
var last_pos := Vector2.ZERO # última posição do mouse (em células) durante o traço


func _ready() -> void:
	data = BuildData.new(40, 28)
	_demo_house()

	view = GridView.new()
	view.data = data
	view.cell_size = CELL
	_fit_view()
	add_child(view)
	data.changed.connect(view.queue_redraw)

	var layer := CanvasLayer.new()
	add_child(layer)
	palette = Palette.new()
	layer.add_child(palette)
	palette.tool_selected.connect(_on_tool_selected)
	palette.tool_deselected.connect(_on_tool_deselected)
	palette.rect_mode_changed.connect(func(on): rect_mode = on)
	palette.action_pressed.connect(_on_action)
	_save_dialog = _make_dialog(FileDialog.FILE_MODE_SAVE_FILE, "Salvar casa")
	_save_dialog.file_selected.connect(_save_to)
	_load_dialog = _make_dialog(FileDialog.FILE_MODE_OPEN_FILE, "Carregar casa")
	_load_dialog.file_selected.connect(_load_from)

	var maker := IconMaker.new()
	add_child(maker)
	maker.icon_ready.connect(palette.set_icon)
	maker.generate(palette.icon_requests()) # miniaturas aparecem aos poucos

	view3d = View3D.new()
	view3d.data = data
	add_child(view3d)
	view3d.set_active(false)
	_update_status()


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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_toggle_3d()
		return
	if mode_3d:
		view3d.handle_input(event) # no 3D não há ferramentas, só câmera
		return
	# 2D: roda = zoom (em torno do mouse), botão do meio arrastando = mover o terreno
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				_zoom_view(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
			return
	if event is InputEventMouseMotion and panning:
		view.position += event.relative
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			painting = true
			erasing = event.button_index == MOUSE_BUTTON_RIGHT
			before = data.to_json()
			last_pos = _mouse_cellf()
			if tool_kind == "move" and not erasing:
				_move_begin(last_pos)
			elif tool_kind == "wall" and not erasing:
				_wall_begin(last_pos)
			elif _rect_tool() and not erasing:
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
			KEY_HOME:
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
	var p := view.get_local_mouse_position()
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## Posição (em 1/SUB de tile) do móvel atual centralizado no ponto pf.
## Normal: encaixa em tiles inteiros. Com Shift: encaixa em 1/4 de tile.
func _object_pos(pf: Vector2, type: String, r: int) -> Vector2i:
	var step := 1 if Input.is_key_pressed(KEY_SHIFT) else BuildData.SUB
	var half := Vector2(BuildData.object_rect(type, Vector2i.ZERO, r).size) / BuildData.SUB / 2.0
	var tl := (pf - half) * BuildData.SUB
	return Vector2i(roundi(tl.x / step) * step, roundi(tl.y / step) * step)


## Mover: pega o móvel sob o ponto (ele sai dos dados e vira preview no cursor).
func _move_begin(pf: Vector2) -> void:
	var i := data.object_index_at_point(pf)
	if i < 0:
		return
	held_orig = data.objects[i]
	held_type = held_orig["type"]
	held_rot = held_orig["rot"]
	data.objects.remove_at(i)
	data.changed.emit()
	_refresh_cursor()


## Solta o móvel na nova posição; se for inválida, ele volta para onde estava.
func _move_end(pf: Vector2) -> void:
	var pos := _object_pos(pf, held_type, held_rot)
	if not data.place_object(held_type, pos, held_rot):
		data.place_object(held_type, held_orig["pos"], held_orig["rot"])
	held_type = ""
	held_orig = {}
	_refresh_cursor()


## Piso/chão em retângulo: arrasta de uma célula à outra e preenche ao soltar.
func _rect_tool() -> bool:
	return rect_mode and (tool_kind == "floor" or tool_kind == "ground")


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
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if tool_kind == "floor":
				data.set_floor(Vector2i(x, y), tool_id)
			else:
				data.set_ground(Vector2i(x, y), tool_id)
	_refresh_cursor()


## Parede em linha reta: começa no canto da grade mais próximo, trava no eixo
## dominante do arraste e só constrói ao soltar o mouse.
func _wall_begin(pf: Vector2) -> void:
	wall_active = true
	wall_press = pf
	wall_start = Vector2i(roundi(pf.x), roundi(pf.y))
	wall_preview = [BuildData.nearest_edge(pf)["edge"]] # sem arrastar = só a aresta clicada
	_refresh_cursor()


func _wall_update(pf: Vector2) -> void:
	var cur := Vector2i(roundi(pf.x), roundi(pf.y))
	var d := pf - Vector2(wall_start)
	var edges: Array = []
	if absf(d.x) >= absf(d.y): # linha horizontal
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


## Enquadra o terreno inteiro entre o menu de cima e a barra de baixo.
func _fit_view() -> void:
	var area := Vector2(1280, 720 - Palette.BAR_HEIGHT - Palette.MENU_HEIGHT)
	var z := minf(area.x / (data.cols * CELL), area.y / (data.rows * CELL)) * 0.97
	view.scale = Vector2(z, z)
	view.position = Vector2((area.x - data.cols * CELL * z) / 2.0, Palette.MENU_HEIGHT + (area.y - data.rows * CELL * z) / 2.0)


## Zoom do 2D em torno do cursor (o ponto sob o mouse fica parado).
func _zoom_view(f: float) -> void:
	var mg := get_global_mouse_position()
	var lp := view.to_local(mg)
	var z := clampf(view.scale.x * f, 0.3, 4.0)
	view.scale = Vector2(z, z)
	view.position = mg - lp * z
	_refresh_cursor()


func _mouse_cellf() -> Vector2:
	return view.get_local_mouse_position() / CELL


## Anda da última posição até a nova em passos curtos, para não pular arestas.
func _stroke_to(p: Vector2) -> void:
	var steps := maxi(1, ceili(last_pos.distance_to(p) / 0.25))
	for i in range(1, steps + 1):
		_apply(last_pos.lerp(p, float(i) / steps))
	last_pos = p


func _apply(pf: Vector2) -> void:
	if tool_kind == "move":
		return
	if _rect_tool() and not erasing:
		return # em área retangular o piso é aplicado ao soltar (_rect_commit)
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if erasing or tool_kind == "erase":
		var ne := BuildData.nearest_edge(pf)
		if ne["dist"] < 0.18 and data.get_wall_edge(ne["edge"]) != "":
			data.set_wall_edge(ne["edge"], "")
		else:
			data.erase_at_point(pf)
	elif tool_kind == "wall":
		pass # o traçado é tratado por _wall_begin / _wall_update / _wall_commit
	elif tool_kind == "ground":
		data.set_ground(c, tool_id)
	elif tool_kind == "floor":
		data.set_floor(c, tool_id)
	elif tool_kind == "object":
		data.place_object(tool_id, _object_pos(pf, tool_id, rot), rot)


func _end_stroke() -> void:
	painting = false
	if rect_active:
		_rect_commit()
	if wall_active:
		_wall_commit()
	if warned:
		warned = false
		_update_status()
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
	view.preview_rot = pr
	if pt != "":
		view.preview_pos = _object_pos(_mouse_cellf(), pt, pr)
	var mouse := _mouse_cellf()
	var wall_tool := tool_kind == "wall"
	view.hover_edge = BuildData.nearest_edge(mouse)["edge"] if wall_tool and not wall_active else BuildData.NO_EDGE
	view.preview_edges = wall_preview if wall_active else []
	view.preview_rect = _rect_cells() if rect_active else Rect2i()
	if wall_active:
		view.hover_vertex = wall_start
	elif wall_tool:
		view.hover_vertex = Vector2i(roundi(mouse.x), roundi(mouse.y))
	else:
		view.hover_vertex = Vector2i(-1, -1)
	view.queue_redraw()


# ---------- Ferramentas e ações ----------

func _on_tool_selected(kind: String, id: String) -> void:
	tool_kind = kind
	tool_id = id
	palette.set_rect_option(kind == "floor" or kind == "ground")
	_refresh_cursor()
	_update_status()


func _on_tool_deselected() -> void:
	tool_kind = "none"
	tool_id = ""
	palette.set_rect_option(false)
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
		data.place_object(held_type, held_orig["pos"], held_orig["rot"])
		held_type = ""
		held_orig = {}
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


## Abre a janela para escolher pasta e nome do arquivo.
func _save() -> void:
	_save_dialog.current_dir = last_dir
	_save_dialog.current_file = last_file
	_save_dialog.popup_centered_ratio(0.7)


## Abre a janela para escolher qual arquivo carregar.
func _load() -> void:
	_load_dialog.current_dir = last_dir
	_load_dialog.popup_centered_ratio(0.7)


func _make_dialog(mode: FileDialog.FileMode, title: String) -> FileDialog:
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true # usa a janela de arquivos do sistema quando disponível
	d.title = title
	d.filters = PackedStringArray(["*.json ; Casa (.json)"])
	add_child(d)
	return d


func _save_to(path: String) -> void:
	if path.get_extension() == "":
		path += ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		palette.set_status("Não foi possível salvar em: " + path)
		return
	f.store_string(data.to_json())
	f.close()
	last_dir = path.get_base_dir()
	last_file = path.get_file()
	palette.set_status("Salvo em: " + path)


func _load_from(path: String) -> void:
	if not FileAccess.file_exists(path):
		palette.set_status("Arquivo não encontrado: " + path)
		return
	var snapshot := data.to_json()
	if data.load_json(FileAccess.get_file_as_string(path)):
		history.record(snapshot)
		last_dir = path.get_base_dir()
		last_file = path.get_file()
		palette.set_status("Carregado: " + path)
		if mode_3d:
			view3d.rebuild()
	else:
		palette.set_status("Arquivo inválido (ou de outro tamanho de terreno): " + path)


func _update_status() -> void:
	palette.set_status("Clique e arraste para pintar · Botão direito apaga · R gira · Shift = encaixe fino · Roda = zoom · Botão do meio = mover · Home = enquadrar (rotação: %d°)" % rot)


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
