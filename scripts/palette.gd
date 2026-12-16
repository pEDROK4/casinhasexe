class_name Palette
extends Control
## Interface: menu em cascata no canto superior esquerdo + barra inferior com abas
## (estilo The Sims). Só emite sinais; não mexe nos dados.
## O visual (cores, cantos, cartões) fica todo em _make_theme().

signal tool_selected(kind: String, id: String)
signal tool_deselected()
## Modo de pintura escolhido no interruptor: "single", "area" ou "room".
signal paint_mode_changed(mode: String)
## Andar escolhido (0 = térreo) e mostrar/esconder telhados.
signal level_selected(level: int)
signal roofs_toggled(on: bool)
signal walls_cycled()
signal sound_toggled(muted: bool)
signal wall_height_cycled()
signal paint_part_changed(part: String)
## Ajuste do telhado: "pitch"/"eave" (-1 ou 1), "tex"/"trim" (id), "rot" ou "auto".
signal roof_option(what: String, value: Variant)
## Variação de cor escolhida nas amostras (0 = original).
signal variant_selected(index: int)
signal action_pressed(action: String)
## Hora do dia escolhida (0..24), só no 3D.
signal time_changed(hour: float)

const BAR_HEIGHT := 200
const MENU_HEIGHT := 32
const GAP := 10 # distância dos painéis até a borda da tela

## Itens do menu em cascata: [id, texto]. "-" é um separador.
const MENU_ITEMS := [
	["save", "Salvar como… (Ctrl+S)"], ["load", "Carregar… (Ctrl+O)"], ["-", ""],
	["undo", "Desfazer (Ctrl+Z)"], ["redo", "Refazer (Ctrl+Y)"], ["rotate", "Girar móvel (R)"],
	["-", ""], ["clear", "Limpar tudo"], ["-", ""], ["start", "Menu inicial"],
]

## Ícone de cada aba e de cada categoria: a miniatura 3D de um item que a representa
## (aparece junto com as miniaturas dos botões). "tipo:id".
const TAB_ICONS := {"Estrutura": "wall:door", "Pintura": "paint:tijolo", "Chão": "ground:grama", "Pisos": "floor:madeira",
	"Móveis": "object:poltrona", "Ferramentas": "move:all"}
const CAT_ICONS := {
	"floor/interna": "floor:taco", "floor/externa": "floor:deck",
	"sala": "object:sofa", "cozinha": "object:fogao", "quarto": "object:cama", "banheiro": "object:banheira",
	"externa": "object:arvore", "piscina": "object:boia_flamingo", "lazer": "object:fliperama",
	"jardim": "object:planta", "pets": "object:casinha_cachorro",
	"bar": "object:jukebox", "restaurante": "object:mesa_redonda", "escola": "object:carteira_escolar", "escritorio": "object:cadeira_escritorio", "garagem": "object:moto",
}

# ---------- Cores do tema ----------
const C_BG := Color(0.106, 0.133, 0.192, 0.95)   # fundo dos painéis
const C_EDGE := Color(1, 1, 1, 0.07)             # contorno fininho dos painéis
const C_CARD := Color(0.165, 0.204, 0.282)       # cartão de item
const C_CARD_HOVER := Color(0.215, 0.267, 0.365)
const C_ACCENT := Color(0.255, 0.6, 1.0)         # azul de destaque
const C_ACCENT_DARK := Color(0.16, 0.36, 0.66)
const C_TEXT := Color(0.94, 0.96, 0.99)
const C_TEXT_DIM := Color(0.62, 0.68, 0.78)

var _group := ButtonGroup.new()


func _init() -> void:
	_group.allow_unpress = true # permite ficar sem ferramenta selecionada
var _status: Label
var _rect_switch: Control # interruptor Individual | Área | Cômodo (piso, chão e demolir)
var _switch_buttons: Array = [] # um botão por modo, na ordem de PAINT_MODES
const PAINT_MODES := [["single", "▪ Individual", "Pinta/apaga célula a célula"],
	["area", "▦ Área", "Arraste de um canto ao outro"],
	["room", "▣ Cômodo", "Um clique preenche o cômodo inteiro (o espaço fechado por paredes)"]]
var _tabs: TabContainer
var _level_pick: OptionButton # andar em edição: porão, térreo, 1º, 2º, 3º
var _roof_btn: Button
var _walls_btn: Button # modo das paredes no 3D (altas / recortadas / baixas)
var _sound_btn: Button
var _height_btn: Button # altura das paredes do andar ativo
var _part_panel: PanelContainer # pintura: parede inteira / metade de cima / metade de baixo
var _muting := false # atualizando os botões por código: não reenvia o sinal
var _swatch_panel: PanelContainer # amostras de cor do item escolhido (estilo The Sims)
var _swatch_row: HBoxContainer
var _swatch_title: Label
var _last_variant := {} # "tipo:id" -> última variação escolhida
var _paint_modes: Array = [] # modos que a ferramenta atual aceita (vazio = sem interruptor)
var _in_3d := false
var _buttons := {}    # "tipo:id" -> botões (um item pode aparecer em mais de uma sub-aba)
var _requests: Array = [] # [tipo, id] únicos, para gerar as miniaturas
var _names := {}      # "tipo:id" -> nome (para o título das amostras)
var _icon_targets := {} # "tipo:id" -> botões de categoria / [abas, índice] que usam essa miniatura
var _bar: Control    # barra inferior
var _hint: Control   # dicas de câmera (só no 3D)
var _time_panel: PanelContainer # relógio: hora do dia (só no 3D)
var _time_slider: HSlider
var _time_label: Label
var _time_play: Button

# ---------- Busca no catálogo ----------
## Nomes das cores do filtro (a cor de cada variação cai numa delas, ver _color_class).
const COLOR_NAMES := ["Branco", "Cinza", "Preto", "Bege", "Marrom", "Vermelho", "Laranja", "Amarelo", "Verde", "Azul", "Roxo", "Rosa"]
const COLOR_SWATCH := ["f4f1ea", "8d939b", "2b2b2e", "e0cfa8", "7a5230", "c0392b", "e67e22", "f1c40f", "27ae60", "2e86c1", "8e44ad", "e88bb0"]
const KIND_WORDS := {"wall": "estrutura", "roof": "telhado estrutura", "paint": "pintura parede", "trim": "acabamento pintura parede", "ground": "chao terreno",
	"floor": "piso", "object": "movel", "move": "ferramenta", "pick": "ferramenta", "erase": "ferramenta", "found": "estrutura casa elevada", "plat": "estrutura desnivel",
	"terrain": "terreno relevo morro chao altura casa", "lake": "agua lago chao"}
var _items: Array = []       # tudo o que tem cartão: {kind, id, name, text, colors, cats}
var _item_keys := {}         # "tipo:id" -> true (cada item entra uma vez só)
var _icons := {}             # "tipo:id" -> miniatura pronta (para os cartões da busca)
var _search_edit: LineEdit
var _search_color: OptionButton
var _search_room: OptionButton
var _search_style: OptionButton
var _search_tab := -1        # índice da aba (escondida) com os resultados
var _search_row: HBoxContainer
var _search_cards: Array = [] # [chave, botão] dos cartões da busca (saem de _buttons ao limpar)
var _tab_before_search := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # cliques passam para a grade
	theme = _make_theme()
	_build_top_menu()
	_build_swatches() # antes da barra: o primeiro botão já nasce marcado
	_build_bottom_bar()
	_build_hint()
	_build_time_panel()
	_build_search()
	_build_part_switch()
	_build_roof_panel()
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
	var pill := PanelContainer.new()
	pill.theme_type_variation = "Pill"
	pill.visible = false
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pill)
	var lbl := Label.new()
	lbl.text = "Botão do meio (ou Alt+arrastar): girar · Shift+botão do meio: mover · roda: zoom · WASD: andar · Q/E: girar · P: paredes"
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", C_TEXT_DIM)
	pill.add_child(lbl)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.position.y = 54 # abaixo da barra de cima (menu, andares, telhado)
	_hint = pill


## No 3D a barra de construção continua; só aparecem as dicas de câmera no topo.
func set_3d_mode(on: bool) -> void:
	_in_3d = on
	_update_rect_visibility()
	_hint.visible = on
	_time_panel.visible = on
	_walls_btn.visible = on
	set_process(on and _time_play.button_pressed)


# ---------- Hora do dia ----------

func _build_time_panel() -> void:
	_time_panel = PanelContainer.new()
	_time_panel.theme_type_variation = "Pill"
	_time_panel.visible = false
	add_child(_time_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	_time_panel.add_child(hb)
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 92
	_time_label.add_theme_font_size_override("font_size", 15)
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
	_time_play.theme_type_variation = "RoundButton"
	_time_play.custom_minimum_size = Vector2(32, 32)
	_time_play.tooltip_text = "Deixar o tempo passar (1 hora a cada 2 segundos)"
	_time_play.toggled.connect(func(on: bool):
		_time_play.text = "❚❚" if on else "▶"
		set_process(on))
	hb.add_child(_time_play)
	_time_slider.value_changed.connect(_on_time_slider)
	_time_slider.value = 13.0
	_on_time_slider(13.0)
	_time_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_time_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_time_panel.position = Vector2(1280 - 400 - GAP, 6)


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
	_swatch_panel.theme_type_variation = "Pill"
	_swatch_panel.visible = false
	add_child(_swatch_panel)
	_swatch_panel.position = Vector2(GAP, 720 - BAR_HEIGHT - GAP - 52) # logo acima da barra de baixo
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	_swatch_panel.add_child(hb)
	_swatch_title = Label.new()
	_swatch_title.add_theme_font_size_override("font_size", 13)
	_swatch_title.add_theme_color_override("font_color", C_TEXT)
	hb.add_child(_swatch_title)
	var sep := VSeparator.new()
	hb.add_child(sep)
	_swatch_row = HBoxContainer.new()
	_swatch_row.add_theme_constant_override("separation", 6)
	hb.add_child(_swatch_row)


## Mostra as variações do item escolhido como bolinhas de cor; some se ele não tiver variações.
static func _variants_of(kind: String, id: String) -> Array:
	match kind:
		"object":
			return Catalog.variants(id)
		"floor", "ground", "paint":
			return Catalog.surface_variants(kind, id)
		"wall":
			return Catalog.wall_variants(id)
		"roof":
			return Catalog.roof_variants(id)
		"trim":
			return Catalog.V_TRIM
	return []


func _show_swatches(kind: String, id: String) -> void:
	var vs: Array = _variants_of(kind, id)
	for c in _swatch_row.get_children():
		_swatch_row.remove_child(c)
		c.queue_free()
	if vs.size() <= 1:
		_swatch_panel.hide()
		return
	var key := kind + ":" + id
	_swatch_title.text = str(_names.get(key, "Cores"))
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
		b.add_theme_stylebox_override("normal", _swatch_style(base, false, false))
		b.add_theme_stylebox_override("hover", _swatch_style(base.lightened(0.08), false, true))
		b.add_theme_stylebox_override("pressed", _swatch_style(base, true, false))
		b.add_theme_stylebox_override("hover_pressed", _swatch_style(base, true, true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if vs[i][2] != "": # segunda cor (madeira, tampo...) num cantinho
			var dot := Panel.new()
			var ds := StyleBoxFlat.new()
			ds.bg_color = Color(vs[i][2])
			ds.set_corner_radius_all(5)
			ds.set_border_width_all(1)
			ds.border_color = Color(0, 0, 0, 0.45)
			dot.add_theme_stylebox_override("panel", ds)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.position = Vector2(17, 17)
			dot.size = Vector2(10, 10)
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


## Bolinha de cor: a escolhida ganha um anel branco com um respiro escuro (fica visível em
## qualquer cor, até no branco).
func _swatch_style(c: Color, selected: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(14)
	sb.anti_aliasing = true
	if selected:
		sb.set_border_width_all(3)
		sb.border_color = Color.WHITE
		sb.shadow_color = Color(C_ACCENT, 0.8)
		sb.shadow_size = 4
	else:
		sb.set_border_width_all(2 if hover else 1)
		sb.border_color = Color(1, 1, 1, 0.6) if hover else Color(0, 0, 0, 0.45)
	return sb


## Itens que precisam de miniatura: lista de [tipo, id].
func icon_requests() -> Array:
	return _requests


## Coloca a miniatura em todos os botões desse item (a faixa de cor some).
func set_icon(kind: String, id: String, tex: Texture2D) -> void:
	_icons[kind + ":" + id] = tex
	for b: Button in _buttons.get(kind + ":" + id, []):
		b.icon = tex
		b.get_child(0).hide()
	for target in _icon_targets.get(kind + ":" + id, []):
		if target is Button:
			target.icon = tex
		else:
			target[0].set_tab_icon(target[1], tex)
			_fit_status.call_deferred(target[0]) # o ícone alarga a aba


func _add_icon_target(key: String, target: Variant) -> void:
	if not _icon_targets.has(key):
		_icon_targets[key] = []
	_icon_targets[key].append(target)


## Interruptor de modos: Individual (célula a célula) | Área (retângulo) | Cômodo (preenche).
func _make_switch() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.visible = false
	var group := ButtonGroup.new()
	for i in PAINT_MODES.size():
		var m: Array = PAINT_MODES[i]
		var b := Button.new()
		b.text = m[1]
		b.tooltip_text = m[2]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 0)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", C_TEXT_DIM)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		b.toggled.connect(func(on): if on: paint_mode_changed.emit(m[0]))
		box.add_child(b)
		_switch_buttons.append(b)
	_switch_buttons[0].button_pressed = true # começa em "Individual"
	return box


## Arredonda só as pontas do interruptor (os botões visíveis mudam conforme a ferramenta).
func _style_switch() -> void:
	var vis: Array = _switch_buttons.filter(func(b): return b.visible)
	for k in vis.size():
		var side := 0 if k == 0 else (1 if k == vis.size() - 1 else 2)
		var b: Button = vis[k]
		b.add_theme_stylebox_override("normal", _seg_style(side, false, false))
		b.add_theme_stylebox_override("hover", _seg_style(side, false, true))
		b.add_theme_stylebox_override("pressed", _seg_style(side, true, false))
		b.add_theme_stylebox_override("hover_pressed", _seg_style(side, true, true))


## Visual de cada metade do interruptor (cantos arredondados só nas pontas).
func _seg_style(side: int, active: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = C_ACCENT if not hover else C_ACCENT.lightened(0.1)
	else:
		sb.bg_color = C_CARD if not hover else C_CARD_HOVER
	var r := 13
	if side == 0:
		sb.corner_radius_top_left = r
		sb.corner_radius_bottom_left = r
	elif side == 1:
		sb.corner_radius_top_right = r
		sb.corner_radius_bottom_right = r
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.anti_aliasing = true
	return sb


## Mostra nos botões o andar ativo e se o telhado está visível (sem disparar sinais).
func show_level(level: int, roofs_on: bool) -> void:
	_muting = true
	_level_pick.select(clampi(level, BuildData.MIN_LEVEL, BuildData.MAX_LEVEL) - BuildData.MIN_LEVEL)
	_roof_btn.button_pressed = roofs_on
	_muting = false


## Mostra no botão a altura das paredes novas (índice de BuildData.WALL_HEIGHTS).
func show_wall_height(i: int) -> void:
	_height_btn.text = "Altura: " + BuildData.WALL_HEIGHT_NAMES[i]


## Mostra no botão se o som está ligado (sem disparar o sinal).
func show_sound(on: bool) -> void:
	_muting = true
	_sound_btn.button_pressed = on
	_sound_btn.text = "Som" if on else "Som: mudo"
	_muting = false


## Mostra no botão o modo das paredes (índice de View3D.WALL_MODE_NAMES).
func show_walls(mode: int) -> void:
	_walls_btn.text = "Paredes: " + View3D.WALL_MODE_NAMES[mode]


## Quais modos o interruptor mostra (ex.: ["single", "area"]); vazio esconde.
## Se o modo marcado não existir na ferramenta nova, volta para "Individual".
func set_paint_modes(modes: Array) -> void:
	_paint_modes = modes
	for i in PAINT_MODES.size():
		_switch_buttons[i].visible = PAINT_MODES[i][0] in modes
	_style_switch()
	var cur := -1
	for i in _switch_buttons.size():
		if _switch_buttons[i].button_pressed:
			cur = i
	if cur < 0 or not _switch_buttons[cur].visible:
		_switch_buttons[0].button_pressed = true
	_update_rect_visibility()


func _update_rect_visibility() -> void:
	_rect_switch.visible = not _paint_modes.is_empty()


## Escolhe uma ferramenta pelo código (conta-gotas, atalhos): abre a aba e a categoria
## do botão, marca a cor e seleciona.
func select_tool(kind: String, id: String, variant := 0) -> void:
	var key := kind + ":" + id
	var list: Array = _buttons.get(key, [])
	if list.is_empty():
		return
	var b: Button = list[0]
	_last_variant[key] = variant
	if b.has_meta("tab"):
		_tabs.current_tab = b.get_meta("tab")
	if b.has_meta("cat"):
		(b.get_meta("cat") as Button).button_pressed = true
	if b.button_pressed:
		b.button_pressed = false # solta e marca de novo para avisar a ferramenta e as cores
	b.button_pressed = true
	var scroll := b.get_parent().get_parent() as ScrollContainer
	if scroll != null:
		scroll.ensure_control_visible.call_deferred(b)


func set_status(text: String) -> void:
	_status.text = text
	_status.tooltip_text = text
	if _tabs != null:
		_fit_status(_tabs)


# ---------- Menu superior esquerdo ----------

func _build_top_menu() -> void:
	var bar := PanelContainer.new()
	bar.theme_type_variation = "Pill"
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	bar.position = Vector2(GAP, 6)
	add_child(bar)
	var mb := MenuButton.new()
	mb.text = "☰  Menu"
	mb.flat = false
	var hb := HBoxContainer.new()
	bar.add_child(hb)
	hb.add_child(mb)
	hb.add_theme_constant_override("separation", 12)
	# andares: Térreo | 1º andar, e o botão de mostrar o telhado
	_level_pick = OptionButton.new()
	_level_pick.focus_mode = Control.FOCUS_NONE
	_level_pick.tooltip_text = "Andar que você está editando (PgUp sobe, PgDn desce)"
	for i in range(BuildData.MIN_LEVEL, BuildData.MAX_LEVEL + 1):
		_level_pick.add_item(BuildData.level_name(i))
	_level_pick.select(-BuildData.MIN_LEVEL) # térreo
	_level_pick.item_selected.connect(func(k: int): if not _muting: level_selected.emit(k + BuildData.MIN_LEVEL))
	hb.add_child(_level_pick)
	_height_btn = Button.new()
	_height_btn.tooltip_text = "Altura das paredes que você vai construir: baixas, médias ou altas (U).\nAs que já existem não mudam; para mudar uma, trace por cima dela."
	_height_btn.focus_mode = Control.FOCUS_NONE
	_height_btn.pressed.connect(func(): wall_height_cycled.emit())
	hb.add_child(_height_btn)
	show_wall_height(1)
	_roof_btn = Button.new()
	_roof_btn.text = "Telhado"
	_roof_btn.tooltip_text = "Mostrar ou esconder os telhados (T)"
	_roof_btn.toggle_mode = true
	_roof_btn.button_pressed = true
	_roof_btn.focus_mode = Control.FOCUS_NONE
	_roof_btn.toggled.connect(func(on): if not _muting: roofs_toggled.emit(on))
	hb.add_child(_roof_btn)
	_walls_btn = Button.new()
	_walls_btn.tooltip_text = "Paredes no 3D: altas, recortadas ou baixas (P)"
	_walls_btn.focus_mode = Control.FOCUS_NONE
	_walls_btn.visible = false # só faz sentido no 3D
	_walls_btn.pressed.connect(func(): walls_cycled.emit())
	hb.add_child(_walls_btn)
	_sound_btn = Button.new()
	_sound_btn.text = "Som"
	_sound_btn.tooltip_text = "Ligar ou desligar os sons (M)"
	_sound_btn.toggle_mode = true
	_sound_btn.button_pressed = true
	_sound_btn.focus_mode = Control.FOCUS_NONE
	_sound_btn.toggled.connect(func(on): if not _muting: sound_toggled.emit(not on))
	hb.add_child(_sound_btn)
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
	panel.offset_left = GAP
	panel.offset_right = -GAP
	panel.offset_bottom = -GAP
	add_child(panel)
	_bar = panel

	var inner := Control.new() # sem layout automático: a linha de status fica por cima, à direita
	panel.add_child(inner)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	inner.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(tabs)

	# dica/aviso: fica no canto direito, na mesma linha das abas
	_status = Label.new()
	_status.theme_type_variation = "StatusLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.clip_text = true
	_status.mouse_filter = Control.MOUSE_FILTER_PASS # mostra a dica inteira ao passar o mouse
	inner.add_child(_status)
	inner.resized.connect(func(): _fit_status(tabs))

	_tab(tabs, "Estrutura", [
		["wall", "wall", "Parede", "4a4f5a"],
		["room", "wall", "Cômodo", "4a4f5a"],
		["wall", "door", "Porta", "8a5a2b"],
		["wall", "door_panel", "Porta almofadada", "6b4a2b"],
		["wall", "door_glass", "Porta de vidro", "2b2b2e"],
		["wall", "door_modern", "Porta moderna", "3a3d44"],
		["wall", "door_barn", "Porta de celeiro", "a8473a"],
		["wall", "door_arch", "Porta em arco", "8a5a2b"],
		["wall", "door_linked", "Porta conexa", "8a5a2b"],
		["wall", "door_opening", "Passagem", "c9c1b3"],
		["wall", "door_archway", "Arco", "c9c1b3"],
		["wall", "window", "Janela", "8fd3ff"],
		["wall", "window_colonial", "Janela colonial", "8fd3ff"],
		["wall", "window_shutters", "Janela com venezianas", "3d6b4a"],
		["wall", "window_round", "Janela redonda", "8fd3ff"],
		["wall", "window_tall", "Porta-janela", "8fd3ff"],
		["wall", "window_slim", "Janela basculante", "8fd3ff"],
		["wall", "window_linked", "Janela conexa", "8fd3ff"],
		["object", "escada", "Escada", "a8794a"],
		["object", "escada_l", "Escada em L", "a8794a"],
		["object", "escada_u", "Escada em U", "a8794a"],
		["object", "escada_larga", "Escada larga", "e8dcc4"],
		["object", "escada_moderna", "Escada moderna", "c9a574"],
		["object", "escada_caracol", "Escada caracol", "8d939b"],
		["object", "coluna", "Coluna quadrada", "f2efe8"],
		["object", "coluna_redonda", "Coluna redonda", "f2efe8"],
		["object", "coluna_classica", "Coluna clássica", "f4f1ea"],
		["object", "coluna_madeira", "Pilar de madeira", "8a5a2b"],
		["roof", "roof_gable", "Telhado duas águas", "a8473a"],
		["roof", "roof_gable_side", "Duas águas (de lado)", "a8473a"],
		["roof", "roof_hip", "Telhado quatro águas", "6b5545"],
		["roof", "roof_shed", "Meia água", "c06a45"],
		["roof", "roof_mansard", "Mansarda", "4f5560"],
		["roof", "roof_curved", "Telhado curvo", "3d5a6b"],
		["roof", "roof_flat", "Laje", "d6d6d2"],
		["found", "all", "Fundação", "9a9187"],
		["plat", "all", "Plataforma", "b9ad9c"],
		["wall", "half_wall", "Meia parede", "8b909a"],
		["wall", "high_wall", "Muro alto", "33363d"],
		["wall", "fence", "Cerca", "a07a4a"],
		["wall", "gate", "Portão", "c9a46b"],
		["wall", "hedge", "Cerca viva", "4f8f45"],
	], true)

	var paints := [] # pinturas de parede: um botão por família, as cores nas amostras
	for f in Catalog.PAINT_FAMILIES:
		paints.append(["paint", f["id"], f["name"], f["variants"][0][1]])
	for t in Catalog.TRIMS: # acabamentos: rodapé, friso e moldura (as cores vêm nas amostras)
		paints.append(["trim", t, Catalog.TRIMS[t], Catalog.V_TRIM[0][1]])
	_tab(tabs, "Pintura", paints)

	var grounds := [] # um botão por família; as variações ficam nas amostras de cor
	for f in Catalog.GROUND_FAMILIES:
		grounds.append(["ground", f["id"], f["name"], f["variants"][0][1]])
	grounds.append_array([["terrain", "raise", "Elevar terreno", "7fb468"], ["terrain", "lower", "Aprofundar terreno", "5b4636"],
		["terrain", "flatten", "Nivelar terreno", "a9a193"], ["terrain", "smooth", "Suavizar terreno", "86bb6d"], ["terrain", "base", "Altura da casa", "c9a77c"], ["lake", "all", "Lago", "4f9ac0"]])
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
		["move", "all", "Mover (H)", "4f86d9"],
		["pick", "all", "Conta-gotas (I)", "e0a030"],
		["erase", "all", "Demolir (J)", "d94f4f"],
	])
	_tabs = tabs
	var res := ScrollContainer.new() # resultados da busca: aba escondida, aparece ao buscar
	res.name = "Busca"
	res.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(res)
	_search_row = HBoxContainer.new()
	_search_row.add_theme_constant_override("separation", 8)
	res.add_child(_search_row)
	_search_tab = tabs.get_tab_count() - 1
	tabs.set_tab_hidden(_search_tab, true)
	for i in tabs.get_tab_count(): # cada cartão sabe em que aba está (para o conta-gotas)
		for card in tabs.get_tab_control(i).find_children("*", "Button", true, false):
			if card.theme_type_variation == "ItemCard":
				card.set_meta("tab", i)

	for i in tabs.get_tab_count():
		var t := tabs.get_tab_title(i)
		if TAB_ICONS.has(t):
			_add_icon_target(TAB_ICONS[t], [tabs, i])
	# o texto de status ocupa o espaço que sobra à direita das abas
	tabs.get_tab_bar().resized.connect(func(): _fit_status(tabs))
	tabs.resized.connect(func(): _fit_status(tabs))
	_fit_status.call_deferred(tabs)


## Encaixa a linha de status à direita das abas (mesma altura).
func _fit_status(tabs: TabContainer) -> void:
	var bar := tabs.get_tab_bar()
	var tabs_w := 0.0
	for i in bar.tab_count:
		tabs_w = maxf(tabs_w, bar.get_tab_rect(i).end.x)
	var inner := _status.get_parent() as Control
	_status.position = Vector2(tabs_w + 24.0, 0.0)
	_status.size = Vector2(maxf(0.0, inner.size.x - tabs_w - 24.0), bar.size.y)


## Aba com as categorias numa lista vertical à esquerda e os itens ao lado.
## items_by_cat: {id da categoria: [itens]}.
func _nested_tab(tabs: TabContainer, title: String, categories: Array, items_by_cat: Dictionary) -> void:
	var box := HBoxContainer.new()
	box.name = title
	box.add_theme_constant_override("separation", 10)
	tabs.add_child(box)

	var side := PanelContainer.new()
	side.theme_type_variation = "SideList"
	side.custom_minimum_size = Vector2(158, 0)
	box.add_child(side)
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(list_scroll)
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
		var items: Array = items_by_cat.get(c[0], [])
		var page_before := pages.get_child_count()
		_tab(pages, c[1], items)
		var page: Control = pages.get_child(page_before)
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.visible = i == 0
		var b := Button.new()
		b.theme_type_variation = "CategoryButton"
		b.text = c[1]
		var rep: String = CAT_ICONS.get(("floor/" if title == "Pisos" else "") + c[0], "")
		if rep != "":
			_add_icon_target(rep, b)
		b.toggle_mode = true
		b.button_group = cat_group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 28)
		var count := Label.new() # quantos itens tem na categoria
		count.theme_type_variation = "CountLabel"
		count.text = str(items.size())
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		count.offset_left = -34
		count.offset_right = -8
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.toggled.connect(func(on): page.visible = on)
		for card in page.find_children("*", "Button", true, false):
			card.set_meta("cat", b)
		list.add_child(b)
		if i == 0:
			b.button_pressed = true


func _tab(tabs: Control, title: String, items: Array, select_first := false) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)
	for i in items.size():
		var it: Array = items[i]
		_remember_item(it)
		var b := _make_card(it)
		row.add_child(b)
		if select_first and i == 0:
			b.button_pressed = true


## Cartão de um item da barra (miniatura em cima, nome embaixo). it = [tipo, id, nome, cor].
func _make_card(it: Array) -> Button:
	var b := Button.new()
	b.theme_type_variation = "ItemCard"
	b.text = it[2]
	b.tooltip_text = it[2]
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(92, 118)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP # ícone em cima, nome embaixo
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.expand_icon = false
	var sw := Panel.new() # faixa de cor (some quando a miniatura fica pronta)
	var ss := StyleBoxFlat.new()
	ss.bg_color = Color.html(it[3])
	ss.set_corner_radius_all(3)
	sw.add_theme_stylebox_override("panel", ss)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.anchor_right = 1.0
	sw.offset_left = 14
	sw.offset_right = -14
	sw.offset_top = 22
	sw.offset_bottom = 52
	b.add_child(sw)
	var key: String = it[0] + ":" + it[1]
	_names[key] = it[2]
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
	return b


# ---------- Pintura: parede inteira ou meia parede ----------

const PAINT_PARTS := [["full", "Parede inteira", "Pinta o lado todo (tira a metade de baixo diferente)"],
	["top", "Metade de cima", "Pinta só acima do friso"], ["bottom", "Metade de baixo", "Pinta só abaixo do friso (meia parede)"]]


## Pílula logo acima das cores, só com a ferramenta de pintura.
func _build_part_switch() -> void:
	_part_panel = PanelContainer.new()
	_part_panel.theme_type_variation = "Pill"
	_part_panel.visible = false
	add_child(_part_panel)
	_part_panel.position = Vector2(GAP, 720 - BAR_HEIGHT - GAP - 52 - 46)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	_part_panel.add_child(hb)
	var group := ButtonGroup.new()
	for i in PAINT_PARTS.size():
		var pp: Array = PAINT_PARTS[i]
		var b := Button.new()
		b.text = pp[1]
		b.tooltip_text = pp[2]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var side := 0 if i == 0 else (1 if i == PAINT_PARTS.size() - 1 else 2)
		b.add_theme_stylebox_override("normal", _seg_style(side, false, false))
		b.add_theme_stylebox_override("hover", _seg_style(side, false, true))
		b.add_theme_stylebox_override("pressed", _seg_style(side, true, false))
		b.add_theme_stylebox_override("hover_pressed", _seg_style(side, true, true))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", C_TEXT_DIM)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		b.toggled.connect(func(on): if on: paint_part_changed.emit(pp[0]))
		hb.add_child(b)
		if i == 0:
			b.button_pressed = true


func show_part_switch(on: bool) -> void:
	_part_panel.visible = on
	_part_panel.reset_size()


# ---------- Telhado: telha, inclinação, beiral e acabamento ----------

var _roof_panel: PanelContainer
var _roof_parts := {} # "tex", "pitch", "eave", "trim", "rot" -> controles


func _build_roof_panel() -> void:
	_roof_panel = PanelContainer.new()
	_roof_panel.theme_type_variation = "Pill"
	_roof_panel.visible = false
	add_child(_roof_panel)
	_roof_panel.position = Vector2(GAP, 720 - BAR_HEIGHT - GAP - 52 - 50)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_roof_panel.add_child(hb)
	_roof_choice(hb, "tex", "Telha", Catalog.ROOF_TEX)
	_roof_stepper(hb, "pitch", "Inclinação", "Inclinação do telhado (9 diminui · 0 aumenta)")
	_roof_stepper(hb, "eave", "Beiral", "Quanto o telhado passa da parede")
	_roof_choice(hb, "trim", "Borda", Catalog.ROOF_TRIMS)
	_roof_parts["rot"] = _roof_button(hb, "Girar (R)", "Vira o telhado para outro lado", func(): roof_option.emit("rot", 1))
	_roof_button(hb, "Cobrir a casa", "Telhado automático: cobre tudo o que ainda está sem telhado neste andar", func(): roof_option.emit("auto", 1))


func _roof_button(parent: Control, text: String, tip: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(act)
	parent.add_child(b)
	return b


func _roof_group(parent: Control, key: String, text: String) -> HBoxContainer:
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 5)
	parent.add_child(g)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", C_TEXT_DIM)
	g.add_child(l)
	_roof_parts[key + "_box"] = g
	return g


func _roof_choice(parent: Control, key: String, text: String, list: Array) -> void:
	var g := _roof_group(parent, key, text)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for it in list:
		o.add_item(it[1])
	o.item_selected.connect(func(i: int): roof_option.emit(key, list[i][0]))
	g.add_child(o)
	_roof_parts[key] = o


func _roof_stepper(parent: Control, key: String, text: String, tip: String) -> void:
	var g := _roof_group(parent, key, text)
	_roof_button(g, "−", tip, func(): roof_option.emit(key, -1))
	var v := Label.new()
	v.custom_minimum_size = Vector2(34, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.add_child(v)
	_roof_button(g, "+", tip, func(): roof_option.emit(key, 1))
	_roof_parts[key] = v


## Mostra os ajustes do estilo escolhido ({} esconde o painel).
func show_roof_panel(style: String, opts: Dictionary) -> void:
	_roof_panel.visible = style != ""
	if style == "":
		return
	var flat := style == "roof_flat"
	_roof_parts["tex_box"].visible = not flat
	_roof_parts["pitch_box"].visible = not flat
	_roof_parts["rot"].visible = Catalog.ROOF_STYLES[style].get("turn", false)
	for k in [["tex", Catalog.ROOF_TEX], ["trim", Catalog.ROOF_TRIMS]]:
		for i in k[1].size():
			if k[1][i][0] == opts[k[0]]:
				_roof_parts[k[0]].select(i)
	_roof_parts["pitch"].text = "%d°" % opts["pitch"]
	_roof_parts["eave"].text = String.num(opts["eave"], 1).replace(".", ",")
	_roof_panel.reset_size()


# ---------- Busca ----------

## Caixa de busca + filtros de cor e cômodo, logo acima da barra, no canto direito.
func _build_search() -> void:
	var pill := PanelContainer.new()
	pill.theme_type_variation = "Pill"
	add_child(pill)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	pill.add_child(hb)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Buscar no catálogo…"
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(190, 0)
	_search_edit.text_changed.connect(func(_t): _refresh_search())
	_search_edit.text_submitted.connect(func(_t): _search_edit.release_focus())
	_search_edit.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			if _search_edit.text != "":
				_search_edit.clear()
				_refresh_search()
			_search_edit.release_focus()
			_search_edit.accept_event())
	hb.add_child(_search_edit)
	_search_color = OptionButton.new()
	_search_color.focus_mode = Control.FOCUS_NONE
	_search_color.tooltip_text = "Mostrar só itens que tenham essa cor"
	_search_color.add_item("Todas as cores")
	for i in COLOR_NAMES.size():
		_search_color.add_icon_item(_dot_icon(Color(COLOR_SWATCH[i])), COLOR_NAMES[i])
	_search_color.item_selected.connect(func(_i): _refresh_search())
	hb.add_child(_search_color)
	_search_room = OptionButton.new()
	_search_room.focus_mode = Control.FOCUS_NONE
	_search_room.tooltip_text = "Mostrar só móveis desse cômodo"
	_search_room.add_item("Todos os cômodos")
	for c in Catalog.OBJECT_CATEGORIES:
		_search_room.add_item(c[1])
	_search_room.item_selected.connect(func(_i): _refresh_search())
	hb.add_child(_search_room)
	_search_style = OptionButton.new()
	_search_style.focus_mode = Control.FOCUS_NONE
	_search_style.tooltip_text = "Mostrar só itens desse estilo"
	_search_style.add_item("Todos os estilos")
	for st in Catalog.STYLES:
		_search_style.add_item(st[1])
	_search_style.item_selected.connect(func(_i): _refresh_search())
	hb.add_child(_search_style)
	pill.reset_size()
	pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	pill.position = Vector2(1280 - GAP - pill.size.x, 720 - BAR_HEIGHT - GAP - 6 - pill.size.y)


## Bolinha de cor para o menu de cores.
static func _dot_icon(c: Color) -> Texture2D:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 14:
			var d := Vector2(x - 6.5, y - 6.5).length()
			if d <= 6.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0.6) if d > 5.5 else c)
	return ImageTexture.create_from_image(img)


## Minúsculas e sem acento ("Fogão" -> "fogao"), para a busca não depender disso.
static func _norm(s: String) -> String:
	s = s.to_lower()
	var from := "áàâãäéèêëíìîïóòôõöúùûüçñ"
	var to := "aaaaaeeeeiiiiooooouuuucn"
	for i in from.length():
		s = s.replace(from[i], to[i])
	return s


## Em qual nome de COLOR_NAMES uma cor cai (pelo matiz, saturação e brilho).
static func _color_class(c: Color) -> int:
	var h := c.h * 360.0
	if c.s < 0.22 or (c.s < 0.3 and c.v < 0.3):
		return 0 if c.v > 0.82 else (2 if c.v < 0.25 else 1)
	if h >= 15.0 and h < 50.0:
		if c.v < 0.6:
			return 4 # marrom (madeira escura, couro)
		if c.s < 0.45:
			return 3 # bege
	if h < 12.0 or h >= 345.0:
		return 5
	if h < 40.0:
		return 6
	if h < 70.0:
		return 7
	if h < 165.0:
		return 8
	if h < 255.0:
		return 9
	if h < 290.0:
		return 10
	return 11


## Guarda o item para a busca (uma vez por item, mesmo que apareça em várias sub-abas).
func _remember_item(it: Array) -> void:
	var key: String = it[0] + ":" + it[1]
	if _item_keys.has(key):
		return
	_item_keys[key] = true
	var cats: Array = []
	var words := [it[2], KIND_WORDS.get(it[0], "")]
	if it[0] == "object":
		cats = Catalog.OBJECTS[it[1]]["cats"]
		for c in Catalog.OBJECT_CATEGORIES:
			if c[0] in cats:
				words.append(c[1])
	var classes: Array = []
	var vs := _variants_of(it[0], it[1])
	if vs.is_empty() and not it[0] in ["move", "pick", "erase"]: # ferramentas não têm cor
		classes.append(_color_class(Color.html(it[3])))
	for v in vs:
		classes.append(_color_class(Color(v[1])))
	var styles: Array = Catalog.ITEM_STYLES.get(it[1], [])
	for st in Catalog.STYLES: # o nome do estilo também vale na busca por texto
		if st[0] in styles:
			words.append(st[1])
	_items.append({"kind": it[0], "id": it[1], "name": it[2], "color": it[3], "cats": cats, "classes": classes, "styles": styles,
		"text": _norm(" ".join(PackedStringArray(words)))})


## Refaz os resultados conforme o texto e os filtros; sem nada, volta para a aba de antes.
func _refresh_search() -> void:
	for pair in _search_cards:
		_buttons[pair[0]].erase(pair[1])
		if pair[1].button_pressed: # o item escolhido continua escolhido: marca o cartão original
			var orig: Array = _buttons[pair[0]]
			if not orig.is_empty():
				orig[0].set_pressed_no_signal(true)
		pair[1].queue_free()
	_search_cards.clear()
	for c in _search_row.get_children():
		_search_row.remove_child(c)
		c.queue_free()
	var words := _norm(_search_edit.text).split(" ", false)
	var color := _search_color.selected - 1 # -1 = todas
	var room := _search_room.selected - 1
	var style := _search_style.selected - 1
	if words.is_empty() and color < 0 and room < 0 and style < 0:
		if _tabs.current_tab == _search_tab:
			_tabs.current_tab = _tab_before_search
		_tabs.set_tab_hidden(_search_tab, true)
		return
	if _tabs.current_tab != _search_tab:
		_tab_before_search = _tabs.current_tab
	var found := 0
	for item in _items:
		var ok := true
		for w in words:
			if not item["text"].contains(w):
				ok = false
				break
		if not ok or (color >= 0 and not color in item["classes"]):
			continue
		if room >= 0 and not Catalog.OBJECT_CATEGORIES[room][0] in item["cats"]:
			continue
		if style >= 0 and not Catalog.STYLES[style][0] in item["styles"]:
			continue
		var key: String = item["kind"] + ":" + item["id"]
		if color >= 0: # já começa na variação da cor filtrada
			var vi: int = item["classes"].find(color)
			if not _variants_of(item["kind"], item["id"]).is_empty():
				_last_variant[key] = vi
		var b := _make_card([item["kind"], item["id"], item["name"], item["color"]])
		_search_cards.append([key, b]) # _make_card já pôs o botão em _buttons
		if _icons.has(key):
			b.icon = _icons[key]
			b.get_child(0).hide()
		_search_row.add_child(b)
		found += 1
	if found == 0:
		var l := Label.new()
		l.text = "Nada encontrado. Tente outra palavra ou tire um filtro."
		l.add_theme_color_override("font_color", C_TEXT_DIM)
		_search_row.add_child(l)
	_tabs.set_tab_title(_search_tab, "Busca (%d)" % found)
	_tabs.set_tab_hidden(_search_tab, false)
	_tabs.current_tab = _search_tab


# ---------- Tema ----------

static func _flat(bg: Color, radius := 10, border := 0, border_col := Color.TRANSPARENT, margin := 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


static func _margins(sb: StyleBox, h: float, v: float) -> StyleBox:
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 13

	# painéis (barra de baixo): cartão escuro com sombra suave
	var panel := _flat(C_BG, 16, 1, C_EDGE, 10)
	panel.shadow_color = Color(0, 0, 0, 0.32)
	panel.shadow_size = 12
	panel.shadow_offset = Vector2(0, 4)
	t.set_stylebox("panel", "PanelContainer", panel)
	# "pílulas" flutuantes (menu, amostras, relógio, dicas)
	t.set_type_variation("Pill", "PanelContainer")
	var pill: StyleBoxFlat = panel.duplicate()
	pill.set_corner_radius_all(18)
	_margins(pill, 12, 6)
	t.set_stylebox("panel", "Pill", pill)
	# lista de categorias
	t.set_type_variation("SideList", "PanelContainer")
	t.set_stylebox("panel", "SideList", _flat(Color(0, 0, 0, 0.18), 12, 0, Color.TRANSPARENT, 5))

	t.set_color("font_color", "Label", C_TEXT)
	t.set_type_variation("StatusLabel", "Label")
	t.set_color("font_color", "StatusLabel", C_TEXT_DIM)
	t.set_font_size("font_size", "StatusLabel", 12)
	t.set_type_variation("CountLabel", "Label")
	t.set_color("font_color", "CountLabel", Color(C_TEXT_DIM, 0.75))
	t.set_font_size("font_size", "CountLabel", 11)

	# botões comuns
	for type in ["Button", "MenuButton"]:
		t.set_stylebox("normal", type, _margins(_flat(C_CARD, 12, 0), 12, 5))
		t.set_stylebox("hover", type, _margins(_flat(C_CARD_HOVER, 12, 0), 12, 5))
		t.set_stylebox("pressed", type, _margins(_flat(C_ACCENT, 12, 0), 12, 5))
		t.set_stylebox("hover_pressed", type, _margins(_flat(C_ACCENT.lightened(0.1), 12, 0), 12, 5))
		t.set_stylebox("disabled", type, _margins(_flat(Color(C_CARD, 0.5), 12, 0), 12, 5))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, C_TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, C_TEXT)
	t.set_type_variation("RoundButton", "Button")
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var base: Color = {"normal": C_CARD, "hover": C_CARD_HOVER, "pressed": C_ACCENT, "hover_pressed": C_ACCENT.lightened(0.1)}[st]
		t.set_stylebox(st, "RoundButton", _flat(base, 16, 0, Color.TRANSPARENT, 4))

	# botão principal (azul) das janelas de salvar/carregar e do menu inicial
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", _margins(_flat(C_ACCENT, 12, 0), 16, 6))
	t.set_stylebox("hover", "AccentButton", _margins(_flat(C_ACCENT.lightened(0.12), 12, 0), 16, 6))
	t.set_stylebox("pressed", "AccentButton", _margins(_flat(C_ACCENT_DARK, 12, 0), 16, 6))
	t.set_stylebox("disabled", "AccentButton", _margins(_flat(Color(C_ACCENT, 0.35), 12, 0), 16, 6))
	t.set_color("font_disabled_color", "AccentButton", Color(1, 1, 1, 0.5))
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	# campo de texto
	t.set_stylebox("normal", "LineEdit", _margins(_flat(Color(0, 0, 0, 0.25), 10, 1, C_EDGE), 12, 6))
	t.set_stylebox("focus", "LineEdit", _margins(_flat(Color(0, 0, 0, 0.25), 10, 2, C_ACCENT), 12, 6))
	t.set_color("font_color", "LineEdit", C_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", C_TEXT_DIM)
	t.set_color("caret_color", "LineEdit", C_ACCENT)
	t.set_font_size("font_size", "LineEdit", 15)

	# cartão de item: ícone em cima, nome embaixo; o escolhido fica azul com brilho
	t.set_type_variation("ItemCard", "Button")
	t.set_stylebox("normal", "ItemCard", _flat(C_CARD, 12, 1, Color(1, 1, 1, 0.05), 6))
	t.set_stylebox("hover", "ItemCard", _flat(C_CARD_HOVER, 12, 1, Color(C_ACCENT, 0.55), 6))
	var sel := _flat(C_ACCENT_DARK, 12, 2, C_ACCENT, 6)
	sel.shadow_color = Color(C_ACCENT, 0.45)
	sel.shadow_size = 6
	t.set_stylebox("pressed", "ItemCard", sel)
	var sel_h: StyleBoxFlat = sel.duplicate()
	sel_h.bg_color = C_ACCENT_DARK.lightened(0.08)
	t.set_stylebox("hover_pressed", "ItemCard", sel_h)
	t.set_font_size("font_size", "ItemCard", 11)
	t.set_constant("icon_max_width", "ItemCard", 58)
	t.set_constant("h_separation", "ItemCard", 2)
	t.set_color("font_color", "ItemCard", Color(C_TEXT, 0.85))

	# categorias: discretas; a escolhida ganha fundo azul e um traço na esquerda
	t.set_type_variation("CategoryButton", "Button")
	t.set_stylebox("normal", "CategoryButton", _margins(_flat(Color.TRANSPARENT, 8, 0), 10, 4))
	t.set_stylebox("hover", "CategoryButton", _margins(_flat(Color(1, 1, 1, 0.06), 8, 0), 10, 4))
	var cat_sel := _margins(_flat(Color(C_ACCENT, 0.22), 8, 0), 10, 4) as StyleBoxFlat
	cat_sel.border_width_left = 3
	cat_sel.border_color = C_ACCENT
	t.set_stylebox("pressed", "CategoryButton", cat_sel)
	t.set_stylebox("hover_pressed", "CategoryButton", cat_sel)
	t.set_color("font_color", "CategoryButton", C_TEXT_DIM)
	t.set_color("font_pressed_color", "CategoryButton", Color.WHITE)
	t.set_color("font_hover_pressed_color", "CategoryButton", Color.WHITE)
	t.set_font_size("font_size", "CategoryButton", 13)
	t.set_constant("icon_max_width", "CategoryButton", 22)
	t.set_constant("h_separation", "CategoryButton", 8)

	# abas em formato de pílula
	var empty := StyleBoxEmpty.new()
	empty.content_margin_top = 8
	t.set_stylebox("panel", "TabContainer", empty)
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	t.set_stylebox("tab_unselected", "TabContainer", _margins(_flat(Color.TRANSPARENT, 14, 0), 14, 5))
	t.set_stylebox("tab_hovered", "TabContainer", _margins(_flat(C_CARD, 14, 0), 14, 5))
	t.set_stylebox("tab_selected", "TabContainer", _margins(_flat(C_ACCENT, 14, 0), 14, 5))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_unselected_color", "TabContainer", C_TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", C_TEXT)
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_font_size("font_size", "TabContainer", 14)
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_constant("icon_max_width", "TabContainer", 22)
	t.set_constant("icon_separation", "TabContainer", 6)

	# barras de rolagem finas
	for sb_type in ["HScrollBar", "VScrollBar"]:
		var track := _flat(Color(1, 1, 1, 0.05), 4, 0, Color.TRANSPARENT, 0)
		_margins(track, 2, 2)
		t.set_stylebox("scroll", sb_type, track)
		t.set_stylebox("scroll_focus", sb_type, track)
		t.set_stylebox("grabber", sb_type, _flat(Color(1, 1, 1, 0.22), 4, 0, Color.TRANSPARENT, 3))
		t.set_stylebox("grabber_highlight", sb_type, _flat(Color(C_ACCENT, 0.8), 4, 0, Color.TRANSPARENT, 3))
		t.set_stylebox("grabber_pressed", sb_type, _flat(C_ACCENT, 4, 0, Color.TRANSPARENT, 3))

	# menu em cascata
	t.set_stylebox("panel", "PopupMenu", _flat(Color(0.12, 0.15, 0.21, 0.98), 12, 1, C_EDGE, 6))
	t.set_stylebox("hover", "PopupMenu", _margins(_flat(Color(C_ACCENT, 0.3), 8, 0), 8, 4))
	var line := StyleBoxLine.new()
	line.color = Color(1, 1, 1, 0.08)
	line.thickness = 1
	t.set_stylebox("separator", "PopupMenu", line)
	t.set_color("font_color", "PopupMenu", C_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("item_start_padding", "PopupMenu", 10)

	# dicas ao passar o mouse
	t.set_stylebox("panel", "TooltipPanel", _flat(Color(0.08, 0.1, 0.15, 0.97), 8, 1, Color(C_ACCENT, 0.4), 8))
	t.set_color("font_color", "TooltipLabel", C_TEXT)

	# controle da hora
	var slider := _flat(Color(1, 1, 1, 0.14), 3, 0, Color.TRANSPARENT, 0)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	var fill := _flat(C_ACCENT, 3, 0, Color.TRANSPARENT, 0)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)

	var vline := StyleBoxLine.new()
	vline.color = Color(1, 1, 1, 0.12)
	vline.thickness = 1
	vline.vertical = true
	t.set_stylebox("separator", "VSeparator", vline)
	return t
