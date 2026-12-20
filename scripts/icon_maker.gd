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
		var spec := _spec(kind, id)
		if spec.is_empty():
			continue
		v3.data = spec["data"]
		v3.terrain = spec["terrain"]
		v3.pitch = deg_to_rad(spec.get("pitch", 32.0))
		v3.rebuild()
		var dist: float = float(spec["radius"]) / tan(deg_to_rad(v3.cam.fov / 2.0)) * 1.0
		v3.frame(spec["center"], dist)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if img == null or img.is_empty():
			continue
		img.resize(OUT, OUT, Image.INTERPOLATE_LANCZOS)
		var tex := ImageTexture.create_from_image(img)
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
			var ctr := Vector3(2, elev + h / 2.0, 2)
			var rad := 0.5 * sqrt(sz.x * sz.x + sz.y * sz.y + h * h)
			var box := AABB()
			for part in Models.parts(id):
				box = box.merge(AABB(part[0] - part[1] / 2.0, part[1]))
			if box.size.x > sz.x + 0.25 or box.size.z > sz.y + 0.25: # sai bem do lugar que ocupa (toldo, placa de bandeira, ombrelone)
				ctr = Vector3(2, elev, 2) + box.get_center()
				rad = box.size.length() / 2.0
			return {"data": d, "terrain": false, "center": ctr,
				"pitch": -14.0 if Catalog.mount(id) == "ceiling" else 32.0, # luminária de teto se vê de baixo
				"radius": rad}
		"ceil": # canto de um cômodo visto de baixo
			var d := BuildData.new(4, 4)
			var up := d._empty_level()
			for y in range(1, 3):
				for x in range(1, 3):
					up["floors"][y][x] = "madeira"
					d.ceils[BuildData._ck(Vector2i(x, y))] = id
			d._stash[1] = up
			for k in range(1, 3):
				for e in [Vector3i(k, 1, 0), Vector3i(1, k, 1)]:
					d.set_wall_edge(e, "wall")
					d.paint[BuildData.paint_key(e, 1)] = "tinta:3"
			return {"data": d, "terrain": false, "center": Vector3(1.9, 1.1, 1.9), "radius": 1.45, "pitch": -24.0}
		"wall":
			var row := _wall_row(id)
			var d := BuildData.new(row.size() + 4, 3)
			for i in row.size():
				d.hwalls[1][2 + i] = row[i]
			return {"data": d, "terrain": false, "center": Vector3(2 + row.size() / 2.0, 0.7, 1.0),
				"radius": row.size() * 0.4 + 0.35}
		"kit": # o cômodo pronto inteiro, sem a parede da frente tampando
			var kit := RoomKit.fetch(id)
			if kit.is_empty():
				return {}
			var d := BuildData.new(maxi(kit["w"], BuildData.LOT_MIN), maxi(kit["h"], BuildData.LOT_MIN))
			RoomKit.stamp(d, kit, Vector2i.ZERO)
			for x in d.cols:
				d.hwalls[kit["h"]][x] = ""
			for y in d.rows:
				d.vwalls[y][kit["w"]] = ""
			for k in d.ground.size(): # só o cômodo: o resto do rascunho não aparece
				for x in d.cols:
					d.ground[k][x] = "cimento"
			return {"data": d, "terrain": true, "center": Vector3(kit["w"] / 2.0, 0.5, kit["h"] / 2.0), "radius": maxf(kit["w"], kit["h"]) * 0.62}
		"paint": # um pedaço de parede com essa pintura na frente
			var d := BuildData.new(4, 3)
			for x in range(1, 3):
				d.hwalls[1][x] = "wall"
				d.paint[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = id
			return {"data": d, "terrain": false, "center": Vector3(2.0, 0.75, 1.0), "radius": 1.05}
		"trim": # pedaço de parede bege com o acabamento branco na frente
			var d := BuildData.new(4, 3)
			for x in range(1, 3):
				d.hwalls[1][x] = "wall" if id != "guarnicao" else "door_opening"
				d.paint[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = "tinta:3" if Catalog.PAINTS.has("tinta:3") else "tinta"
				d.trims[BuildData.paint_key(Vector3i(x, 1, 0), 1)] = {id: "f4f1ea"}
			return {"data": d, "terrain": false, "center": Vector3(2.0, 0.75, 1.0), "radius": 1.05}
		"lake": # laguinho
			var d := BuildData.new(4, 4)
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
