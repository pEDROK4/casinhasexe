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
		if kind == "move" or kind == "erase":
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
	match id:
		"wall", "half_wall", "high_wall", "fence":
			return [id, id, id]
		"gate":
			return ["fence", "gate", "fence"]
		"door", "window":
			return ["wall", id, "wall"]
		"door_linked", "window_linked":
			return ["wall", id, id, "wall"]
	return [id]


## Ícones simples (sem 3D) para as ferramentas Mover e Demolir.
func _flat_icon(kind: String) -> Texture2D:
	var img := Image.create(OUT, OUT, false, Image.FORMAT_RGBA8)
	var c := OUT / 2
	if kind == "erase":
		var col := Color("e0564f")
		for i in range(12, OUT - 12):
			for t in range(-2, 3):
				_px(img, i + t, i, col)
				_px(img, i + t, OUT - 1 - i, col)
	else:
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


func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)
