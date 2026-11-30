class_name SceneryView
extends Node2D
## O cenário em volta do terreno visto de cima, no 2D (o mesmo do 3D, vindo de Scenery).
## Fica atrás da grade e é desenhado uma vez só: não redesenha quando o mouse mexe.

var data: BuildData
var cell_size := 30


func _draw() -> void:
	var sc := Scenery.generate(data.cols, data.rows)
	var s := float(cell_size)
	var cx: float = sc["cx"]
	var rw := Scenery.ROAD_W
	var sw := Scenery.SIDEWALK_W
	var hz: Array = sc["hroads"]
	var vx: Array = sc["vroads"]

	# grama em volta (bem maior que qualquer zoom), ruas e calçadas dos quarteirões
	draw_rect(Rect2(Vector2(cx - 400.0, -400.0) * s, Vector2(800.0, data.rows + 800.0) * s), Scenery.GRASS_OUT)
	var far := 300.0
	for z0 in hz:
		draw_rect(Rect2((cx - far) * s, z0 * s, 2.0 * far * s, rw * s), Scenery.ROAD_COL)
	for x0 in vx:
		draw_rect(Rect2(x0 * s, (data.rows / 2.0 - far) * s, rw * s, 2.0 * far * s), Scenery.ROAD_COL)
	var x := cx - 200.0
	while x < cx + 200.0: # faixas tracejadas (sem passar pelos cruzamentos)
		var free := true
		for x0 in vx:
			if x > x0 - 0.8 and x < x0 + rw + 0.8:
				free = false
		if free:
			for z0 in hz:
				draw_rect(Rect2((x - 0.6) * s, (z0 + rw / 2.0 - 0.07) * s, 1.2 * s, 0.14 * s), Scenery.LINE_COL)
		x += 2.6
	var z := data.rows / 2.0 - 200.0
	while z < data.rows / 2.0 + 200.0:
		var free2 := true
		for z0 in hz:
			if z > z0 - 0.8 and z < z0 + rw + 0.8:
				free2 = false
		if free2:
			for x0 in vx:
				draw_rect(Rect2((x0 + rw / 2.0 - 0.07) * s, (z - 0.6) * s, 0.14 * s, 1.2 * s), Scenery.LINE_COL)
		z += 2.6
	for cw: Rect2 in sc["crosswalks"]:
		for i in 7:
			draw_rect(Rect2(cw.position.x * s, (cw.position.y + 0.32 + i * 0.66) * s, cw.size.x * s, 0.36 * s), Color("eeeeea"))
	for r: Rect2 in sc["blocks"]:
		var rr := Rect2(r.position * s, r.size * s)
		draw_rect(rr, Scenery.SIDEWALK_COL)
		draw_rect(rr.grow(-sw * s), Scenery.GRASS_OUT)
		draw_rect(rr, Scenery.SIDEWALK_COL.darkened(0.3), false, 2.0)
	var park: Rect2 = sc["park"]
	if park.size != Vector2.ZERO:
		var inner := park.grow(-sw)
		var c := park.get_center()
		draw_rect(Rect2(inner.position * s, inner.size * s), Color("8cc474"))
		draw_rect(Rect2(Vector2(inner.position.x, c.y - 1.1) * s, Vector2(inner.size.x, 2.2) * s), Color("d9cfb8"))
		draw_rect(Rect2(Vector2(c.x - 1.1, inner.position.y) * s, Vector2(2.2, inner.size.y) * s), Color("d9cfb8"))
		draw_rect(Rect2((c - Vector2(4.5, 4.5)) * s, Vector2(9, 9) * s), Color("d9cfb8"))
		draw_rect(Rect2(Vector2(c.x - park.size.x * 0.4 - 3.0, c.y - 4.5) * s, Vector2(6, 9) * s), Color("6fae5a"))
		for it in sc["park_items"]:
			_draw_parts(Models.parts_top_down(it["type"]), it["pos"] * s, -it["yaw"], it["scale"], s)

	for h in sc["houses"]:
		_draw_lot(h, s)
	for p in sc["posts"]:
		_draw_parts(Models.parts_top_down("poste"), p * s, 0.0, 1.0, s)
	for p in sc["street_trees"]:
		_draw_parts(Models.parts_top_down("arvore"), p * s, 0.0, 0.85, s)
	for t in sc["trees"]:
		_draw_parts(Models.parts_top_down(t["type"]), t["pos"] * s, -t["yaw"], t["scale"], s)


## Retângulo no espaço local do lote (centro, tamanho), já com a transformação ativa.
func _lr(c: Vector2, size: Vector2, col: Color, s: float, outline := false) -> void:
	var r := Rect2((c - size / 2.0) * s, size * s)
	draw_rect(r, col)
	if outline:
		draw_rect(r, col.darkened(0.35), false, 1.0)


## Um lote visto de cima: grama, caminho, cerca, telhado (conforme o estilo), garagem,
## piscina e enfeites.
func _draw_lot(h: Dictionary, s: float) -> void:
	var lw: float = h["lw"]
	var ld: float = h["ld"]
	var hp: Vector2 = h["hpos"]
	var w: float = h["w"]
	var d: float = h["d"]
	var front := ld / 2.0
	draw_set_transform(h["pos"] * s, -h["yaw"], Vector2.ONE)
	_lr(Vector2.ZERO, Vector2(lw, ld), h["lawn"], s)
	if h["style"] == "": # terreno vazio à venda
		_lr(Vector2(2.0, front - 0.95), Vector2(1.4, 0.2), Color("f4f1ea"), s, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for dc in h["deco"]:
			_draw_parts(Models.parts_top_down(dc["type"]), Scenery.to_world(h, dc["pos"]) * s, -float(dc["yaw"]) - float(h["yaw"]), dc["scale"], s)
		return
	var door_x := hp.x - w * 0.22
	var house_front := hp.y + d / 2.0
	_lr(Vector2(door_x, (house_front + front) / 2.0), Vector2(1.0, front - house_front), Color("d8d2c4"), s)
	if h["garage"]:
		var gp: Vector2 = h["gpos"]
		_lr(Vector2(gp.x, (gp.y + 1.6 + front) / 2.0), Vector2(2.8, front - gp.y - 1.6), Color("bdb9b1"), s)
	var pool: Vector2 = h["pool"]
	if pool != Vector2.INF:
		_lr(pool, Vector2(4.2, 2.4), Color("e3e6e8"), s)
		_lr(pool, Vector2(3.6, 1.8), Color("4fb3e8"), s)
	var tr: Vector2 = h["trampoline"]
	if tr != Vector2.INF:
		draw_circle(tr * s, 1.1 * s, Color("2e86c1"))
		draw_circle(tr * s, 0.95 * s, Color("1c1c1e"))
	# cerca (só o contorno)
	var fc: Color = {"picket": Color("f4f1ea"), "wood": Color("a8814f"), "hedge": Color("4f8f45"), "wall": h["wall"].darkened(0.1)}.get(h["fence"], Color(0, 0, 0, 0))
	if fc.a > 0.0:
		var t := 0.5 if h["fence"] == "hedge" else 0.18
		var r := Rect2(Vector2(-lw / 2.0 + 0.1, -ld / 2.0 + 0.1) * s, Vector2(lw - 0.2, ld - 0.2) * s)
		draw_rect(r, fc, false, t * s)
	# casa: sombra + telhado
	var ov := 0.6 if h["style"] == "moderna" else Scenery.ROOF_OVERHANG
	var size := Vector2(w + 2.0 * ov, d + 2.0 * ov)
	var roof: Color = h["roof"] if h["style"] != "moderna" else h["trim"]
	var rr := Rect2((hp - size / 2.0) * s, size * s)
	draw_rect(Rect2(rr.position + Vector2(5, 6), rr.size), Color(0, 0, 0, 0.18))
	match h["style"]:
		"moderna": # laje: cor lisa com borda e uma caixinha de ar-condicionado
			draw_rect(rr, roof.lightened(0.15))
			draw_rect(rr.grow(-0.35 * s), roof)
			_lr(hp + Vector2(w * 0.25, -d * 0.2), Vector2(0.8, 0.6), Color("d6d9dd"), s, true)
		"gable_x", "sobrado": # cumeeira de lado a lado: metade de trás mais escura
			draw_rect(Rect2(rr.position, Vector2(rr.size.x, rr.size.y / 2.0)), roof.darkened(0.15))
			draw_rect(Rect2(rr.position + Vector2(0, rr.size.y / 2.0), Vector2(rr.size.x, rr.size.y / 2.0)), roof)
			draw_line(Vector2(rr.position.x, rr.get_center().y), Vector2(rr.end.x, rr.get_center().y), roof.darkened(0.4), 2.0)
		_: # cumeeira da frente para trás
			draw_rect(Rect2(rr.position, Vector2(rr.size.x / 2.0, rr.size.y)), roof.darkened(0.15))
			draw_rect(Rect2(rr.position + Vector2(rr.size.x / 2.0, 0), Vector2(rr.size.x / 2.0, rr.size.y)), roof)
			draw_line(Vector2(rr.get_center().x, rr.position.y), Vector2(rr.get_center().x, rr.end.y), roof.darkened(0.4), 2.0)
	draw_rect(rr, roof.darkened(0.45), false, 1.5)
	if h["chimney"] != 0:
		_lr(hp + Vector2(w * 0.22 * h["chimney"], -d * 0.15), Vector2(0.6, 0.6), Scenery.CHIMNEY_COL, s, true)
	if h["porch"]:
		var pw := w * 0.55
		_lr(Vector2(hp.x + door_x - hp.x + pw * 0.25, house_front + 0.85), Vector2(pw + 0.3, 1.8), h["roof"].lightened(0.1), s, true)
	if h["garage"]:
		_lr(h["gpos"], Vector2(3.5, 3.5), h["trim"], s, true)
		var car: Color = h["car"]
		if car.a > 0.0:
			_lr(Vector2(h["gpos"].x, front - 1.45), Vector2(1.6, 2.7), car, s, true)
			_lr(Vector2(h["gpos"].x, front - 1.65), Vector2(1.4, 1.2), Color("6f9fc0"), s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for dc in h["deco"]:
		var wp: Vector2 = Scenery.to_world(h, dc["pos"])
		if dc["type"] == "flores":
			draw_set_transform(wp * s, -h["yaw"], Vector2.ONE)
			_lr(Vector2.ZERO, Vector2(1.6, 0.6), Color("6b4a2b"), s)
			for k in 6:
				draw_circle(Vector2(-0.6 + k * 0.24, 0.08 * (k % 2 * 2 - 1)) * s, 0.07 * s, dc["color"])
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			_draw_parts(Models.parts_top_down(dc["type"]), wp * s, -float(dc["yaw"]) - float(h["yaw"]), dc["scale"], s)


## Peças de um modelo vistas de cima (da mais baixa para a mais alta), giradas e escaladas.
func _draw_parts(parts: Array, center: Vector2, angle: float, scale: float, s: float) -> void:
	draw_set_transform(center, angle, Vector2(scale, scale))
	for part in parts:
		var c: Color = part[2]
		var sz := Vector2(part[1].x, part[1].z) * s
		var rr := Rect2(Vector2(part[0].x, part[0].z) * s - sz / 2.0, sz)
		draw_rect(rr, c)
		draw_rect(rr, c.darkened(0.35), false, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
