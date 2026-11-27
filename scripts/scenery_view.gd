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
	var road_z: float = sc["road_z"]
	var far_z: float = sc["far_z"]

	# grama em volta (bem maior que qualquer zoom) + rua e calçadas
	draw_rect(Rect2(Vector2(cx - 400.0, -400.0) * s, Vector2(800.0, data.rows + 800.0) * s), Scenery.GRASS_OUT)
	var x0 := (cx - 300.0) * s
	var wbig := 600.0 * s
	draw_rect(Rect2(x0, data.rows * s, wbig, Scenery.SIDEWALK_W * s), Scenery.SIDEWALK_COL)
	draw_rect(Rect2(x0, road_z * s, wbig, Scenery.ROAD_W * s), Scenery.ROAD_COL)
	draw_rect(Rect2(x0, far_z * s, wbig, Scenery.SIDEWALK_W * s), Scenery.SIDEWALK_COL)
	for z in [road_z, far_z]: # meio-fio
		draw_line(Vector2(x0, z * s), Vector2(x0 + wbig, z * s), Scenery.SIDEWALK_COL.darkened(0.3), 2.0)
	var zc := road_z + Scenery.ROAD_W / 2.0
	var x := cx - 110.0
	while x < cx + 110.0: # faixa central tracejada
		draw_rect(Rect2((x - 0.6) * s, (zc - 0.07) * s, 1.2 * s, 0.14 * s), Scenery.LINE_COL)
		x += 2.6

	for h in sc["houses"]:
		_draw_house(h, s)
	for car in sc["cars"]:
		_draw_parts(car["parts"], car["pos"] * s, -car["yaw"], 1.0, s)
	for p in sc["posts"]:
		_draw_parts(Models.parts_top_down("poste"), p * s, 0.0, 1.0, s)
	for p in sc["street_trees"]:
		_draw_parts(Models.parts_top_down("arvore"), p * s, 0.0, 0.85, s)
	for t in sc["trees"]:
		_draw_parts(Models.parts_top_down(t["type"]), t["pos"] * s, -t["yaw"], t["scale"], s)


## Telhado visto de cima: duas águas (uma metade mais escura), cumeeira e chaminé.
func _draw_house(h: Dictionary, s: float) -> void:
	var ov := Scenery.ROOF_OVERHANG
	var size := Vector2(h["w"] + 2.0 * ov, h["d"] + 2.0 * ov) * s
	var r := Rect2(-size / 2.0, size)
	var roof: Color = h["roof"]
	draw_set_transform(h["pos"] * s, -h["yaw"], Vector2.ONE)
	draw_rect(Rect2(r.position + Vector2(5, 6), r.size), Color(0, 0, 0, 0.18)) # sombra
	draw_rect(Rect2(r.position, Vector2(r.size.x / 2.0, r.size.y)), roof.darkened(0.15))
	draw_rect(Rect2(r.position + Vector2(r.size.x / 2.0, 0), Vector2(r.size.x / 2.0, r.size.y)), roof)
	draw_line(Vector2(0, r.position.y), Vector2(0, r.end.y), roof.darkened(0.4), 2.0) # cumeeira
	draw_rect(r, roof.darkened(0.45), false, 1.5)
	var ch := Vector2(h["w"] * 0.22 * h["chimney"], -h["d"] * 0.15) * s
	draw_rect(Rect2(ch - Vector2(0.3, 0.3) * s, Vector2(0.6, 0.6) * s), Scenery.CHIMNEY_COL)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
