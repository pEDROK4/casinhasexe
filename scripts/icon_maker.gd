class_name IconMaker
extends Node
## Gera as miniaturas dos botões renderizando cada item com o próprio motor 3D
## (assim a prévia sempre bate com o que aparece no jogo).

signal icon_ready(kind: String, id: String, tex: Texture2D)

const SIZE := 192 # renderização (maior, depois reduzida: fica mais suave)
const OUT := 64   # tamanho final do ícone


## requests: lista de [kind, id]. Emite icon_ready aos poucos, conforme renderiza.
func generate(requests: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return # sem tela não há o que renderizar
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var v3 := View3D.new()
	v3.shadows = false
	v3.transparent = true
	v3.surroundings = false
	vp.add_child(v3)
	v3.cam.fov = 28.0
	v3.yaw = deg_to_rad(30)
	v3.pitch = deg_to_rad(32)
	v3.set_active(true)

	for r in requests:
		var kind: String = r[0]
		var id: String = r[1]
		var tex: Texture2D = null
		if kind == "move" or kind == "erase" or kind == "pick":
			tex = _flat_icon(kind)
		else:
			var spec := _spec(kind, id)
			if spec.is_empty():
				continue
			v3.data = spec["data"]
			v3.terrain = spec["terrain"]
			v3.rebuild()
			var dist: float = float(spec["radius"]) / tan(deg_to_rad(v3.cam.fov / 2.0)) * 1.0
			v3.frame(spec["center"], dist)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			if img == null or img.is_empty():
				continue
			img.resize(OUT, OUT, Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
		icon_ready.emit(kind, id, tex)
	vp.queue_free()


## Monta uma mini-cena com só aquele item e diz onde apontar a câmera.
func _spec(kind: String, id: String) -> Dictionary:
	match kind:
		"object":
			var sz := Catalog.size_tiles(id)
			var d := BuildData.new(4, 4)
			var pos := Vector2i(roundi((4.0 - sz.x) / 2.0 * BuildData.SUB), roundi((4.0 - sz.y) / 2.0 * BuildData.SUB))
			d.force_place(id, pos, 0) # sem regras: a miniatura não tem piscina, mas a boia precisa aparecer
			var h := Models.height(id)
			var elev := d.elevation_for(id, pos, 0) # itens de parede ficam no alto
			return {"data": d, "terrain": false, "center": Vector3(2, elev + h / 2.0, 2),
				"radius": 0.5 * sqrt(sz.x * sz.x + sz.y * sz.y + h * h)}
		"wall":
			var row := _wall_row(id)
			var d := BuildData.new(row.size() + 4, 3)
			for i in row.size():
				d.hwalls[1][2 + i] = row[i]
			return {"data": d, "terrain": false, "center": Vector3(2 + row.size() / 2.0, 0.7, 1.0),
				"radius": row.size() * 0.4 + 0.35}
		"paint": # um pedaço de parede com essa pintura na frente
			var d := BuildData.new(4, 3)
			for x in range(1, 3):
				d.hwalls[1][x] = "wall"
				d.paint[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = id
			return {"data": d, "terrain": false, "center": Vector3(2.0, 0.75, 1.0), "radius": 1.05}
		"trim": # pedaço de parede bege com o acabamento branco na frente
			var d := BuildData.new(4, 3)
			for x in range(1, 3):
				d.hwalls[1][x] = "wall"
				d.paint[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = "tinta:3" if Catalog.PAINTS.has("tinta:3") else "tinta"
				d.trims[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = {id: "f4f1ea"}
			return {"data": d, "terrain": false, "center": Vector3(2.0, 0.75, 1.0), "radius": 1.05}
		"terrain", "lake": # morrinho de grama (ou laguinho)
			var d := BuildData.new(4, 4)
			for y in 5:
				for x in 5:
					var dd := Vector2(x, y).distance_to(Vector2(2, 2))
					var h := maxf(0.0, 1.0 - dd / 2.2)
					d.theight[y][x] = {"raise": h, "lower": -h, "flatten": h * 0.25, "smooth": h * 0.6, "base": minf(h * 2.0, 0.8)}.get(id, 0.0)
			if kind == "lake":
				d.set_lakes([Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)], true)
			return {"data": d, "terrain": true, "center": Vector3(2.0, 0.1, 2.0), "radius": 2.0}
		"found", "plat": # bloco elevado com piso de madeira (e uma portinha com degraus na fundação)
			var d := BuildData.new(4, 4)
			for y in range(1, 3):
				for x in range(1, 3):
					d.floors[y][x] = "madeira"
					if kind == "found":
						d.found[BuildData._ck(Vector2i(x, y))] = true
					else:
						d.plat[BuildData._ck(Vector2i(x, y))] = 0.45
			if kind == "found":
				d.hwalls[3][1] = "door_opening"
			return {"data": d, "terrain": true, "center": Vector3(2.0, 0.3, 2.0), "radius": 1.7}
		"roof": # casinha 2 x 2 com esse telhado
			var d := BuildData.new(4, 4)
			for k in range(1, 3):
				d.hwalls[1][k] = "wall"
				d.hwalls[3][k] = "wall"
				d.vwalls[k][1] = "wall"
				d.vwalls[k][3] = "wall"
			d.roofs.append(BuildData.make_roof(Rect2i(1, 1, 2, 2), 0, id, Catalog.ROOF_STYLES[id]["color"], {"trim": "f4f1ea"}))
			return {"data": d, "terrain": false, "center": Vector3(2.0, 1.5, 2.0), "radius": 1.9}
		"room": # quatro paredes fechando um cômodo 3 x 2, com piso
			var d := BuildData.new(5, 4)
			for x in range(1, 4):
				d.hwalls[1][x] = "wall"
				d.hwalls[3][x] = "wall"
				for y in range(1, 3):
					d.floors[y][x] = "madeira"
			for y in range(1, 3):
				d.vwalls[y][1] = "wall"
				d.vwalls[y][4] = "wall"
			return {"data": d, "terrain": true, "center": Vector3(2.5, 0.4, 2.0), "radius": 2.0}
		"floor", "ground":
			var d := BuildData.new(3, 3)
			for y in 3:
				for x in 3:
					if kind == "floor":
						d.floors[y][x] = id
					else:
						d.ground[y][x] = id
			return {"data": d, "terrain": true, "center": Vector3(1.5, 0, 1.5), "radius": 2.0}
	return {}


## Trecho de aresta que mostra o item em contexto (portas/janelas entre paredes, etc.).
func _wall_row(id: String) -> Array:
	if id.begins_with("door") or id.begins_with("window"):
		return ["wall", id, id, "wall"] if id.ends_with("_linked") else ["wall", id, "wall"]
	match id:
		"wall", "half_wall", "high_wall", "fence", "hedge":
			return [id, id, id]
		"gate":
			return ["fence", "gate", "fence"]
		"door", "window":
			return ["wall", id, "wall"]
		"door_linked", "window_linked":
			return ["wall", id, id, "wall"]
	return [id]


## Ícones desenhados (sem 3D) para as ferramentas: mover (setas), conta-gotas e marreta.
func _flat_icon(kind: String) -> Texture2D:
	var img := Image.create(OUT, OUT, false, Image.FORMAT_RGBA8)
	var c := OUT / 2
	match kind:
		"erase": # marreta: cabo de madeira na diagonal e cabeça de ferro
			_rot_rect(img, Vector2(27, 37), 4.0, 22.0, PI / 4.0, Color("b07a45"))
			_rot_rect(img, Vector2(42, 22), 14.0, 8.0, PI / 4.0, Color("8a929c"))
			_rot_rect(img, Vector2(42, 22), 12.0, 5.0, PI / 4.0, Color("c3cad2"))
			_rot_rect(img, Vector2(14, 50), 5.0, 6.0, PI / 4.0, Color("e0564f"))
		"pick": # conta-gotas: bulbo de borracha, corpo de vidro e a ponta com uma gota
			_rot_rect(img, Vector2(30, 34), 5.5, 15.0, PI / 4.0, Color("9fd8f0"))
			_rot_rect(img, Vector2(30, 34), 3.0, 13.0, PI / 4.0, Color("e0a030"))
			_rot_rect(img, Vector2(17, 47), 2.0, 6.0, PI / 4.0, Color("dfe6ec"))
			_rot_rect(img, Vector2(43, 21), 7.5, 4.0, PI / 4.0, Color("c0392b"))
			for y in OUT:
				for x in OUT:
					if Vector2(x, y).distance_to(Vector2(49, 15)) < 7.5:
						_px(img, x, y, Color("e0564f"))
					if Vector2(x, y).distance_to(Vector2(11, 55)) < 3.5:
						_px(img, x, y, Color("e0a030"))
		_:
			var col := Color("5b9bf0")
			for i in range(10, OUT - 10):
				for t in range(-2, 3):
					_px(img, c + t, i, col)
					_px(img, i, c + t, col)
			for k in range(10): # pontas de seta nos quatro lados
				for dx in range(-k, k + 1):
					_px(img, c + dx, 4 + k, col)
					_px(img, c + dx, OUT - 5 - k, col)
					_px(img, 4 + k, c + dx, col)
					_px(img, OUT - 5 - k, c + dx, col)
	return ImageTexture.create_from_image(img)


## Retângulo girado (meia-largura hw, meia-altura hh) pintado pixel a pixel.
func _rot_rect(img: Image, center: Vector2, hw: float, hh: float, ang: float, col: Color) -> void:
	for y in OUT:
		for x in OUT:
			var d := (Vector2(x, y) - center).rotated(-ang)
			if absf(d.x) <= hw and absf(d.y) <= hh:
				_px(img, x, y, col)


func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)
