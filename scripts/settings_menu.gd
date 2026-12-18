class_name SettingsMenu
extends Control
## Tela de Configurações: cartão no meio, com abas (Tela, Desempenho, Som, Câmera). Cada mudança
## é gravada na hora (GameSettings) e avisada por `changed`; quem aplica na cena é o main.
## Abre pelo botão "Configurações" do menu inicial (que também é o menu ☰ do jogo).

signal changed(key: String)
signal closed

const TABS := [["tela", "Tela"], ["desempenho", "Desempenho"], ["som", "Som"], ["camera", "Câmera"]]

var _pages := {}       # aba -> VBoxContainer
var _tab_btns := {}    # aba -> Button
var _refreshers: Array[Callable] = [] # cada controle sabe se mostrar de novo (depois do "Restaurar")
var _res_option: OptionButton
var _res_note: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.TEXT.darkened(0.5), 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	center.add_child(card)
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(26)
	sb.set_corner_radius_all(24)
	card.add_theme_stylebox_override("panel", sb)
	UiTheme.stitch(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(620, 0)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)
	head.add_child(UiIcons.rect("gear", 30, UiTheme.ACCENT))
	var title := Label.new()
	title.text = "Configurações"
	title.theme_type_variation = "TitleLabel"
	title.add_theme_font_size_override("font_size", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := Button.new()
	x.icon = UiIcons.tex("close", 20)
	x.theme_type_variation = "RoundButton"
	x.focus_mode = Control.FOCUS_NONE
	x.tooltip_text = "Fechar (Esc)"
	x.pressed.connect(close)
	head.add_child(x)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	col.add_child(tabs)
	var group := ButtonGroup.new()
	for t in TABS:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "TabButton"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_show_tab.bind(t[0]))
		tabs.add_child(b)
		_tab_btns[t[0]] = b

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	for t in TABS:
		var p := VBoxContainer.new()
		p.add_theme_constant_override("separation", 14)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pages.add_child(p)
		_pages[t[0]] = p
	_build_pages()

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	var reset := Button.new()
	reset.text = "Restaurar o padrão"
	reset.theme_type_variation = "GhostButton"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_reset)
	foot.add_child(reset)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	var ok := Button.new()
	ok.text = "Pronto"
	ok.theme_type_variation = "AccentButton"
	ok.custom_minimum_size = Vector2(120, 40)
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(close)
	foot.add_child(ok)
	_show_tab("tela")


func open() -> void:
	for r in _refreshers:
		r.call()
	visible = true


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _show_tab(id: String) -> void:
	for k in _pages:
		_pages[k].visible = k == id
	_tab_btns[id].button_pressed = true


func _build_pages() -> void:
	var p: VBoxContainer = _pages["tela"]
	_choice(p, "tela", "Modo", "Tela cheia usa a resolução do monitor (inclusive ultrawide 21:9 e 32:9)",
		[["janela", "Janela"], ["cheia", "Tela cheia"], ["exclusiva", "Tela cheia exclusiva"]])
	var res: Array = []
	for r in GameSettings.RESOLUTIONS:
		res.append(["%dx%d" % [r[0], r[1]], "%d × %d  (%s)" % r])
	_res_option = _choice(p, "resolucao", "Resolução da janela", "", res)
	_res_note = p.get_child(p.get_child_count() - 1).get_child(0).get_child(1)
	_refreshers.append(_update_res_note)
	_slider(p, "interface", "Tamanho da interface", "Botões e textos maiores ou menores (bom em telas grandes)",
		0.75, 1.5, 0.05, "%d%%", 100.0)
	_toggle(p, "vsync", "Sincronia vertical (VSync)", "Evita cortes na imagem ao girar a câmera")
	_choice(p, "fps_max", "Limite de quadros", "Menos quadros = menos calor e barulho no PC",
		[[30, "30 fps"], [60, "60 fps"], [120, "120 fps"], [144, "144 fps"], [0, "Sem limite"]])

	p = _pages["desempenho"]
	_slider(p, "escala_3d", "Resolução da cena 3D", "Abaixe se o jogo estiver pesado; a interface continua nítida",
		0.5, 1.0, 0.05, "%d%%", 100.0)
	_choice(p, "msaa", "Bordas suaves (antisserrilhado)", "Tira o serrilhado das bordas; 4x pesa mais",
		[[0, "Desligado"], [2, "2x"], [4, "4x"]])
	_choice(p, "sombras", "Sombras", "", [["alta", "Altas"], ["media", "Médias"], ["desligadas", "Desligadas"]])
	_toggle(p, "luz_preenchimento", "Luz de preenchimento",
		"Clareia o lado dos móveis que fica contra o sol. Desligar ganha uns 5% de fps")
	_choice(p, "lampadas", "Lâmpadas acesas ao mesmo tempo", "À noite, as mais perto da câmera iluminam de verdade",
		[[4, "4"], [8, "8"], [12, "12"], [16, "16"]])
	_toggle(p, "transito", "Carros e pedestres na rua", "")
	_toggle(p, "passaros", "Pássaros", "")

	p = _pages["som"]
	_slider(p, "volume_geral", "Volume geral", "", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(p, "volume_efeitos", "Efeitos", "Construir, pintar, colocar móveis", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(p, "volume_ambiente", "Som de fundo", "Chuva (e, mais para frente, a música)", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_note(p, "A tecla M liga e desliga todos os sons.")

	p = _pages["camera"]
	_slider(p, "camera_vel", "Velocidade da câmera", "WASD ou setas movem, Q e E giram", 0.4, 2.0, 0.1, "%d%%", 100.0)
	_note(p, "Botão do meio gira a câmera, a roda aproxima e afasta.")


# ---------- Linhas ----------

## Linha com o nome à esquerda (e uma dica embaixo) e o controle à direita.
func _row(parent: Control, label: String, hint: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	var txt := VBoxContainer.new()
	txt.add_theme_constant_override("separation", 0)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 16)
	txt.add_child(l)
	var h := Label.new()
	h.text = hint
	h.visible = hint != ""
	h.theme_type_variation = "StatusLabel"
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.custom_minimum_size = Vector2(300, 0)
	txt.add_child(h)
	return row


func _note(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "StatusLabel"
	parent.add_child(l)


func _choice(parent: Control, key: String, label: String, hint: String, options: Array) -> OptionButton:
	var row := _row(parent, label, hint)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(250, 38)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in options.size():
		o.add_item(str(options[i][1]))
		o.set_item_metadata(i, options[i][0])
	var show := func():
		var cur = GameSettings.get_value(key)
		o.select(-1)
		for i in options.size():
			if str(options[i][0]) == str(cur):
				o.select(i)
	show.call()
	_refreshers.append(show)
	o.item_selected.connect(func(i: int):
		GameSettings.set_value(key, o.get_item_metadata(i))
		if key == "tela":
			_update_res_note()
		changed.emit(key))
	row.add_child(o)
	return o


func _toggle(parent: Control, key: String, label: String, hint: String) -> void:
	var row := _row(parent, label, hint)
	var track := PanelContainer.new()
	track.theme_type_variation = "SegTrack"
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(track)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	track.add_child(hb)
	var group := ButtonGroup.new()
	var btns := []
	for v in [true, false]:
		var b := Button.new()
		b.text = "Ligado" if v else "Desligado"
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "SegButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(100, 32)
		b.pressed.connect(func():
			GameSettings.set_value(key, v)
			changed.emit(key))
		hb.add_child(b)
		btns.append(b)
	var show := func():
		var on := bool(GameSettings.get_value(key))
		btns[0].set_pressed_no_signal(on)
		btns[1].set_pressed_no_signal(not on)
	show.call()
	_refreshers.append(show)


## Barra deslizante; shown = formato do número ao lado, com o valor multiplicado por mult.
func _slider(parent: Control, key: String, label: String, hint: String, lo: float, hi: float, step: float,
		shown: String, mult: float) -> void:
	var row := _row(parent, label, hint)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hb)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false # a roda do mouse rola a lista, não mexe no valor
	s.custom_minimum_size = Vector2(190, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(s)
	var num := Label.new()
	num.custom_minimum_size = Vector2(50, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(num)
	var show := func():
		s.set_value_no_signal(float(GameSettings.get_value(key)))
		num.text = shown % roundi(s.value * mult)
	show.call()
	_refreshers.append(show)
	s.value_changed.connect(func(v: float):
		num.text = shown % roundi(v * mult)
		GameSettings.set_value(key, v)
		if key != "interface": # a interface muda ao soltar: mudar de tamanho embaixo do mouse confunde
			changed.emit(key))
	s.drag_ended.connect(func(_c: bool):
		if key == "interface":
			changed.emit(key))


## A resolução só vale no modo janela; em tela cheia vale a do monitor.
func _update_res_note() -> void:
	if _res_option == null:
		return
	var windowed := str(GameSettings.get_value("tela")) == "janela"
	_res_option.disabled = not windowed
	var scr := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	_res_note.text = "Escolha o tamanho da janela" if windowed else \
		"Em tela cheia vale a do monitor: %d × %d" % [scr.x, scr.y]
	_res_note.visible = true


func _reset() -> void:
	GameSettings.reset()
	for r in _refreshers:
		r.call()
	changed.emit("") # "" = tudo
