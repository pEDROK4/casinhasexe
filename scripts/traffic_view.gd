class_name TrafficView
extends Node2D
## Carros e pedestres da rua vistos de cima, no 2D (os mesmos do 3D, vindos de Traffic).

var traffic: Traffic
var cell_size := 30
var _car_parts := {} # cor -> peças do carro (vista de cima)


func _process(_dt: float) -> void:
	if traffic != null and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if traffic == null:
		return
	var s := float(cell_size)
	for a in traffic.agents:
		var p: Vector2 = a["pos"] * s
		match a["kind"]:
			"car":
				var key: String = a.get("model", "carro") + a["color"]
				if not _car_parts.has(key):
					_car_parts[key] = Models.sort_top_down(Models.parts_colored(a.get("model", "carro"), a["color"]))
				# frente do modelo = +y local; gira para o lado em que anda
				var ang := (0.0 if a["dir"] > 0 else PI) if a.get("axis", "x") == "z" else (-PI / 2.0 if a["dir"] > 0 else PI / 2.0)
				draw_set_transform(p, ang, Vector2.ONE)
				if not a.has("shirt"):
					draw_rect(Rect2(Vector2(-0.95, -1.45) * s + Vector2(3, 4), Vector2(1.9, 2.9) * s), Color(0, 0, 0, 0.18))
				for part in _car_parts[key]:
					var sz := Vector2(part[1].x, part[1].z) * s
					var rr := Rect2(Vector2(part[0].x, part[0].z) * s - sz / 2.0, sz)
					draw_rect(rr, part[2])
					draw_rect(rr, part[2].darkened(0.35), false, 1.0)
				if a.has("shirt"): # piloto visto de cima
					draw_rect(Rect2(Vector2(-0.15, -0.25) * s, Vector2(0.3, 0.2) * s), a["shirt"])
					draw_circle(Vector2(0, -0.08) * s, 0.11 * s, a["shirt"].darkened(0.4) if a["model"] == "moto" else a["hair"])
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"ped":
				var step := sin(a["phase"]) * 0.12 * s
				draw_circle(p + Vector2(2, 3), 0.2 * s, Color(0, 0, 0, 0.18))
				draw_rect(Rect2(p + Vector2(-0.06 * s + step, -0.16 * s), Vector2(0.12, 0.08) * s), a["pants"])
				draw_rect(Rect2(p + Vector2(-0.06 * s - step, 0.08 * s), Vector2(0.12, 0.08) * s), a["pants"])
				draw_rect(Rect2(p - Vector2(0.09, 0.17) * s, Vector2(0.18, 0.34) * s), a["shirt"])
				draw_circle(p, 0.11 * s, a["hair"])
			"dog":
				var r := Rect2(p - Vector2(0.2, 0.08) * s, Vector2(0.4, 0.16) * s)
				draw_rect(r, a["color"])
				draw_rect(Rect2(p + Vector2(0.18 * a["dir"] * s - 0.07 * s, -0.07 * s), Vector2(0.14, 0.14) * s), a["color"].darkened(0.1))
