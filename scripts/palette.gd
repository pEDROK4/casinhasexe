class_name Palette
extends Control
## Interface: menu em cascata no canto superior esquerdo + barra inferior com abas
## (estilo The Sims). Só emite sinais; não mexe nos dados.

signal tool_selected(kind: String, id: String)
signal tool_deselected()
signal rect_mode_changed(on: bool)
## Variação de cor escolhida nas amostras (0 = original).
signal variant_selected(index: int)
signal action_pressed(action: String)
## Hora do dia escolhida (0..24), só no 3D.
signal time_changed(hour: float)

const BAR_HEIGHT := 190
const MENU_HEIGHT := 32

## Itens do menu em cascata: [id, texto]. "-" é um separador.
const MENU_ITEMS := [
	["view3d", "Ver em 3D / voltar ao 2D (V)"], ["-", ""],
	["save", "Salvar como… (Ctrl+S)"], ["load", "Carregar… (Ctrl+O)"], ["-", ""],
	["undo", "Desfazer (Ctrl+Z)"], ["redo", "Refazer (Ctrl+Y)"], ["rotate", "Girar móvel (R)"],
	["-", ""], ["clear", "Limpar tudo"],
]

var _group := ButtonGroup.new()


func _init() -> void:
	_group.allow_unpress = true # permite ficar sem ferramenta selecionada
var _status: Label
var _rect_switch: Control # interruptor Individual | Área (só para piso/chão)
var _switch_buttons: Array = [] # [botão "Individual", botão "Área"]
var _swatch_panel: PanelContainer # amostras de cor do item escolhido (estilo The Sims)
var _swatch_row: HBoxContainer
var _last_variant := {} # "tipo:id" -> última variação escolhida
var _tool_allows_rect := false
var _in_3d := false
var _buttons := {}    # "tipo:id" -> botões (um item pode aparecer em mais de uma sub-aba)
var _requests: Array = [] # [tipo, id] únicos, para gerar as miniaturas
var _bar: Control    # barra inferior (escondida no 3D)
var _hint: Label     # dicas de câmera (só no 3D)
var _time_panel: PanelContainer # relógio: hora do dia (só no 3D)
var _time_slider: HSlider
var _time_label: Label
var _time_play: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # cliques passam para a grade
	_build_top_menu()
	_build_swatches() # antes da barra: o primeiro botão já nasce marcado
	_build_bottom_bar()
	_build_hint()
	_build_time_panel()
	set_process(false)


## Tira a seleção da ferramenta atual.
func clear_selection() -> void:
	var b := _group.get_pressed_button()
	if b != null:
		b.button_pressed = false


# Ao trocar de botão o antigo desliga antes do novo ligar; só avisa se nada ficou marcado.
func _check_deselected() -> void:
	if _group.get_pressed_button() == null:
		_swatch_panel.hide()
		tool_deselected.emit()


func _build_hint() -> void:
	_hint = Label.new()
	_hint.text = "3D · botão do meio (ou Alt+arrastar): girar · Shift+botão do meio: mover · roda: zoom · WASD: andar · Q/E: girar · V: voltar ao 2D"
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.visible = false
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint.position.y = 8


## No 3D a barra de construção continua; só aparecem as dicas de câmera no topo.
func set_3d_mode(on: bool) -> void:
	_in_3d = on
	_update_rect_visibility()
	_hint.visible = on
	_time_panel.visible = on
	set_process(on and _time_play.button_pressed)


# ---------- Hora do dia ----------

func _build_time_panel() -> void:
	_time_panel = PanelContainer.new()
	_time_panel.visible = false
	add_child(_time_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_time_panel.add_child(hb)
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 92
	hb.add_child(_time_label)
	_time_slider = HSlider.new()
	_time_slider.min_value = 0.0
	_time_slider.max_value = 24.0
	_time_slider.step = 0.0
	_time_slider.focus_mode = Control.FOCUS_NONE # setas/WASD continuam movendo a câmera
	_time_slider.custom_minimum_size = Vector2(220, 24)
	_time_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_time_slider.tooltip_text = "Hora do dia: arraste para mudar a posição do sol (à noite aparece a lua e as luzes acendem)"
	hb.add_child(_time_slider)
	_time_play = Button.new()
	_time_play.text = "▶"
	_time_play.toggle_mode = true
	_time_play.focus_mode = Control.FOCUS_NONE
	_time_play.tooltip_text = "Deixar o tempo passar (1 hora a cada 2 segundos)"
	_time_play.toggled.connect(func(on: bool):
		_time_play.text = "❚❚" if on else "▶"
		set_process(on))
	hb.add_child(_time_play)
	_time_slider.value_changed.connect(_on_time_slider)
	_time_slider.value = 13.0
	_on_time_slider(13.0)
	_time_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_time_panel.position = Vector2(1280 - 380 - 8, 34)


func _on_time_slider(v: float) -> void:
	var h := int(v) % 24
	var m := int((v - floorf(v)) * 60.0)
	var icon := "☀" if h >= 6 and h < 18 else "☾"
	_time_label.text = "%s  %02d:%02d" % [icon, h, m]
	time_changed.emit(v)


func set_time_of_day(h: float) -> void:
	_time_slider.value = h


func _process(dt: float) -> void: # tempo passando (botão ▶)
	var v := _time_slider.value + dt * 0.5
	if v >= 24.0:
		v -= 24.0
	_time_slider.set_value_no_signal(v)
	_on_time_slider(v)


# ---------- Amostras de cor (variações) ----------

func _build_swatches() -> void:
	_swatch_panel = PanelContainer.new()
	_swatch_panel.visible = false
	add_child(_swatch_panel)
	_swatch_panel.position = Vector2(8, 720 - BAR_HEIGHT - 46) # logo acima da barra de baixo
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_swatch_panel.add_child(hb)
	var lbl := Label.new()
	lbl.text = "Cores:"
	lbl.add_theme_font_size_override("font_size", 12)
	hb.add_child(lbl)
	_swatch_row = HBoxContainer.new()
	_swatch_row.add_theme_constant_override("separation", 6)
	hb.add_child(_swatch_row)


## Mostra as variações do item escolhido como bolinhas de cor; some se ele não tiver variações.
func _show_swatches(kind: String, id: String) -> void:
	var vs: Array = []
	match kind:
		"object":
			vs = Catalog.variants(id)
		"floor", "ground":
			vs = Catalog.surface_variants(kind, id)
	for c in _swatch_row.get_children():
		_swatch_row.remove_child(c)
		c.queue_free()
	if vs.size() <= 1:
		_swatch_panel.hide()
		return
	var key := kind + ":" + id
	var group := ButtonGroup.new()
	var buttons: Array = []
	for i in vs.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(28, 28)
		b.tooltip_text = vs[i][0]
		var base := Color(vs[i][1])
		b.add_theme_stylebox_override("normal", _swatch_style(base, false))
		b.add_theme_stylebox_override("hover", _swatch_style(base.lightened(0.1), false))
		b.add_theme_stylebox_override("pressed", _swatch_style(base, true))
		b.add_theme_stylebox_override("hover_pressed", _swatch_style(base, true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if vs[i][2] != "": # segunda cor (madeira, tampo...) num cantinho
			var dot := ColorRect.new()
			dot.color = Color(vs[i][2])
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.position = Vector2(15, 15)
			dot.size = Vector2(9, 9)
			b.add_child(dot)
		b.toggled.connect(func(on):
			if on:
				_last_variant[key] = i
				variant_selected.emit(i))
		_swatch_row.add_child(b)
		buttons.append(b)
	_swatch_panel.show()
	_swatch_panel.reset_size()
	buttons[clampi(_last_variant.get(key, 0), 0, buttons.size() - 1)].button_pressed = true


func _swatch_style(c: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(3 if selected else 1)
	sb.border_color = Color.WHITE if selected else Color(0, 0, 0, 0.5)
	return sb


## Itens que precisam de miniatura: lista de [tipo, id].
func icon_requests() -> Array:
	return _requests


## Coloca a miniatura em todos os botões desse item (a faixa de cor some).
func set_icon(kind: String, id: String, tex: Texture2D) -> void:
	for b: Button in _buttons.get(kind + ":" + id, []):
		b.icon = tex
		b.get_child(0).hide()


## Interruptor de dois lados: Individual (pinta célula a célula) | Área (retângulo).
func _make_switch() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.visible = false
	box.tooltip_text = "Individual: pinta célula a célula · Área: arraste de um canto ao outro"
	var group := ButtonGroup.new()
	var labels := ["Individual", "Área"]
	for i in 2:
		var b := Button.new()
		b.text = labels[i]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(86, 0)
		b.add_theme_stylebox_override("normal", _seg_style(i, false, false))
		b.add_theme_stylebox_override("hover", _seg_style(i, false, true))
		b.add_theme_stylebox_override("pressed", _seg_style(i, true, false))
		b.add_theme_stylebox_override("hover_pressed", _seg_style(i, true, true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		b.toggled.connect(func(on): if on: rect_mode_changed.emit(i == 1))
		box.add_child(b)
		_switch_buttons.append(b)
	_switch_buttons[0].button_pressed = true # começa em "Individual"
	return box


## Visual de cada metade do interruptor (cantos arredondados só nas pontas).
func _seg_style(side: int, active: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.22, 0.46, 0.93) if not hover else Color(0.3, 0.53, 0.97)
	else:
		sb.bg_color = Color(0.2, 0.22, 0.26) if not hover else Color(0.27, 0.3, 0.35)
	var r := 13
	if side == 0:
		sb.corner_radius_top_left = r
		sb.corner_radius_bottom_left = r
	else:
		sb.corner_radius_top_right = r
		sb.corner_radius_bottom_right = r
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


## O interruptor só aparece com piso/chão selecionado.
func set_rect_option(tool_allows: bool) -> void:
	_tool_allows_rect = tool_allows
	_update_rect_visibility()


func _update_rect_visibility() -> void:
	_rect_switch.visible = _tool_allows_rect


func set_status(text: String) -> void:
	_status.text = text


# ---------- Menu superior esquerdo ----------

func _build_top_menu() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	add_child(bar)
	var mb := MenuButton.new()
	mb.text = "☰  Menu"
	mb.flat = true
	var hb := HBoxContainer.new()
	bar.add_child(hb)
	hb.add_child(mb)
	hb.add_theme_constant_override("separation", 12)
	_rect_switch = _make_switch()
	hb.add_child(_rect_switch)
	var popup := mb.get_popup()
	for i in MENU_ITEMS.size():
		var it: Array = MENU_ITEMS[i]
		if it[0] == "-":
			popup.add_separator()
		else:
			popup.add_item(it[1], i)
	popup.id_pressed.connect(func(i: int): action_pressed.emit(MENU_ITEMS[i][0]))


# ---------- Barra inferior com abas ----------

func _build_bottom_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -BAR_HEIGHT
	add_child(panel)
	_bar = panel

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
	col.add_child(_status)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(tabs)

	_tab(tabs, "Estrutura", [
		["wall", "wall", "Parede", "4a4f5a"],
		["wall", "door", "Porta", "8a5a2b"],
		["wall", "window", "Janela", "8fd3ff"],
		["wall", "door_linked", "Porta conexa", "8a5a2b"],
		["wall", "window_linked", "Janela conexa", "8fd3ff"],
		["wall", "half_wall", "Meia parede", "8b909a"],
		["wall", "high_wall", "Muro alto", "33363d"],
		["wall", "fence", "Cerca", "a07a4a"],
		["wall", "gate", "Portão", "c9a46b"],
	], true)

	var grounds := [] # um botão por família; as variações ficam nas amostras de cor
	for f in Catalog.GROUND_FAMILIES:
		grounds.append(["ground", f["id"], f["name"], f["variants"][0][1]])
	_tab(tabs, "Chão", grounds)

	var floors := {}
	for f in Catalog.FLOOR_FAMILIES:
		if not floors.has(f["cat"]):
			floors[f["cat"]] = []
		floors[f["cat"]].append(["floor", f["id"], f["name"], f["variants"][0][1]])
	_nested_tab(tabs, "Pisos", Catalog.FLOOR_CATEGORIES, floors)

	var objs := {}
	for id in Catalog.OBJECTS:
		var o: Dictionary = Catalog.OBJECTS[id]
		for cat in o["cats"]:
			if not objs.has(cat):
				objs[cat] = []
			objs[cat].append(["object", id, o["name"], o["color"]])
	_nested_tab(tabs, "Móveis", Catalog.OBJECT_CATEGORIES, objs)

	_tab(tabs, "Ferramentas", [
		["move", "all", "Mover", "4f86d9"],
		["erase", "all", "Demolir", "d94f4f"],
	])


## Aba com as categorias numa lista vertical à esquerda e os itens ao lado.
## items_by_cat: {id da categoria: [itens]}.
func _nested_tab(tabs: TabContainer, title: String, categories: Array, items_by_cat: Dictionary) -> void:
	var box := HBoxContainer.new()
	box.name = title
	box.add_theme_constant_override("separation", 8)
	tabs.add_child(box)

	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(130, 0)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(list_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	list_scroll.add_child(list)

	var pages := VBoxContainer.new() # só a página da categoria escolhida fica visível
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(pages)

	var cat_group := ButtonGroup.new()
	for i in categories.size():
		var c: Array = categories[i]
		var page_before := pages.get_child_count()
		_tab(pages, c[1], items_by_cat.get(c[0], []))
		var page: Control = pages.get_child(page_before)
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.visible = i == 0
		var b := Button.new()
		b.text = c[1]
		b.toggle_mode = true
		b.button_group = cat_group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 12)
		b.custom_minimum_size = Vector2(0, 24)
		b.toggled.connect(func(on): page.visible = on)
		list.add_child(b)
		if i == 0:
			b.button_pressed = true


func _tab(tabs: Control, title: String, items: Array, select_first := false) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	scroll.add_child(row)
	for i in items.size():
		var it: Array = items[i]
		var b := Button.new()
		b.text = it[2]
		b.toggle_mode = true
		b.button_group = _group
		b.custom_minimum_size = Vector2(84, 84)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP # ícone em cima, nome embaixo
		b.add_theme_font_size_override("font_size", 12)
		var sw := ColorRect.new()
		sw.color = Color.html(it[3])
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.anchor_right = 1.0
		sw.offset_bottom = 6
		b.add_child(sw)
		var key: String = it[0] + ":" + it[1]
		if not _buttons.has(key):
			_buttons[key] = []
			_requests.append([it[0], it[1]])
		_buttons[key].append(b)
		b.toggled.connect(func(on):
			if on:
				tool_selected.emit(it[0], it[1])
				_show_swatches(it[0], it[1])
			else:
				_check_deselected.call_deferred())
		row.add_child(b)
		if select_first and i == 0:
			b.button_pressed = true
