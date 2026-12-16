extends Node2D
## Controlador: liga dados, visual, interface e entrada do jogador.

var data: BuildData
var view := ToolPreview.new() # estado do cursor/prévias (o View3D desenha)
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
var confirm: ConfirmBox   # perguntas ("salvar antes de sair?")
var _saved_content := ""  # a casa como estava ao abrir/salvar (ver _unsaved)
var _autosaved_at := 0    # _changes do último salvamento automático
var _after_save := Callable() # o que fazer quando a janela de salvar terminar (sair, abrir outra...)
const AUTOSAVE_SECONDS := 30.0
var current_name := ""    # nome da casa aberta (sugestão ao salvar)
var _in_start := false
var roofs_on := true      # telhados à mostra (T); o menu inicial mostra sempre e depois volta a isto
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
# Demolir: cada traçado só apaga o mesmo tipo da primeira coisa apagada
# ("wall" = item de parede, "edge" = parede, "surface", "floor" = móvel, "tile" = piso)
var erase_lock := ""
var warned := false # há uma mensagem de regra na barra de status
var held_type := ""   # móvel sendo movido ("" = nenhum)
var held_rot := 0
var held_dy := 0.0  # altura ajustada (9/0) do móvel segurado
var lift := 0.0     # altura ajustada (9/0) do móvel do catálogo que vai ser colocado
var brush := 1.5 # raio do pincel de relevo (9/0 muda)
## Força do pincel de relevo (Alt+9/0): quanto sobe/desce por segundo no meio do pincel.
const BRUSH_RATES := [0.25, 0.5, 1.0, 1.8, 3.0]
const BRUSH_NAMES := ["muito suave", "suave", "média", "forte", "muito forte"]
var brush_force := 2
var flatten_target := 0.0 # Nivelar: altura onde o traço começou (botão direito: altura da casa)
var _terrain_tick := 0.0  # som e status do pincel não precisam ser a cada quadro
var paint_part := "full" # pintura: "full" parede inteira, "top" metade de cima, "bottom" metade de baixo
var held_orig := {}    # posição/rotação originais, para voltar se a nova for inválida
var held_children: Array = [] # itens que estavam em cima do móvel sendo movido (vão junto)
var held_copy := false # Ctrl+arrastar com Mover: leva uma cópia e o original fica
var last_pos := Vector2.ZERO # última posição do mouse (em células) durante o traço
var sfx: Sfx                  # sons (criado depois da barra, para o 1º item não "clicar" ao abrir)
var _changes := 0             # quantas vezes os dados mudaram (para saber se uma ação fez algo)


func _ready() -> void:
	data = BuildData.new(40, 28)
	_demo_house()
	HouseFiles.keep_leftover()
	get_tree().auto_accept_quit = false # fechar a janela passa por _notification, que pergunta antes
	var auto := Timer.new()
	auto.wait_time = AUTOSAVE_SECONDS
	auto.autostart = true
	auto.timeout.connect(_autosave)
	add_child(auto)

	traffic = Traffic.new() # carros e pedestres passando na rua
	traffic.setup(data.cols, data.rows)
	add_child(traffic)
	data.changed.connect(func(): _changes += 1)
	data.changed.connect(func(): if view3d != null: view3d.mark_dirty())
	data.changed.connect(func(): if palette != null and view3d != null: palette.show_level(data.level, view3d.show_roofs))
	data.items_dropped.connect(_on_items_dropped)
	data.refused.connect(func(why: String):
		palette.set_status(why)
		warned = true
		_play("bad"))
	data.resized.connect(_on_lot_resized)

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
	palette.walls_cycled.connect(_cycle_walls)
	sfx = Sfx.new()
	add_child(sfx)
	palette.sound_toggled.connect(_set_muted)
	palette.wall_height_cycled.connect(_cycle_wall_height)
	palette.paint_part_changed.connect(func(p: String):
		paint_part = p
		_update_status())
	palette.roof_option.connect(_on_roof_option)
	palette.show_wall_height(data.build_h)
	palette.show_sound(not sfx.muted)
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
	palette.show_walls(view3d.wall_mode)
	palette.set_3d_mode(true)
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
	save_menu.save_requested.connect(_on_save_requested)
	save_menu.load_requested.connect(func(path: String): _guard(_load_from.bind(path)))
	save_menu.closed.connect(func(): _after_save = Callable())
	confirm = ConfirmBox.new()
	confirm.theme = palette.theme
	menus.add_child(confirm)
	_mark_saved()
	_show_start(false)


# ---------- Entrada ----------

func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event.keycode == KEY_SHIFT or event.keycode == KEY_ALT):
		_refresh_cursor()
	# garante que o traço termina mesmo se o mouse soltar sobre o painel
	if event is InputEventMouseButton and not event.pressed and painting:
		_end_stroke()


func _unhandled_input(event: InputEvent) -> void:
	if _in_start or save_menu.visible or confirm.visible:
		return # menu aberto: o jogo atrás não recebe nada
	# botão do meio/roda (ou Alt+esquerdo, ou esquerdo sem ferramenta) mexem na câmera;
	# o resto segue para as ferramentas
	if view3d.handle_camera_input(event, tool_kind == "none", not _placing_object() and not wall_active):
		return
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus() # clicou no terreno: a busca solta o teclado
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
			if tool_kind == "terrain" and data.level == 0 and data.in_bounds(Vector2i(floori(last_pos.x), floori(last_pos.y))):
				flatten_target = data.base_h if erasing else data.terrain_at(last_pos)
				if tool_id == "base" and not erasing: # Altura da casa: clique no terreno = casa nessa altura
					data.set_base_h(data.terrain_at(last_pos))
					_play("wall")
					_update_status()
			if tool_kind == "move" and not erasing:
				_move_begin(last_pos)
			elif tool_kind == "wall" or tool_kind == "room":
				_wall_begin(last_pos)
			elif _room_fill_tool():
				_room_fill(_mouse_cellf(), erasing)
				return
			elif tool_kind == "roof" and erasing: # botão direito: tira o telhado daqui
				var ri := _roof_under()
				if ri >= 0:
					data.remove_roof(ri)
					_play("erase")
				return
			elif tool_kind == "roof" and _roof_pull_begin():
				return
			elif _rect_tool() and (not erasing or tool_kind in ["erase", "floor", "found", "plat", "lake"]):
				_rect_begin(Vector2i(floori(last_pos.x), floori(last_pos.y)))
			_apply(last_pos)
	elif event is InputEventMouseMotion:
		_refresh_cursor()
		if rect_active:
			_rect_update(_mouse_cellf())
		if wall_active:
			_wall_update(_mouse_cellf())
		if painting and not roof_pull.is_empty():
			_roof_pull_to()
		elif painting:
			_stroke_to(_mouse_cellf())
	elif event is InputEventKey and event.pressed and not event.echo:
		var ctrl: bool = event.ctrl_pressed or event.meta_pressed
		match event.keycode:
			KEY_R:
				# R: 45° · Alt+R: 15° (giro fino) · com Shift gira para o outro lado
				_rotate((15 if event.alt_pressed else 45) * (-1 if event.shift_pressed else 1))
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
			KEY_P, KEY_END:
				_cycle_walls()
			KEY_M:
				_set_muted(not sfx.muted)
			KEY_U:
				_cycle_wall_height()
			KEY_9, KEY_KP_9:
				_lift(-1, event.shift_pressed)
			KEY_0, KEY_KP_0:
				_lift(1, event.shift_pressed)
			KEY_H:
				palette.select_tool("move", "all")
			KEY_I:
				palette.select_tool("pick", "all")
			KEY_J:
				palette.select_tool("erase", "all")
			KEY_HOME:
				view3d.reframe()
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


## Demolir/botão direito: o objeto que o raio do mouse acerta primeiro, depois parede e piso.
## Depois da primeira coisa apagada, o resto do traçado só apaga coisas do mesmo tipo
## (assim um clique no vasinho não leva a mesa embaixo, nem a parede atrás do quadro).
func _erase(pf: Vector2) -> void:
	# o mesmo alvo que fica destacado sob o cursor; arrastando, só apaga coisas da mesma
	# camada da primeira (não come a mesa quando você queria só os itens em cima dela)
	var tg := _target(pf, true)
	if tg["obj"] >= 0:
		var layer := Catalog.mount(data.objects[tg["obj"]]["type"])
		if erase_lock == "" or erase_lock == layer:
			erase_lock = layer
			data.remove_object(tg["obj"])
		return
	if tg["edge"] != BuildData.NO_EDGE:
		if erase_lock == "" or erase_lock == "edge":
			erase_lock = "edge"
			data.set_wall_edge(tg["edge"], "")
		return
	if (erase_lock == "" or erase_lock == "tile") and data.clear_floor_at(pf):
		erase_lock = "tile"


## Destaque do que a ferramenta vai pegar: móvel (Demolir, Mover, Conta-gotas), parede
## inteira (Demolir, Conta-gotas) ou um lado da parede (Pintura).
func _update_hover_target(pf: Vector2) -> void:
	view.hover_object = -1
	view.hover_face = []
	if held_type != "" or rect_active or wall_active:
		return
	match tool_kind:
		"erase", "move", "pick":
			view.hover_color = {"erase": Color(0.95, 0.25, 0.2), "move": Color(0.25, 0.55, 1.0), "pick": Color(1.0, 0.65, 0.15)}[tool_kind]
			var tg := _target(pf, tool_kind != "move")
			view.hover_object = tg["obj"]
			if tg["obj"] < 0 and tg["edge"] != BuildData.NO_EDGE:
				view.hover_face = [tg["edge"], -1] # -1 = a parede toda
		"paint", "trim":
			if not _room_fill_tool():
				view.hover_color = Color(0.25, 0.55, 1.0)
				view.hover_face = _paint_face(pf)


## O que está sob o cursor para Demolir/Mover/Conta-gotas: {"obj": índice ou -1,
## "edge": parede ou NO_EDGE, "side": lado da parede}. É o mesmo cálculo do destaque.
## É o que o raio do mouse acerta primeiro (peça por peça dos móveis, ou a parede).
func _target(_pf: Vector2, walls: bool) -> Dictionary:
	var out := {"obj": -1, "edge": BuildData.NO_EDGE, "side": 0}
	var po := view3d._pick_object_t()
	var pw: Dictionary = view3d.pick_wall() if walls else {"edge": BuildData.NO_EDGE, "t": INF}
	if po[0] >= 0 and po[1] <= pw["t"]:
		out["obj"] = po[0]
	elif pw["edge"] != BuildData.NO_EDGE:
		out["edge"] = pw["edge"]
		out["side"] = pw["side"]
	return out


## Posição (em 1/SUB de tile) do móvel atual centralizado no ponto pf.
## Normal: passos de 1/4 de tile. Shift: tiles inteiros. Alt: livre (1/16 de tile).
func _object_pos(pf: Vector2, type: String, r: int) -> Vector2i:
	var step := _place_step()
	var half := Vector2(BuildData.object_rect(type, Vector2i.ZERO, r).size) / BuildData.SUB / 2.0
	if Catalog.OBJECTS[type].get("snap", "") == "vertex" and not Input.is_key_pressed(KEY_ALT):
		# colunas: centro no canto da grade mais próximo (onde as paredes se encontram)
		var v := Vector2(roundf(pf.x), roundf(pf.y))
		return Vector2i(((v - half) * BuildData.SUB).round())
	var tl := (pf - half) * BuildData.SUB
	return Vector2i(roundi(tl.x / step) * step, roundi(tl.y / step) * step)


## Mover: pega o móvel sob o cursor (ele sai dos dados e vira preview no cursor).
## Se for um móvel com tampo, o que está em cima dele vai junto.
func _move_begin(pf: Vector2) -> void:
	var i: int = _target(pf, false)["obj"] # o mesmo que está destacado
	if i < 0:
		return
	held_orig = data.objects[i].duplicate()
	held_dy = float(held_orig.get("dy", 0.0))
	held_type = held_orig["type"]
	held_rot = held_orig["rot"]
	held_children = []
	held_copy = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	_play("lift")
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
	_sync_free_place()
	var pl := _placement(pf, held_type, held_rot)
	var pos: Vector2i = pl[0]
	var r: int = pl[1]
	var placed := data.place_object(held_type, pos, r, int(held_orig.get("var", 0)), held_dy)
	_play("place" if placed else "bad")
	if placed:
		var c0 := _rect_center(held_type, held_orig["pos"], held_orig["rot"])
		var c1 := _rect_center(held_type, pos, r)
		var dr: int = r - int(held_orig["rot"])
		for ch in held_children:
			var nc := c1 + (_rect_center(ch["type"], ch["pos"], ch["rot"]) - c0).rotated(deg_to_rad(dr))
			var nrot := posmod(int(ch["rot"]) + dr, 360)
			var sz := Vector2(BuildData.object_rect(ch["type"], Vector2i.ZERO, nrot).size)
			data.force_place(ch["type"], Vector2i((nc * BuildData.SUB - sz / 2.0).round()), nrot, int(ch.get("var", 0)), float(ch.get("dy", 0.0)))
		held_type = ""
		held_orig = {}
		held_children = []
	else:
		var why := data.object_rule_error(held_type, pos, r, held_dy)
		if why != "":
			palette.set_status(why)
			warned = true
		_restore_held()
	_refresh_cursor()


## Devolve o móvel segurado (e o que estava em cima) para onde estava.
## Se era uma cópia (Ctrl), ela só some: o original nunca saiu do lugar.
func _restore_held() -> void:
	if not held_copy:
		data.force_place(held_type, held_orig["pos"], held_orig["rot"], int(held_orig.get("var", 0)), float(held_orig.get("dy", 0.0)))
		for ch in held_children:
			data.force_place(ch["type"], ch["pos"], ch["rot"], int(ch.get("var", 0)), float(ch.get("dy", 0.0)))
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
	var step := _place_step()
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
	_play("erase")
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
	var tg := _target(pf, true)
	var oi: int = tg["obj"]
	if oi >= 0:
		var o: Dictionary = data.objects[oi]
		rot = int(o["rot"])
		palette.select_tool("object", o["type"], int(o.get("var", 0)))
		return
	var ne := {"edge": tg["edge"], "dist": 0.0}
	var wid := data.get_wall_edge(ne["edge"])
	var face := _paint_face(pf)
	if not face.is_empty() and Catalog.wall_base(wid) == "wall" and data.get_paint(face[0], face[1]) != "":
		var pid := data.get_paint(face[0], face[1]) # parede pintada: pega a pintura
		palette.select_tool("paint", Catalog.PAINTS[pid]["family"], int(Catalog.PAINTS[pid]["variant"]))
		return
	if ne["dist"] < 0.18 and wid != "":
		palette.select_tool("wall", Catalog.wall_base(wid), int(wid.get_slice(":", 1)) if ":" in wid else 0)
		if BuildData.uses_height(wid): # conta-gotas pega a altura também
			_set_build_height(data.wall_h_index(ne["edge"]))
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


## Lado de parede sob o cursor (para pintar): [aresta, lado], ou [] se não há parede.
## É a parede que o mouse acerta, do lado que está virado para a câmera.
func _paint_face(_pf: Vector2) -> Array:
	var pw := view3d.pick_wall()
	var w3 := Catalog.wall_base(data.get_wall_edge(pw["edge"]))
	if pw["edge"] == BuildData.NO_EDGE or w3 in ["fence", "gate", "hedge"]:
		return []
	return [pw["edge"], pw["side"]]


## Piso (ou pintura) no modo Cômodo, ou Shift+clique: o espaço fechado por paredes todo.
func _room_fill_tool() -> bool:
	return tool_kind in ["floor", "paint", "trim"] and (paint_mode == "room" or Input.is_key_pressed(KEY_SHIFT))


## Cor escolhida nas amostras do acabamento (rodapé, friso, moldura).
func _trim_color() -> String:
	return Catalog.V_TRIM[clampi(tool_var, 0, Catalog.V_TRIM.size() - 1)][1]


func _room_fill(pf: Vector2, clear: bool) -> void:
	painting = false
	var c := Vector2i(floori(pf.x), floori(pf.y))
	var tris := data.room_tris(pf) # em triângulos: cômodos cortados por diagonal ficam certinhos
	if tris.is_empty():
		palette.set_status("Isso não é um cômodo fechado: feche o espaço com paredes (porta e janela também fecham).")
		warned = true
		return
	var snap := data.to_json()
	if tool_kind == "paint": # pinta todas as paredes do cômodo, só do lado de dentro
		data.set_paints(data.room_faces(c, pf), "" if clear else tool_id, paint_part)
	elif tool_kind == "trim": # acabamento em todas as paredes do cômodo
		data.set_trims(data.room_faces(c, pf), tool_id, "" if clear else _trim_color())
	else:
		data.set_floor_tris(tris, "" if clear else tool_id)
	if data.to_json() != snap:
		history.record(snap)
		_play("erase" if clear else ("paint" if tool_kind in ["paint", "trim"] else "floor"))


func _on_items_dropped(count: int) -> void:
	palette.set_status(("1 item que ficaria solto saiu junto. Ctrl+Z desfaz." if count == 1 else "%d itens que ficariam soltos saíram junto. Ctrl+Z desfaz." % count))
	warned = true


## Piso/chão em retângulo: arrasta de uma célula à outra e preenche ao soltar.
func _rect_tool() -> bool:
	return tool_kind in ["roof", "found", "plat"] or (paint_mode == "area" and tool_kind in ["floor", "ground", "erase", "lake"])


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
	var n := _changes
	_rect_commit_tool()
	if _changes != n:
		_play("erase" if tool_kind == "erase" or erasing else ("roof" if tool_kind == "roof" else ("wall" if tool_kind in ["found", "plat"] else "floor")))


# ---------- Telhado ----------

var roof_opts := {}      # estilo -> ajustes do próximo telhado {pitch, eave, tex, trim, rot}
var roof_pull := {}      # borda sendo puxada: {i, side, y, grab: folga do clique, orig: telhado antes}
var roof_click := -1     # telhado que estava sob o cursor ao apertar o botão


func _roof_opts() -> Dictionary:
	if not roof_opts.has(tool_id):
		var def: Dictionary = Catalog.ROOF_STYLES[tool_id]
		roof_opts[tool_id] = {"pitch": def["pitch"], "eave": def["eave"], "tex": "t_colonial", "trim": Catalog.ROOF_TRIMS[0][0], "rot": 0}
	return roof_opts[tool_id]


func _roof_color() -> String:
	var vs := Catalog.roof_variants(tool_id)
	return vs[clampi(tool_var, 0, vs.size() - 1)][1]


## Com a ferramenta de telhado na mão, as paredes ficam inteiras e os telhados aparecem.
func _roof_tool(on: bool) -> void:
	if view3d != null:
		view3d.roof_tool = on
		if on and not view3d.show_roofs:
			_set_roofs(true)
	palette.show_roof_panel(tool_id if on else "", _roof_opts() if on else {})


func _roof_plane() -> float:
	return data.level_top(data.level) - data.level_base(data.level)


func _roof_under() -> int:
	return view3d.pick_roof() if view3d.show_roofs else -1


## Apertou em cima da borda de um telhado: passa a puxar (Shift começa um telhado novo ali).
func _roof_pull_begin() -> bool:
	roof_click = _roof_under()
	var e := view3d.pick_roof_edge() if view3d.show_roofs and not Input.is_key_pressed(KEY_SHIFT) else {}
	if e.is_empty():
		return false
	roof_pull = e
	e["orig"] = data.roofs[e["i"]]
	var r: Rect2i = e["orig"]["rect"]
	var p := view3d.mouse_plane(e["y"])
	e["grab"] = [r.position.x, r.end.x, r.position.y, r.end.y][e["side"]] - (p.x if e["side"] < 2 else p.y)
	_refresh_cursor()
	return true


func _roof_pull_to() -> void:
	var p := view3d.mouse_plane(roof_pull["y"])
	data.pull_roof(roof_pull["i"], roof_pull["side"], roundi((p.x if roof_pull["side"] < 2 else p.y) + roof_pull["grab"]))
	_refresh_cursor()


## Painel do telhado (e teclas 9/0 e R). Com o cursor em cima de um telhado, as teclas mudam
## só ele; pelo painel, vale para o próximo.
func _on_roof_option(what: String, value: Variant, i := -1) -> void:
	_settle()
	if what == "auto":
		_roof_auto()
		return
	var o: Dictionary = data.roofs[i].duplicate() if i >= 0 else _roof_opts()
	var style: String = o["style"] if i >= 0 else tool_id
	var msg := ""
	match what:
		"pitch":
			if style == "roof_flat":
				msg = "A laje é reta: não tem inclinação."
			else:
				var stepped: float = snappedf(o["pitch"], 5.0) + 5.0 * value # os 28° das quatro águas entram no passo de 5
				o["pitch"] = clampf(stepped, Catalog.ROOF_PITCH_MIN, Catalog.ROOF_PITCH_MAX)
				msg = "Inclinação: %d°" % o["pitch"]
		"eave":
			o["eave"] = snappedf(clampf(o["eave"] + 0.1 * value, 0.0, Catalog.ROOF_EAVE_MAX), 0.1)
			msg = "Beiral: %s" % String.num(o["eave"], 1).replace(".", ",")
		"rot":
			if Catalog.ROOF_STYLES[style].get("turn", false):
				o["rot"] = posmod(o["rot"] + int(value), 4)
			else:
				msg = "Este telhado é igual dos quatro lados: não precisa girar."
		_:
			o[what] = value
	if i >= 0:
		var snap := data.to_json()
		data.set_roof(i, o)
		if data.to_json() != snap:
			history.record(snap)
	palette.show_roof_panel(tool_id, _roof_opts())
	_play("rotate")
	_refresh_cursor()
	if msg != "":
		palette.set_status(msg + (" (só este telhado)" if i >= 0 and style != "roof_flat" and what != "rot" else ""))
		warned = true


func _roof_auto() -> void:
	var inside := view3d.inside_cells()
	var snap := data.to_json()
	var n := data.auto_roofs(inside, tool_id, _roof_color(), _roof_opts())
	if n > 0:
		history.record(snap)
		_play("roof")
		palette.set_status("Casa coberta (%d %s). Ctrl+Z desfaz." % [n, "telhado" if n == 1 else "telhados que se encaixam"])
	elif inside.is_empty():
		_play("bad")
		palette.set_status("Nada para cobrir em %s: feche um cômodo com paredes primeiro." % BuildData.level_name(data.level).to_lower())
	else:
		palette.set_status("Tudo o que é fechado neste andar já tem telhado ou um andar em cima.")
	warned = true
	_refresh_cursor()


## Fantasma do telhado em traçado e bordas do que está sob o cursor.
func _roof_preview() -> void:
	view.preview_roof = {}
	view.roof_handles = []
	view.preview_lift = _roof_plane() if tool_kind == "roof" else 0.0
	if tool_kind != "roof" or _in_start:
		return
	if rect_active:
		if rect_start != rect_cur or roof_click < 0:
			view.preview_roof = BuildData.make_roof(_rect_cells(), data.level, tool_id, _roof_color(), _roof_opts())
		return
	if not view3d.show_roofs:
		return
	var e := roof_pull if not roof_pull.is_empty() else view3d.pick_roof_edge()
	var i: int = e["i"] if not e.is_empty() else _roof_under()
	if i >= 0:
		view.hover = Vector2i(-1, -1) # o destaque é o telhado, não a célula
		var es := RoofMesh.edges(data.roofs[i], data.roof_eaves(data.roofs[i]))
		for k in 4:
			view.roof_handles.append([es[k][0], es[k][1], not e.is_empty() and e["side"] == k])


func _rect_commit_tool() -> void:
	rect_active = false
	var r := _rect_cells()
	if tool_kind == "erase":
		data.clear_area(r)
		_refresh_cursor()
		return
	if tool_kind == "roof":
		if rect_start == rect_cur and roof_click >= 0 and roof_click < data.roofs.size(): # só um clique: muda o que está aqui
			var old: Dictionary = data.roofs[roof_click]
			var opts := _roof_opts().duplicate()
			opts["rot"] = old["rot"] # para girar um pronto é o R
			data.set_roof(roof_click, BuildData.make_roof(old["rect"], old["level"], tool_id, _roof_color(), opts))
		else:
			data.add_roof(r, tool_id, _roof_color(), _roof_opts())
		_refresh_cursor()
		return
	if tool_kind == "found":
		if data.level != 0:
			palette.set_status("A fundação é só no térreo.")
			warned = true
			return
		data.set_found(r, not erasing)
		_refresh_cursor()
		return
	if tool_kind == "plat":
		data.set_plat(r, 0.0 if erasing else data.build_plat)
		_refresh_cursor()
		return
	if tool_kind == "lake":
		var lc: Array = []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				lc.append(Vector2i(x, y))
		data.set_lakes(lc, not erasing)
		_refresh_cursor()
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
	elif not wall_room and minf(absf(d.x), absf(d.y)) > 0.55 * maxf(absf(d.x), absf(d.y)) and roundi((absf(d.x) + absf(d.y)) / 2.0) > 0:
		# perto de 45°: parede diagonal, uma célula por passo
		var n := roundi((absf(d.x) + absf(d.y)) / 2.0)
		var sx := 1 if d.x > 0 else -1
		var sy := 1 if d.y > 0 else -1
		for i in n:
			var cx := wall_start.x + i * sx + (0 if sx > 0 else -1)
			var cy := wall_start.y + i * sy + (0 if sy > 0 else -1)
			edges.append(Vector3i(cx, cy, 2 if sx == sy else 3))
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
	_sync_free_place() # Alt ao soltar: a parede passa pelos móveis
	wall_active = false
	var n := _changes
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
	if _changes != n:
		_play("erase" if wall_erase else "wall")
	elif refused != "":
		_play("bad")
	_refresh_cursor()


func _process(dt: float) -> void:
	if _in_start: # menu inicial: a câmera dá a volta no bairro bem devagar
		view3d.yaw += dt * 0.05
		view3d._update_cam()
		return
	if painting and tool_kind == "terrain" and not save_menu.visible and not confirm.visible:
		_terrain_step(dt)


## Pincel de relevo: enquanto o botão está apertado, sobe/desce/nivela/suaviza um pouco a
## cada quadro (parado num lugar, o morro continua crescendo). Botão direito faz o contrário.
func _terrain_step(dt: float) -> void:
	if data.level != 0 or tool_id == "base":
		return
	var p := _mouse_cellf()
	if not data.in_bounds(Vector2i(floori(p.x), floori(p.y))):
		return
	var mode := tool_id
	if erasing:
		mode = {"raise": "lower", "lower": "raise"}.get(mode, mode)
	var changed := data.terrain_brush(p, brush, mode, BRUSH_RATES[brush_force] * minf(dt, 0.05), flatten_target)
	_terrain_tick -= dt
	if changed and _terrain_tick <= 0.0:
		_terrain_tick = 0.18
		_play("floor")
		_update_status()
		_refresh_cursor()


func _mouse_cellf() -> Vector2:
	if tool_kind == "roof": # a mira é no topo das paredes, onde o telhado fica
		return view3d.mouse_plane(_roof_plane())
	# a mira depende do item: na altura da parede, no tampo dos móveis, ou no chão
	var t := held_type if held_type != "" else (tool_id if tool_kind == "object" else "")
	if t != "":
		match Catalog.mount(t):
			"wall":
				return view3d.mouse_plane(float(Catalog.OBJECTS[t]["y"]) + Models.height(t) / 2.0)
			"surface":
				return view3d.mouse_on_surfaces()
	return view3d.mouse_ground()


## Anda da última posição até a nova em passos curtos, para não pular arestas.
func _stroke_to(p: Vector2) -> void:
	var steps := maxi(1, ceili(last_pos.distance_to(p) / 0.25))
	if erasing or tool_kind == "erase":
		steps = 1 # o apagar mira pelo raio do mouse: um alvo por movimento
	for i in range(1, steps + 1):
		_apply(last_pos.lerp(p, float(i) / steps))
	last_pos = p


func _apply(pf: Vector2) -> void:
	var n := _changes
	_apply_tool(pf)
	if _changes != n:
		if (erasing and tool_kind != "terrain") or tool_kind == "erase":
			_play("erase")
		else:
			_play({"paint": "paint", "trim": "paint", "ground": "floor", "floor": "floor", "object": "place", "terrain": "floor", "lake": "paint"}.get(tool_kind, ""))


func _apply_tool(pf: Vector2) -> void:
	if tool_kind == "move" or tool_kind == "pick":
		return
	if rect_active:
		return # em área retangular o piso é aplicado ao soltar (_rect_commit)
	if wall_active:
		return # o traçado de parede/cômodo é tratado por _wall_begin / _wall_update / _wall_commit
	var c := Vector2i(floori(pf.x), floori(pf.y))
	if tool_kind == "terrain":
		if data.level != 0:
			palette.set_status("O relevo do terreno é só no térreo.")
			warned = true
			return
		pass # o pincel age por tempo enquanto o botão está apertado (_terrain_step em _process)
	elif tool_kind == "lake":
		if data.level != 0:
			palette.set_status("Lago só no térreo.")
			warned = true
			return
		data.set_lakes([c], not erasing) # botão direito tira a água (não apaga pisos/móveis)
	elif erasing or tool_kind == "erase":
		_erase(pf)
	elif tool_kind == "paint":
		var face := _paint_face(pf)
		if not face.is_empty():
			data.set_paints([face], "" if erasing else tool_id, paint_part)
	elif tool_kind == "trim":
		var face := _paint_face(pf)
		if not face.is_empty():
			data.set_trims([face], tool_id, "" if erasing else _trim_color())
	elif tool_kind == "ground":
		data.set_ground(c, tool_id)
	elif tool_kind == "floor":
		var split := data.tfloors.has(BuildData._ck(c)) or data.get_wall_edge(Vector3i(c.x, c.y, 2)) != "" or data.get_wall_edge(Vector3i(c.x, c.y, 3)) != ""
		if Input.is_key_pressed(KEY_ALT) or split:
			# Alt: só o triângulo sob o cursor; célula com diagonal: só a metade daquele lado
			data.set_floor_tris(data.tris_at_point(pf, Input.is_key_pressed(KEY_ALT)), tool_id)
		else:
			data.set_floor(c, tool_id)
	elif tool_kind == "object":
		_sync_free_place()
		var pl := _placement(pf, tool_id, rot)
		var opos: Vector2i = pl[0]
		var orot: int = pl[1]
		if not data.place_object(tool_id, opos, orot, tool_var, lift):
			var why := data.object_rule_error(tool_id, opos, orot, lift)
			if why != "":
				palette.set_status(why)
				warned = true
			if not painting or last_pos.distance_to(pf) < 0.01: # só no clique, não a cada passo do arraste
				_play("bad")


func _end_stroke() -> void:
	painting = false
	roof_pull = {}
	if rect_active:
		_rect_commit()
	if wall_active:
		_wall_commit()
	if held_type != "":
		_move_end(_mouse_cellf())
	if data.to_json() != before:
		history.record(before)


## Passo da posição dos móveis (em 1/SUB de tile): Shift = tile inteiro, Alt = 1/16, normal = 1/4.
func _place_step() -> int:
	if Input.is_key_pressed(KEY_SHIFT):
		return BuildData.SUB
	return 1 if Input.is_key_pressed(KEY_ALT) else BuildData.QUARTER


## Uma ferramenta que coloca móvel está ativa (catálogo ou Mover)?
func _placing_object() -> bool:
	return tool_kind == "object" or tool_kind == "move"


## Alt segurado = colocação livre (móveis podem se sobrepor e atravessar paredes, e a parede
## em traçado passa pelos móveis), como no The Sims.
func _sync_free_place() -> void:
	data.ignore_collisions = Input.is_key_pressed(KEY_ALT) and (_placing_object() or wall_active)


func _refresh_cursor() -> void:
	_sync_free_place()
	if tool_kind in ["terrain", "lake"] and not warned and not _in_start:
		_update_status() # mostra a altura sob o cursor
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
	view.preview_dy = held_dy if held_type != "" else lift
	view.preview_rot = pr
	if pt != "":
		var pl := _placement(_mouse_cellf(), pt, pr)
		view.preview_pos = pl[0]
		view.preview_rot = pl[1] # itens de parede viram sozinhos para fora da parede
	var mouse := _mouse_cellf()
	var wall_tool := tool_kind == "wall" or tool_kind == "room" or tool_kind == "paint"
	var mouse_pre := _mouse_cellf()
	var rtris := data.room_tris(mouse_pre) if _room_fill_tool() and not painting else {}
	room_preview = []
	var part: Array = [] # triângulos soltos (células cortadas por diagonal)
	var count := {}
	for t in rtris:
		var cc := Vector2i(t.x, t.y)
		count[cc] = int(count.get(cc, 0)) + 1
	for cc in count:
		if count[cc] == 4:
			room_preview.append(cc)
	for t in rtris:
		if count[Vector2i(t.x, t.y)] < 4:
			part.append(t)
	view.preview_cells = room_preview
	view.preview_tris = part
	if tool_kind == "floor" and paint_mode == "single" and not _room_fill_tool() and not painting:
		var hc := _mouse_cell()
		if Input.is_key_pressed(KEY_ALT) or data.tfloors.has(BuildData._ck(hc)) or data.get_wall_edge(Vector3i(hc.x, hc.y, 2)) != "" or data.get_wall_edge(Vector3i(hc.x, hc.y, 3)) != "":
			view.preview_tris = data.tris_at_point(mouse_pre, Input.is_key_pressed(KEY_ALT)).keys()
	view.preview_bad = (wall_active and wall_erase) or (rect_active and (tool_kind == "erase" or erasing))
	view.brush_radius = brush if tool_kind == "terrain" and tool_id != "base" else 0.0
	view.brush_center = mouse_pre
	_update_hover_target(mouse)
	if tool_kind == "paint":
		view.hover_edge = BuildData.NO_EDGE # a pintura destaca só o lado (hover_face)
	else:
		view.hover_edge = BuildData.nearest_edge(mouse)["edge"] if wall_tool and not wall_active else BuildData.NO_EDGE
	view.preview_edges = wall_preview if wall_active else []
	view.preview_blocked = {}
	if wall_active and not wall_erase:
		for e in wall_preview: # trechos que não vão ser construídos (móvel no caminho, por exemplo)
			if not (wall_room and data.get_wall_edge(e) != "") and data.wall_rule_error(e, tool_id) != "":
				view.preview_blocked[e] = true
	view.preview_rect = _rect_cells() if rect_active else Rect2i()
	if wall_active:
		view.hover_vertex = wall_start
	elif wall_tool:
		view.hover_vertex = Vector2i(roundi(mouse.x), roundi(mouse.y))
	else:
		view.hover_vertex = Vector2i(-1, -1)
	_roof_preview()
	view3d.update_cursor(view)


# ---------- Ferramentas e ações ----------

func _on_tool_selected(kind: String, id: String) -> void:
	_settle() # atalho no meio de um traço: o traço não pode terminar com a ferramenta nova
	_play("ui")
	lift = 0.0
	tool_kind = kind
	tool_id = id
	tool_base = id
	tool_var = 0 # a paleta manda a variação lembrada logo em seguida
	view.show_grid = kind in ["floor", "ground", "wall", "room", "roof", "found", "plat", "lake"]
	match kind:
		"floor":
			palette.set_paint_modes(["single", "area", "room"])
		"paint", "trim":
			palette.set_paint_modes(["single", "room"])
		"ground", "erase", "lake":
			palette.set_paint_modes(["single", "area"])
		_:
			palette.set_paint_modes([])
	palette.show_part_switch(kind == "paint")
	_roof_tool(kind == "roof")
	_refresh_cursor()
	_update_status()


## Amostra de cor escolhida: piso/chão vira o id da variação; móvel guarda o índice.
func _on_variant_selected(i: int) -> void:
	match tool_kind:
		"floor", "ground", "paint", "wall":
			tool_id = Catalog.surface_id(tool_base, i)
		"roof", "object", "trim":
			tool_var = i
	_refresh_cursor()


func _on_tool_deselected() -> void:
	_settle()
	_roof_tool(false)
	palette.show_part_switch(false)
	tool_kind = "none"
	tool_id = ""
	view.show_grid = false
	palette.set_paint_modes([])
	_refresh_cursor()
	_update_status()


## Cancela o que está no meio do caminho e ainda não entrou na casa: retângulo, traçado de
## parede ou móvel na mão (que volta para onde estava). Retorna se havia algo.
func _cancel_action() -> bool:
	if rect_active:
		rect_active = false
	elif wall_active:
		wall_active = false
		wall_preview = []
	elif not roof_pull.is_empty(): # solta a borda e volta ao tamanho de antes
		data.set_roof(roof_pull["i"], roof_pull["orig"])
		roof_pull = {}
	elif held_type != "":
		_restore_held()
	else:
		return false
	painting = false
	_refresh_cursor()
	return true


## Deixa a casa num estado inteiro antes de desfazer, salvar, trocar de ferramenta ou de
## andar com o botão do mouse ainda apertado: cancela o que está no meio do caminho, ou
## encerra o traço (pincel, piso...) como se o botão tivesse sido solto.
## Retorna true se cancelou algo.
func _settle() -> bool:
	if _cancel_action():
		return true
	if painting:
		_end_stroke()
	return false


## Esc: cancela a ação no meio do caminho; senão, tira a seleção da ferramenta.
func _escape() -> void:
	if _cancel_action():
		return
	palette.clear_selection()
	_on_tool_deselected()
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
		"start":
			_show_start(true)
			return
	view3d.rebuild() # desfazer/carregar/limpar pelo menu com o 3D aberto


func _rotate(step := 45) -> void:
	if tool_kind == "roof":
		_on_roof_option("rot", signi(step), _roof_under())
		return
	_play("rotate")
	if held_type != "":
		held_rot = posmod(held_rot + step, 360)
	else:
		rot = posmod(rot + step, 360)
	_refresh_cursor()
	_update_status()


func _undo() -> void:
	if _settle():
		return # Ctrl+Z com um móvel na mão ou no meio de uma parede: só cancela isso
	var prev := history.undo(data.to_json())
	if prev != "":
		data.load_json(prev)
		_play("undo")


func _redo() -> void:
	_settle()
	var nxt := history.redo(data.to_json())
	if nxt != "":
		data.load_json(nxt)
		_play("redo")


## Abre a janela de salvar (na pasta padrão), já com o nome da casa atual.
func _save() -> void:
	_settle()
	_after_save = Callable()
	save_menu.open("save", current_name if current_name != "" else "Minha casa")


## Abre a lista das casas salvas na pasta padrão.
func _load() -> void:
	_settle()
	save_menu.open("load")


## Salva a casa e uma miniatura da tela (sem a interface) com o mesmo nome.
func _save_to(path: String) -> bool:
	var content := _content()
	if not HouseFiles.write(path, data.to_json()):
		confirm.ask("Não foi possível salvar", "A casa não foi gravada em:\n%s\n\nVeja se há espaço no disco ou tente outro nome. O que você construiu continua aberto." % path, [["Entendi", "cancel"]])
		return false
	current_name = path.get_file().get_basename()
	_mark_saved(content)
	# foto: esconde a interface por um quadro e captura a tela
	palette.visible = false
	start_menu.visible = false
	var drawn := await _wait_drawn()
	var img: Image = get_viewport().get_texture().get_image() if drawn else null
	palette.visible = not _in_start
	start_menu.visible = _in_start
	if img != null and not img.is_empty():
		img.resize(SaveMenu.THUMB.x, SaveMenu.THUMB.y, Image.INTERPOLATE_BILINEAR)
		img.save_png(path.get_basename() + ".png")
	palette.set_status("Casa \"%s\" salva em: %s" % [current_name, path.get_base_dir()])
	return true


## Espera a tela ser desenhada, mas não para sempre: com a janela encoberta ou minimizada o
## sistema pode não desenhar nada, e o que vem depois de salvar (sair, por exemplo) travaria.
func _wait_drawn() -> bool:
	var drawn := [false]
	var mark := func(): drawn[0] = true
	RenderingServer.frame_post_draw.connect(mark, CONNECT_ONE_SHOT)
	for i in 30:
		await get_tree().process_frame
		if drawn[0]:
			return true
	RenderingServer.frame_post_draw.disconnect(mark)
	return false


func _on_save_requested(path: String) -> void:
	var then := _after_save
	_after_save = Callable()
	if await _save_to(path) and then.is_valid():
		then.call()


## Abre uma casa. Começa um desfazer novo: Ctrl+Z não traz a casa anterior com o nome desta.
func _load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		palette.set_status("Arquivo não encontrado: " + path)
		return false
	var bak := HouseFiles.backup_path(path)
	var from_backup := false
	if not data.load_json(FileAccess.get_file_as_string(path)):
		from_backup = FileAccess.file_exists(bak) and data.load_json(FileAccess.get_file_as_string(bak))
		if not from_backup:
			confirm.ask("Não foi possível abrir", "O arquivo desta casa está danificado:\n%s" % path, [["Entendi", "cancel"]])
			return false
	var lost := data.load_skipped
	_opened(path.get_file().get_basename())
	if lost > 0 and not from_backup:
		confirm.ask("Casa aberta, mas faltam móveis", "%d móvel(is) deste arquivo não puderam ser lidos: estão danificados ou são de um tipo que não existe mais. O resto abriu normalmente.\n\nAo salvar por cima, o arquivo de agora fica guardado como \"%s.bak\"." % [lost, current_name], [["Entendi", "cancel"]])
	elif from_backup:
		_saved_content = "" # ainda não está salva no arquivo principal
		confirm.ask("Casa recuperada da cópia anterior", "O arquivo de \"%s\" está danificado, então abri a versão salva antes dela. Confira e salve de novo." % current_name, [["Entendi", "cancel"]])
	else:
		palette.set_status("Casa \"%s\" carregada." % current_name)
	return true


## Depois de trocar a casa inteira (abrir, nova, exemplo, recuperar).
func _opened(name: String) -> void:
	history = History.new()
	current_name = name
	_mark_saved()
	view3d.rebuild()
	if _in_start:
		_leave_start()


# ---------- Não perder trabalho ----------

## A casa em texto, sem contar qual andar está aberto (olhar outro andar não é mudança).
func _content() -> String:
	var lv := data.use_level(0)
	var text := data.to_json()
	data.use_level(lv)
	return text


func _unsaved() -> bool:
	return _content() != _saved_content


func _mark_saved(content := "") -> void:
	_saved_content = content if content != "" else _content()
	_autosaved_at = _changes
	HouseFiles.clear_autosave()


## Chama `then` (que descarta a casa aberta). Se há mudanças não salvas, pergunta antes.
func _guard(then: Callable) -> void:
	if confirm.visible:
		return # já há uma pergunta na tela
	_settle()
	if not _unsaved():
		then.call()
		return
	_autosave() # se o jogo for encerrado com a pergunta aberta, dá para recuperar a casa
	var what := "A casa \"%s\" tem" % current_name if current_name != "" else "Esta casa tem"
	confirm.ask("Salvar antes de continuar?", what + " mudanças que ainda não foram salvas.",
		[["Salvar", "save"], ["Não salvar", "discard"], ["Cancelar", "cancel"]])
	match await confirm.answered:
		"discard":
			then.call()
		"save":
			if current_name == "": # ainda sem nome: a janela de salvar pergunta
				_save()
				_after_save = then
			elif await _save_to(SaveMenu.path_for(current_name)):
				then.call()


## De tempos em tempos guarda a casa não salva num arquivo à parte (se o jogo travar ou a
## luz cair, o menu inicial oferece recuperar).
func _autosave() -> void:
	if _changes == _autosaved_at or painting or held_type != "" or not _unsaved():
		return
	if HouseFiles.autosave(data.to_json(), current_name):
		_autosaved_at = _changes


func _recover() -> void:
	var r := HouseFiles.recovery()
	if r.is_empty() or not data.load_json(r["house"]):
		confirm.ask("Não foi possível recuperar", "O salvamento automático está danificado.", [["Entendi", "cancel"]])
		return
	_opened(r["name"])
	_saved_content = "" # recuperada, mas ainda não salva
	if HouseFiles.autosave(data.to_json(), current_name): # só larga a recuperação com outra cópia garantida
		HouseFiles.clear_recovery()
	palette.set_status("Casa recuperada. Use Ctrl+S para salvar.")


func _quit() -> void:
	HouseFiles.clear_autosave()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if confirm == null:
			get_tree().quit()
		else:
			_guard(_quit)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if confirm != null: # foi para outra janela: garante a casa antes
			_autosave()


# ---------- Andares e telhado ----------

## Troca o andar em edição (o 3D mostra do térreo até ele).
func _set_level(i: int) -> void:
	i = clampi(i, BuildData.MIN_LEVEL, BuildData.MAX_LEVEL)
	if i != data.level:
		_settle()
		data.set_level(i)
		palette.set_status("Editando: %s." % BuildData.level_name(i))
		warned = true
	palette.show_level(data.level, view3d.show_roofs)
	_refresh_cursor()


func _set_roofs(on: bool) -> void:
	roofs_on = on
	view3d.show_roofs = on
	view3d.mark_dirty()
	palette.show_level(data.level, on)


## Paredes do 3D: altas -> recortadas -> baixas -> altas (P ou End, como no The Sims).
func _cycle_walls() -> void:
	_play("ui")
	var m := (view3d.wall_mode + 1) % View3D.WALL_MODE_NAMES.size()
	view3d.set_wall_mode(m)
	palette.show_walls(m)
	palette.set_status("Paredes: %s." % View3D.WALL_MODE_NAMES[m].to_lower())
	warned = true


## Teclas 9 (desce) e 0 (sobe), como no The Sims. Shift = passo 5x maior.
## Segurando um móvel (Mover) ou com um do catálogo: ajusta a altura dele antes de soltar.
## Mover sem segurar nada: ajusta na hora o móvel (ou a janela) destacado sob o cursor.
## Ferramenta de janela: a altura das janelas que você vai colocar (e traçar por cima muda).
func _lift(dir: int, big: bool) -> void:
	if tool_kind == "roof":
		_on_roof_option("pitch", dir * (3 if big else 1), _roof_under())
		return
	var step := BuildData.LIFT_STEP * (5.0 if big else 1.0) * dir
	var shown := 0.0
	if held_type != "":
		held_dy = BuildData.clamp_lift(held_type, held_dy + step)
		shown = held_dy
	elif tool_kind == "object":
		lift = BuildData.clamp_lift(tool_id, lift + step)
		shown = lift
	if held_type != "" or tool_kind == "object": # móvel na mão ou do catálogo: só ele muda
		var t := held_type if held_type != "" else tool_id
		if Catalog.mount(t) == "wall":
			# item de parede: não passa do topo da parede que está sob o cursor
			var pl := _placement(_mouse_cellf(), t, held_rot if held_type != "" else rot)
			var lim := data.wall_lift_limit(t, pl[0], pl[1])
			if held_type != "":
				held_dy = minf(held_dy, lim)
				shown = held_dy
			else:
				lift = minf(lift, lim)
				shown = lift
	elif tool_kind == "lake":
		var c := _mouse_cell()
		var snap := data.to_json()
		if data.shift_lake_level(c, BuildData.LAKE_STEP * dir * (4.0 if big else 1.0)):
			history.record(snap)
			palette.set_status("Nível da água deste lago: %s (9 desce · 0 sobe)" % _fmt_h(data.lake_level(c)))
			_play("rotate")
		else:
			palette.set_status("Ponha o cursor em cima de um lago para mudar o nível da água com 9/0.")
		warned = true
		return
	elif tool_kind == "terrain" and tool_id == "base":
		var snap := data.to_json()
		data.set_base_h(data.base_h + BuildData.BASE_STEP * 2.0 * dir * (5.0 if big else 1.0))
		if data.to_json() != snap:
			history.record(snap)
		palette.set_status("Altura da casa: %s (9 desce · 0 sobe · Shift = passo maior)" % _fmt_h(data.base_h))
		warned = true
		_refresh_cursor()
		_play("rotate")
		return
	elif tool_kind == "terrain" and Input.is_key_pressed(KEY_ALT):
		brush_force = clampi(brush_force + dir, 0, BRUSH_RATES.size() - 1)
		palette.set_status("Força do pincel: %s (Alt+9 diminui · Alt+0 aumenta)" % BRUSH_NAMES[brush_force])
		warned = true
		_play("rotate")
		return
	elif tool_kind == "terrain":
		brush = clampf(brush + 0.5 * dir * (2.0 if big else 1.0), 0.5, 5.0)
		palette.set_status("Pincel do relevo: %s de raio (9 diminui · 0 aumenta · Alt+9/0 muda a força)" % String.num(brush, 1).replace(".", ","))
		warned = true
		_refresh_cursor()
		_play("rotate")
		return
	elif tool_kind == "plat":
		data.build_plat = clampf(snappedf(data.build_plat + (BuildData.PLAT_STEP if dir > 0 else -BuildData.PLAT_STEP) * (2.0 if big else 1.0), BuildData.PLAT_STEP), BuildData.PLAT_STEP, BuildData.PLAT_MAX)
		palette.set_status("Plataformas novas: %s de altura (9 desce · 0 sobe)" % String.num(data.build_plat, 2).replace(".", ","))
		warned = true
		_play("rotate")
		return
	elif tool_kind == "wall" and BuildData.is_window(tool_id):
		data.build_woff = BuildData.clamp_woff(data.build_woff + step)
		palette.set_status("Janelas novas: %s · traçar por cima de uma janela pronta muda a altura dela" % _fmt_lift(data.build_woff))
		warned = true
		_refresh_cursor()
		_play("rotate")
		return
	elif tool_kind == "move":
		var snap := data.to_json()
		var tg := _target(_mouse_cellf(), true)
		var changed := false
		if tg["obj"] >= 0:
			var o: Dictionary = data.objects[tg["obj"]]
			changed = data.set_object_lift(tg["obj"], float(o.get("dy", 0.0)) + step)
			shown = float(data.objects[tg["obj"]].get("dy", 0.0)) if tg["obj"] < data.objects.size() else 0.0
		elif tg["edge"] != BuildData.NO_EDGE and BuildData.is_window(data.get_wall_edge(tg["edge"])):
			changed = data.set_window_offset(tg["edge"], data.window_offset(tg["edge"]) + step)
			shown = data.window_offset(tg["edge"])
		else:
			palette.set_status("Passe o mouse num móvel ou janela e use 9 (desce) e 0 (sobe).")
			warned = true
			return
		if changed:
			history.record(snap)
		else:
			palette.set_status("Não dá para subir/descer mais (ou bateria em outro móvel).")
			warned = true
			_play("bad")
			return
	else:
		palette.set_status("9 e 0 sobem e descem móveis, quadros e janelas (com o Mover, o catálogo ou a ferramenta de janela).")
		warned = true
		return
	palette.set_status("Altura: %s  (9 desce · 0 sobe · Shift = passo maior)" % _fmt_lift(shown))
	warned = true
	_play("rotate")
	_refresh_cursor()


static func _fmt_lift(v: float) -> String:
	if absf(v) < 0.001:
		return "normal"
	return ("+" if v > 0 else "") + String.num(v, 2).replace(".", ",")


## Altura das paredes que você VAI construir: baixas -> médias -> altas. As que já existem
## não mudam; para mudar uma, trace por cima dela com a altura nova.
func _cycle_wall_height() -> void:
	_set_build_height((data.build_h + 1) % BuildData.WALL_HEIGHTS.size())
	palette.set_status("Paredes novas: %s. Para mudar uma parede pronta, trace por cima dela." % BuildData.WALL_HEIGHT_NAMES[data.build_h].to_lower())
	warned = true
	_play("ui")


func _set_build_height(i: int) -> void:
	data.build_h = i
	palette.show_wall_height(i)
	_refresh_cursor()


# ---------- Sons ----------

func _play(name: String) -> void:
	if sfx != null and name != "":
		sfx.play(name)


func _set_muted(on: bool) -> void:
	sfx.set_muted(on)
	palette.show_sound(not on)
	palette.set_status("Som desligado." if on else "Som ligado.")
	warned = true
	_play("ui")


# ---------- Menu inicial ----------

## Mostra o menu inicial com o bairro girando em 3D atrás. from_game = aberto pelo menu ☰
## (aí aparece o "Voltar para a construção", sem perder nada).
func _show_start(from_game: bool) -> void:
	_settle()
	_in_start = true
	palette.visible = false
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
	view3d.show_roofs = roofs_on
	view3d.mark_dirty()
	view3d.set_active(true)
	view3d.reframe()
	_refresh_cursor()


func _on_start_choice(action: String) -> void:
	match action:
		"resume":
			_leave_start()
		"continue":
			var saves := SaveMenu.list_saves()
			if not saves.is_empty():
				_guard(_load_from.bind(saves[0]["path"]))
		"recover":
			_guard(_recover)
		"demo":
			_guard(func():
				if data.cols != 40 or data.rows != 28: # a casa de exemplo é feita para o terreno grande
					data.resize(40, 28)
				data.clear(false)
				_demo_house()
				data.changed.emit()
				_opened(""))
		"load":
			_load()
		_ when action.begins_with("new:"): # "new:30x20" = terreno vazio desse tamanho
			var wh := action.substr(4).split("x")
			_guard(func():
				data.resize(int(wh[0]), int(wh[1]))
				_opened(""))
		"quit":
			_guard(_quit)


## Terreno de outro tamanho: refaz o bairro em volta, as ruas e enquadra de novo.
func _on_lot_resized() -> void:
	traffic.reset(data.cols, data.rows)
	view3d.reset_scenery()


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
			tip = "Clique para colocar · R gira 45° (%d°) · Alt+R gira 15° · 9/0 altura · Alt = livre (passo fino, sobrepõe) · Shift = encaixa no grid · botão direito apaga" % rot
		"move":
			tip = "Arraste um móvel para mover · Ctrl+arrastar copia · R/Alt+R gira · 9/0 altura · Alt = livre (passo fino, sobrepõe) · Delete joga fora · Esc devolve"
		"pick":
			tip = "Clique em qualquer coisa para pegar igual (com a mesma cor)"
		"roof":
			tip = "Arraste para cobrir · puxe a borda para mudar o tamanho · clique num telhado aplica o estilo e a cor · 9/0 inclinação · R gira · Shift começa outro em cima da borda · botão direito tira"
		"terrain":
			if tool_id == "base":
				tip = "Clique no terreno para pôr a casa nessa altura · 9/0 sobe e desce · tudo o que está construído vai junto (casa: %s)" % _fmt_h(data.base_h)
			else:
				tip = {"raise": "Segure para subir o terreno · botão direito cava", "lower": "Segure para cavar · botão direito sobe",
					"flatten": "Segure para nivelar na altura onde clicou · botão direito nivela na altura da casa",
					"smooth": "Segure para suavizar o relevo"}.get(tool_id, "") \
					+ " · 9/0 tamanho · Alt+9/0 força (%s) · a borda do lote fica no nível da rua" % BRUSH_NAMES[brush_force]
		"lake":
			tip = "Pinte o lago (o fundo é cavado sozinho) · 9/0 em cima do lago muda o nível da água · botão direito tira a água · cavar ao lado alaga"
		"found":
			tip = "Arraste um retângulo para elevar a casa (só no térreo) · portas na borda ganham degraus · botão direito arrastando tira"
		"plat":
			tip = "Arraste um retângulo para fazer uma plataforma de %s · 9/0 muda a altura · botão direito arrastando tira" % String.num(data.build_plat, 2).replace(".", ",")
		"paint":
			tip = {"full": "Clique no lado da parede para pintar", "top": "Pintando só a metade de CIMA", "bottom": "Pintando só a metade de BAIXO"}[paint_part] + " · Shift+clique pinta o cômodo inteiro · botão direito tira"
		"trim":
			tip = "Clique no lado da parede para pôr %s · Shift+clique: o cômodo inteiro · botão direito tira" % Catalog.TRIMS.get(tool_id, "").to_lower()
		"erase":
			tip = "Clique ou arraste para demolir" if paint_mode == "single" else "Arraste um retângulo: tudo dentro dele sai"
		_:
			tip = "Escolha algo na barra de baixo · H mover · I conta-gotas · J demolir · PgUp/PgDn troca de andar · U altura das paredes novas · M som"
	if tool_kind in ["terrain", "lake"] and data.level == 0:
		var mp := _mouse_cellf()
		if data.in_bounds(Vector2i(floori(mp.x), floori(mp.y))):
			var wl := data.lake_level(Vector2i(floori(mp.x), floori(mp.y)))
			tip = "Altura aqui: %s%s · %s" % [_fmt_h(data.terrain_at(mp)), (" (água: %s)" % _fmt_h(wl)) if wl > -INF else "", tip]
	palette.set_status(tip + " · Ctrl+Z desfaz · Roda = zoom · Q/E = girar")


## Altura com sinal e vírgula: "+0,85", "-0,30".
func _fmt_h(h: float) -> String:
	return ("+" if h >= 0.0 else "") + String.num(snappedf(h, 0.01), 2).replace(".", ",")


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
