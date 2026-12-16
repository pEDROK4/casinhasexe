class_name SaveMenu
extends Control
## Janela própria de salvar/carregar (sem o explorador de arquivos do sistema).
## Todas as casas ficam numa pasta só (save_dir()); cada uma é um .json com uma
## miniatura .png do lado. No modo "load" só aparecem as casas dessa pasta.

signal save_requested(path: String)
signal load_requested(path: String)
signal closed()

const THUMB := Vector2i(384, 216)
const BAD_CHARS := ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]

var mode := "save"
var _title: Label
var _path_label: Label
var _grid: GridContainer
var _empty: Label
var _name_edit: LineEdit
var _spacer: Control
var _msg: Label
var _main_btn: Button
var _delete_btn: Button
var _group := ButtonGroup.new()
var _selected := ""        # caminho da casa escolhida na lista
var _confirm := ""         # ação esperando o segundo clique ("over:caminho" ou "del:caminho")


## Pasta das casas: Documentos/Construtor de Casas (ou a pasta de dados do jogo, se não houver Documentos).
static func save_dir() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	var dir := docs.path_join("Construtor de Casas") if docs != "" else ProjectSettings.globalize_path("user://saves")
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	return dir


## Casas salvas, da mais recente para a mais antiga: [{path, name, time, thumb}].
static func list_saves() -> Array:
	var out: Array = []
	var dir := save_dir()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() != "json":
			continue
		var path := dir.path_join(f)
		var png := path.get_basename() + ".png"
		out.append({"path": path, "name": f.get_basename(), "time": FileAccess.get_modified_time(path),
			"thumb": png if FileAccess.file_exists(png) else ""})
	out.sort_custom(func(a, b): return a["time"] > b["time"])
	return out


## Nome digitado -> caminho do arquivo (tira caracteres que o sistema não aceita).
static func path_for(name: String) -> String:
	var n := name.strip_edges()
	for ch in BAD_CHARS:
		n = n.replace(ch, "_")
	if n == "":
		n = "Minha casa"
	return save_dir().path_join(n + ".json")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # bloqueia o jogo atrás
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.TEXT.darkened(0.5), 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := PanelContainer.new()
	add_child(panel)
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	UiTheme.stitch(panel)
	panel.custom_minimum_size = Vector2(820, 560)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -410
	panel.offset_right = 410
	panel.offset_top = -280
	panel.offset_bottom = 280
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", 24)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	close.icon = UiIcons.tex("close", 18)
	close.theme_type_variation = "RoundButton"
	close.custom_minimum_size = Vector2(34, 34)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_menu)
	head.add_child(close)
	_path_label = Label.new()
	_path_label.theme_type_variation = "StatusLabel"
	_path_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_path_label.clip_text = true
	col.add_child(_path_label)

	var list_bg := PanelContainer.new()
	list_bg.theme_type_variation = "SideList"
	list_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(list_bg)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_bg.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	inner.add_child(_grid)
	_empty = Label.new()
	_empty.text = "Nenhuma casa salva ainda."
	_empty.theme_type_variation = "StatusLabel"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.custom_minimum_size = Vector2(0, 120)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inner.add_child(_empty)

	_msg = Label.new()
	_msg.theme_type_variation = "StatusLabel"
	_msg.add_theme_color_override("font_color", UiTheme.ACCENT.darkened(0.1))
	col.add_child(_msg)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Nome da casa"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0, 38)
	_name_edit.text_submitted.connect(func(_t): _on_main())
	_name_edit.text_changed.connect(func(_t): _confirm = ""; _msg.text = "")
	foot.add_child(_name_edit)
	_spacer = Control.new() # no modo carregar (sem o campo de nome) empurra os botões para a direita
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_spacer)
	_delete_btn = Button.new()
	_delete_btn.text = "Excluir"
	_delete_btn.icon = UiIcons.tex("trash", 18)
	_delete_btn.focus_mode = Control.FOCUS_NONE
	_delete_btn.custom_minimum_size = Vector2(110, 38)
	_delete_btn.pressed.connect(_on_delete)
	foot.add_child(_delete_btn)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.custom_minimum_size = Vector2(110, 38)
	cancel.pressed.connect(close_menu)
	foot.add_child(cancel)
	_main_btn = Button.new()
	_main_btn.theme_type_variation = "AccentButton"
	_main_btn.focus_mode = Control.FOCUS_NONE
	_main_btn.custom_minimum_size = Vector2(130, 38)
	_main_btn.pressed.connect(_on_main)
	foot.add_child(_main_btn)


## Abre no modo "save" (com o nome sugerido) ou "load".
func open(m: String, suggested_name := "") -> void:
	mode = m
	_confirm = ""
	_msg.text = ""
	_selected = ""
	var saving := mode == "save"
	_title.text = "Salvar casa" if saving else "Minhas casas"
	_path_label.text = "Pasta: " + save_dir()
	_name_edit.visible = saving
	_spacer.visible = not saving
	_name_edit.text = suggested_name
	_main_btn.text = "Salvar" if saving else "Abrir"
	_delete_btn.visible = true
	_refresh()
	visible = true
	if saving:
		_name_edit.grab_focus()
		_name_edit.caret_column = _name_edit.text.length()


func close_menu() -> void:
	visible = false
	_name_edit.release_focus()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_menu()
		get_viewport().set_input_as_handled()


## Monta os cartões das casas salvas (miniatura, nome e data).
func _refresh() -> void:
	for c in _grid.get_children():
		c.queue_free()
	var saves := list_saves()
	_empty.visible = saves.is_empty()
	_delete_btn.disabled = true
	_main_btn.disabled = mode == "load"
	for s in saves:
		var b := Button.new()
		b.theme_type_variation = "ItemCard"
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(250, 190)
		b.tooltip_text = s["path"]
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 8
		v.offset_right = -8
		v.offset_top = 8
		v.offset_bottom = -6
		v.add_theme_constant_override("separation", 2)
		b.add_child(v)
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.custom_minimum_size = Vector2(0, 128)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if s["thumb"] != "":
			var img := Image.load_from_file(s["thumb"])
			if img != null and not img.is_empty():
				tr.texture = ImageTexture.create_from_image(img)
		else: # salva sem foto
			tr.texture = UiIcons.tex("home", 48)
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.modulate = UiTheme.EDGE
		v.add_child(tr)
		var nm := Label.new()
		nm.text = s["name"]
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.clip_text = true
		v.add_child(nm)
		var dt := Label.new()
		dt.text = _date(s["time"])
		dt.theme_type_variation = "CountLabel"
		dt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(dt)
		var path: String = s["path"]
		var nme: String = s["name"]
		b.toggled.connect(func(on):
			if on:
				_selected = path
				_confirm = ""
				_msg.text = ""
				_delete_btn.disabled = false
				_main_btn.disabled = false
				if mode == "save":
					_name_edit.text = nme)
		b.gui_input.connect(func(ev): # clique duplo: carrega / salva por cima
			if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT:
				_selected = path
				if mode == "save":
					_name_edit.text = nme
				_on_main())
		_grid.add_child(b)


static func _date(unix: int) -> String:
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	return "%02d/%02d/%04d às %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


func _on_main() -> void:
	if mode == "save":
		var path := path_for(_name_edit.text)
		if FileAccess.file_exists(path) and _confirm != "over:" + path:
			_confirm = "over:" + path
			_msg.text = "Já existe uma casa chamada \"%s\". Clique em Salvar de novo para substituir." % path.get_file().get_basename()
			return
		visible = false
		_name_edit.release_focus()
		save_requested.emit(path)
	else:
		if _selected == "":
			_msg.text = "Escolha uma casa na lista."
			return
		visible = false
		load_requested.emit(_selected)


func _on_delete() -> void:
	if _selected == "":
		return
	if _confirm != "del:" + _selected:
		_confirm = "del:" + _selected
		_msg.text = "Clique em Excluir de novo para apagar \"%s\" de vez." % _selected.get_file().get_basename()
		return
	DirAccess.remove_absolute(_selected)
	for extra in [_selected.get_basename() + ".png", HouseFiles.backup_path(_selected)]:
		if FileAccess.file_exists(extra):
			DirAccess.remove_absolute(extra)
	_msg.text = "Casa apagada."
	_selected = ""
	_confirm = ""
	_refresh()
