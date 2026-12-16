class_name PhotoMode
extends Control
## Modo foto: some com a interface, deixa a câmera livre e grava a imagem em alta resolução
## em Documentos/Construtor de Casas/Fotos. A foto é desenhada à parte (SubViewport), então
## não depende do tamanho da janela.

signal closed()
signal shot() # para o som

const FRAMES := [["16:9", Vector2i(2560, 1440)], ["4:3", Vector2i(2400, 1800)], ["Quadrada", Vector2i(2000, 2000)], ["Em pé 9:16", Vector2i(1440, 2560)]]
const FILTERS := ["Sem filtro", "Quente", "Frio", "Vibrante", "Preto e branco", "Sépia", "Antiga"]
const FILTER_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform int mode = 0;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	if (mode == 1) c *= vec3(1.1, 1.0, 0.84);
	else if (mode == 2) c *= vec3(0.86, 0.98, 1.12);
	else if (mode == 3) c = (mix(vec3(g), c, 1.4) - 0.5) * 1.06 + 0.5;
	else if (mode == 4) c = vec3((g - 0.5) * 1.12 + 0.5);
	else if (mode == 5) c = g * vec3(1.12, 0.94, 0.72);
	else if (mode == 6) {
		c = mix(vec3(g), c, 0.65) * vec3(1.02, 0.95, 0.82) + vec3(0.07, 0.05, 0.06);
		c *= 1.0 - smoothstep(0.35, 0.85, distance(UV, vec2(0.5))) * 0.55;
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""

var view3d: View3D
var _frame := 0
var _filter: ColorRect
var _bars: Array = []
var _thirds: Control
var _bar: PanelContainer
var _msg: Label
var _flash: ColorRect
var _whole: Button
var _lens: HSlider
var _before := {} # câmera e modo de exibição de antes, para devolver ao sair
var _busy := false


static func dir() -> String:
	var d := SaveMenu.save_dir().path_join("Fotos")
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)
	return d


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # o mouse é da câmera
	visible = false
	_filter = _make_filter()
	add_child(_filter)
	for i in 4:
		var b := ColorRect.new()
		b.color = Color(0, 0, 0, 0.6)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		_bars.append(b)
	_thirds = Control.new()
	_thirds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thirds.visible = false
	_thirds.draw.connect(func():
		for k in [1.0 / 3.0, 2.0 / 3.0]:
			_thirds.draw_line(Vector2(_thirds.size.x * k, 0), Vector2(_thirds.size.x * k, _thirds.size.y), Color(1, 1, 1, 0.45))
			_thirds.draw_line(Vector2(0, _thirds.size.y * k), Vector2(_thirds.size.x, _thirds.size.y * k), Color(1, 1, 1, 0.45)))
	add_child(_thirds)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)

	_bar = PanelContainer.new()
	_bar.theme_type_variation = "Pill"
	add_child(_bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_bar.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var frame := OptionButton.new()
	for f in FRAMES:
		frame.add_item(f[0])
	frame.tooltip_text = "Formato da foto"
	frame.focus_mode = Control.FOCUS_NONE
	frame.item_selected.connect(func(i: int): _frame = i; _layout())
	row.add_child(frame)
	var filt := OptionButton.new()
	for f in FILTERS:
		filt.add_item(f)
	filt.tooltip_text = "Filtro de cor"
	filt.focus_mode = Control.FOCUS_NONE
	filt.item_selected.connect(_set_filter)
	row.add_child(filt)
	var l := Label.new()
	l.text = "Lente"
	row.add_child(l)
	_lens = HSlider.new()
	_lens.min_value = 20
	_lens.max_value = 85
	_lens.step = 1
	_lens.focus_mode = Control.FOCUS_NONE
	_lens.custom_minimum_size = Vector2(110, 24)
	_lens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lens.tooltip_text = "Para a esquerda aproxima, para a direita abre o ângulo"
	_lens.value_changed.connect(func(v: float): if view3d != null: view3d.cam.fov = v)
	row.add_child(_lens)
	var grid := _button(row, "Grade", "Linhas de terços para compor a foto (não saem na imagem)", func(): pass)
	grid.toggle_mode = true
	grid.toggled.connect(func(on: bool): _thirds.visible = on)
	_whole = _button(row, "Casa inteira", "Ligado: todos os andares, com paredes e telhado. Desligado: como você estava editando", func(): pass)
	_whole.toggle_mode = true
	_whole.toggled.connect(func(_on: bool): _apply_whole())
	var snap := _button(row, "Tirar foto", "Espaço", take)
	snap.theme_type_variation = "AccentButton"
	_button(row, "Abrir pasta", "Pasta das fotos", func(): OS.shell_open(dir()))
	_button(row, "Sair", "Esc ou F", close)
	_msg = Label.new()
	_msg.theme_type_variation = "StatusLabel"
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_msg)
	resized.connect(_layout)


func _button(parent: Control, text: String, tip: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(act)
	parent.add_child(b)
	return b


func _make_filter() -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = FILTER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	r.visible = false
	return r


func _set_filter(i: int) -> void:
	_filter.visible = i > 0
	(_filter.material as ShaderMaterial).set_shader_parameter("mode", i)


func open(v: View3D) -> void:
	view3d = v
	_before = {"target": v.target, "yaw": v.yaw, "pitch": v.pitch, "dist": v.dist, "fov": v.cam.fov, "all": v.all_levels, "roofs": v.show_roofs}
	v.free_cam = true
	v.clear_cursor()
	_lens.value = v.cam.fov
	_whole.set_pressed_no_signal(true)
	_apply_whole()
	_say("Arraste para girar · Shift+arrastar ou WASD move · roda aproxima · 9/0 desce e sobe a câmera · Espaço tira a foto")
	visible = true
	_layout()


func close() -> void:
	if not visible or _busy:
		return
	visible = false
	view3d.free_cam = false
	view3d.cam.fov = _before["fov"]
	view3d.all_levels = _before["all"]
	view3d.show_roofs = _before["roofs"]
	for k in ["target", "yaw", "pitch", "dist"]:
		view3d.set(k, _before[k])
	view3d._update_cam()
	view3d.mark_dirty()
	closed.emit()


func _apply_whole() -> void:
	view3d.all_levels = true if _whole.button_pressed else _before["all"]
	view3d.show_roofs = true if _whole.button_pressed else _before["roofs"]
	view3d.mark_dirty()


func _say(t: String) -> void:
	_msg.text = t
	_layout.call_deferred()


## Retângulo da tela que sai na foto.
func _crop() -> Rect2:
	var px: Vector2i = FRAMES[_frame][1]
	var a := float(px.x) / px.y
	var s := Vector2(size.y * a, size.y) if size.x / size.y > a else Vector2(size.x, size.x / a)
	return Rect2((size - s) / 2.0, s)


func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var r := _crop()
	var parts := [Rect2(0, 0, r.position.x, size.y), Rect2(r.end.x, 0, size.x - r.end.x, size.y),
		Rect2(0, 0, size.x, r.position.y), Rect2(0, r.end.y, size.x, size.y - r.end.y)]
	for i in 4:
		_bars[i].position = parts[i].position
		_bars[i].size = parts[i].size.max(Vector2.ZERO)
	_thirds.position = r.position
	_thirds.size = r.size
	_thirds.queue_redraw()
	_bar.reset_size()
	_bar.position = Vector2((size.x - _bar.size.x) / 2.0, size.y - _bar.size.y - 12.0)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if view3d.handle_camera_input(event, true):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE, KEY_F:
				if not event.echo:
					close()
			KEY_SPACE, KEY_ENTER:
				if not event.echo:
					take()
			KEY_9, KEY_KP_9, KEY_0, KEY_KP_0:
				var up := 1.0 if event.keycode in [KEY_0, KEY_KP_0] else -1.0
				view3d.target.y = clampf(view3d.target.y + 0.15 * up, -2.0, 14.0)
				view3d._update_cam()
			_:
				return
		get_viewport().set_input_as_handled()


func take() -> void:
	if _busy:
		return
	_busy = true
	var px: Vector2i = FRAMES[_frame][1]
	var sv := SubViewport.new()
	sv.size = px
	sv.world_3d = get_viewport().find_world_3d()
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var c := Camera3D.new()
	sv.add_child(c)
	c.global_transform = view3d.cam.global_transform
	c.near = view3d.cam.near
	c.far = view3d.cam.far
	# mesma abertura que aparece dentro do quadro (que pode ser mais baixo que a tela)
	c.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(view3d.cam.fov) / 2.0) * _crop().size.y / size.y))
	c.make_current()
	if _filter.visible:
		var f := _make_filter()
		f.material = _filter.material
		f.visible = true
		sv.add_child(f)
		f.size = px
	var img: Image = null
	if await _drawn():
		img = sv.get_texture().get_image()
	sv.queue_free()
	_busy = false
	if img == null or img.is_empty():
		_say("Não consegui tirar a foto agora: deixe a janela do jogo visível e tente de novo.")
		return
	var t := Time.get_datetime_dict_from_system()
	var stem := dir().path_join("foto %04d-%02d-%02d %02d-%02d-%02d" % [t["year"], t["month"], t["day"], t["hour"], t["minute"], t["second"]])
	var path := stem + ".png"
	var n := 2
	while FileAccess.file_exists(path): # duas no mesmo segundo
		path = "%s (%d).png" % [stem, n]
		n += 1
	if img.save_png(path) != OK:
		_say("Não foi possível gravar a foto em: " + path)
		return
	shot.emit()
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)
	_say("Foto salva: " + path)


## Dois quadros desenhados (o primeiro pode sair sem tudo), sem esperar para sempre.
func _drawn() -> bool:
	var n := [0]
	var mark := func(): n[0] += 1
	RenderingServer.frame_post_draw.connect(mark)
	for i in 40:
		await get_tree().process_frame
		if n[0] >= 3:
			break
	RenderingServer.frame_post_draw.disconnect(mark)
	return n[0] >= 2
