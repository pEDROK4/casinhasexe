class_name ConfirmBox
extends Control
## Janelinha de pergunta por cima de tudo, no visual do jogo.
## Uso: confirm.ask("Título", "Texto", [["Salvar", "save"], ["Cancelar", "cancel"]])
##      var r: String = await confirm.answered
## O primeiro botão é o principal; Esc responde "cancel".

signal answered(answer: String)

var typed := "" # o que foi digitado em prompt()
var _edit: LineEdit

var _title: Label
var _text: Label
var _row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # bloqueia o que está atrás
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.TEXT.darkened(0.5), 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	UiTheme.stitch(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(480, 0)
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", 22)
	col.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(480, 0)
	col.add_child(_text)
	_edit = LineEdit.new()
	_edit.custom_minimum_size = Vector2(0, 38)
	_edit.max_length = 60
	_edit.text_submitted.connect(func(_t): _answer("ok"))
	col.add_child(_edit)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_END
	_row.add_theme_constant_override("separation", 10)
	col.add_child(_row)


## options = [[texto do botão, resposta], ...]
func ask(title: String, text: String, options: Array) -> void:
	_title.text = title
	_text.text = text
	_edit.visible = false
	for b in _row.get_children():
		b.queue_free()
	for i in range(options.size() - 1, -1, -1): # o principal fica na direita
		var b := Button.new()
		b.text = options[i][0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(110, 38)
		if i == 0:
			b.theme_type_variation = "AccentButton"
		b.pressed.connect(_answer.bind(options[i][1]))
		_row.add_child(b)
	visible = true


## Pergunta com um campo de texto: responde "ok" (o texto fica em `typed`) ou "cancel".
func prompt(title: String, text: String, ok_text: String, suggestion := "") -> void:
	ask(title, text, [[ok_text, "ok"], ["Cancelar", "cancel"]])
	_edit.text = suggestion
	_edit.visible = true
	_edit.grab_focus()
	_edit.select_all()


func _answer(a: String) -> void:
	typed = _edit.text.strip_edges()
	_edit.release_focus()
	visible = false
	answered.emit(a)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_answer("cancel")
