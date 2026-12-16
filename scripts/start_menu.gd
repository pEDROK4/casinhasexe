class_name StartMenu
extends Control
## Menu inicial: título, botões e a última casa salva. Fica por cima do bairro em 3D,
## que gira devagar ao fundo (quem gira a câmera é o main).

signal chosen(action: String) # "resume", "continue", "recover", "new:CxL", "demo", "load", "quit"

var _continue_btn: Button
var _resume_btn: Button
var _recover_btn: Button # só aparece se o jogo fechou sem salvar da última vez
var _last_label: Label
var _thumb: TextureRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# degradê escuro na esquerda, para o texto ler bem por cima do bairro
	var grad := Gradient.new()
	grad.set_color(0, Color(0.05, 0.07, 0.12, 0.92))
	grad.set_color(1, Color(0.05, 0.07, 0.12, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.25, 0)
	gt.fill_to = Vector2(0.75, 0)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(90, 120)
	col.custom_minimum_size = Vector2(380, 0)
	add_child(col)

	var title := Label.new()
	title.text = "Construtor\nde Casas"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("line_spacing", -8)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Monte, decore e mobilie a casa dos seus sonhos"
	sub.theme_type_variation = "StatusLabel"
	sub.add_theme_font_size_override("font_size", 15)
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	col.add_child(gap)

	_resume_btn = _button(col, "Voltar para a construção", "resume", true)
	_continue_btn = _button(col, "Continuar a última casa", "continue", true)
	_last_label = Label.new()
	_last_label.theme_type_variation = "CountLabel"
	col.add_child(_last_label)
	_recover_btn = _button(col, "Recuperar casa não salva", "recover")
	var new_btn := _button(col, "Novo terreno vazio  ▸", "")
	var sizes := HBoxContainer.new() # escolha do tamanho, aparece ao clicar
	sizes.add_theme_constant_override("separation", 6)
	sizes.visible = false
	col.add_child(sizes)
	for ls in BuildData.LOT_SIZES:
		var b := Button.new()
		b.text = "%s\n%d × %d" % [ls[0], ls[1], ls[2]]
		b.custom_minimum_size = Vector2(90, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Terreno vazio de %d × %d" % [ls[1], ls[2]]
		b.pressed.connect(func(): chosen.emit("new:%dx%d" % [ls[1], ls[2]]))
		sizes.add_child(b)
	new_btn.pressed.connect(func():
		sizes.visible = not sizes.visible
		new_btn.text = "Novo terreno vazio  " + ("▾" if sizes.visible else "▸"))
	_button(col, "Começar com a casa de exemplo", "demo")
	_button(col, "Carregar casa…", "load")
	_button(col, "Sair", "quit")

	# miniatura da última casa salva (canto direito, embaixo)
	var card := PanelContainer.new()
	card.theme_type_variation = "Pill"
	add_child(card)
	card.anchor_left = 1.0
	card.anchor_top = 1.0
	card.anchor_right = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -340
	card.offset_top = -250
	card.offset_right = -30
	card.offset_bottom = -30
	var cv := VBoxContainer.new()
	card.add_child(cv)
	var cap := Label.new()
	cap.text = "Última casa salva"
	cap.theme_type_variation = "StatusLabel"
	cv.add_child(cap)
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = Vector2(288, 162)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cv.add_child(_thumb)
	_thumb.get_parent().get_parent().visible = false
	refresh()


func _button(parent: Control, text: String, action: String, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 46)
	b.add_theme_font_size_override("font_size", 17)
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
	_continue_btn.theme_type_variation = "" if can_resume else "AccentButton"
	var rec := {} if can_resume else HouseFiles.recovery()
	_recover_btn.visible = not rec.is_empty()
	if _recover_btn.visible:
		_recover_btn.tooltip_text = "O jogo fechou sem salvar. Cópia automática de %s" % SaveMenu._date(rec["time"])
	var saves := SaveMenu.list_saves()
	_continue_btn.disabled = saves.is_empty()
	var card := _thumb.get_parent().get_parent() as Control
	if saves.is_empty():
		_last_label.text = "Nenhuma casa salva ainda"
		card.visible = false
		return
	var s: Dictionary = saves[0]
	_last_label.text = "%s · %s" % [s["name"], SaveMenu._date(s["time"])]
	card.visible = s["thumb"] != ""
	if card.visible:
		var img := Image.load_from_file(s["thumb"])
		if img != null and not img.is_empty():
			_thumb.texture = ImageTexture.create_from_image(img)
