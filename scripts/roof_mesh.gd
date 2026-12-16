class_name RoofMesh
extends RefCounted
## Geometria dos telhados. Um telhado é um dicionário de BuildData.roofs: {rect, level, style,
## color, pitch (graus), eave (beiral, em tiles), tex, trim, rot (quartos de volta)}.
## `ov` = beiral de cada lado [-x, +x, -z, +z]: o lado que encosta num andar de cima fica sem.
## Tudo é montado com y = 0 no topo da parede; o View3D põe no lugar.

const THICK := 0.14        # espessura da borda
const WALL_T := 0.18         # a mesma espessura das paredes do View3D
const FLARE := 0.364       # caimento do beiral da mansarda e do curvo (tan 20°)
const SIDES := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK] # -x, +x, -z, +z


## Quartos de volta de verdade ("de lado" é o duas águas já girado).
static func turns(r: Dictionary) -> int:
	if not Catalog.ROOF_STYLES[r["style"]].get("turn", false):
		return 0
	return posmod(int(r.get("rot", 0)) + (1 if r["style"] == "roof_gable_side" else 0), 4)


static func _ringed(style: String) -> bool:
	return style in ["roof_hip", "roof_mansard"]


static func _slope(r: Dictionary) -> float:
	return tan(deg_to_rad(float(r["pitch"])))


## Sobe um pouco para a quina de fora da capa da parede (0,04 de altura) não furar a telha.
static func _raise(r: Dictionary) -> float:
	if r["style"] == "roof_flat":
		return 0.0
	return 0.06 + (FLARE if r["style"] in ["roof_mansard", "roof_curved"] else _slope(r)) * (WALL_T + 0.05) / 2.0


static func _center_xf(r: Dictionary) -> Transform3D:
	var rect: Rect2i = r["rect"]
	var c := Vector2(rect.position) + Vector2(rect.size) / 2.0
	return Transform3D(Basis(Vector3.UP, turns(r) * PI / 2.0), Vector3(c.x, _raise(r), c.y))


## Beirais nos lados locais do telhado já girado, na ordem de SIDES.
static func _local_ov(r: Dictionary, ov: Array) -> Array:
	var b := Basis(Vector3.UP, turns(r) * PI / 2.0)
	return SIDES.map(func(s: Vector3) -> float: return ov[side_of(b * s)])


static func side_of(v: Vector3) -> int:
	for i in 4:
		if SIDES[i].dot(v) > 0.9:
			return i
	return 0


## Corte do telhado (largura x altura), de um beiral ao outro.
static func _profile(r: Dictionary, span: float, ova: float, ovb: float) -> PackedVector2Array:
	var h := span / 2.0
	var t := _slope(r)
	var p := PackedVector2Array()
	match r["style"]:
		"roof_shed": # meia água: baixa em -x, alta em +x
			p = [Vector2(-h - ova, -ova * t), Vector2(h + ovb, span * t + ovb * t)]
		"roof_curved":
			var rise := h * t
			var rad := (h * h + rise * rise) / (2.0 * rise) if t < 1.0 else h
			var tall := maxf(t, 1.0) # acima de 45° o arco estica para cima (senão passaria da parede)
			var a := atan2(h, rad - minf(rise, h))
			if ova > 0.0:
				p.append(Vector2(-h - ova, -ova * FLARE))
			for i in 17:
				var k := lerpf(-a, a, i / 16.0)
				p.append(Vector2(sin(k) * rad, rise - rad * tall + cos(k) * rad * tall))
			if ovb > 0.0:
				p.append(Vector2(h + ovb, -ovb * FLARE))
		_:
			p = [Vector2(-h - ova, -ova * t), Vector2(0, h * t), Vector2(h + ovb, -ovb * t)]
	return p


static func _height_at(p: PackedVector2Array, x: float) -> float:
	for i in p.size() - 1:
		if x <= p[i + 1].x:
			return lerpf(p[i].y, p[i + 1].y, clampf((x - p[i].x) / maxf(p[i + 1].x - p[i].x, 0.0001), 0.0, 1.0))
	return p[p.size() - 1].y


## Borda de cada lado do mundo, para puxar com o mouse: [ponta a, ponta b].
static func edges(r: Dictionary, ov: Array) -> Array:
	var rect := Rect2(r["rect"])
	var x0: float = rect.position.x - ov[0]
	var x1: float = rect.end.x + ov[1]
	var z0: float = rect.position.y - ov[2]
	var z1: float = rect.end.y + ov[3]
	var y := [0.0, 0.0, 0.0, 0.0]
	var b := Basis(Vector3.UP, turns(r) * PI / 2.0)
	if _ringed(r["style"]):
		var t: float = FLARE if r["style"] == "roof_mansard" else _slope(r)
		for i in 4:
			y[i] = -ov[i] * t
	elif r["style"] != "roof_flat":
		var lo := _local_ov(r, ov)
		var p := _profile(r, rect.size.x if turns(r) % 2 == 0 else rect.size.y, lo[0], lo[1])
		y[side_of(b * Vector3.LEFT)] = p[0].y
		y[side_of(b * Vector3.RIGHT)] = p[p.size() - 1].y
	var up := _raise(r)
	return [[Vector3(x0, y[0] + up, z0), Vector3(x0, y[0] + up, z1)], [Vector3(x1, y[1] + up, z0), Vector3(x1, y[1] + up, z1)],
		[Vector3(x0, y[2] + up, z0), Vector3(x1, y[2] + up, z0)], [Vector3(x0, y[3] + up, z1), Vector3(x1, y[3] + up, z1)]]


## Monta o telhado: {"mesh", "kinds": superfície -> "tile" | "trim" | "wall", "boxes": [[Transform3D,
## cor]], "xf", "tris": triângulos da telha já no lugar (mira do mouse)}.
static func build(r: Dictionary, ov: Array) -> Dictionary:
	var xf := _center_xf(r)
	var rect: Rect2i = r["rect"]
	var w := float(rect.size.x)
	var d := float(rect.size.y)
	if turns(r) % 2 == 1:
		w = float(rect.size.y)
		d = float(rect.size.x)
	var lo := _local_ov(r, ov)
	var col := Color.html(r["color"])
	var trim := trim_color(r)
	var st := {}
	for k in ["tile", "trim", "wall"]:
		st[k] = SurfaceTool.new()
		st[k].begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := PackedVector3Array()
	var boxes: Array = []
	if r["style"] == "roof_flat":
		_slab(xf, w, d, lo, col, trim, boxes, tris)
	elif _ringed(r["style"]):
		_rings(st, _ring_list(r, w, d, lo), tris, boxes, col)
	else:
		_extruded(st, r, w, d, lo, tris, boxes, col)
	var mesh := ArrayMesh.new()
	var kinds: Array = []
	for k in st:
		var n := mesh.get_surface_count()
		st[k].commit(mesh)
		if mesh.get_surface_count() > n:
			kinds.append(k)
	if r["style"] != "roof_flat":
		for b in boxes:
			b[0] = xf * b[0]
		for i in tris.size():
			tris[i] = xf * tris[i]
	return {"mesh": mesh, "kinds": kinds, "boxes": boxes, "xf": xf, "tris": tris}


static func trim_color(r: Dictionary) -> Color:
	var id := str(r.get("trim", ""))
	return Color.html(id) if id != "" else Color.html(r["color"]).darkened(0.12)


## Face com os pontos em volta dela; `out` diz para que lado ela aparece.
static func _face(st: SurfaceTool, pts: Array, out: Vector3, uvs: Array = []) -> void:
	for i in range(1, pts.size() - 1):
		var idx := [0, i, i + 1]
		var n: Vector3 = (pts[i] - pts[0]).cross(pts[i + 1] - pts[0])
		if n.length_squared() < 1e-8:
			continue
		n = n.normalized()
		if n.dot(out) < 0.0:
			n = -n
			idx = [0, i + 1, i]
		for k in [idx[0], idx[2], idx[1]]: # a frente, na Godot, é o sentido horário
			st.set_normal(n)
			st.set_uv(uvs[k] if not uvs.is_empty() else Vector2.ZERO)
			st.add_vertex(pts[k])


## Um pano de telha, com a parte de baixo dele. uv: x ao longo do beiral, y descendo a água.
static func _tile_face(st: Dictionary, pts: Array, uvs: Array, tris: PackedVector3Array) -> void:
	_face(st["tile"], pts, Vector3.UP, uvs)
	_face(st["trim"], pts.map(func(p: Vector3) -> Vector3: return p + Vector3.DOWN * THICK), Vector3.DOWN)
	for i in range(1, pts.size() - 1):
		for p in [pts[0], pts[i], pts[i + 1]]:
			tris.append(p)


static func _border(st: Dictionary, a: Vector3, b: Vector3, out: Vector3) -> void:
	var dn := Vector3.DOWN * THICK
	_face(st["trim"], [a, b, b + dn, a + dn], out)


## Duas águas, meia água e curvo: o mesmo corte de ponta a ponta.
static func _extruded(st: Dictionary, r: Dictionary, w: float, d: float, lo: Array, tris: PackedVector3Array, boxes: Array, col: Color) -> void:
	var p := _profile(r, w, lo[0], lo[1])
	var z0: float = -d / 2.0 - lo[2]
	var z1: float = d / 2.0 + lo[3]
	var run := PackedFloat32Array([0.0]) # distância andada pela telha desde o beiral -x
	for i in p.size() - 1:
		run.append(run[i] + p[i].distance_to(p[i + 1]))
	var last := run[run.size() - 1]
	for i in p.size() - 1:
		var up := p[i + 1].y >= p[i].y
		var va := -run[i] if up else run[i] - last
		var vb := -run[i + 1] if up else run[i + 1] - last
		_tile_face(st, [Vector3(p[i].x, p[i].y, z0), Vector3(p[i + 1].x, p[i + 1].y, z0), Vector3(p[i + 1].x, p[i + 1].y, z1), Vector3(p[i].x, p[i].y, z1)],
			[Vector2(z0, va), Vector2(z0, vb), Vector2(z1, vb), Vector2(z1, va)], tris)
		for z in [z0, z1]:
			_border(st, Vector3(p[i].x, p[i].y, z), Vector3(p[i + 1].x, p[i + 1].y, z), Vector3(0, 0, signf(z)))
	for i in [0, p.size() - 1]:
		_border(st, Vector3(p[i].x, p[i].y, z0), Vector3(p[i].x, p[i].y, z1), Vector3(-1.0 if i == 0 else 1.0, 0, 0))
	# empenas: fecham as pontas, da parede até a telha
	var half := w / 2.0 + WALL_T / 2.0
	var xs := PackedFloat32Array([-half])
	for q in p:
		if absf(q.x) < half:
			xs.append(q.x)
	xs.append(half)
	var y0 := -_raise(r) - THICK * 0.6
	for sg in [-1.0, 1.0]:
		var z: float = sg * (d / 2.0 + WALL_T / 2.0)
		for i in xs.size() - 1:
			var q := [Vector3(xs[i], y0, z), Vector3(xs[i + 1], y0, z), Vector3(xs[i + 1], _height_at(p, xs[i + 1]) - THICK * 0.6, z), Vector3(xs[i], _height_at(p, xs[i]) - THICK * 0.6, z)]
			_face(st["wall"], q, Vector3(0, 0, sg))
			_face(st["wall"], q, Vector3(0, 0, -sg))
	if r["style"] == "roof_shed": # parede alta dos fundos
		var yt := _height_at(p, half) - THICK * 0.6
		var q := [Vector3(half, y0, -d / 2.0 - WALL_T / 2.0), Vector3(half, y0, d / 2.0 + WALL_T / 2.0), Vector3(half, yt, d / 2.0 + WALL_T / 2.0), Vector3(half, yt, -d / 2.0 - WALL_T / 2.0)]
		_face(st["wall"], q, Vector3.RIGHT)
		_face(st["wall"], q, Vector3.LEFT)
	elif r["style"] != "roof_curved":
		_cap(boxes, r, Vector3(0, p[1].y, z0), Vector3(0, p[1].y, z1), col)
		if p[1].y > 1.0: # janelinha do sótão
			boxes.append([Transform3D(Basis.from_scale(Vector3(0.6, 0.6, 0.06)), Vector3(0, p[1].y * 0.4, d / 2.0 + WALL_T / 2.0)), Color("f4f1ea")])
			boxes.append([Transform3D(Basis.from_scale(Vector3(0.46, 0.46, 0.08)), Vector3(0, p[1].y * 0.4, d / 2.0 + WALL_T / 2.0)), Color("b9dcef")])


## Cumeeira: a fileira de telhas que cobre a quina.
static func _cap(boxes: Array, r: Dictionary, a: Vector3, b: Vector3, col: Color) -> void:
	if r.get("tex", "") == "t_lisa" or a.distance_to(b) < 0.1:
		return
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	boxes.append([Transform3D(Basis(side * 0.2, side.cross(dir) * 0.09, dir * a.distance_to(b)), (a + b) / 2.0), col.darkened(0.14)])


## Quatro águas e mansarda: "anéis" do beiral até a cumeeira. Cada anel são os 4 cantos.
static func _ring_list(r: Dictionary, w: float, d: float, lo: Array) -> Dictionary:
	var t := _slope(r)
	var m := minf(w, d) / 2.0
	var mansard: bool = r["style"] == "roof_mansard"
	var eave_t := FLARE if mansard else t
	var ring := func(ins: float, y: float) -> Array:
		var x := w / 2.0 - ins
		var z := d / 2.0 - ins
		return [Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z)]
	var eave := [Vector3(-w / 2.0 - lo[0], -maxf(lo[0], lo[2]) * eave_t, -d / 2.0 - lo[2]), Vector3(w / 2.0 + lo[1], -maxf(lo[1], lo[2]) * eave_t, -d / 2.0 - lo[2]),
		Vector3(w / 2.0 + lo[1], -maxf(lo[1], lo[3]) * eave_t, d / 2.0 + lo[3]), Vector3(-w / 2.0 - lo[0], -maxf(lo[0], lo[3]) * eave_t, d / 2.0 + lo[3])]
	var list: Array = [eave]
	if mansard:
		var a := clampf(m * 0.3, 0.25, 0.8)
		var ya := a * tan(deg_to_rad(70.0))
		list.append_array([ring.call(0.0, 0.0), ring.call(a, ya), ring.call(m, ya + (m - a) * t)])
	else:
		list.append(ring.call(m, m * t))
	return {"rings": list, "roof": r}


static func _rings(st: Dictionary, info: Dictionary, tris: PackedVector3Array, boxes: Array, col: Color) -> void:
	var rings: Array = info["rings"]
	for s in 4:
		var t := (s + 1) % 4
		var along := Vector3.RIGHT if s % 2 == 0 else Vector3.BACK
		var v := 0.0
		for i in rings.size() - 1:
			var a: Vector3 = rings[i][s]
			var b: Vector3 = rings[i][t]
			var c: Vector3 = rings[i + 1][t]
			var e: Vector3 = rings[i + 1][s]
			var rise := (c + e) / 2.0 - (a + b) / 2.0
			var v2 := v - (rise - along * rise.dot(along)).length() # distância subindo a água
			_tile_face(st, [a, b, c, e], [Vector2(a.dot(along), v), Vector2(b.dot(along), v), Vector2(c.dot(along), v2), Vector2(e.dot(along), v2)], tris)
			v = v2
			_cap(boxes, info["roof"], a, e, col)
		var o := (rings[0][s] as Vector3) + (rings[0][t] as Vector3)
		_border(st, rings[0][s], rings[0][t], (o - along * o.dot(along)) * Vector3(1, 0, 1))
	var top: Array = rings[rings.size() - 1]
	if top[0].distance_to(top[1]) > top[1].distance_to(top[2]):
		_cap(boxes, info["roof"], top[0], top[1], col)
	else:
		_cap(boxes, info["roof"], top[1], top[2], col)


## Laje com mureta.
static func _slab(xf: Transform3D, w: float, d: float, lo: Array, col: Color, trim: Color, boxes: Array, tris: PackedVector3Array) -> void:
	var x0: float = -w / 2.0 - lo[0]
	var x1: float = w / 2.0 + lo[1]
	var z0: float = -d / 2.0 - lo[2]
	var z1: float = d / 2.0 + lo[3]
	var add := func(a: Vector3, b: Vector3, c: Color) -> void:
		boxes.append([xf * Transform3D(Basis.from_scale(b - a), (a + b) / 2.0), c])
	add.call(Vector3(x0, 0.04, z0), Vector3(x1, 0.16, z1), col)
	for z in [z0, z1 - 0.1]:
		add.call(Vector3(x0, 0.14, z), Vector3(x1, 0.34, z + 0.1), trim)
	for x in [x0, x1 - 0.1]:
		add.call(Vector3(x, 0.14, z0 + 0.1), Vector3(x + 0.1, 0.34, z1 - 0.1), trim)
	for p in [Vector3(x0, 0.2, z0), Vector3(x1, 0.2, z0), Vector3(x1, 0.2, z1), Vector3(x0, 0.2, z0), Vector3(x1, 0.2, z1), Vector3(x0, 0.2, z1)]:
		tris.append(xf * p)
