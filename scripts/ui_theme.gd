class_name UiTheme
extends RefCounted
## O visual da interface num lugar só: papel creme, texto marrom, terracota no que está
## escolhido. Para mudar o clima do jogo, mude as cores daqui.

const PAPER := Color("fbf3e4")       # painéis
const CARD := Color("fffbf3")        # cartões e botões em cima do papel
const CARD_HOVER := Color("fff0dc")
const SUNK := Color("f0e3cc")        # fundos rebaixados (interruptores, campos)
const EDGE := Color("e3d0b1")
const TEXT := Color("54402f")
const TEXT_DIM := Color("7d6650")
const ACCENT := Color("c8643f")      # terracota
const ACCENT_SOFT := Color("f7d8c4")
const SAGE := Color("6f8f62")
const SHADOW := Color(0.29, 0.19, 0.1, 0.26)

static var _fonts := {}


static func font(title := false, weight := 700) -> Font:
	var key := "%s%d" % [title, weight]
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = load("res://fonts/Fredoka.ttf" if title else "res://fonts/Nunito.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = f
	return _fonts[key]


static func flat(bg: Color, radius := 12, border := 0, border_col := Color.TRANSPARENT, h := 8.0, v := -1.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 10
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = h if v < 0.0 else v
	sb.content_margin_bottom = h if v < 0.0 else v
	return sb


## Linha tracejada por dentro do painel, como uma costura.
static func stitch(panel: Control) -> void:
	panel.draw.connect(func():
		var r := Rect2(Vector2.ZERO, panel.size).grow(-5.0)
		var pts := PackedVector2Array()
		var rad := 13.0
		for k in 4: # cantos arredondados
			var cc: Vector2 = [Vector2(r.end.x - rad, r.position.y + rad), r.end - Vector2(rad, rad), Vector2(r.position.x + rad, r.end.y - rad), r.position + Vector2(rad, rad)][k]
			for s in 7:
				pts.append(cc + Vector2.from_angle(-PI / 2.0 + (k + s / 6.0) * PI / 2.0) * rad)
		pts.append(pts[0])
		var run := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var l := a.distance_to(pts[i + 1])
			var d := (pts[i + 1] - a) / maxf(l, 0.001)
			var t := 0.0
			while t < l: # 6 de traço, 5 de espaço, sem reiniciar nas curvas
				var on := fmod(run, 11.0) < 6.0
				var step := minf(l - t, (6.0 if on else 11.0) - fmod(run, 11.0) + 0.001)
				if on:
					panel.draw_line(a + d * t, a + d * (t + step), Color(EDGE, 0.9), 1.5, true)
				t += step
				run += step)


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 14

	# painéis
	var panel := flat(PAPER, 20, 2, EDGE, 14)
	panel.shadow_color = SHADOW
	panel.shadow_size = 10
	panel.shadow_offset = Vector2(0, 4)
	t.set_stylebox("panel", "PanelContainer", panel)
	_variation(t, "Pill", "PanelContainer")
	var pill: StyleBoxFlat = panel.duplicate()
	pill.set_content_margin_all(7)
	t.set_stylebox("panel", "Pill", pill)
	_variation(t, "SideList", "PanelContainer") # fundo rebaixado (lista de casas)
	t.set_stylebox("panel", "SideList", flat(SUNK, 14, 0, Color.TRANSPARENT, 10))
	_variation(t, "SegTrack", "PanelContainer") # trilho dos interruptores
	t.set_stylebox("panel", "SegTrack", flat(SUNK, 13, 0, Color.TRANSPARENT, 3))
	_variation(t, "Toast", "PanelContainer") # recados no topo
	var toast := flat(TEXT, 18, 0, Color.TRANSPARENT, 18, 9)
	toast.shadow_color = SHADOW
	toast.shadow_size = 8
	t.set_stylebox("panel", "Toast", toast)

	# textos
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT_DIM)
	t.set_font("normal_font", "RichTextLabel", font(false, 600))
	t.set_font("bold_font", "RichTextLabel", font(false, 800))
	t.set_font_size("normal_font_size", "RichTextLabel", 13)
	t.set_font_size("bold_font_size", "RichTextLabel", 13)
	_label(t, "TitleLabel", TEXT, 18, font(true, 500))
	_label(t, "StatusLabel", TEXT_DIM, 13, font(false, 600))
	_label(t, "CountLabel", TEXT_DIM, 12, font(false, 600))
	_label(t, "ToastLabel", PAPER, 14, font())

	# botões: cada tipo = [normal, por cima, escolhido, escolhido por cima], cores do texto e margens
	_button(t, "Button", CARD, CARD_HOVER, ACCENT, 12, 12, 6, EDGE)
	_button(t, "AccentButton", ACCENT, ACCENT.lightened(0.1), ACCENT.darkened(0.12), 14, 16, 7, Color.TRANSPARENT, Color.WHITE)
	_button(t, "GhostButton", Color.TRANSPARENT, CARD_HOVER, ACCENT_SOFT, 12, 9, 6, Color.TRANSPARENT, TEXT, ACCENT.darkened(0.2))
	_button(t, "RoundButton", Color.TRANSPARENT, CARD_HOVER, ACCENT_SOFT, 12, 7, 7, Color.TRANSPARENT, TEXT, ACCENT.darkened(0.2))
	_button(t, "SegButton", Color.TRANSPARENT, Color(1, 1, 1, 0.45), CARD, 10, 12, 4, Color.TRANSPARENT, TEXT_DIM, ACCENT.darkened(0.12))
	_button(t, "TabButton", Color.TRANSPARENT, CARD_HOVER, ACCENT, 14, 13, 7, Color.TRANSPARENT, TEXT)
	_button(t, "ChipButton", Color.TRANSPARENT, CARD_HOVER, ACCENT_SOFT, 11, 10, 3, Color.TRANSPARENT, TEXT_DIM, ACCENT.darkened(0.2))
	_button(t, "RailButton", Color.TRANSPARENT, CARD_HOVER, ACCENT, 14, 4, 5, Color.TRANSPARENT, TEXT)
	_button(t, "ItemCard", CARD, CARD_HOVER, ACCENT_SOFT, 14, 6, 6, EDGE, TEXT, ACCENT.darkened(0.25))
	_button(t, "SmallButton", CARD, CARD_HOVER, ACCENT, 10, 10, 1, EDGE)
	for type in ["SegButton", "ChipButton", "SmallButton"]:
		t.set_font_size("font_size", type, 13)
	t.set_font("font", "TabButton", font(true, 500))
	t.set_font_size("font_size", "TabButton", 15)
	t.set_font_size("font_size", "RailButton", 11)
	t.set_constant("h_separation", "RailButton", 1)
	t.set_font_size("font_size", "ItemCard", 12)
	t.set_constant("icon_max_width", "ItemCard", 60)
	t.set_constant("h_separation", "ItemCard", 1)
	t.set_constant("line_spacing", "ItemCard", -4)
	for c in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_color("icon_%s_color" % c, "ItemCard", Color.WHITE) # miniaturas 3D: sem tingir
	for st in ["pressed", "hover_pressed"]:
		var sel: StyleBoxFlat = t.get_stylebox(st, "ItemCard")
		sel.set_border_width_all(3)
		sel.border_color = ACCENT

	# campos de texto
	t.set_stylebox("normal", "LineEdit", flat(CARD, 14, 2, EDGE, 12, 5))
	t.set_stylebox("focus", "LineEdit", flat(CARD, 14, 2, ACCENT, 12, 5))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXT_DIM, 0.8))
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.3))
	t.set_color("clear_button_color", "LineEdit", TEXT_DIM)
	t.set_icon("clear", "LineEdit", UiIcons.tex("close", 14))
	t.set_color("clear_button_color_pressed", "LineEdit", ACCENT)

	# listas que abrem
	t.set_icon("arrow", "OptionButton", UiIcons.tex("down", 14))
	t.set_constant("modulate_arrow", "OptionButton", 1)
	t.set_constant("arrow_margin", "OptionButton", 10)
	var pop := flat(PAPER, 14, 2, EDGE, 8)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("panel", "PopupPanel", pop)
	t.set_stylebox("hover", "PopupMenu", flat(ACCENT_SOFT, 9, 0, Color.TRANSPARENT, 8, 4))
	var line := StyleBoxLine.new()
	line.color = EDGE
	line.thickness = 2
	t.set_stylebox("separator", "PopupMenu", line)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", ACCENT.darkened(0.25))
	t.set_color("font_accelerator_color", "PopupMenu", TEXT_DIM)
	t.set_constant("v_separation", "PopupMenu", 9)
	t.set_constant("item_start_padding", "PopupMenu", 8)
	t.set_constant("item_end_padding", "PopupMenu", 10)
	for ic in ["radio_checked", "checked"]:
		t.set_icon(ic, "PopupMenu", tinted("check", 16, ACCENT))
	for ic in ["radio_unchecked", "unchecked"]:
		t.set_icon(ic, "PopupMenu", UiIcons.tex("blank", 16))

	# dicas ao passar o mouse
	t.set_stylebox("panel", "TooltipPanel", flat(TEXT, 10, 0, Color.TRANSPARENT, 10, 6))
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 13)

	# rolagem e controle deslizante
	for type in ["HScrollBar", "VScrollBar"]:
		var track := flat(Color(SUNK, 0.8), 4, 0, Color.TRANSPARENT, 3)
		t.set_stylebox("scroll", type, track)
		t.set_stylebox("scroll_focus", type, track)
		t.set_stylebox("grabber", type, flat(Color("d3b88f"), 4, 0, Color.TRANSPARENT, 3))
		t.set_stylebox("grabber_highlight", type, flat(ACCENT.lightened(0.2), 4, 0, Color.TRANSPARENT, 3))
		t.set_stylebox("grabber_pressed", type, flat(ACCENT, 4, 0, Color.TRANSPARENT, 3))
	t.set_stylebox("slider", "HSlider", flat(SUNK.darkened(0.06), 4, 0, Color.TRANSPARENT, 4))
	for st in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(st, "HSlider", flat(ACCENT.lightened(0.25), 4, 0, Color.TRANSPARENT, 4))
	for ic in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(ic, "HSlider", UiIcons.tex("knob", 20))
	for type in ["HSeparator", "VSeparator"]:
		var s: StyleBoxLine = line.duplicate()
		s.vertical = type == "VSeparator"
		t.set_stylebox("separator", type, s)

	var bare := StyleBoxEmpty.new() # as páginas do catálogo: quem desenha as abas é a Palette
	t.set_stylebox("panel", "TabContainer", bare)
	t.set_stylebox("tabbar_background", "TabContainer", bare)
	return t


static func _variation(t: Theme, name: String, base: String) -> void:
	t.set_type_variation(name, base)


static func _label(t: Theme, name: String, color: Color, size: int, f: Font) -> void:
	_variation(t, name, "Label")
	t.set_color("font_color", name, color)
	t.set_font_size("font_size", name, size)
	t.set_font("font", name, f)


static func _button(t: Theme, name: String, normal: Color, hover: Color, on: Color, radius: int, h: float, v: float,
		edge := Color.TRANSPARENT, text := TEXT, text_on := Color.WHITE) -> void:
	if name != "Button":
		_variation(t, name, "Button")
	var w := 2 if edge.a > 0.0 else 0
	var boxes := {"normal": flat(normal, radius, w, edge, h, v), "hover": flat(hover, radius, w, ACCENT.lightened(0.3) if w > 0 else edge, h, v),
		"pressed": flat(on, radius, w, on, h, v), "hover_pressed": flat(on.lightened(0.06), radius, w, on, h, v),
		"disabled": flat(Color(normal, normal.a * 0.5), radius, w, Color(edge, edge.a * 0.5), h, v), "focus": StyleBoxEmpty.new()}
	var colors := {"": text, "_hover": text, "_focus": text, "_pressed": text_on, "_hover_pressed": text_on, "_disabled": Color(text, 0.4)}
	for st in boxes:
		t.set_stylebox(st, name, boxes[st])
	for c in colors:
		t.set_color("font%s_color" % c, name, colors[c])
		t.set_color("icon%s_color" % (c if c != "" else "_normal"), name, colors[c])


## Ícone já colorido (onde o Godot não deixa o tema escolher a cor).
static func tinted(name: String, size: int, color: Color) -> Texture2D:
	var img := UiIcons.tex(name, size).get_image()
	img.clear_mipmaps()
	for y in img.get_height():
		for x in img.get_width():
			img.set_pixel(x, y, Color(color, img.get_pixel(x, y).a))
	var out := ImageTexture.create_from_image(img)
	out.set_size_override(Vector2i(size, size))
	return out
