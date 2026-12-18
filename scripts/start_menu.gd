class_name StartMenu
extends Control
## Menu inicial: cartão com título, a última casa salva e os botões. Fica por cima do bairro em 3D,
## que gira devagar ao fundo (quem gira a câmera é o main).

signal chosen(action: String) # "resume", "continue", "recover", "new:CxL", "scen:id", "demo", "load", "settings", "quit"

const SEASON_TINT := {"verao": Color("8fc274"), "outono": Color("d98a32"), "inverno": Color("cfe0e8"), "primavera": Color("f4a6c0")}

var _continue_btn: Button
var _resume_btn: Button
var _recover_btn: Button # só aparece se o jogo fechou sem salvar da última vez
var _continue_title: Label
var _last_label: Label
var _date_label: Label
var _frame: PanelContainer
var _thumb: TextureRect
var _scen_panel: Control # cartões dos cenários prontos (por cima de tudo)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var card := PanelContainer.new() # cartão de papel à esquerda; o bairro continua aparecendo
	add_child(card)
	card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.offset_left = 56
	card.offset_right = 56
	card.offset_top = 0
	card.offset_bottom = 0
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(30)
	sb.set_corner_radius_all(28)
	card.add_theme_stylebox_override("panel", sb)
	UiTheme.stitch(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(370, 0)
	card.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	col.add_child(top)
	top.add_child(UiIcons.rect("home", 64, UiTheme.ACCENT))
	var title := Label.new()
	title.text = "Construtor\nde Casas"
	title.theme_type_variation = "TitleLabel"
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_constant_override("line_spacing", -10)
	top.add_child(title)
	var sub := Label.new()
	sub.text = "Monte, decore e mobilie a casa dos seus sonhos"
	sub.theme_type_variation = "StatusLabel"
	sub.add_theme_font_size_override("font_size", 15)
	col.add_child(sub)
	_gap(col, 8)

	_resume_btn = _button(col, "Voltar para a construção", "right", "resume", true)
	# a última casa salva, com a foto dela
	_continue_btn = Button.new()
	_continue_btn.theme_type_variation = "AccentButton"
	_continue_btn.focus_mode = Control.FOCUS_NONE
	_continue_btn.custom_minimum_size = Vector2(0, 92)
	_continue_btn.pressed.connect(func(): chosen.emit("continue"))
	col.add_child(_continue_btn)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_continue_btn.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	_frame = PanelContainer.new() # moldura de foto
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.CARD, 8, 0, Color.TRANSPARENT, 4))
	row.add_child(_frame)
	_thumb = TextureRect.new()
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb.custom_minimum_size = Vector2(112, 63)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_frame.add_child(_thumb)
	var txt := VBoxContainer.new()
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.alignment = BoxContainer.ALIGNMENT_CENTER
	txt.add_theme_constant_override("separation", 0)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	_continue_title = Label.new()
	_continue_title.text = "Continuar"
	_continue_title.theme_type_variation = "TitleLabel"
	_continue_title.add_theme_font_size_override("font_size", 21)
	txt.add_child(_continue_title)
	_last_label = Label.new()
	_last_label.theme_type_variation = "StatusLabel"
	_last_label.clip_text = true
	_last_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	txt.add_child(_last_label)
	_date_label = Label.new()
	_date_label.theme_type_variation = "CountLabel"
	txt.add_child(_date_label)

	_recover_btn = _button(col, "Recuperar casa não salva", "life", "recover")
	_gap(col, 2)
	var new_btn := _button(col, "Nova casa", "plus", "")
	var sizes := HBoxContainer.new() # escolha do tamanho, aparece ao clicar
	sizes.add_theme_constant_override("separation", 6)
	sizes.visible = false
	col.add_child(sizes)
	for ls in BuildData.LOT_SIZES:
		var b := Button.new()
		b.text = "%s\n%d × %d" % [ls[0], ls[1], ls[2]]
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Terreno vazio de %d × %d" % [ls[1], ls[2]]
		b.pressed.connect(func(): chosen.emit("new:%dx%d" % [ls[1], ls[2]]))
		sizes.add_child(b)
	new_btn.pressed.connect(func(): sizes.visible = not sizes.visible)
	var scen_btn := _button(col, "Cenários prontos", "leaf", "")
	scen_btn.pressed.connect(func(): _scen_panel.visible = true)
	_button(col, "Minhas casas", "folder", "load")
	_button(col, "Casa de exemplo", "sofa", "demo")
	_button(col, "Configurações", "gear", "settings")
	_button(col, "Sair", "exit", "quit").theme_type_variation = "GhostButton"
	_build_scenarios()
	refresh()


## Tela dos cenários prontos: um cartão para cada, com a foto (quando houver), o tamanho
## e a estação. Os que ainda não estão prontos aparecem como "em breve".
func _build_scenarios() -> void:
	_scen_panel = Control.new()
	_scen_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scen_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_scen_panel.visible = false
	add_child(_scen_panel)
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.08, 0.06, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scen_panel.add_child(shade)
	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(26)
	sb.set_corner_radius_all(28)
	card.add_theme_stylebox_override("panel", sb)
	UiTheme.stitch(card)
	_scen_panel.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "Escolha um cenário"
	title.theme_type_variation = "TitleLabel"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := Button.new()
	back.text = "Voltar"
	back.icon = UiIcons.tex("close", 18)
	back.focus_mode = Control.FOCUS_NONE
	back.theme_type_variation = "GhostButton"
	back.pressed.connect(func(): _scen_panel.visible = false)
	head.add_child(back)
	var sub := Label.new()
	sub.text = "Cada lugar tem o seu tamanho, estação e clima. O terreno é plano e está vazio, pronto para construir."
	sub.theme_type_variation = "StatusLabel"
	col.add_child(sub)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	var seasons := {}
	for it in Catalog.SEASONS:
		seasons[it[0]] = it[1]
	for sc in Scenarios.LIST:
		grid.add_child(_scen_card(sc, seasons))


func _scen_card(sc: Dictionary, seasons: Dictionary) -> Button:
	var ok := Scenarios.ready(sc["id"])
	var b := Button.new()
	b.custom_minimum_size = Vector2(196, 168)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not ok
	b.tooltip_text = sc["desc"]
	b.pressed.connect(func():
		_scen_panel.visible = false
		chosen.emit("scen:" + sc["id"]))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var pic_path := "res://scenarios/%s.jpg" % sc["id"]
	if ResourceLoader.exists(pic_path):
		var tr := TextureRect.new()
		tr.texture = load(pic_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(180, 96)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(tr)
	else: # sem foto ainda: a cor da estação
		var cr := ColorRect.new()
		cr.color = SEASON_TINT.get(sc["season"], Color("8fc274"))
		cr.custom_minimum_size = Vector2(180, 96)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(cr)
	var name := Label.new()
	name.text = sc["name"]
	name.add_theme_font_size_override("font_size", 15)
	name.clip_text = true
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name)
	var info := Label.new()
	info.text = "%d × %d · %s" % [sc["size"][0], sc["size"][1], seasons.get(sc["season"], "")] if ok else "Em breve"
	info.theme_type_variation = "CountLabel"
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(info)
	if not ok:
		b.modulate = Color(1, 1, 1, 0.55)
	return b


func _gap(parent: Control, h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	parent.add_child(g)


func _button(parent: Control, text: String, icon: String, action: String, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiIcons.tex(icon, 22)
	b.add_theme_constant_override("h_separation", 12)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	if accent:
		b.theme_type_variation = "AccentButton"
	if action != "":
		b.pressed.connect(func(): chosen.emit(action))
	parent.add_child(b)
	return b


## Atualiza o "Continuar" com a casa salva mais recente. can_resume = veio do jogo
## (aparece o "Voltar para a construção", que não perde nada do que está montado).
func refresh(can_resume := false) -> void:
	if _continue_btn == null:
		return
	_resume_btn.visible = can_resume
	_continue_btn.theme_type_variation = "Button" if can_resume else "AccentButton"
	for l in [_continue_title, _last_label, _date_label]:
		l.add_theme_color_override("font_color", UiTheme.TEXT if can_resume else Color.WHITE)
	_continue_title.text = "Abrir a última salva" if can_resume else "Continuar"
	var rec := {} if can_resume else HouseFiles.recovery()
	_recover_btn.visible = not rec.is_empty()
	if _recover_btn.visible:
		_recover_btn.tooltip_text = "O jogo fechou sem salvar. Cópia automática de %s" % SaveMenu._date(rec["time"])
	var saves := SaveMenu.list_saves()
	_continue_btn.visible = not saves.is_empty()
	if saves.is_empty():
		return
	var s: Dictionary = saves[0]
	_last_label.text = s["name"]
	_date_label.text = SaveMenu._date(s["time"])
	_frame.visible = s["thumb"] != ""
	if _frame.visible:
		var img := Image.load_from_file(s["thumb"])
		if img != null and not img.is_empty():
			_thumb.texture = ImageTexture.create_from_image(img)
