class_name ConfirmBox
extends Control
## Janelinha de pergunta por cima de tudo, no visual do jogo.
## Uso: confirm.ask("Título", "Texto", [["Salvar", "save"], ["Cancelar", "cancel"]])
##      var r: String = await confirm.answered
## O primeiro botão é o principal; Esc responde "cancel".

signal answered(answer: String)

var _title: Label
var _text: Label
var _row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # bloqueia o que está atrás
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.09, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(480, 0)
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	col.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(480, 0)
	col.add_child(_text)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_END
	_row.add_theme_constant_override("separation", 10)
	col.add_child(_row)


## options = [[texto do botão, resposta], ...]
func ask(title: String, text: String, options: Array) -> void:
	_title.text = title
	_text.text = text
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


func _answer(a: String) -> void:
	visible = false
	answered.emit(a)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_answer("cancel")
