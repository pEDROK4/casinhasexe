class_name Palette
extends Control
## Interface do jogo. Cada canto tem um papel só:
##   em cima à esquerda: menu e desfazer/refazer   em cima à direita: hora, estação, foto, som, ajuda
##   esquerda: ferramentas                         direita: andares e o que aparece
##   embaixo: catálogo (abas > categorias > itens) e, logo acima dele, o cartão do item escolhido
##   em cima no meio: recados que somem sozinhos
## Só emite sinais; não mexe nos dados. Cores e formas ficam em UiTheme, desenhos em UiIcons.

signal tool_selected(kind: String, id: String)
signal tool_deselected()
## Modo de pintura escolhido no interruptor: "single", "area" ou "room".
signal paint_mode_changed(mode: String)
## Andar escolhido (0 = térreo) e mostrar/esconder telhados.
signal level_selected(level: int)
signal roofs_toggled(on: bool)
signal walls_cycled()
signal sound_toggled(muted: bool)
signal wall_height_picked(i: int)
signal paint_part_changed(part: String)
## Pintar móvel / Luzes: cor fora das amostras, escolhida no seletor.
signal custom_color(hex: String)
signal light_power(power: float)
signal climate_changed(season: String, weather: String)
signal photo_pressed()
signal kit_delete(id: String)
signal rotate_pressed()
## Ferramenta Mover: "item", "room" ou "wall"; e o que fazer com os móveis selecionados.
signal move_mode_changed(mode: String)
signal selection_action(what: String)
## Ajuste do telhado: "pitch"/"eave" (-1 ou 1), "tex"/"trim" (id), "rot" ou "auto".
signal roof_option(what: String, value: Variant)
signal variant_selected(index: int)
signal action_pressed(action: String)
## Hora do dia escolhida (0..24).
signal time_changed(hour: float)

const BAR_HEIGHT := 238 # catálogo aberto
const BAR_CLOSED := 64  # só a linha das abas
const GAP := 10         # distância dos painéis até a borda da tela
const RAIL := 76        # largura das colunas da esquerda e da direita

## Menu: [ação, texto, ícone]. "-" é um separador.
const MENU_ITEMS := [
	["save", "Salvar   Ctrl+S", "save"], ["load", "Minhas casas   Ctrl+O", "folder"], ["-", "", ""],
	["clear", "Limpar o terreno", "trash"], ["-", "", ""], ["start", "Menu inicial", "home"],
]
## Ferramentas da coluna da esquerda: [tipo, nome, texto do botão, dica].
const TOOLS := [
	["move", "Mover", "Mover", "Mover móveis, cômodos e paredes (H)"],
	["pick", "Conta-gotas", "Copiar", "Conta-gotas: pega um item igual ao que você clicar (I)"],
	["tint", "Pintar móvel", "Pintar", "Pintar partes de um móvel (K)"],
	["lamp", "Luzes", "Luzes", "Cor e força das luzes (L)"],
	["erase", "Demolir", "Demolir", "Demolir (J)"],
]
const TABS := [["Construir", "build"], ["Pintura", "paint"], ["Chão", "ground"], ["Pisos", "floor"], ["Móveis", "sofa"], ["Cômodos", "rooms"]]
const HELP := [
	["Câmera", [["Botão do meio", "girar"], ["Shift + meio", "mover"], ["Roda", "aproximar"], ["W A S D", "andar"], ["Q  E", "girar"], ["Home", "centralizar"]]],
	["Construir", [["Botão direito", "apagar"], ["R", "girar"], ["9  0", "altura, tamanho"], ["Alt", "colocar livre"], ["Shift + clique", "cômodo inteiro"], ["Esc", "soltar a ferramenta"]]],
	["Mover", [["Arrastar no vazio", "selecionar vários"], ["Shift + clique", "pôr ou tirar da seleção"], ["Ctrl + arrastar", "copiar"], ["H de novo", "móvel, cômodo ou parede"], ["Delete", "jogar fora"]]],
	["Ver", [["PgUp  PgDn", "trocar de andar"], ["T", "telhado"], ["P", "paredes"], ["U", "altura das paredes novas"], ["Tab", "esconder o catálogo"], ["F", "modo foto"]]],
	["Ferramentas", [["H", "mover"], ["I", "conta-gotas"], ["K", "pintar móvel"], ["L", "luzes"], ["J", "demolir"], ["Ctrl+Z", "desfazer"]]],
]
const SEASON_ICONS := {"primavera": "flower", "verao": "sun", "outono": "leaf", "inverno": "snow"}
const WEATHER_ICONS := {"limpo": "sun", "nublado": "cloud", "chuva": "rain", "neve": "snow", "neblina": "fog"}

var _group := ButtonGroup.new()
var _muting := false # atualizando os botões por código: não reenvia o sinal

# cartão do item escolhido
var _opts: PanelContainer
var _opts_row: HBoxContainer
var _opts_icon: TextureRect
var _opts_title: Label
var _opts_key := ""
var _variant_label: Label
var _tip: RichTextLabel
var _tip_text := ""
var _swatch_row: HBoxContainer
var _last_variant := {} # "tipo:id" -> última variação escolhida
var _rect_switch: Control # interruptor Individual | Área | Cômodo
var _switch_buttons: Array = [] # um botão por modo, na ordem de PAINT_MODES
const PAINT_MODES := [["single", "Individual", "Pinta/apaga célula a célula"],
	["area", "Área", "Arraste de um canto ao outro"],
	["room", "Cômodo", "Um clique preenche o cômodo inteiro (o espaço fechado por paredes)"]]
const PAINT_PARTS := [["full", "Parede inteira", "Pinta o lado todo (tira a metade de baixo diferente)"],
	["top", "Metade de cima", "Pinta só acima do friso"], ["bottom", "Metade de baixo", "Pinta só abaixo do friso (meia parede)"]]
var _part_panel: Control
var _height_panel: Control # altura das paredes novas
var _height_btns: Array = []

# catálogo
var _bar: PanelContainer
var _tabs: TabContainer
var _tab_btns: Array = []
var _fold_btn: Button
var _folded := false
var _buttons := {}    # "tipo:id" -> botões (um item pode aparecer em mais de uma categoria)
var _requests: Array = [] # [tipo, id] únicos, para gerar as miniaturas
var _names := {}      # "tipo:id" -> nome

# cantos da tela
var _status: Label # recado do topo
var _toast: PanelContainer
var _toast_tween: Tween
var _level_btns := {} # andar -> botão
var _roof_btn: Button
var _walls_btn: Button # modo das paredes (altas / recortadas / baixas)
var _sound_btn: Button
var _sound_on := true
var _drag_from := Vector2.INF # onde o arrasto na casa começou
var _pops: Array = [] # painéis que abrem de um botão: [botão, painel]

# hora, estação e tempo
var _sky_btn: Button
var _time_slider: HSlider
var _time_label: Label
var _time_play: Button
var _season := "verao"
var _weather := "limpo"
var _season_btns := {}
var _climate_nodes: Array = [] # títulos e botões de estação/tempo (somem nos cenários prontos)
var _weather_btns := {}

# ---------- Busca no catálogo ----------
## Nomes das cores do filtro (a cor de cada variação cai numa delas, ver _color_class).
const COLOR_NAMES := ["Branco", "Cinza", "Preto", "Bege", "Marrom", "Vermelho", "Laranja", "Amarelo", "Verde", "Azul", "Roxo", "Rosa"]
const COLOR_SWATCH := ["f4f1ea", "8d939b", "2b2b2e", "e0cfa8", "7a5230", "c0392b", "e67e22", "f1c40f", "27ae60", "2e86c1", "8e44ad", "e88bb0"]
const KIND_WORDS := {"wall": "estrutura", "roof": "telhado estrutura", "paint": "pintura parede", "ceil": "teto forro pintura", "trim": "acabamento pintura parede", "ground": "chao terreno",
	"floor": "piso", "object": "movel", "kit": "comodo pronto", "found": "estrutura casa elevada", "plat": "estrutura desnivel",
	"lake": "agua lago chao"}
var _items: Array = []       # tudo o que tem cartão: {kind, id, name, text, colors, cats}
var _item_keys := {}         # "tipo:id" -> true (cada item entra uma vez só)
var _icons := {}             # "tipo:id" -> miniatura pronta
var _search_edit: LineEdit
var _search_color := -1      # índice em COLOR_NAMES, -1 = todas
var _color_btns: Array = []
var _search_room: OptionButton
var _search_style: OptionButton
var _filter_btn: Button
var _search_tab := -1        # página com os resultados
var _search_row: HBoxContainer
var _search_count: Label
var _search_cards: Array = [] # [chave, botão] dos cartões da busca (saem de _buttons ao limpar)
var _tab_before_search := 0


func _init() -> void:
	_group.allow_unpress = true # permite ficar sem ferramenta selecionada


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # cliques passam para o terreno
	theme = UiTheme.build()
	_build_top_left()
	_build_top_right()
	_build_tools()
	_build_view()
	_build_options()
	_build_catalog()
	_build_filters()
	_build_toast()
	set_process(false)


# ---------- Peças comuns ----------

## Painel com uma fila dentro; devolve a fila. `preset` prende num canto da tela.
func _panel(preset: LayoutPreset, at: Vector2, vertical := false, kind := "Pill") -> BoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = kind
	add_child(p)
	p.set_anchors_preset(preset)
	p.offset_left = at.x
	p.offset_right = at.x
	p.offset_top = at.y
	p.offset_bottom = at.y
	if p.anchor_left == 1.0:
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if p.anchor_top == 1.0:
		p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	return box


func _btn(parent: Control, text: String, icon: String, tip: String, kind: String, act := Callable(), size := 20) -> Button:
	var b := Button.new()
	b.text = text
	if icon != "":
		b.icon = UiIcons.tex(icon, size)
	b.tooltip_text = tip
	b.theme_type_variation = kind
	b.focus_mode = Control.FOCUS_NONE
	if act.is_valid():
		b.pressed.connect(act)
	parent.add_child(b)
	return b


## Interruptor com um escolhido por vez. options = [[valor, texto, dica]]. Devolve [painel, botões].
func _segment(parent: Control, options: Array, picked: Callable) -> Array:
	var track := PanelContainer.new()
	track.theme_type_variation = "SegTrack"
	parent.add_child(track)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	track.add_child(hb)
	var group := ButtonGroup.new()
	var out: Array = []
	for o in options:
		var b := _btn(hb, o[1], "", o[2], "SegButton")
		b.toggle_mode = true
		b.button_group = group
		b.toggled.connect(func(on): if on and not _muting: picked.call(o[0]))
		out.append(b)
	_mark(out, 0)
	return [track, out]


## Marca um botão da lista sem avisar ninguém.
func _mark(list: Array, i: int) -> void:
	for k in list.size():
		list[k].set_pressed_no_signal(k == i)


## Liga um botão a um painel que abre e fecha; clicar fora fecha.
func _popover(b: Button, p: Control) -> void:
	p.visible = false
	_pops.append([b, p])
	b.pressed.connect(func():
		var show_it := not p.visible
		_close_pops()
		p.visible = show_it
		p.move_to_front())


func _close_pops() -> void:
	for x in _pops:
		x[1].visible = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		for x in _pops:
			if x[1].visible and not x[1].get_global_rect().has_point(event.position) and not x[0].get_global_rect().has_point(event.position):
				x[1].visible = false
		_drag_from = event.position if get_viewport().gui_get_hovered_control() == null else Vector2.INF
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT) != 0:
		if _opts.visible and _drag_from != Vector2.INF and event.position.distance_to(_drag_from) > 10.0:
			_opts.visible = false # arrastando na casa: o cartão sai da frente e volta ao soltar
	elif event is InputEventMouseButton and not event.pressed:
		_drag_from = Vector2.INF
		_opts.visible = _group.get_pressed_button() != null


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_TAB and is_visible_in_tree():
		set_folded(not _folded)
		get_viewport().set_input_as_handled()


func _small(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "StatusLabel"
	parent.add_child(l)
	return l


func _heading(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "TitleLabel"
	parent.add_child(l)
	return l


# ---------- Em cima à esquerda: menu, desfazer e refazer ----------

func _build_top_left() -> void:
	var hb := _panel(PRESET_TOP_LEFT, Vector2(GAP, GAP))
	var mb := MenuButton.new()
	mb.text = "Menu"
	mb.icon = UiIcons.tex("menu")
	mb.flat = false
	mb.theme_type_variation = "GhostButton"
	hb.add_child(mb)
	var popup := mb.get_popup()
	for i in MENU_ITEMS.size():
		var it: Array = MENU_ITEMS[i]
		if it[0] == "-":
			popup.add_separator()
		else:
			popup.add_icon_item(UiIcons.tex(it[2], 18), it[1], i)
			popup.set_item_icon_modulate(popup.item_count - 1, UiTheme.ACCENT)
	popup.id_pressed.connect(func(i: int): action_pressed.emit(MENU_ITEMS[i][0]))
	hb.add_child(VSeparator.new())
	_btn(hb, "", "undo", "Desfazer (Ctrl+Z)", "RoundButton", func(): action_pressed.emit("undo"))
	_btn(hb, "", "redo", "Refazer (Ctrl+Y)", "RoundButton", func(): action_pressed.emit("redo"))


# ---------- Em cima à direita: hora, estação, tempo, foto, som e ajuda ----------

func _build_top_right() -> void:
	var hb := _panel(PRESET_TOP_RIGHT, Vector2(-GAP, GAP))
	_sky_btn = _btn(hb, "", "sun", "Hora do dia, estação e tempo", "GhostButton")
	_sky_btn.custom_minimum_size.x = 158
	_sky_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hb.add_child(VSeparator.new())
	_btn(hb, "Foto", "camera", "Modo foto (F)", "GhostButton", func(): photo_pressed.emit())
	_sound_btn = _btn(hb, "", "sound", "Ligar ou desligar os sons (M)", "RoundButton", func(): sound_toggled.emit(_sound_on))
	var help_btn := _btn(hb, "", "help", "Atalhos e ajuda", "RoundButton")
	_build_sky()
	_build_help(help_btn)


func _build_sky() -> void:
	var col := _panel(PRESET_TOP_RIGHT, Vector2(-GAP, 70), true, "PanelContainer")
	col.add_theme_constant_override("separation", 8)
	_popover(_sky_btn, col.get_parent())
	var head := HBoxContainer.new()
	col.add_child(head)
	_heading(head, "Hora do dia").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_label = _heading(head, "")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	col.add_child(hb)
	_time_slider = HSlider.new()
	_time_slider.max_value = 24.0
	_time_slider.step = 0.0
	_time_slider.focus_mode = Control.FOCUS_NONE # setas/WASD continuam movendo a câmera
	_time_slider.custom_minimum_size = Vector2(270, 24)
	_time_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_time_slider.tooltip_text = "Arraste para mudar a posição do sol. À noite as luzes acendem"
	hb.add_child(_time_slider)
	_time_play = _btn(hb, "", "play", "Deixar o tempo passar (1 hora a cada 2 segundos)", "RoundButton")
	_time_play.toggle_mode = true
	_time_play.toggled.connect(func(on: bool):
		_time_play.icon = UiIcons.tex("pause" if on else "play")
		set_process(on))
	for part in [["Estação", Catalog.SEASONS, SEASON_ICONS, _season_btns], ["Tempo", Catalog.WEATHERS, WEATHER_ICONS, _weather_btns]]:
		var before := col.get_child_count()
		_heading(col, part[0])
		var grid := GridContainer.new()
		grid.columns = 2 if part[1].size() == 4 else 3
		col.add_child(grid)
		for i in range(before, col.get_child_count()):
			_climate_nodes.append(col.get_child(i))
		var group := ButtonGroup.new()
		for it in part[1]:
			var b := _btn(grid, it[1], part[2][it[0]], "", "ChipButton", Callable(), 18)
			b.toggle_mode = true
			b.button_group = group
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size.y = 32
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			part[3][it[0]] = b
			b.pressed.connect(func():
				if part[3] == _season_btns:
					_season = it[0]
				else:
					_weather = it[0]
				_show_sky()
				climate_changed.emit(_season, _weather))
	_time_slider.value_changed.connect(_on_time_slider)
	_time_slider.value = 13.0


## Cenário pronto: estação e tempo são do cenário (só a hora continua livre).
func lock_climate(on: bool) -> void:
	for n in _climate_nodes:
		n.visible = not on


## Põe o relógio numa hora (o cenário abre nela).
func set_hour(h: float) -> void:
	_time_slider.value = h


func show_climate(season: String, weather: String) -> void:
	_season = season
	_weather = weather
	_show_sky()


func _show_sky() -> void:
	_mark(_season_btns.values(), _season_btns.keys().find(_season))
	_mark(_weather_btns.values(), _weather_btns.keys().find(_weather))
	var h := int(_time_slider.value) % 24
	var clock := "%02d:%02d" % [h, int(fposmod(_time_slider.value, 1.0) * 60.0)]
	_time_label.text = clock
	_sky_btn.text = "%s · %s" % [clock, _season_btns[_season].text]
	_sky_btn.icon = UiIcons.tex(WEATHER_ICONS[_weather] if _weather != "limpo" else ("sun" if h >= 6 and h < 18 else "moon"))


func _on_time_slider(v: float) -> void:
	_show_sky()
	time_changed.emit(v)


func _process(dt: float) -> void: # tempo passando (botão de tocar)
	_time_slider.set_value_no_signal(fmod(_time_slider.value + dt * 0.5, 24.0))
	_on_time_slider(_time_slider.value)


## Mostra se o som está ligado.
func show_sound(on: bool) -> void:
	_sound_on = on
	_sound_btn.icon = UiIcons.tex("sound" if on else "mute")


func _build_help(b: Button) -> void:
	var col := _panel(PRESET_TOP_RIGHT, Vector2(-GAP, 70), true, "PanelContainer")
	_popover(b, col.get_parent())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	for part in HELP:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		grid.add_child(v)
		_heading(v, part[0])
		for k in part[1]:
			var line := HBoxContainer.new()
			v.add_child(line)
			var key := Label.new()
			key.text = k[0]
			key.custom_minimum_size.x = 122
			key.add_theme_color_override("font_color", UiTheme.ACCENT.darkened(0.12))
			line.add_child(key)
			_small(line, k[1])


# ---------- Esquerda: ferramentas ----------

func _build_tools() -> void:
	var col := _panel(PRESET_TOP_LEFT, Vector2(GAP, 70), true)
	col.add_theme_constant_override("separation", 2)
	for t in TOOLS:
		var b := _btn(col, t[2], t[0], t[3], "RailButton", Callable(), 24)
		_stack_icon(b)
		_wire(b, t[0], "all", t[1])


func _stack_icon(b: Button) -> void:
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = Vector2(RAIL - 14, 50)


# ---------- Direita: andares e o que aparece ----------

func _build_view() -> void:
	var col := _panel(PRESET_TOP_RIGHT, Vector2(-GAP, 70), true)
	var l := _small(col, "Andar")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var track := PanelContainer.new()
	track.theme_type_variation = "SegTrack"
	col.add_child(track)
	var floors := VBoxContainer.new()
	floors.add_theme_constant_override("separation", 1)
	track.add_child(floors)
	var group := ButtonGroup.new()
	for i in range(BuildData.MAX_LEVEL, BuildData.MIN_EDIT - 1, -1): # o de cima fica em cima
		var b := _btn(floors, "Térreo" if i == 0 else "%dº" % i, "", BuildData.level_name(i) + "  (PgUp sobe, PgDn desce)", "SegButton")
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(RAIL - 20, 27)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb: StyleBox = theme.get_stylebox(st, "SegButton").duplicate()
			sb.content_margin_left = 2
			sb.content_margin_right = 2
			b.add_theme_stylebox_override(st, sb)
		b.toggled.connect(func(on): if on and not _muting: level_selected.emit(i))
		_level_btns[i] = b
	_roof_btn = _btn(col, "Telhado", "roof", "Mostrar ou esconder os telhados (T)", "ChipButton", Callable(), 24)
	_roof_btn.toggle_mode = true
	_roof_btn.toggled.connect(func(on): if not _muting: roofs_toggled.emit(on))
	_walls_btn = _btn(col, "Paredes", "walls_1", "", "ChipButton", func(): walls_cycled.emit(), 24)
	for b in [_roof_btn, _walls_btn]:
		_stack_icon(b)
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_constant_override("h_separation", 1)
	show_level(0, true)


## Mostra o andar ativo e se o telhado está visível (sem disparar sinais).
func show_level(level: int, roofs_on: bool) -> void:
	_muting = true
	_level_btns[clampi(level, BuildData.MIN_EDIT, BuildData.MAX_LEVEL)].button_pressed = true
	_roof_btn.button_pressed = roofs_on
	_muting = false


## Mostra no botão o modo das paredes (índice de View3D.WALL_MODE_NAMES).
func show_walls(mode: int) -> void:
	_walls_btn.icon = UiIcons.tex("walls_%d" % mode, 24)
	_walls_btn.tooltip_text = "Paredes: %s. Clique para trocar (P)" % View3D.WALL_MODE_NAMES[mode].to_lower()


# ---------- Recados ----------

func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.theme_type_variation = "Toast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	add_child(_toast)
	_toast.set_anchors_preset(PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status = Label.new()
	_status.theme_type_variation = "ToastLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_child(_status)


## Recado no topo da tela; some sozinho.
func set_status(text: String) -> void:
	_status.text = text
	var f := _status.get_theme_font("font")
	_status.custom_minimum_size.x = minf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 4.0, 500.0)
	_toast.offset_left = -30 # o meio do espaço livre entre os dois painéis de cima
	_toast.offset_right = -30
	_toast.offset_top = GAP + 4
	_toast.offset_bottom = GAP + 4
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.5 + text.length() * 0.04)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(_toast.hide)


# ---------- Cartão do item escolhido ----------

func _build_options() -> void:
	var col := _panel(PRESET_BOTTOM_LEFT, Vector2(GAP + RAIL + GAP, 0), true, "PanelContainer")
	col.add_theme_constant_override("separation", 8)
	_opts = col.get_parent()
	_opts.visible = false
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	_opts_icon = TextureRect.new()
	_opts_icon.custom_minimum_size = Vector2(34, 34)
	_opts_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_opts_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_opts_icon)
	_opts_title = _heading(head, "")
	_swatch_row = HBoxContainer.new()
	_swatch_row.add_theme_constant_override("separation", 6)
	head.add_child(_swatch_row)
	_variant_label = _small(head, "")
	_variant_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(head, "", "close", "Soltar (Esc)", "RoundButton", clear_selection, 16)

	_opts_row = HBoxContainer.new()
	_opts_row.add_theme_constant_override("separation", 12)
	col.add_child(_opts_row)
	var sw := _segment(_opts_row, PAINT_MODES, func(m): paint_mode_changed.emit(m))
	_rect_switch = sw[0]
	_switch_buttons = sw[1]
	_part_panel = _segment(_opts_row, PAINT_PARTS, func(p): paint_part_changed.emit(p))[0]
	var hs: Array = []
	for i in BuildData.WALL_HEIGHT_NAMES.size():
		hs.append([i, BuildData.WALL_HEIGHT_NAMES[i], "Altura das paredes que você vai construir (U). As prontas não mudam: para mudar uma, trace por cima dela"])
	_height_panel = _labeled(_opts_row, "Altura")
	_height_btns = _segment(_height_panel, hs, func(i): wall_height_picked.emit(i))[1]
	_light_panel = _labeled(_opts_row, "Força")
	_light_btns = _segment(_light_panel, Catalog.LIGHT_POWERS.map(func(p): return [p[1], p[0], "Força da luz (9 diminui · 0 aumenta)"]), func(p): light_power.emit(p))[1]
	_mark(_light_btns, 2)
	_build_kit_panel()
	_build_move_panel()
	_build_roof_panel()
	for c in _opts_row.get_children():
		c.visible = false
		c.visibility_changed.connect(_sync_options)
	_sync_options()

	_tip = RichTextLabel.new()
	_tip.bbcode_enabled = true
	_tip.fit_content = true
	_tip.scroll_active = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.custom_minimum_size = Vector2(500, 0)
	col.add_child(_tip)


func _labeled(parent: Control, text: String) -> HBoxContainer:
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 6)
	parent.add_child(g)
	_small(g, text)
	return g


## A linha de opções só ocupa espaço quando a ferramenta tem alguma.
func _sync_options() -> void:
	_opts_row.visible = _opts_row.get_children().any(func(c): return c.visible)


## Como usar a ferramenta. O que vem antes do primeiro " · " aparece em destaque.
func set_tip(text: String) -> void:
	if text == _tip_text:
		return
	_tip_text = text
	var parts := text.replace("[", "(").split(" · ", true, 1)
	_tip.text = "[color=#%s][b]%s[/b][/color]%s" % [UiTheme.TEXT.to_html(false), parts[0], (" · " + parts[1]) if parts.size() > 1 else ""]


## Tira a seleção da ferramenta atual.
func clear_selection() -> void:
	var b := _group.get_pressed_button()
	if b != null:
		b.button_pressed = false


# Ao trocar de botão o antigo desliga antes do novo ligar; só avisa se nada ficou marcado.
func _check_deselected() -> void:
	if _group.get_pressed_button() == null:
		_opts.visible = false
		tool_deselected.emit()


## Liga o botão de um item ou ferramenta ao resto da interface.
func _wire(b: Button, kind: String, id: String, name: String) -> void:
	var key := kind + ":" + id
	b.toggle_mode = true
	b.button_group = _group
	_names[key] = name
	if not _buttons.has(key):
		_buttons[key] = []
	_buttons[key].append(b)
	b.toggled.connect(func(on):
		if on:
			tool_selected.emit(kind, id)
			_show_item(kind, id)
		else:
			_check_deselected.call_deferred())


func _show_item(kind: String, id: String) -> void:
	_opts_key = kind + ":" + id
	_opts_title.text = _names[_opts_key]
	_opts.visible = true
	_height_panel.visible = kind == "room" or (kind == "wall" and BuildData.uses_height(id))
	_show_opts_icon()
	_show_swatches(kind, id)


func _show_opts_icon() -> void:
	var kind := _opts_key.get_slice(":", 0)
	var drawn := UiIcons.PATHS.has(kind) and not kind in ["ground", "floor", "paint"] # ferramenta: o mesmo desenho do botão dela
	_opts_icon.texture = UiIcons.tex(kind, 30) if drawn else _icons.get(_opts_key)
	_opts_icon.modulate = UiTheme.ACCENT if drawn else Color.WHITE


# ---------- Amostras de cor (variações) ----------

## Variações de cor de um item: [[nome, cor, segunda cor]].
static func _variants_of(kind: String, id: String) -> Array:
	match kind:
		"object":
			return Catalog.variants(id)
		"floor", "ground", "paint", "ceil":
			return Catalog.surface_variants(kind, id)
		"wall":
			return Catalog.wall_variants(id)
		"roof":
			return Catalog.roof_variants(id)
		"trim":
			return Catalog.V_TRIM
		"tint":
			return Catalog.V_TINT
		"lamp":
			return Catalog.V_LIGHT
	return []


## As variações do item escolhido, como bolinhas de cor.
func _show_swatches(kind: String, id: String) -> void:
	var vs: Array = _variants_of(kind, id)
	for c in _swatch_row.get_children():
		_swatch_row.remove_child(c)
		c.queue_free()
	_variant_label.text = ""
	if vs.size() <= 1:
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
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
				_variant_label.text = vs[i][0]
				variant_selected.emit(i))
		_swatch_row.add_child(b)
		buttons.append(b)
	if kind in ["tint", "lamp"]: # qualquer outra cor
		var cp := ColorPickerButton.new()
		cp.custom_minimum_size = Vector2(44, 28)
		cp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cp.focus_mode = Control.FOCUS_NONE
		cp.tooltip_text = "Escolher outra cor"
		cp.edit_alpha = false
		cp.color = Color("59b8b0")
		for sig in [cp.pressed, cp.color_changed]:
			sig.connect(func(_c = null):
				_variant_label.text = "Cor escolhida"
				custom_color.emit(cp.color.to_html(false)))
		_swatch_row.add_child(cp)
	buttons[clampi(_last_variant.get(key, 0), 0, buttons.size() - 1)].button_pressed = true


## Bolinha de cor: a escolhida ganha um anel terracota com um respiro claro.
func _swatch_style(c: Color, selected: bool, hover: bool) -> StyleBoxFlat:
	var sb := UiTheme.flat(c, 14, 2, UiTheme.EDGE.darkened(0.12) if not hover else UiTheme.ACCENT.lightened(0.2))
	if selected:
		sb.set_border_width_all(3)
		sb.border_color = UiTheme.CARD
		sb.shadow_color = UiTheme.ACCENT
		sb.shadow_size = 3
	return sb


# ---------- Opções de cada ferramenta ----------

## Quais modos o interruptor mostra (ex.: ["single", "area"]); vazio esconde.
## Se o modo marcado não existir na ferramenta nova, volta para "Individual".
func set_paint_modes(modes: Array) -> void:
	_rect_switch.visible = not modes.is_empty()
	var lost := false
	for i in PAINT_MODES.size():
		_switch_buttons[i].visible = PAINT_MODES[i][0] in modes
		lost = lost or (_switch_buttons[i].button_pressed and not _switch_buttons[i].visible)
	if lost:
		_switch_buttons[0].button_pressed = true


## Mostra a altura das paredes novas (índice de BuildData.WALL_HEIGHTS).
func show_wall_height(i: int) -> void:
	_mark(_height_btns, i)


func show_part_switch(on: bool) -> void:
	_part_panel.visible = on


var _light_panel: Control
var _light_btns: Array = []


func show_light_panel(on: bool) -> void:
	_light_panel.visible = on


## Passo na intensidade (teclas 9/0).
func step_light(dir: int) -> void:
	for i in _light_btns.size():
		if _light_btns[i].button_pressed:
			_light_btns[clampi(i + dir, 0, _light_btns.size() - 1)].button_pressed = true
			return


var _kit_row: HBoxContainer
var _kit_panel: Control
var _kit_del: Button
var _kit_id := ""


func _build_kit_panel() -> void:
	_kit_panel = HBoxContainer.new()
	_opts_row.add_child(_kit_panel)
	_btn(_kit_panel, "Girar", "rotate", "Vira o cômodo um quarto de volta (R)", "Button", func(): rotate_pressed.emit(), 16)
	_kit_del = _btn(_kit_panel, "Apagar do catálogo", "trash", "Não mexe nas casas em que ele já foi usado", "Button", func(): kit_delete.emit(_kit_id), 16)


## Opções do cômodo pronto escolhido ("" esconde).
func show_kit_panel(id: String) -> void:
	_kit_id = id
	_kit_panel.visible = id != ""
	_kit_del.visible = RoomKit.is_mine(id)


const MOVE_MODES := [["item", "Móveis", "Arraste um móvel, ou selecione vários"],
	["room", "Cômodo", "Leva o cômodo inteiro, com tudo o que tem dentro"],
	["wall", "Parede", "Empurra ou puxa uma parede para mudar o tamanho do cômodo"]]
var _move_panel: Control
var _move_btns: Array = []
var _sel_panel: Control
var _sel_label: Label


func _build_move_panel() -> void:
	var seg := _segment(_opts_row, MOVE_MODES, func(m): move_mode_changed.emit(m))
	_move_panel = seg[0]
	_move_btns = seg[1]
	_sel_panel = HBoxContainer.new()
	_opts_row.add_child(_sel_panel)
	_sel_label = _small(_sel_panel, "")
	for a in [["turn", "Girar", "rotate", "Gira todos juntos (R)"], ["copy", "Duplicar", "copy", "Pega uma cópia de todos: clique onde ela vai ficar"], ["delete", "Jogar fora", "trash", "Delete"]]:
		_btn(_sel_panel, a[1], a[2], a[3], "Button", func(): selection_action.emit(a[0]), 16)


func show_move_panel(on: bool, mode := "item") -> void:
	_move_panel.visible = on
	_mark(_move_btns, ["item", "room", "wall"].find(mode))


## Botões para os móveis selecionados (menos de 2 = esconde).
func show_selection(n: int) -> void:
	_sel_panel.visible = n > 1
	_sel_label.text = "%d móveis" % n


var _roof_panel: Control
var _roof_parts := {} # "tex", "pitch", "eave", "trim", "rot" -> controles


func _build_roof_panel() -> void:
	_roof_panel = HBoxContainer.new()
	_roof_panel.add_theme_constant_override("separation", 12)
	_opts_row.add_child(_roof_panel)
	_roof_choice("tex", "Telha", Catalog.ROOF_TEX)
	_roof_stepper("pitch", "Inclinação", "Inclinação do telhado (9 diminui · 0 aumenta)")
	_roof_stepper("eave", "Beiral", "Quanto o telhado passa da parede")
	_roof_choice("trim", "Borda", Catalog.ROOF_TRIMS)
	_roof_parts["rot"] = _btn(_roof_panel, "Girar", "rotate", "Vira o telhado para outro lado (R)", "Button", func(): roof_option.emit("rot", 1), 16)
	_btn(_roof_panel, "Cobrir a casa", "roof", "Telhado automático: cobre tudo o que ainda está sem telhado neste andar", "AccentButton", func(): roof_option.emit("auto", 1), 16)


func _roof_choice(key: String, text: String, list: Array) -> void:
	var g := _labeled(_roof_panel, text)
	_roof_parts[key + "_box"] = g
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for it in list:
		o.add_item(it[1])
	o.item_selected.connect(func(i: int): roof_option.emit(key, list[i][0]))
	g.add_child(o)
	_roof_parts[key] = o


func _roof_stepper(key: String, text: String, tip: String) -> void:
	var g := _labeled(_roof_panel, text)
	g.add_theme_constant_override("separation", 2)
	_roof_parts[key + "_box"] = g
	_btn(g, "", "minus", tip, "RoundButton", func(): roof_option.emit(key, -1), 14)
	var v := Label.new()
	v.custom_minimum_size = Vector2(32, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.add_child(v)
	_btn(g, "", "plus", tip, "RoundButton", func(): roof_option.emit(key, 1), 14)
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


# ---------- Catálogo ----------

func _build_catalog() -> void:
	_bar = PanelContainer.new()
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = GAP
	_bar.offset_right = -GAP
	_bar.offset_bottom = -GAP
	UiTheme.stitch(_bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_bar.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	col.add_child(head)
	var group := ButtonGroup.new()
	group.allow_unpress = true # na busca nenhuma aba fica marcada
	for i in TABS.size():
		var b := _btn(head, TABS[i][0], TABS[i][1], "", "TabButton")
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func():
			_tab_before_search = i
			clear_search()
			_open_tab(i)
			set_folded(false))
		_tab_btns.append(b)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_build_search(head)
	_fold_btn = _btn(head, "", "down", "Esconder ou mostrar o catálogo (Tab)", "RoundButton", func(): set_folded(not _folded))

	_tabs = TabContainer.new()
	_tabs.tabs_visible = false
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)

	_page([["paredes", "Paredes"], ["portas", "Portas"], ["janelas", "Janelas"], ["telhados", "Telhados"], ["escadas", "Escadas"],
		["colunas", "Colunas"], ["base", "Base da casa"], ["cercas", "Muros e cercas"]], {
		"paredes": [
			["wall", "wall", "Parede", "4a4f5a"],
			["room", "wall", "Cômodo", "4a4f5a"],
			["wall", "half_wall", "Meia parede", "8b909a"],
		],
		"portas": [
			["wall", "door", "Porta", "8a5a2b"],
			["wall", "door_panel", "Porta almofadada", "6b4a2b"],
			["wall", "door_glass", "Porta de vidro", "2b2b2e"],
			["wall", "door_modern", "Porta moderna", "3a3d44"],
			["wall", "door_barn", "Porta de celeiro", "a8473a"],
			["wall", "door_arch", "Porta em arco", "8a5a2b"],
			["wall", "door_rustic", "Porta rústica", "7a5434"],
			["wall", "door_shop", "Porta de loja", "2f5a44"],
			["wall", "door_linked", "Porta conexa", "8a5a2b"],
			["wall", "door_opening", "Passagem", "c9c1b3"],
			["wall", "door_archway", "Arco", "c9c1b3"],
		],
		"janelas": [
			["wall", "window", "Janela", "8fd3ff"],
			["wall", "window_colonial", "Janela colonial", "8fd3ff"],
			["wall", "window_shutters", "Janela com venezianas", "3d6b4a"],
			["wall", "window_round", "Janela redonda", "8fd3ff"],
			["wall", "window_tall", "Porta-janela", "8fd3ff"],
			["wall", "window_slim", "Janela basculante", "8fd3ff"],
			["wall", "window_shop", "Vitrine", "2f5a44"],
			["wall", "window_small", "Janela pequena", "8fd3ff"],
			["wall", "window_arched", "Janela em arco", "8fd3ff"],
			["wall", "window_linked", "Janela conexa", "8fd3ff"],
		],
		"telhados": [
			["roof", "roof_gable", "Telhado duas águas", "a8473a"],
			["roof", "roof_gable_side", "Duas águas (de lado)", "a8473a"],
			["roof", "roof_hip", "Telhado quatro águas", "6b5545"],
			["roof", "roof_shed", "Meia água", "c06a45"],
			["roof", "roof_mansard", "Mansarda", "4f5560"],
			["roof", "roof_curved", "Telhado curvo", "3d5a6b"],
			["roof", "roof_flat", "Laje", "d6d6d2"],
		],
		"escadas": [
			["object", "escada", "Escada", "a8794a"],
			["object", "escada_l", "Escada em L", "a8794a"],
			["object", "escada_u", "Escada em U", "a8794a"],
			["object", "escada_larga", "Escada larga", "e8dcc4"],
			["object", "escada_moderna", "Escada moderna", "c9a574"],
			["object", "escada_caracol", "Escada caracol", "8d939b"],
		],
		"colunas": [
			["object", "coluna", "Coluna quadrada", "f2efe8"],
			["object", "coluna_redonda", "Coluna redonda", "f2efe8"],
			["object", "coluna_classica", "Coluna clássica", "f4f1ea"],
			["object", "coluna_madeira", "Pilar de madeira", "8a5a2b"],
		],
		"base": [
			["found", "all", "Fundação", "9a9187"],
			["plat", "all", "Plataforma", "b9ad9c"],
		],
		"cercas": [
			["wall", "high_wall", "Muro alto", "33363d"],
			["wall", "fence", "Cerca", "a07a4a"],
			["wall", "gate", "Portão", "c9a46b"],
			["wall", "hedge", "Cerca viva", "4f8f45"],
		],
	})

	var paints := [] # um cartão por família, as cores aparecem ao escolher
	for f in Catalog.PAINT_FAMILIES:
		paints.append(["paint", f["id"], f["name"], f["variants"][0][1]])
	var trims := []
	for t in Catalog.TRIMS:
		trims.append(["trim", t, Catalog.TRIMS[t], Catalog.V_TRIM[0][1]])
	var ceils := []
	for f in Catalog.CEIL_FAMILIES:
		ceils.append(["ceil", f["id"], f["name"], f["variants"][0][1]])
	_page([["tinta", "Tintas e revestimentos"], ["acabamento", "Acabamentos"], ["teto", "Teto"]], {"tinta": paints, "acabamento": trims, "teto": ceils})

	var grounds := []
	for f in Catalog.GROUND_FAMILIES:
		grounds.append(["ground", f["id"], f["name"], f["variants"][0][1]])
	_page([["chao", "Cobertura do terreno"], ["agua", "Água"]], {"chao": grounds,
		"agua": [["lake", "all", "Lago", "4f9ac0"]]})

	var floors := {}
	for f in Catalog.FLOOR_FAMILIES:
		if not floors.has(f["cat"]):
			floors[f["cat"]] = []
		floors[f["cat"]].append(["floor", f["id"], f["name"], f["variants"][0][1]])
	_page(Catalog.FLOOR_CATEGORIES, floors)

	var objs := {}
	for id in Catalog.OBJECTS:
		var o: Dictionary = Catalog.OBJECTS[id]
		for cat in o["cats"]:
			if not objs.has(cat):
				objs[cat] = []
			objs[cat].append(["object", id, o["name"], o["color"]])
	_page(Catalog.OBJECT_CATEGORIES, objs)

	var kits := _page([], {})
	var top := kits.get_child(0) as HBoxContainer
	var keep := _btn(top, "Guardar um cômodo meu", "plus", "Copia um cômodo da sua casa para usar de novo", "SmallButton", Callable(), 16)
	_wire(keep, "keep", "all", "Guardar cômodo")
	_small(top, "Cômodos inteiros, já mobiliados. Os que você guardar aparecem aqui.")
	_kit_row = _card_row(kits, _kit_items())

	var res := _page([], {}) # resultados da busca
	_search_tab = _tabs.get_tab_count() - 1
	_search_count = _small(res.get_child(0), "")
	_btn(res.get_child(0), "Limpar a busca", "close", "", "ChipButton", clear_search, 14)
	_search_row = _card_row(res, [])

	for i in _tabs.get_tab_count(): # cada cartão sabe em que aba está (para o conta-gotas)
		for b in _tabs.get_tab_control(i).find_children("*", "Button", true, false):
			if b.button_group == _group:
				b.set_meta("tab", i)
	_open_tab(0)
	set_folded(false)


## Página de uma aba: a linha das categorias em cima e os itens embaixo.
## items_by_cat: {id da categoria: [itens]}.
func _page(categories: Array, items_by_cat: Dictionary) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	_tabs.add_child(page)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 2)
	chips.custom_minimum_size.y = 28
	page.add_child(chips)
	var group := ButtonGroup.new()
	for i in categories.size():
		var c: Array = categories[i]
		var row := _card_row(page, items_by_cat.get(c[0], []))
		var scroll := row.get_parent() as Control
		scroll.visible = i == 0
		var b := _btn(chips, c[1], "", "", "ChipButton")
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 0
		b.toggled.connect(func(on): scroll.visible = on)
		for card in row.get_children():
			card.set_meta("cat", b)
	return page


## Fila de cartões que rola de lado (a roda do mouse também rola).
func _card_row(parent: Control, items: Array) -> HBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	scroll.add_child(row)
	for it in items:
		_remember_item(it)
		row.add_child(_make_card(it))
	return row


## Cartão de um item (miniatura em cima, nome embaixo). it = [tipo, id, nome, cor].
func _make_card(it: Array) -> Button:
	var b := Button.new()
	b.theme_type_variation = "ItemCard"
	b.text = it[2]
	b.tooltip_text = it[2]
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(92, 122)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var sw := Panel.new() # mancha de cor (some quando a miniatura fica pronta)
	sw.add_theme_stylebox_override("panel", UiTheme.flat(Color.html(it[3]), 10))
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.anchor_right = 1.0
	sw.offset_left = 22
	sw.offset_right = -22
	sw.offset_top = 10
	sw.offset_bottom = 44
	b.add_child(sw)
	var key: String = it[0] + ":" + it[1]
	if not _buttons.has(key):
		_requests.append([it[0], it[1]])
	_wire(b, it[0], it[1], it[2])
	return b


func _open_tab(i: int) -> void:
	_tabs.current_tab = i
	_mark(_tab_btns, i)


## Recolhe o catálogo: sobra só a linha das abas, e a casa ganha espaço.
func set_folded(on: bool) -> void:
	_folded = on
	_tabs.visible = not on
	_fold_btn.icon = UiIcons.tex("up" if on else "down")
	var h := BAR_CLOSED if on else BAR_HEIGHT
	_bar.offset_top = -GAP - h
	for p in [[_opts, 8], [_filter_panel, 8]]:
		if p[0] != null:
			p[0].offset_top = -GAP - h - p[1]
			p[0].offset_bottom = p[0].offset_top


## Itens que precisam de miniatura: lista de [tipo, id].
func icon_requests() -> Array:
	return _requests


## Coloca a miniatura em todos os cartões desse item.
func set_icon(kind: String, id: String, tex: Texture2D) -> void:
	var key := kind + ":" + id
	_icons[key] = tex
	for b: Button in _buttons.get(key, []):
		_put_icon(b, tex)
	if key == _opts_key:
		_show_opts_icon()


func _put_icon(card: Button, tex: Texture2D) -> void:
	card.icon = tex
	card.get_child(0).hide() # a mancha de cor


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
		_open_tab(b.get_meta("tab"))
	if b.has_meta("cat"):
		(b.get_meta("cat") as Button).button_pressed = true
	if b.button_pressed:
		b.button_pressed = false # solta e marca de novo para avisar a ferramenta e as cores
	b.button_pressed = true
	var scroll := b.get_parent().get_parent() as ScrollContainer
	if scroll != null:
		scroll.ensure_control_visible.call_deferred(b)


# ---------- Cômodos prontos ----------

func _kit_items() -> Array:
	return RoomKit.list().map(func(k): return ["kit", k[0], k[1], "a8794a" if RoomKit.is_mine(k[0]) else "8d939b"])


## Refaz a aba depois de guardar ou apagar um. Retorna as miniaturas que faltam.
func refresh_kits() -> Array:
	clear_search()
	var tab: int = _kit_row.get_child(0).get_meta("tab")
	for b in _kit_row.get_children():
		if b.button_pressed:
			b.button_pressed = false
		_kit_row.remove_child(b)
		b.queue_free()
	for key in _buttons.keys():
		if key.begins_with("kit:"):
			_buttons.erase(key)
			_item_keys.erase(key)
	_items = _items.filter(func(it): return it["kind"] != "kit")
	_requests = _requests.filter(func(r): return r[0] != "kit")
	var need: Array = []
	for it in _kit_items():
		_remember_item(it)
		var b := _make_card(it)
		b.set_meta("tab", tab)
		_kit_row.add_child(b)
		var key: String = "kit:" + it[1]
		if _icons.has(key):
			_put_icon(b, _icons[key])
		else:
			need.append(["kit", it[1]])
	return need


## Miniatura velha (o cômodo foi guardado de novo com o mesmo nome).
func forget_icon(kind: String, id: String) -> void:
	_icons.erase(kind + ":" + id)


# ---------- Busca ----------

var _filter_panel: PanelContainer


func _build_search(head: Control) -> void:
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Buscar no catálogo…"
	_search_edit.right_icon = UiTheme.tinted("search", 16, UiTheme.TEXT_DIM)
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(210, 0)
	_search_edit.text_changed.connect(func(_t): _refresh_search())
	_search_edit.text_submitted.connect(func(_t): _search_edit.release_focus())
	_search_edit.focus_entered.connect(func(): set_folded(false))
	_search_edit.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			if _search_edit.text != "":
				_search_edit.clear()
				_refresh_search()
			_search_edit.release_focus()
			_search_edit.accept_event())
	head.add_child(_search_edit)
	_filter_btn = _btn(head, "Filtros", "filter", "Procurar por cor, cômodo ou estilo", "GhostButton")


## Filtros da busca: abrem em cima do botão.
func _build_filters() -> void:
	var col := _panel(PRESET_BOTTOM_RIGHT, Vector2(-GAP, 0), true, "PanelContainer")
	col.add_theme_constant_override("separation", 8)
	_filter_panel = col.get_parent()
	_popover(_filter_btn, _filter_panel)
	_heading(col, "Cor")
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for i in COLOR_NAMES.size():
		var b := _btn(grid, "", "", COLOR_NAMES[i], "Button")
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(28, 28)
		for st in [["normal", false, false], ["hover", false, true], ["pressed", true, false], ["hover_pressed", true, true]]:
			b.add_theme_stylebox_override(st[0], _swatch_style(Color(COLOR_SWATCH[i]), st[1], st[2]))
		b.pressed.connect(func():
			_search_color = i if b.button_pressed else -1
			_refresh_search())
		_color_btns.append(b)
	_heading(col, "Cômodo")
	_search_room = _filter_list(col, "Todos os cômodos", Catalog.OBJECT_CATEGORIES)
	_heading(col, "Estilo")
	_search_style = _filter_list(col, "Todos os estilos", Catalog.STYLES)
	_btn(col, "Limpar filtros", "close", "", "GhostButton", clear_search, 14)
	set_folded(_folded) # encaixa o painel acima do catálogo


func _filter_list(parent: Control, all: String, list: Array) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.add_item(all)
	for it in list:
		o.add_item(it[1])
	o.item_selected.connect(func(_i): _refresh_search())
	parent.add_child(o)
	return o


func clear_search() -> void:
	_search_edit.clear()
	_search_color = -1
	for b in _color_btns:
		b.set_pressed_no_signal(false)
	_search_room.select(0)
	_search_style.select(0)
	_refresh_search()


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
	if vs.is_empty():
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
	var color := _search_color
	var room := _search_room.selected - 1
	var style := _search_style.selected - 1
	var active := int(color >= 0) + int(room >= 0) + int(style >= 0)
	_filter_btn.text = "Filtros (%d)" % active if active > 0 else "Filtros"
	if words.is_empty() and color < 0 and room < 0 and style < 0:
		if _tabs.current_tab == _search_tab:
			_open_tab(_tab_before_search)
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
			_put_icon(b, _icons[key])
		_search_row.add_child(b)
		found += 1
	_search_count.text = "Nada encontrado. Tente outra palavra ou tire um filtro." if found == 0 \
		else ("1 item encontrado" if found == 1 else "%d itens encontrados" % found)
	_open_tab(_search_tab)
	set_folded(false)
