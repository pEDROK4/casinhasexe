class_name Models
extends RefCounted
## Modelos 3D "quadradões" dos móveis: cada um é uma lista de caixas [centro, tamanho, cor].
## Coordenadas locais: origem no centro da base do móvel, y para cima, e a FRENTE é +z
## (o lado "para baixo" no 2D). Largura x profundidade = tamanho do móvel em tiles.
## Cor com alfa < 1 vira vidro (transparente) no 3D.
## Escala: a parede tem 1,6 de altura e a porta 1,3; móveis altos param por volta de 1,5.
## Para criar/ajustar um móvel, mexa só aqui.
## Móveis com arquivo em models/ (tools/make_models.py) usam a malha dele no lugar das caixas. A
## lista de peças é a mesma: [centro, tamanho, cor, tipo, malha], com a caixa em volta da parte.


static func _b(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color) -> void:
	p.append([Vector3(x, y, z), Vector3(w, h, d), col])


## Lance de escada do ponto a ao b (visto de cima, em tiles locais), subindo de h0 a h1
## em n degraus maciços de largura w. rail = corrimão dos dois lados.
static func _flight(p: Array, a: Vector2, b: Vector2, w: float, h0: float, h1: float, n: int, c: Color, rail := true) -> void:
	var d := b - a
	var along_x := absf(d.x) > absf(d.y)
	var step := d.length() / n
	var railc := Color("2b2b2e")
	for k in n:
		var hk := h0 + (h1 - h0) * (k + 1) / n
		var m := a + d * (k + 0.5) / n
		var sz := Vector3(step, hk, w) if along_x else Vector3(w, hk, step)
		_b(p, m.x, hk / 2.0, m.y, sz.x, sz.y, sz.z, c if k % 2 == 0 else c.lightened(0.06))
		_b(p, m.x, hk + 0.012, m.y, sz.x + 0.01, 0.025, sz.z + 0.01, c.darkened(0.18))
		if rail:
			for s in [-1, 1]:
				var off := Vector2(0, s * (w / 2.0 - 0.04)) if along_x else Vector2(s * (w / 2.0 - 0.04), 0)
				_b(p, m.x + off.x, hk + 0.62, m.y + off.y, step + 0.01 if along_x else 0.04, 0.04, 0.04 if along_x else step + 0.01, railc)
				if k % 3 == 0 or k == n - 1:
					_b(p, m.x + off.x, hk + 0.31, m.y + off.y, 0.035, 0.62, 0.035, railc)


## Água animada no 3D (reflexos andando). glass = transparente (aquário, cascata).
static func _w(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, glass := false) -> void:
	p.append([Vector3(x, y, z), Vector3(w, h, d), col, "water_glass" if glass else "water"])


## Caixa "macia": duas caixas cruzadas que quebram as quinas de cima e de baixo.
## Parece estofada/chanfrada e continua low-poly. e = tamanho do chanfro.
## (Ocupa 2 peças: não use para a peça que acende de um móvel com luz.)
static func _s(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, e := 0.04) -> void:
	_b(p, x, y, z, w, h - 2.0 * e, d, col)
	_b(p, x, y, z, w - 2.0 * e, h, d - 2.0 * e, col)


## Sofá/poltrona: pés, estrutura, `n` almofadas de assento e de encosto, braços e almofadinhas.
static func _sofa(p: Array, w: float, c: Color, n: int, oz := 0.0) -> void:
	var leg := Color("3b2a1e")
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_b(p, sx * (w / 2.0 - 0.1), 0.05, oz + sz * 0.34, 0.07, 0.1, 0.07, leg)
	_b(p, 0, 0.21, oz + 0.02, w - 0.04, 0.22, 0.84, c.darkened(0.12))        # estrutura
	_s(p, 0, 0.52, oz - 0.36, w - 0.04, 0.6, 0.14, c.darkened(0.2), 0.03)     # encosto
	var inner := w - 0.36
	var cw := inner / n
	for i in n:
		var x := -inner / 2.0 + cw * (i + 0.5)
		_s(p, x, 0.39, oz + 0.1, cw - 0.03, 0.15, 0.64, c.lightened(0.12), 0.03)   # assento
		_s(p, x, 0.6, oz - 0.22, cw - 0.04, 0.34, 0.16, c.lightened(0.04), 0.03)   # almofada do encosto
	for sx in [-1, 1]:
		_s(p, sx * (w / 2.0 - 0.1), 0.4, oz + 0.02, 0.18, 0.5, 0.84, c.darkened(0.12), 0.04) # braços
	if w > 1.5: # almofadinhas decorativas nos cantos
		for sx in [-1, 1]:
			_s(p, sx * (inner / 2.0 - 0.2), 0.6, oz - 0.1, 0.26, 0.24, 0.1, c.lightened(0.45), 0.03)


## Cama: pés, estrado, colchão, coberta com a dobra do lençol, travesseiros, cabeceira e peseira.
static func _bed(p: Array, w: float, c: Color, wood: Color) -> void:
	var sheet := Color("f4f1ea")
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_b(p, sx * (w / 2.0 - 0.06), 0.06, sz * 0.94, 0.08, 0.12, 0.08, wood.darkened(0.25))
	_b(p, 0, 0.17, 0.02, w - 0.02, 0.1, 1.9, wood)                       # estrado
	_s(p, 0, 0.3, 0.02, w - 0.08, 0.16, 1.86, sheet, 0.03)                # colchão
	_s(p, 0, 0.36, 0.33, w - 0.02, 0.2, 1.26, c, 0.03)                    # coberta (cai nas laterais)
	_b(p, 0, 0.375, -0.31, w - 0.04, 0.19, 0.1, sheet)                     # dobra do lençol
	_b(p, 0, 0.465, 0.72, w, 0.02, 0.3, c.darkened(0.25))                  # peseira de tecido
	var n := 1 if w < 1.5 else 2
	for i in n:
		var x := 0.0 if n == 1 else (i - 0.5) * w / 2.0
		_s(p, x, 0.44, -0.66, minf(0.62, w / n - 0.2), 0.12, 0.32, Color.WHITE, 0.03)  # travesseiro
	_b(p, 0, 0.5, -0.96, w + 0.02, 0.92, 0.08, wood)                       # cabeceira
	_b(p, 0, 0.98, -0.96, w + 0.06, 0.05, 0.12, wood.lightened(0.1))
	if w > 1.5: # cabeceira estofada na de casal
		_s(p, 0, 0.66, -0.91, w - 0.3, 0.42, 0.06, c.darkened(0.3), 0.02)
	_b(p, 0, 0.28, 0.97, w + 0.02, 0.48, 0.06, wood)                       # peseira


## Árvore: tronco e copa em blocos de três tons; `fruit` (opcional) espalha frutas na copa.
static func _tree(p: Array, c: Color, s: float, trunk_h: float, fruit := Color(0, 0, 0, 0), fs := 0.14) -> void:
	var trunk := Color("6b4a2b")
	_b(p, 0, trunk_h / 2.0, 0, 0.26, trunk_h, 0.26, trunk)
	_b(p, 0, 0.06, 0, 0.42, 0.12, 0.42, trunk.darkened(0.1))
	_b(p, 0.2, trunk_h - 0.1, 0, 0.32, 0.08, 0.08, trunk)
	var y0 := trunk_h + 0.45 * s
	_s(p, 0, y0, 0, 1.5 * s, 0.9 * s, 1.5 * s, c, 0.12 * s)
	_s(p, 0.35 * s, y0 + 0.55 * s, 0.2 * s, 1.0 * s, 0.7 * s, 1.0 * s, c.lightened(0.1), 0.1 * s)
	_s(p, -0.4 * s, y0 + 0.35 * s, -0.25 * s, 0.9 * s, 0.6 * s, 0.9 * s, c.darkened(0.08), 0.1 * s)
	_s(p, 0, y0 + 1.0 * s, 0, 0.6 * s, 0.5 * s, 0.6 * s, c.lightened(0.2), 0.08 * s)
	_s(p, 0.55 * s, y0 - 0.15 * s, -0.45 * s, 0.6 * s, 0.5 * s, 0.6 * s, c.darkened(0.05), 0.08 * s)
	if fruit.a <= 0.0:
		return
	var r := 0.75 * s + fs * 0.3
	for f in [[1, -0.1, 0.4], [-1, 0.15, -0.3], [0.4, -0.05, 1], [-0.45, 0.2, -1], [1, 0.25, -0.1],
			[-1, -0.15, 0.45], [-0.1, 0.1, 1], [0.5, 0.15, -1], [-0.7, -0.2, 1], [1, -0.25, -0.7]]:
		_b(p, f[0] * r, y0 + f[1] * s, f[2] * r, fs, fs, fs, fruit)


## Gabinete de cozinha: rodapé recuado, corpo, tampo (topo em `top`) e frente com portas.
static func _cabinet(p: Array, w: float, c: Color, stone: Color, top: float) -> void:
	_b(p, 0, 0.05, -0.06, w - 0.04, 0.1, 0.7, Color("2b2b2e"))
	_b(p, 0, (top - 0.05 + 0.1) / 2.0, -0.02, w, top - 0.05 - 0.1, 0.86, c)
	_b(p, 0, top - 0.025, 0, w + 0.02, 0.05, 0.95, stone)


## Número "sorteado" fixo (0..1) a partir de um inteiro: folhas espalhadas sempre iguais.
static func _rnd(i: int) -> float:
	return fposmod(sin(i * 12.9898 + 4.1) * 43758.5453, 1.0)


## Folhagem de trepadeira presa na parede (a parede fica em -z): `n` folhas em tons de `c`
## até a altura `top`; `dense_top` deixa o alto mais cheio (buganvília) em vez da base (hera).
static func _climber(p: Array, c: Color, n: int, width: float, top: float, dense_top: bool, seed: int) -> void:
	var greens := [c, c.lightened(0.12), c.darkened(0.12), c.lightened(0.22)]
	for k in 3: # galhos subindo
		_b(p, -width * 0.3 + k * width * 0.3, top * 0.45, -0.115, 0.03, top * 0.9, 0.02, Color("5a4a2a"))
	for i in n:
		var x := (_rnd(seed + i) - 0.5) * width
		var t := _rnd(seed + i + 100)
		t = sqrt(t) if dense_top else t * t * 0.4 + t * 0.6
		var y := 0.06 + t * (top - 0.1)
		var sz := 0.09 + _rnd(seed + i + 300) * 0.1
		_b(p, x, y, -0.1 + _rnd(seed + i + 400) * 0.05, sz, sz * 0.85, 0.03, greens[i % 4])


## Base de tijolo (mesma da churrasqueira): corpo com rejunte e tampo de granito em `top`.
## Frente em +z (0,45), igual à churrasqueira, para alinhar quando ficam lado a lado.
static func _brick(p: Array, w: float, top: float, c: Color, stone: Color) -> void:
	var h := top - 0.04
	_b(p, 0, h / 2.0, 0.1, w, h, 0.7, c)
	for k in int(h / 0.2):
		var y := 0.2 * (k + 1)
		if y < h - 0.02:
			_b(p, 0, y, 0.452, w, 0.012, 0.01, c.lightened(0.2))       # rejunte deitado
		var off := 0.125 if k % 2 == 0 else 0.0
		var x := -w / 2.0 + off + 0.25
		while x < w / 2.0 - 0.05:
			_b(p, x, y - 0.1, 0.452, 0.012, 0.19, 0.01, c.lightened(0.2)) # rejunte em pé, desencontrado
			x += 0.25
	_b(p, 0, top - 0.02, 0.1, w + 0.05, 0.04, 0.75, stone)                # granito


## Portinha de madeira na frente da bancada de tijolo.
static func _brick_door(p: Array, x: float, w: float, h: float) -> void:
	var wood := Color("8a5a2b")
	_b(p, x, 0.1 + h / 2.0, 0.458, w, h, 0.02, wood)
	for k in 3:
		_b(p, x - w / 2.0 + w * (k + 0.5) / 3.0, 0.1 + h / 2.0, 0.47, 0.01, h - 0.04, 0.005, wood.darkened(0.2))
	_b(p, x + w * 0.35, 0.1 + h * 0.75, 0.475, 0.03, 0.1, 0.02, Color("2b2b2e"))


## Calopsita: corpo cinza, cabeça amarela com bochecha laranja e topete. Olha para +z.
static func _bird(p: Array, x: float, y: float, z: float, s: float, body: Color, head := Color("f4e27a")) -> void:
	var feet := Color("b8a8a0")
	for sx in [-1, 1]:
		_b(p, x + 0.025 * sx * s, y + 0.01 * s, z + 0.01 * s, 0.02 * s, 0.02 * s, 0.04 * s, feet)
	_s(p, x, y + 0.09 * s, z, 0.09 * s, 0.12 * s, 0.1 * s, body, 0.015 * s)
	_b(p, x, y + 0.08 * s, z + 0.045 * s, 0.06 * s, 0.07 * s, 0.012 * s, body.lightened(0.18)) # peito
	for sx in [-1, 1]:
		_b(p, x + 0.048 * sx * s, y + 0.1 * s, z - 0.01 * s, 0.012 * s, 0.09 * s, 0.09 * s, body.darkened(0.15)) # asas
		_b(p, x + 0.055 * sx * s, y + 0.11 * s, z + 0.01 * s, 0.006 * s, 0.03 * s, 0.05 * s, Color("f4f1ea"))
		_b(p, x + 0.041 * sx * s, y + 0.17 * s, z + 0.045 * s, 0.006 * s, 0.03 * s, 0.03 * s, Color("f08a3c")) # bochecha
		_b(p, x + 0.041 * sx * s, y + 0.195 * s, z + 0.035 * s, 0.006 * s, 0.015 * s, 0.015 * s, Color("1c1c1e"))
	_b(p, x, y + 0.05 * s, z - 0.11 * s, 0.04 * s, 0.02 * s, 0.15 * s, body.darkened(0.1)) # rabo comprido
	_b(p, x, y + 0.18 * s, z + 0.025 * s, 0.08 * s, 0.08 * s, 0.08 * s, head)
	_b(p, x, y + 0.245 * s, z + 0.005 * s, 0.02 * s, 0.07 * s, 0.02 * s, head)        # topete
	_b(p, x, y + 0.275 * s, z - 0.015 * s, 0.015 * s, 0.04 * s, 0.015 * s, head)
	_b(p, x, y + 0.17 * s, z + 0.075 * s, 0.025 * s, 0.025 * s, 0.025 * s, Color("8a8a8a")) # bico


## Gaiola de arame (fundo, grades, teto em degraus e porta) com centro da base em (x, y, z).
static func _cage(p: Array, x: float, y: float, z: float, w: float, h: float, col: Color) -> void:
	_b(p, x, y + 0.03, z, w + 0.04, 0.06, w + 0.04, col.darkened(0.3))          # bandeja
	_b(p, x, y + 0.061, z, w - 0.02, 0.005, w - 0.02, Color("e6d7b8"))            # forro (jornal)
	var n := 6
	for k in n + 1:
		var a := -w / 2.0 + w * k / n
		for side in [-1.0, 1.0]:
			_b(p, x + a, y + 0.06 + h / 2.0, z + side * w / 2.0, 0.012, h, 0.012, col)
			_b(p, x + side * w / 2.0, y + 0.06 + h / 2.0, z + a, 0.012, h, 0.012, col)
	for yy in [y + 0.06 + h * 0.5, y + 0.06 + h]:
		for side in [-1.0, 1.0]:
			_b(p, x, yy, z + side * w / 2.0, w, 0.015, 0.015, col)
			_b(p, x + side * w / 2.0, yy, z, 0.015, 0.015, w, col)
	for t in 3: # teto
		var tw := w * (0.8 - t * 0.25)
		_b(p, x, y + 0.08 + h + t * 0.04, z, tw, 0.012, tw, col)
	_b(p, x, y + 0.2 + h, z, 0.05, 0.05, 0.05, col)                            # argola
	_b(p, x, y + 0.06 + h * 0.4, z, w - 0.04, 0.015, 0.015, Color("a8794a"))      # poleiro de dentro
	_b(p, x + w * 0.35, y + 0.06 + h * 0.3, z + w / 2.0 - 0.04, 0.06, 0.04, 0.05, Color("e53935")) # comedouro
	_b(p, x - w * 0.35, y + 0.06 + h * 0.3, z + w / 2.0 - 0.04, 0.06, 0.04, 0.05, Color("2e86c1")) # bebedouro


## Peça que acende à noite (neon, painel de luz): fica no grupo "glow" do 3D.
static func _g(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color) -> void:
	p.append([Vector3(x, y, z), Vector3(w, h, d), col, "glow"])


## Fileira de garrafas de alturas e cores variadas entre x0 e x1, em pé sobre a altura y.
static func _bottles(p: Array, x0: float, x1: float, y: float, z: float, seed: int) -> void:
	var cols := [Color("2e7d32"), Color("6d3b22"), Color("c9a03b"), Color("8e2b2b"), Color("e8f0f2"), Color("1e5aa8")]
	var x := x0
	var k := 0
	while x < x1:
		var h := 0.14 + _rnd(seed * 31 + k) * 0.08
		var col: Color = cols[(seed + k) % cols.size()]
		_b(p, x, y + h / 2.0, z, 0.06, h, 0.06, col)
		_b(p, x, y + h + 0.025, z, 0.025, 0.05, 0.025, col.darkened(0.2))
		x += 0.09 + _rnd(seed * 17 + k) * 0.04
		k += 1


## Rodas com calota, faróis (cor fff3c4: acendem no trânsito), lanternas, para-choques e
## retrovisores, iguais para todos os carros. w = largura, zf/zb = frente/traseira,
## zw = distância das rodas, h = altura do meio da carroceria.
static func _car_common(p: Array, c: Color, w: float, zf: float, zb: float, zw: float, h: float, chrome: Color) -> void:
	var wr := 0.48 if h > 0.5 else 0.44
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_b(p, (w / 2.0) * sx, wr / 2.0, zw * sz, 0.22, wr, wr, Color("1c1c1e"))
			_b(p, (w / 2.0 + 0.11) * sx, wr / 2.0, zw * sz, 0.02, wr * 0.45, wr * 0.45, chrome)
		_b(p, (w / 2.0 - 0.3) * sx, h + 0.05, zf + 0.01, 0.32, 0.12, 0.03, Color("fff3c4"))
		_b(p, (w / 2.0 - 0.28) * sx, h + 0.05, zb - 0.01, 0.28, 0.12, 0.03, Color("b02020"))
		_b(p, (w / 2.0 - 0.02) * sx, h + 0.32, zf * 0.35, 0.1, 0.08, 0.12, c.darkened(0.2))
	for z in [zf, zb]:
		_b(p, 0, h - 0.15, z + (0.05 if z > 0 else -0.05), w + 0.04, 0.14, 0.1, Color("3a3a3e"))
	_b(p, 0, h - 0.02, zf + 0.02, 0.6, 0.1, 0.02, Color("2a2a2e"))
	_b(p, 0, h - 0.02, zb - 0.02, 0.4, 0.12, 0.02, Color("f4f1ea"))


static func _height_of(list: Array) -> float:
	var top := 0.1
	for part in list:
		top = maxf(top, part[0].y + part[1].y / 2.0)
	return top


static func height(type: String) -> float:
	return _height_of(parts(type))


## Luminária de teto descida `drop` (9): a base continua no teto e o fio estica até ela.
static func hung(type: String, list: Array, drop: float) -> Array:
	var def: Dictionary = Catalog.OBJECTS[type]
	if drop < 0.001 or not def.has("hang"):
		return list
	var out: Array = []
	for part in list:
		if part[0].y > def["hang"]:
			part = part.duplicate()
			part[0] += Vector3(0, drop, 0)
		out.append(part)
	for x in def.get("hang_x", [0.0]):
		out.append([Vector3(x, def["hang"] + drop / 2.0 - 0.005, 0), Vector3(0.02, drop + 0.03, 0.02), Color("2b2b2e")])
	return out


static var _foot_cache := {}


## Onde o móvel encosta no chão de verdade, visto de cima (em tiles, coordenadas locais):
## a caixa das peças, presa dentro do tamanho do catálogo. Serve para a colisão: uma
## cadeira de 0,6 não precisa ocupar o tile inteiro.
static func footprint(type: String) -> Rect2:
	if _foot_cache.has(type):
		return _foot_cache[type]
	var sz := Catalog.size_tiles(type)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for part in parts(type):
		var c: Vector3 = part[0]
		var s: Vector3 = part[1]
		lo = lo.min(Vector2(c.x - s.x / 2.0, c.z - s.z / 2.0))
		hi = hi.max(Vector2(c.x + s.x / 2.0, c.z + s.z / 2.0))
	var full := Rect2(-sz / 2.0, sz)
	var r := Rect2(lo, hi - lo).intersection(full) if lo.x < INF else full
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		r = full
	_foot_cache[type] = r
	return r


static var _low_foot_cache := {}


## Como footprint(), mas só com as peças que começam perto do chão: a copa da árvore ou o
## guarda-sol podem passar por cima do muro, o tronco não.
static func low_footprint(type: String) -> Rect2:
	if _low_foot_cache.has(type):
		return _low_foot_cache[type]
	var r := Rect2()
	for part in parts(type):
		var c: Vector3 = part[0]
		var s: Vector3 = part[1]
		if c.y - s.y / 2.0 > 0.5:
			continue
		var pr := Rect2(c.x - s.x / 2.0, c.z - s.z / 2.0, s.x, s.z)
		r = pr if r.size == Vector2.ZERO else r.merge(pr)
	var full := footprint(type)
	r = r.intersection(full)
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		r = full
	_low_foot_cache[type] = r
	return r


static var _cache := {}
static var _top_down_cache := {}


## Peças do móvel (cacheadas): lista de [centro, tamanho, cor].
static func parts(type: String) -> Array:
	if not _cache.has(type):
		_cache[type] = _build(type)
	return _cache[type]


static var _var_cache := {}
static var _var_top_cache := {}


## Peças na variação de cor v (0 = original). Variações inválidas voltam para a original.
static func parts_v(type: String, v: int) -> Array:
	if v <= 0:
		return parts(type)
	var key := "%s#%d" % [type, v]
	if not _var_cache.has(key):
		var vs := Catalog.variants(type)
		if v >= vs.size():
			return parts(type)
		_var_cache[key] = _build(type, vs[v][1], vs[v][2])
	return _var_cache[key]


# ---------- Cores por parte do móvel ----------

static var _zone_cache := {}
static var _tint_cache := {}


## Separa as peças em zonas pintáveis (estofado, pés, tampo...): peças da mesma cor, ou de tons
## dela, ficam juntas. {"of": zona de cada peça (-1 = vidro, água e neon não pintam), "rep": peça
## que dá o tom de cada zona}. É por variação: as raças de cachorro e gato têm peças diferentes.
static func zones(type: String, v := 0) -> Dictionary:
	var key := "%s#%d" % [type, v]
	if _zone_cache.has(key):
		return _zone_cache[key]
	var ps := parts_v(type, v)
	var order: Array = range(ps.size())
	var area := func(i: int) -> float:
		var s: Vector3 = ps[i][1]
		return s.x * s.y + s.y * s.z + s.x * s.z
	order.sort_custom(func(a, b): return area.call(a) > area.call(b) if not is_equal_approx(area.call(a), area.call(b)) else a < b)
	var of := PackedInt32Array()
	of.resize(ps.size())
	of.fill(-1)
	var rep: Array = []
	for i in order:
		if (ps[i].size() > 3 and not ps[i][3] in ["", "lamp"]) or ps[i][2].a < 1.0:
			continue
		for z in rep.size():
			if _same_paint(ps[rep[z]][2], ps[i][2]):
				of[i] = z
				break
		if of[i] < 0:
			of[i] = rep.size()
			rep.append(i)
	_zone_cache[key] = {"of": of, "rep": rep}
	return _zone_cache[key]


## A cor `b` é a mesma tinta que `a`, só mais clara ou mais escura?
static func _same_paint(a: Color, b: Color) -> bool:
	if a.s < 0.14 or b.s < 0.14: # brancos, cinzas e pretos: só o brilho separa
		return a.s < 0.2 and b.s < 0.2 and absf(a.v - b.v) < 0.28
	var dh := absf(a.h - b.h)
	return minf(dh, 1.0 - dh) < 0.035 and absf(a.s - b.s) < 0.3 and absf(a.v - b.v) < 0.4


## Peças na variação v com as zonas de `tint` ({"zona": cor}) repintadas, guardando o claro e
## escuro de cada peça.
static func parts_tint(type: String, v: int, tint: Dictionary) -> Array:
	if tint.is_empty():
		return parts_v(type, v)
	var key := "%s#%d#%s" % [type, v, tint]
	if _tint_cache.has(key):
		return _tint_cache[key]
	if _tint_cache.size() > 400: # testar muitas cores não pode encher a memória
		_tint_cache.clear()
	var zs := zones(type, v)
	var out: Array = []
	var src := parts_v(type, v)
	for i in src.size():
		var z := str(zs["of"][i]) if i < zs["of"].size() else "-1"
		if not tint.has(z):
			out.append(src[i])
			continue
		var c := Color.html(tint[z])
		var k: float = (src[i][2].get_luminance() + 0.05) / (src[zs["rep"][int(z)]][2].get_luminance() + 0.05)
		c = c.lerp(Color.WHITE, minf((k - 1.0) * 0.5, 0.4)) if k > 1.0 else c * maxf(k, 0.35)
		c.a = 1.0
		out.append([src[i][0], src[i][1], c] + src[i].slice(3))
	_tint_cache[key] = out
	return out


## Igual a parts_v, ordenado de baixo para cima (para o desenho visto de cima no 2D).
static func parts_top_down_v(type: String, v: int) -> Array:
	if v <= 0:
		return parts_top_down(type)
	var key := "%s#%d" % [type, v]
	if not _var_top_cache.has(key):
		_var_top_cache[key] = sort_top_down(parts_v(type, v))
	return _var_top_cache[key]


## As mesmas peças, da mais baixa para a mais alta (para desenhar de cima no 2D).
static func parts_top_down(type: String) -> Array:
	if not _top_down_cache.has(type):
		_top_down_cache[type] = sort_top_down(parts(type))
	return _top_down_cache[type]


## Cópia das peças ordenada da mais baixa para a mais alta (para desenhar vista de cima).
static func sort_top_down(list: Array) -> Array:
	var sorted: Array = list.duplicate()
	sorted.sort_custom(func(a, b): return a[0].y + a[1].y / 2.0 < b[0].y + b[1].y / 2.0)
	return sorted


## Mesmas peças, mas com outra cor base (usado nos carros do cenário).
static func parts_colored(type: String, hex: String) -> Array:
	return _build(type, hex)


static var _file_cache := {}


## Partes do arquivo models/`type`.json ([] = o móvel ainda é de caixas): {c, kind, center, size,
## mesh: {v, n}}, com os vértices em volta do centro da parte.
static func _file_parts(type: String) -> Array:
	if _file_cache.has(type):
		return _file_cache[type]
	var out: Array = []
	var path := "res://models/%s.json" % type
	if ResourceLoader.exists(path):
		for part in (load(path) as JSON).data["parts"]:
			var v := _vectors(part, "v")
			var box := AABB(v[0], Vector3.ZERO)
			for q in v:
				box = box.expand(q)
			out.append({"c": part["c"], "kind": part["kind"], "center": box.get_center(), "size": box.size.max(Vector3.ONE * 0.004),
				"mesh": {"v": Transform3D(Basis.IDENTITY, -box.get_center()) * v, "n": _vectors(part, "n")}})
	_file_cache[type] = out
	return out


static func _vectors(part: Dictionary, k: String) -> PackedVector3Array:
	return Marshalls.base64_to_raw(part[k]).decompress(int(part["size"]), FileAccess.COMPRESSION_GZIP).to_vector3_array()


## A peça é uma malha (e não uma caixa)? Devolve {v, n} ou null.
static func mesh_of(part: Array) -> Variant:
	return part[4] if part.size() > 4 else null


static func _build(type: String, col_override := "", accent_override := "") -> Array:
	var def: Dictionary = Catalog.OBJECTS[type]
	var c := Color.html(col_override if col_override != "" else def["color"])
	var p: Array = []
	# pelagem de duas cores: "acc_light" só aparece com a cor de detalhe mais clara que a principal
	# (peito e patas brancos), "acc_dark" só com ela mais escura (manchas, listras); sem ela, nenhuma
	var acc_kind := ""
	if accent_override != "":
		acc_kind = "acc_light" if Color(accent_override).get_luminance() > c.get_luminance() else "acc_dark"
	for f in _file_parts(type):
		var kind: String = f["kind"]
		if kind.begins_with("acc_"):
			if kind != acc_kind:
				continue
			kind = ""
		var tone := float(String(f["c"]).get_slice(":", 1)) if ":" in f["c"] else 0.0
		var base: Color
		var id := String(f["c"]).get_slice(":", 0)
		if id == "main":
			base = c
		elif id == "accent": # a cor de detalhe; sem ela, a principal
			base = Color.html(accent_override) if accent_override != "" else c
		elif id.begins_with("accent"): # "accent#cor": a cor vale quando a variação não tem a de detalhe
			base = Color.html(accent_override if accent_override != "" else id.trim_prefix("accent"))
		else:
			base = Color.html(id)
		p.append([f["center"], f["size"], base.lightened(tone) if tone > 0.0 else base.darkened(-tone), kind, f["mesh"]])
	if not p.is_empty():
		return p
	# cor de detalhe da variação: substitui a madeira e os tampos (quando o móvel tem)
	var wood := Color(accent_override if accent_override != "" else "8a6a46")
	var top_stone := Color(accent_override if accent_override != "" else "6a6f78")
	var top_light := Color(accent_override if accent_override != "" else "f2efe8")
	var white := Color("eef1f4")
	var metal := Color("b8c0c8")
	var dark := Color("2b2b2e")
	var gold := Color("d4b24a")
	var screen := Color("26384d")
	var screen_hi := Color("3d6f99")
	var glass := Color(0.82, 0.93, 1.0, 0.32)
	match type:
		"sofa": # 2 x 1
			_sofa(p, 2.0, c, 2)
		"sofa3": # 3 x 1
			_sofa(p, 3.0, c, 3)
		"poltrona": # 1 x 1
			_sofa(p, 0.92, c, 1)
		"cama": # 1 x 2 (cabeceira em -z)
			_bed(p, 1.0, c, wood)
		"cama_casal": # 2 x 2 (cabeceira em -z)
			_bed(p, 2.0, c, wood)
		"mesa": # 2 x 2 (tampo em 0,76)
			var leg := c.darkened(0.25)
			_b(p, 0, 0.73, 0, 2, 0.06, 2, c)
			_b(p, 0, 0.765, 0, 1.84, 0.01, 1.84, c.lightened(0.06))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.86 * sx, 0.4, 0.86 * sz, 0.12, 0.6, 0.12, leg)
					_b(p, 0.86 * sx, 0.05, 0.86 * sz, 0.09, 0.1, 0.09, leg.darkened(0.15))
				_b(p, 0, 0.64, 0.86 * sx, 1.6, 0.1, 0.05, leg)
				_b(p, 0.86 * sx, 0.64, 0, 0.05, 0.1, 1.6, leg)
		"planta": # 1 x 1
			var pot := Color("b5654a")
			_b(p, 0, 0.15, 0, 0.36, 0.3, 0.36, pot)
			_b(p, 0, 0.31, 0, 0.42, 0.05, 0.42, pot.lightened(0.08))
			_b(p, 0, 0.336, 0, 0.34, 0.01, 0.34, Color("4a3426"))
			_b(p, 0, 0.45, 0, 0.05, 0.24, 0.05, Color("5a7a3a"))
			_s(p, 0, 0.62, 0, 0.5, 0.3, 0.5, c, 0.06)
			_s(p, 0.15, 0.82, 0.08, 0.34, 0.26, 0.34, c.lightened(0.12), 0.05)
			_s(p, -0.14, 0.78, -0.1, 0.3, 0.24, 0.3, c.darkened(0.1), 0.05)
			_s(p, 0.02, 1.0, -0.02, 0.22, 0.18, 0.22, c.lightened(0.22), 0.04)
			_b(p, 0.27, 0.55, -0.12, 0.14, 0.12, 0.14, c.darkened(0.15))
			_b(p, -0.22, 0.6, 0.2, 0.12, 0.1, 0.12, c.lightened(0.05))
		"vaso": # privada, 1 x 1
			_b(p, 0, 0.16, 0.1, 0.3, 0.32, 0.4, white)                   # pé
			_s(p, 0, 0.36, 0.12, 0.46, 0.14, 0.58, white, 0.03)          # bacia
			_s(p, 0, 0.445, 0.12, 0.48, 0.04, 0.6, Color("dfe3e8"), 0.01) # tampa
			_s(p, 0, 0.62, -0.31, 0.52, 0.42, 0.2, white, 0.03)          # caixa acoplada
			_b(p, 0, 0.845, -0.31, 0.56, 0.03, 0.24, Color("dfe3e8"))
			_b(p, 0, 0.865, -0.31, 0.1, 0.02, 0.08, metal)               # botão
			_b(p, 0.32, 0.55, -0.3, 0.04, 0.06, 0.12, metal)             # papel higiênico
			_b(p, 0.36, 0.5, -0.3, 0.08, 0.12, 0.12, Color("fbfaf6"))
		"banheira": # 2 x 1
			var shell := Color("f4f6f8")
			_s(p, 0, 0.1, 0, 2, 0.2, 0.9, shell, 0.04)                          # fundo
			for sz in [-1, 1]:
				_s(p, 0, 0.29, 0.39 * sz, 2, 0.58, 0.12, shell, 0.03)        # bordas
			for sx in [-1, 1]:
				_s(p, 0.94 * sx, 0.29, 0, 0.12, 0.58, 0.9, shell, 0.03)
			_w(p, 0, 0.44, 0, 1.78, 0.02, 0.68, c)                            # água
			_b(p, -0.86, 0.68, -0.36, 0.05, 0.2, 0.05, metal)                # torneira
			_b(p, -0.86, 0.76, -0.29, 0.05, 0.05, 0.14, metal)
			_b(p, -0.74, 0.6, -0.4, 0.06, 0.04, 0.06, metal)
			_b(p, -0.98, 0.6, -0.4, 0.06, 0.04, 0.06, metal)
			_b(p, 0.4, 0.48, 0.1, 0.1, 0.07, 0.12, Color("f9d342"))          # patinho de borracha
			_b(p, 0.4, 0.55, 0.14, 0.07, 0.07, 0.07, Color("f9d342"))
			_b(p, 0.4, 0.545, 0.19, 0.04, 0.02, 0.04, Color("e8872a"))
			for b in [[-0.3, 0.05, 0.14], [-0.1, -0.15, 0.1], [0.1, 0.12, 0.12]]:
				_b(p, b[0], 0.46, b[1], b[2], 0.04, b[2], Color.WHITE)        # espuma
			_s(p, 0.82, 0.62, 0, 0.2, 0.1, 0.5, Color("ffffff"), 0.02)        # travesseiro de banho
		"tv": # 1 x 1
			var rk := Color("6b4f33")
			for sx in [-1, 1]:
				_b(p, 0.4 * sx, 0.03, 0, 0.06, 0.06, 0.4, dark)
			_b(p, 0, 0.25, 0, 0.92, 0.38, 0.5, rk)
			_b(p, 0, 0.455, 0, 0.96, 0.03, 0.54, rk.lightened(0.1))
			for sx in [-1, 1]:
				_b(p, 0.22 * sx, 0.25, 0.255, 0.42, 0.3, 0.02, rk.darkened(0.15))
				_b(p, 0.04 * sx, 0.25, 0.27, 0.02, 0.1, 0.02, metal)
			_b(p, 0, 0.485, -0.04, 0.3, 0.03, 0.16, dark)                   # pé da TV
			_b(p, 0, 0.54, -0.06, 0.06, 0.1, 0.04, dark)
			_b(p, 0, 0.8, -0.06, 0.86, 0.5, 0.05, c)                         # moldura
			_b(p, 0, 0.81, -0.033, 0.8, 0.43, 0.01, screen)
			_b(p, -0.22, 0.9, -0.027, 0.24, 0.16, 0.002, screen_hi)          # reflexo
		"fogao": # 1 x 1
			_b(p, 0, 0.04, 0, 0.84, 0.08, 0.82, dark)                        # rodapé
			_b(p, 0, 0.47, 0, 0.9, 0.78, 0.86, c)                            # corpo
			_b(p, 0, 0.875, 0, 0.9, 0.03, 0.86, Color("323236"))            # mesa preta
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.2 * sx, 0.895, 0.04 + 0.19 * sz, 0.24, 0.02, 0.24, Color("4a4a50"))
					_b(p, 0.2 * sx, 0.905, 0.04 + 0.19 * sz, 0.1, 0.01, 0.1, Color("18181a"))
			_b(p, 0, 0.98, -0.4, 0.9, 0.2, 0.06, c)                           # painel de trás
			for k in 4:
				_b(p, -0.3 + k * 0.2, 0.98, -0.365, 0.06, 0.06, 0.02, dark)  # botões
			_b(p, 0, 0.44, 0.44, 0.76, 0.48, 0.02, c.darkened(0.12))        # porta do forno
			_b(p, 0, 0.43, 0.452, 0.54, 0.26, 0.01, Color("1e1e22"))
			_b(p, 0, 0.72, 0.47, 0.6, 0.04, 0.04, metal)                      # puxador
			_b(p, 0, 0.13, 0.44, 0.76, 0.06, 0.02, c.darkened(0.2))         # gaveta
		"geladeira": # 1 x 1
			_b(p, 0, 0.04, 0.02, 0.84, 0.08, 0.8, dark)
			_s(p, 0, 0.79, 0, 0.9, 1.42, 0.86, c, 0.03)
			_b(p, 0, 1.06, 0.432, 0.88, 0.025, 0.01, c.darkened(0.3))      # divisão (congelador em cima)
			_b(p, -0.36, 1.26, 0.46, 0.04, 0.24, 0.05, metal)                # puxadores
			_b(p, -0.36, 0.76, 0.46, 0.04, 0.42, 0.05, metal)
			_b(p, 0.16, 1.28, 0.434, 0.22, 0.14, 0.01, Color("2a2e36"))     # painel / dispenser
			_b(p, 0.16, 1.31, 0.44, 0.1, 0.03, 0.004, Color("6fd0ff"))
			_b(p, 0.12, 0.7, 0.436, 0.18, 0.22, 0.004, Color("fff3c4"))      # desenho preso no ímã
			_b(p, 0.1, 0.73, 0.439, 0.08, 0.06, 0.003, Color("e57373"))
			_b(p, 0.16, 0.66, 0.439, 0.06, 0.05, 0.003, Color("64b5f6"))
			_b(p, 0.12, 0.82, 0.44, 0.04, 0.04, 0.01, Color("e53935"))
		"estante": # 2 x 1
			_b(p, 0, 0.73, -0.42, 2, 1.42, 0.06, wood.darkened(0.15))
			for sx in [-1, 1]:
				_b(p, 0.97 * sx, 0.73, 0, 0.06, 1.46, 0.9, wood)
			_b(p, 0, 1.475, 0, 2.04, 0.05, 0.94, wood.lightened(0.08))
			_b(p, 0, 0.04, 0.02, 1.9, 0.08, 0.86, wood.darkened(0.2))
			for y in [0.1, 0.46, 0.82, 1.18]:
				_b(p, 0, y, 0, 1.88, 0.04, 0.86, wood.lightened(0.1))
			var cols := [Color("b94a48"), Color("4a6fa5"), Color("d1a54a"), Color("5b8a5b"), Color("8a5a9a"), Color("e8e2d4")]
			var k := 0
			for r in [[0.12, -0.88, 7], [0.48, -0.2, 9], [0.84, -0.88, 5], [1.2, 0.05, 8]]:
				var x: float = r[1]
				for i in int(r[2]):
					var bw := 0.07 + fmod(k * 0.53, 0.04)
					var bh := 0.2 + fmod(k * 0.37, 0.1)
					_b(p, x + bw / 2.0, r[0] + bh / 2.0, 0.02, bw, bh, 0.5, cols[k % cols.size()])
					x += bw + 0.006
					k += 1
			_b(p, 0.5, 0.23, 0.05, 0.55, 0.22, 0.6, Color("c9a574"))           # cesto
			_b(p, 0.5, 0.31, 0.05, 0.56, 0.04, 0.61, Color("a8844f"))
			_b(p, -0.6, 0.57, 0.0, 0.14, 0.18, 0.14, Color("e8e2d4"))         # vasinho
			_s(p, -0.6, 0.72, 0.0, 0.22, 0.14, 0.22, Color("5aa860"), 0.03)
			for i in 3:                                                          # livros deitados
				_b(p, 0.5, 0.86 + i * 0.045, 0.02, 0.4 - i * 0.04, 0.04, 0.32, cols[(i + 2) % cols.size()])
			_b(p, -0.55, 1.31, -0.3, 0.22, 0.22, 0.03, dark)                   # porta-retrato
			_b(p, -0.55, 1.31, -0.283, 0.17, 0.17, 0.005, Color("8ec5e8"))
		"carro": # 2 x 3 (frente em +z)
			_b(p, 0, 0.45, 0, 1.8, 0.46, 3, c)                                  # carroceria
			_b(p, 0, 0.7, 0.85, 1.7, 0.06, 1.1, c.lightened(0.06))             # capô
			_b(p, 0, 0.88, -0.2, 1.6, 0.36, 1.5, Color("6f9fc0"))              # vidros
			_b(p, 0, 0.88, -0.2, 1.64, 0.3, 1.2, c)                             # colunas
			_b(p, 0, 1.08, -0.25, 1.62, 0.07, 1.4, c)                           # teto
			for sz in [-1, 1]:
				_b(p, 0, 0.3, 1.5 * sz, 1.84, 0.14, 0.1, Color("3a3a3e"))       # para-choques
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.9 * sx, 0.23, 0.95 * sz, 0.22, 0.46, 0.46, Color("1c1c1e"))   # rodas
					_b(p, 1.01 * sx, 0.23, 0.95 * sz, 0.02, 0.22, 0.22, metal)            # calotas
				_b(p, 0.6 * sx, 0.5, 1.51, 0.34, 0.12, 0.03, Color("fff3c4"))   # faróis
				_b(p, 0.62 * sx, 0.5, -1.51, 0.3, 0.12, 0.03, Color("b02020"))  # lanternas
				_b(p, 0.88 * sx, 0.78, 0.5, 0.1, 0.08, 0.12, c.darkened(0.2))   # retrovisores
			_b(p, 0, 0.42, 1.51, 0.6, 0.1, 0.02, Color("2a2a2e"))               # grade
			_b(p, 0, 0.42, -1.52, 0.4, 0.12, 0.02, Color("f4f1ea"))             # placa
		"hatch": # 2 x 3: compacto, traseira reta
			_b(p, 0, 0.45, 0.1, 1.76, 0.46, 2.6, c)
			_b(p, 0, 0.7, 0.85, 1.66, 0.06, 0.9, c.lightened(0.06))
			_b(p, 0, 0.88, -0.25, 1.56, 0.38, 1.6, Color("6f9fc0"))
			_b(p, 0, 0.88, -0.25, 1.6, 0.3, 1.3, c)
			_b(p, 0, 1.08, -0.32, 1.6, 0.07, 1.45, c)
			_car_common(p, c, 1.76, 1.4, -1.2, 0.82, 0.46, metal)
		"suv": # 2 x 3: alto, rodas grandes, rack no teto e estepe atrás
			_b(p, 0, 0.56, 0, 1.86, 0.62, 2.9, c)
			_b(p, 0, 0.9, 0.95, 1.76, 0.06, 0.95, c.lightened(0.06))
			_b(p, 0, 1.08, -0.3, 1.7, 0.42, 1.9, Color("6f9fc0"))
			_b(p, 0, 1.08, -0.3, 1.74, 0.34, 1.6, c)
			_b(p, 0, 1.32, -0.32, 1.74, 0.08, 1.85, c)
			for sx in [-1, 1]:
				_b(p, 0.7 * sx, 1.39, -0.32, 0.05, 0.05, 1.6, Color("2b2b2e"))
			_b(p, 0, 0.62, -1.5, 0.5, 0.5, 0.14, Color("1c1c1e"))
			_b(p, 0, 0.62, -1.56, 0.26, 0.26, 0.02, metal)
			_car_common(p, c, 1.86, 1.45, -1.45, 0.95, 0.56, metal)
		"picape": # 2 x 3: cabine na frente e caçamba atrás
			_b(p, 0, 0.5, 0, 1.84, 0.5, 3.0, c)
			_b(p, 0, 0.94, 0.25, 1.66, 0.38, 1.1, Color("6f9fc0"))
			_b(p, 0, 0.94, 0.25, 1.7, 0.3, 0.8, c)
			_b(p, 0, 1.16, 0.2, 1.7, 0.07, 1.05, c)
			_b(p, 0, 0.76, -0.85, 1.64, 0.02, 1.3, Color("2b2b2e"))
			for sx in [-1, 1]:
				_b(p, 0.88 * sx, 0.88, -0.85, 0.08, 0.26, 1.3, c)
			_b(p, 0, 0.88, -1.46, 1.84, 0.26, 0.08, c.darkened(0.1))
			_b(p, 0, 0.84, -0.35, 1.7, 0.18, 0.06, c.darkened(0.15))
			_car_common(p, c, 1.84, 1.5, -1.5, 0.95, 0.5, metal)
		"van": # 2 x 3: furgão alto, duas cores
			_b(p, 0, 0.52, 0, 1.86, 0.64, 3.0, c)
			_b(p, 0, 1.15, 0, 1.86, 0.62, 3.0, Color("f4f1ea"))
			_b(p, 0, 1.12, 1.502, 1.66, 0.42, 0.01, Color("6f9fc0"))
			for sx in [-1, 1]:
				_b(p, 0.932 * sx, 1.15, -0.2, 0.01, 0.34, 1.9, Color("6f9fc0"))
			_b(p, 0, 0.85, 1.5, 0.6, 0.3, 0.02, Color("f4f1ea"))
			_b(p, 0, 1.47, 0, 1.8, 0.04, 2.9, Color("e8e2d4"))
			_car_common(p, c, 1.86, 1.5, -1.5, 0.95, 0.5, metal)
		"esportivo": # 2 x 3: baixo e largo, com aerofólio
			_b(p, 0, 0.38, 0, 1.92, 0.34, 3.0, c)
			_b(p, 0, 0.58, 0.85, 1.8, 0.06, 1.2, c.lightened(0.08))
			_b(p, 0, 0.7, -0.2, 1.5, 0.28, 1.2, Color("3a4a5a"))
			_b(p, 0, 0.7, -0.2, 1.54, 0.2, 0.9, c)
			_b(p, 0, 0.86, -0.28, 1.5, 0.05, 0.95, c)
			_b(p, 0, 0.82, -1.38, 1.7, 0.04, 0.25, c.darkened(0.2))
			for sx in [-1, 1]:
				_b(p, 0.6 * sx, 0.66, -1.38, 0.05, 0.28, 0.05, c.darkened(0.3))
				_b(p, 0.3 * sx, 0.42, 1.51, 0.4, 0.06, 0.02, Color("1c1c1e"))
			_car_common(p, c, 1.92, 1.5, -1.5, 0.95, 0.38, metal)
		"carro_antigo": # 2 x 3: arredondado, para-lamas saltados e cromados
			_s(p, 0, 0.5, 0, 1.6, 0.46, 2.8, c, 0.1)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_s(p, 0.8 * sx, 0.45, 0.95 * sz, 0.32, 0.36, 0.78, c, 0.07)
			_s(p, 0, 0.9, -0.25, 1.36, 0.4, 1.3, Color("6f9fc0"), 0.08)
			_s(p, 0, 0.92, -0.25, 1.4, 0.32, 1.0, c, 0.06)
			_s(p, 0, 1.1, -0.28, 1.3, 0.08, 1.15, c, 0.03)
			_car_common(p, c, 1.6, 1.42, -1.42, 0.95, 0.45, Color("e0e4e8"))
		"moto": # 0,5 x 1: rodas, motor, tanque, banco, guidão e farol
			for z in [0.36, -0.36]:
				_b(p, 0, 0.17, z, 0.08, 0.34, 0.22, Color("1c1c1e"))
				_b(p, 0, 0.17, z, 0.08, 0.22, 0.34, Color("1c1c1e"))
				_b(p, 0, 0.17, z, 0.09, 0.1, 0.1, metal)
			_b(p, 0, 0.27, 0, 0.14, 0.16, 0.24, metal.darkened(0.15))          # motor
			_b(p, 0, 0.38, 0, 0.06, 0.06, 0.6, Color("2b2b2e"))                # quadro
			_s(p, 0, 0.5, 0.08, 0.2, 0.12, 0.26, c, 0.02)                      # tanque
			_b(p, 0, 0.52, -0.16, 0.18, 0.06, 0.3, Color("1c1c1e"))            # banco
			_b(p, 0, 0.45, -0.34, 0.16, 0.08, 0.16, c)                         # rabeta
			_b(p, 0, -0.0 + 0.44, -0.42, 0.08, 0.04, 0.03, Color("b02020"))
			for sx in [-1, 1]:
				_b(p, 0.05 * sx, 0.36, 0.33, 0.03, 0.42, 0.03, metal)          # garfo
			_b(p, 0, 0.62, 0.3, 0.06, 0.06, 0.06, Color("2b2b2e"))
			_b(p, 0, 0.66, 0.28, 0.46, 0.03, 0.03, Color("2b2b2e"))            # guidão
			_b(p, 0, 0.58, 0.36, 0.1, 0.08, 0.04, Color("fff3c4"))             # farol
			_b(p, 0.1, 0.2, -0.2, 0.05, 0.05, 0.36, metal)                     # escapamento
		"bicicleta": # 0,25 x 0,75: aros, quadro, banco e guidão
			for z in [0.25, -0.25]:
				for sg in [[0, 0.32, 0.03], [0, 0.02, 0.03]]:
					_b(p, 0, sg[1], z, 0.025, 0.025, 0.2, Color("1c1c1e"))
				_b(p, 0, 0.17, z + 0.15, 0.025, 0.2, 0.025, Color("1c1c1e"))
				_b(p, 0, 0.17, z - 0.15, 0.025, 0.2, 0.025, Color("1c1c1e"))
				_b(p, 0, 0.17, z, 0.03, 0.03, 0.03, metal)
			_b(p, 0, 0.36, 0.02, 0.025, 0.025, 0.3, c)                        # quadro
			_b(p, 0, 0.27, 0.1, 0.025, 0.18, 0.025, c)
			_b(p, 0, 0.27, -0.1, 0.025, 0.2, 0.025, c)
			_b(p, 0, 0.17, -0.15, 0.025, 0.025, 0.2, c)
			_b(p, 0, 0.28, 0.2, 0.025, 0.24, 0.025, c)                        # garfo
			_b(p, 0, 0.42, -0.1, 0.06, 0.025, 0.1, Color("1c1c1e"))           # banco
			_b(p, 0, 0.46, 0.2, 0.24, 0.02, 0.02, Color("2b2b2e"))            # guidão
			_b(p, 0, 0.17, -0.02, 0.1, 0.02, 0.02, metal)                     # pedal
		"mesa_centro": # 2 x 1 (tampo em 0,41)
			_b(p, 0, 0.385, 0, 1.8, 0.05, 0.8, c)
			_b(p, 0, 0.405, 0, 1.66, 0.01, 0.66, c.lightened(0.12))
			_b(p, 0, 0.12, 0, 1.6, 0.03, 0.62, c.darkened(0.15))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.82 * sx, 0.18, 0.32 * sz, 0.08, 0.36, 0.08, c.darkened(0.3))
			_b(p, -0.4, 0.145, 0.05, 0.32, 0.02, 0.24, Color("c0504d"))         # revistas
			_b(p, -0.37, 0.165, 0.03, 0.3, 0.02, 0.22, Color("4a7ab0"))
			_b(p, 0.45, 0.16, 0.0, 0.2, 0.05, 0.2, Color("e8e2d4"))
		"rack": # 2 x 1 (tampo em 0,64)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.9 * sx, 0.04, 0.28 * sz, 0.06, 0.08, 0.06, dark)
			_b(p, 0, 0.35, 0, 2, 0.54, 0.7, c)
			_b(p, 0, 0.62, 0, 2.04, 0.04, 0.74, c.lightened(0.12))
			for sx in [-1, 1]:
				_b(p, 0.62 * sx, 0.35, 0.355, 0.7, 0.46, 0.02, c.darkened(0.15))
				_b(p, 0.32 * sx, 0.35, 0.37, 0.03, 0.14, 0.02, metal)
			_b(p, 0, 0.35, 0.345, 0.46, 0.46, 0.02, c.darkened(0.5))           # nicho aberto
			_b(p, 0, 0.17, 0.36, 0.38, 0.07, 0.02, Color("1c1c1e"))             # aparelho
			_b(p, 0.12, 0.17, 0.372, 0.05, 0.012, 0.005, Color("4fc3f7"))
		"luminaria": # 1 x 1 (a peça 2 é a cúpula que acende)
			_b(p, 0, 0.025, 0, 0.36, 0.05, 0.36, dark)
			_b(p, 0, 0.66, 0, 0.05, 1.22, 0.05, dark)
			_b(p, 0, 1.3, 0, 0.42, 0.3, 0.42, c)
			_b(p, 0, 1.455, 0, 0.34, 0.02, 0.34, c.darkened(0.15))
			_b(p, 0, 1.15, 0, 0.44, 0.02, 0.44, c.darkened(0.15))
			_b(p, 0, 0.065, 0, 0.24, 0.03, 0.24, dark.lightened(0.15))
		"piano": # 2 x 1 (teclado na frente)
			var keys := Color("f6f4ee")
			_b(p, 0, 0.6, -0.22, 2, 1.0, 0.46, c)
			_b(p, 0, 1.12, -0.22, 2.04, 0.04, 0.5, c.lightened(0.08))
			_b(p, 0, 0.05, -0.22, 2.02, 0.1, 0.5, c.darkened(0.3))
			_b(p, 0, 0.66, 0.16, 1.9, 0.08, 0.32, c)
			_b(p, 0, 0.715, 0.17, 1.7, 0.03, 0.26, keys)
			for o in 4:
				for off in [0.06, 0.12, 0.24, 0.30, 0.36]:
					_b(p, -0.84 + o * 0.42 + off, 0.74, 0.12, 0.03, 0.02, 0.15, Color("1a1a1c"))
			for sx in [-1, 1]:
				_b(p, 0.92 * sx, 0.73, 0.16, 0.12, 0.12, 0.34, c)
				_b(p, 0.9 * sx, 0.31, 0.26, 0.08, 0.62, 0.08, c)
			_b(p, 0, 0.9, -0.02, 0.7, 0.26, 0.03, c.darkened(0.1))              # estante de partitura
			_b(p, -0.12, 0.92, 0.0, 0.22, 0.2, 0.01, keys)
			_b(p, 0.12, 0.92, 0.0, 0.22, 0.2, 0.01, keys.darkened(0.04))
			for i in 3:
				_b(p, -0.08 + 0.08 * i, 0.12, 0.04, 0.04, 0.02, 0.1, gold)      # pedais
			_b(p, 0.7, 1.19, -0.22, 0.06, 0.1, 0.06, Color("f4f1ea"))           # velas
			_b(p, 0.82, 1.17, -0.22, 0.06, 0.06, 0.06, Color("f4f1ea"))
		"lareira": # 2 x 1 (abertura na frente; a peça 2 é o fogo)
			_b(p, 0, 0.6, -0.14, 2, 1.2, 0.62, c)
			_b(p, 0, 0.36, 0.17, 0.9, 0.56, 0.02, Color("1d1d1d"))
			_b(p, 0, 0.22, 0.16, 0.5, 0.22, 0.04, Color("ff9a3a"))
			_b(p, 0, 0.28, 0.172, 0.24, 0.16, 0.02, Color("ffd36a"))
			_b(p, 0, 0.12, 0.17, 0.62, 0.07, 0.07, Color("4a2e1c"))            # lenha
			_b(p, 0.05, 0.17, 0.18, 0.5, 0.06, 0.06, Color("5c3b26"))
			_b(p, 0, 0.68, 0.2, 1.1, 0.1, 0.06, c.lightened(0.15))             # moldura
			for sx in [-1, 1]:
				_b(p, 0.5 * sx, 0.36, 0.2, 0.1, 0.62, 0.06, c.lightened(0.15))
			_b(p, 0, 0.98, 0.04, 2.2, 0.07, 0.46, Color("6b4a2b"))             # consolo de madeira
			_b(p, 0, 0.03, 0.3, 1.5, 0.06, 0.32, c.darkened(0.2))              # soleira
			_b(p, -0.75, 1.07, 0.05, 0.06, 0.12, 0.06, Color("f4f1ea"))         # velas
			_b(p, -0.64, 1.05, 0.05, 0.06, 0.08, 0.06, Color("f4f1ea"))
			_b(p, 0.6, 1.11, 0.02, 0.22, 0.2, 0.1, Color("8a5a2b"))             # relógio
			_b(p, 0.6, 1.12, 0.075, 0.14, 0.14, 0.005, Color("f4f1ea"))
			_b(p, 0.05, 1.12, -0.1, 0.4, 0.22, 0.03, gold)                     # quadrinho
			_b(p, 0.05, 1.12, -0.083, 0.34, 0.16, 0.005, Color("8ec5e8"))
		"cadeira": # 1 x 1
			var leg := c.darkened(0.3)
			for sx in [-1, 1]:
				_b(p, 0.25 * sx, 0.22, 0.3, 0.06, 0.44, 0.06, leg)
				_b(p, 0.25 * sx, 0.48, -0.21, 0.06, 0.96, 0.06, leg)          # pé de trás sobe e vira encosto
			_b(p, 0, 0.46, 0.05, 0.62, 0.05, 0.62, c)
			_s(p, 0, 0.5, 0.07, 0.52, 0.05, 0.5, c.lightened(0.25), 0.015)  # almofada
			_b(p, 0, 0.9, -0.21, 0.62, 0.12, 0.05, c)
			for x in [-0.12, 0.0, 0.12]:
				_b(p, x, 0.69, -0.21, 0.05, 0.32, 0.03, c.darkened(0.1))
			_b(p, 0, 0.12, 0.05, 0.5, 0.03, 0.03, leg)
		"pia": # 2 x 1 (cuba na esquerda; tampo em 0,845)
			_cabinet(p, 2.0, c, top_stone, 0.845)
			_b(p, 0, 0.9, -0.46, 2.02, 0.12, 0.03, top_stone)                   # rodapia
			_b(p, -0.45, 0.848, 0.04, 0.74, 0.01, 0.56, metal)                  # cuba
			_b(p, -0.45, 0.852, 0.04, 0.64, 0.005, 0.46, Color("6f7780"))
			_b(p, -0.45, 0.88, -0.32, 0.08, 0.06, 0.08, metal)                  # torneira
			_b(p, -0.45, 1.0, -0.32, 0.05, 0.22, 0.05, metal)
			_b(p, -0.45, 1.1, -0.2, 0.05, 0.05, 0.24, metal)
			_b(p, -0.45, 1.06, -0.1, 0.05, 0.06, 0.05, metal)
			for sx in [-1, 1]:
				_b(p, 0.5 * sx, 0.45, 0.415, 0.94, 0.6, 0.02, c.darkened(0.1))
				_b(p, 0.1 * sx, 0.65, 0.432, 0.03, 0.12, 0.02, metal)
			_b(p, 0.55, 0.5, 0.43, 0.18, 0.26, 0.01, Color("e57373"))           # pano de prato
			_b(p, 0.55, 0.5, 0.432, 0.18, 0.04, 0.008, Color("fbfaf6"))
			_b(p, 0.5, 0.87, -0.2, 0.22, 0.04, 0.22, Color("e8e2d4"))           # pratos
			_b(p, 0.5, 0.91, -0.2, 0.2, 0.04, 0.2, Color("e8e2d4").darkened(0.05))
		"balcao": # 1 x 1 (tampo em 0,845)
			_cabinet(p, 0.95, c, top_stone, 0.845)
			_b(p, 0, 0.9, -0.46, 1.0, 0.12, 0.03, top_stone)
			_b(p, 0, 0.7, 0.415, 0.86, 0.14, 0.02, c.darkened(0.1))
			_b(p, 0, 0.7, 0.43, 0.24, 0.03, 0.02, metal)
			_b(p, 0, 0.36, 0.415, 0.86, 0.48, 0.02, c.darkened(0.1))
			_b(p, 0.34, 0.5, 0.43, 0.03, 0.14, 0.02, metal)
		"armario": # 1 x 1
			_b(p, 0, 0.05, -0.1, 0.9, 0.1, 0.6, dark)
			_b(p, 0, 0.79, -0.12, 0.95, 1.38, 0.7, c)
			_b(p, 0, 1.5, -0.12, 0.99, 0.04, 0.74, c.lightened(0.1))
			_b(p, 0, 1.12, 0.235, 0.88, 0.66, 0.02, c.darkened(0.1))
			_b(p, 0, 0.45, 0.235, 0.88, 0.64, 0.02, c.darkened(0.1))
			_b(p, 0.36, 0.92, 0.25, 0.03, 0.18, 0.02, metal)
			_b(p, 0.36, 0.68, 0.25, 0.03, 0.18, 0.02, metal)
		"ilha": # 3 x 1 (tampo em 0,88; sobra atrás para as banquetas)
			_b(p, 0, 0.05, 0.04, 2.8, 0.1, 0.6, dark)
			_b(p, 0, 0.475, 0.08, 2.9, 0.75, 0.74, c)
			_b(p, 0, 0.85, 0, 3, 0.06, 1, top_light)
			for sx in [-1, 0, 1]:
				_b(p, 0.95 * sx, 0.7, 0.455, 0.88, 0.14, 0.02, c.darkened(0.12))
				_b(p, 0.95 * sx, 0.7, 0.47, 0.24, 0.03, 0.02, metal)
				_b(p, 0.95 * sx, 0.36, 0.455, 0.88, 0.48, 0.02, c.darkened(0.12))
				_b(p, 0.95 * sx + 0.34, 0.5, 0.47, 0.03, 0.14, 0.02, metal)
		"guarda_roupa": # 2 x 1
			_b(p, 0, 0.05, -0.02, 1.94, 0.1, 0.72, c.darkened(0.3))
			_b(p, 0, 0.79, 0, 2, 1.38, 0.8, c)
			_b(p, 0, 1.505, 0, 2.06, 0.05, 0.86, c.lightened(0.1))
			for sx in [-1, 1]:
				_b(p, 0.5 * sx, 0.92, 0.405, 0.95, 1.08, 0.02, c.darkened(0.1))
				_b(p, 0.5 * sx, 0.24, 0.405, 0.95, 0.22, 0.02, c.darkened(0.15))
				_b(p, 0.07 * sx, 0.95, 0.425, 0.03, 0.22, 0.02, gold)
				_b(p, 0.5 * sx, 0.24, 0.425, 0.14, 0.03, 0.02, gold)
			_b(p, 0.5, 0.94, 0.418, 0.6, 0.86, 0.006, Color("d6eef8"))           # espelho na porta
		"criado": # 1 x 1 (tampo em 0,5)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.26 * sx, 0.04, 0.26 * sz, 0.05, 0.08, 0.05, c.darkened(0.3))
			_b(p, 0, 0.28, 0, 0.62, 0.4, 0.62, c)
			_b(p, 0, 0.49, 0, 0.66, 0.02, 0.66, c.lightened(0.12))
			for y in [0.37, 0.18]:
				_b(p, 0, y, 0.315, 0.54, 0.16, 0.02, c.darkened(0.15))
				_b(p, 0, y, 0.335, 0.06, 0.04, 0.03, gold)
		"comoda": # 2 x 1 (tampo em 0,845)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.88 * sx, 0.04, 0.28 * sz, 0.06, 0.08, 0.06, c.darkened(0.3))
			_b(p, 0, 0.44, 0, 1.9, 0.72, 0.7, c)
			_b(p, 0, 0.82, 0, 2, 0.05, 0.78, c.lightened(0.12))
			for y in [0.2, 0.43, 0.66]:
				for sx in [-1, 1]:
					_b(p, 0.46 * sx, y, 0.355, 0.86, 0.2, 0.02, c.darkened(0.15))
					_b(p, 0.46 * sx, y, 0.37, 0.14, 0.03, 0.02, gold)
		"escrivaninha": # 2 x 1 (tampo em 0,75)
			_b(p, 0, 0.72, 0, 2, 0.06, 0.9, c)
			_b(p, -0.93, 0.345, 0, 0.06, 0.69, 0.84, c.darkened(0.2))
			_b(p, 0.7, 0.345, 0, 0.5, 0.69, 0.82, c.darkened(0.08))           # gaveteiro
			for y in [0.13, 0.35, 0.57]:
				_b(p, 0.7, y, 0.415, 0.44, 0.19, 0.02, c.darkened(0.2))
				_b(p, 0.7, y, 0.43, 0.12, 0.03, 0.02, metal)
			_b(p, -0.12, 0.45, -0.4, 1.56, 0.4, 0.03, c.darkened(0.2))
			_b(p, 0, 0.765, -0.28, 0.24, 0.03, 0.16, dark)                     # monitor
			_b(p, 0, 0.83, -0.3, 0.05, 0.12, 0.04, dark)
			_b(p, 0, 1.0, -0.3, 0.64, 0.38, 0.04, Color("1c1f26"))
			_b(p, 0, 1.0, -0.278, 0.58, 0.32, 0.005, screen_hi)
			_b(p, -0.05, 0.76, 0.08, 0.46, 0.02, 0.15, Color("d6d9dd"))         # teclado e mouse
			_b(p, 0.3, 0.76, 0.1, 0.05, 0.02, 0.08, Color("d6d9dd"))
			_b(p, -0.6, 0.8, -0.1, 0.08, 0.1, 0.08, Color("e57373"))            # caneca
		"pia_banheiro": # 1 x 1
			_b(p, 0, 0.03, -0.16, 0.3, 0.06, 0.26, c)
			_b(p, 0, 0.36, -0.16, 0.2, 0.62, 0.18, c)
			_s(p, 0, 0.76, -0.1, 0.66, 0.18, 0.5, c, 0.03)
			_b(p, 0, 0.852, -0.07, 0.5, 0.01, 0.34, Color("d6dde3"))
			_b(p, 0, 0.9, -0.3, 0.05, 0.1, 0.05, metal)
			_b(p, 0, 0.94, -0.24, 0.04, 0.04, 0.12, metal)
			for sx in [-1, 1]:
				_b(p, 0.12 * sx, 0.88, -0.3, 0.05, 0.04, 0.05, metal)
			_b(p, 0.24, 0.87, -0.26, 0.08, 0.04, 0.05, Color("f8bbd0"))         # sabonete
		"box": # 1 x 1 (entrada na frente, à esquerda)
			_b(p, 0, 0.04, 0, 0.96, 0.08, 0.96, Color("f2f4f6"))
			_b(p, 0, 0.082, 0, 0.1, 0.005, 0.1, metal)                           # ralo
			_b(p, 0, 0.79, -0.46, 0.96, 1.42, 0.04, c)                          # paredes de azulejo
			_b(p, -0.46, 0.79, 0, 0.04, 1.42, 0.96, c)
			_b(p, 0.46, 0.79, 0.02, 0.02, 1.42, 0.88, glass)                    # vidros
			_b(p, 0.14, 0.79, 0.46, 0.62, 1.42, 0.02, glass)
			_b(p, 0.46, 0.79, 0.46, 0.03, 1.42, 0.03, metal)
			_b(p, 0.46, 1.5, 0, 0.03, 0.03, 0.96, metal)
			_b(p, 0.0, 1.5, 0.46, 0.96, 0.03, 0.03, metal)
			_b(p, 0, 1.0, -0.42, 0.03, 0.8, 0.03, metal)                        # chuveiro
			_b(p, 0, 1.4, -0.34, 0.03, 0.03, 0.16, metal)
			_b(p, 0, 1.38, -0.26, 0.16, 0.03, 0.16, metal)
			_b(p, 0, 0.9, -0.43, 0.08, 0.08, 0.03, metal)
			_b(p, -0.32, 0.47, -0.36, 0.22, 0.02, 0.12, metal)                  # prateleira
			_b(p, -0.38, 0.55, -0.36, 0.06, 0.14, 0.06, Color("4fc3f7"))
			_b(p, -0.29, 0.53, -0.36, 0.06, 0.1, 0.06, Color("f48fb1"))
		"lavadora": # 1 x 1 (tampo em 0,9)
			_s(p, 0, 0.46, 0, 0.9, 0.84, 0.85, c, 0.03)
			_b(p, 0, 0.89, 0, 0.9, 0.02, 0.85, c.lightened(0.05))
			_b(p, 0, 0.79, 0.43, 0.84, 0.14, 0.01, c.darkened(0.08))
			_b(p, 0.18, 0.79, 0.437, 0.18, 0.06, 0.005, Color("2a2e36"))
			_b(p, 0.18, 0.79, 0.44, 0.08, 0.02, 0.003, Color("6fd0ff"))
			_b(p, -0.25, 0.79, 0.44, 0.09, 0.09, 0.02, metal)
			_b(p, 0, 0.42, 0.435, 0.56, 0.4, 0.02, metal)                       # porta redonda
			_b(p, 0, 0.42, 0.435, 0.4, 0.56, 0.02, metal)
			_b(p, 0, 0.42, 0.447, 0.42, 0.3, 0.01, Color("5e8aa3"))
			_b(p, 0, 0.42, 0.447, 0.3, 0.42, 0.01, Color("5e8aa3"))
			_b(p, 0.05, 0.35, 0.453, 0.18, 0.08, 0.004, Color("e57373"))       # roupa girando
		"arvore": # 2 x 2
			_tree(p, c, 1.0, 1.1)
		"arbusto": # 1 x 1
			_s(p, 0, 0.3, 0, 0.8, 0.6, 0.8, c, 0.08)
			_s(p, 0.15, 0.62, 0.1, 0.5, 0.3, 0.5, c.lightened(0.12), 0.06)
			_s(p, -0.2, 0.52, -0.15, 0.4, 0.3, 0.4, c.darkened(0.08), 0.05)
			for f in [[0.41, 0.4, 0.15], [-0.41, 0.3, -0.1], [0.1, 0.45, 0.41], [-0.2, 0.25, 0.41], [0.25, 0.5, -0.41], [-0.3, 0.6, 0.2]]:
				_b(p, f[0], f[1], f[2], 0.07, 0.07, 0.07, Color("f48fb1"))
		"churrasqueira": # 1 x 1: base de tijolo, bancada, fogo, coifa e chaminé
			var brick := c
			_b(p, 0, 0.4, 0.1, 0.9, 0.8, 0.7, brick)
			_b(p, 0, 0.82, 0.1, 0.95, 0.04, 0.75, Color("6a6f78"))
			_b(p, 0, 1.05, -0.15, 0.9, 0.5, 0.2, brick)
			_b(p, 0.42, 1.05, 0.05, 0.06, 0.5, 0.3, brick)
			_b(p, -0.42, 1.05, 0.05, 0.06, 0.5, 0.3, brick)
			_b(p, 0, 0.9, 0.1, 0.7, 0.02, 0.5, Color("2b2b2e"))
			_b(p, 0, 0.86, 0.05, 0.6, 0.03, 0.4, Color("e8572a"))
			_b(p, 0, 1.4, -0.05, 0.9, 0.2, 0.6, brick.darkened(0.15))
			_b(p, 0, 1.9, -0.2, 0.35, 0.9, 0.3, brick.darkened(0.15))
			_b(p, 0, 0.4, 0.455, 0.6, 0.5, 0.02, brick.darkened(0.25))
			for y in [0.2, 0.4, 0.6]:                                          # rejunte dos tijolos
				_b(p, 0, y, 0.452, 0.9, 0.012, 0.01, brick.lightened(0.2))
			_b(p, -0.15, 0.93, 0.15, 0.2, 0.04, 0.08, Color("8e3b2a"))         # linguiças
			_b(p, 0.15, 0.93, 0.05, 0.2, 0.04, 0.08, Color("8e3b2a"))
		"espreguicadeira": # 1 x 2 (cabeceira em -z)
			var frame := Color("b88a56")
			for sx in [-1, 1]:
				_b(p, 0.32 * sx, 0.1, 0.7, 0.05, 0.2, 0.05, frame)
				_b(p, 0.32 * sx, 0.1, -0.2, 0.05, 0.2, 0.05, frame)
				_b(p, 0.34 * sx, 0.22, 0.25, 0.04, 0.04, 1.2, frame)
			for i in 6:
				_b(p, 0, 0.21, -0.25 + i * 0.2, 0.68, 0.03, 0.14, frame)
			_s(p, 0, 0.27, 0.25, 0.6, 0.08, 1.0, c, 0.02)
			_s(p, 0, 0.33, -0.48, 0.6, 0.1, 0.24, c.darkened(0.08), 0.02)
			_s(p, 0, 0.42, -0.7, 0.6, 0.14, 0.22, c.darkened(0.12), 0.02)
			_s(p, 0, 0.5, -0.66, 0.4, 0.08, 0.14, Color.WHITE, 0.02)            # travesseiro
			_b(p, 0.1, 0.32, 0.6, 0.32, 0.02, 0.24, Color("4fc3f7"))            # toalha
		"mesa_piquenique": # 2 x 2
			for i in 4:
				_b(p, 0, 0.75, -0.3 + i * 0.2, 2, 0.06, 0.18, c)
			for sz in [-1, 1]:
				_b(p, 0, 0.42, 0.75 * sz, 2, 0.06, 0.3, c.darkened(0.12))
			for sx in [-1, 1]:
				_b(p, 0.8 * sx, 0.38, 0, 0.08, 0.76, 1.7, c.darkened(0.3))
			_b(p, 0.3, 0.79, 0.1, 0.5, 0.01, 0.5, Color("e57373"))             # toalhinha xadrez
			_b(p, 0.3, 0.795, 0.1, 0.5, 0.01, 0.1, Color("fbfaf6"))
			_b(p, 0.3, 0.795, 0.1, 0.1, 0.01, 0.5, Color("fbfaf6"))
		"caixa_correio": # 1 x 1
			_b(p, 0, 0.5, 0, 0.08, 1.0, 0.08, Color("6b4a2b"))
			_b(p, 0, 1.08, 0, 0.36, 0.22, 0.5, c)
			_b(p, 0, 1.22, 0, 0.28, 0.06, 0.5, c)
			_b(p, 0, 1.25, 0, 0.16, 0.04, 0.5, c)
			_b(p, 0, 1.12, 0.251, 0.3, 0.24, 0.01, c.darkened(0.2))
			_b(p, 0.2, 1.22, -0.05, 0.03, 0.24, 0.06, Color("f1c40f"))
			_b(p, 0.2, 1.3, 0.02, 0.03, 0.08, 0.1, Color("f1c40f"))
		"poste": # 1 x 1 (a peça 2 é a lâmpada que acende)
			_b(p, 0, 0.1, 0, 0.3, 0.2, 0.3, Color("333338"))
			_b(p, 0, 1.3, 0, 0.08, 2.4, 0.08, Color("333338"))
			_b(p, 0, 2.6, 0, 0.3, 0.2, 0.3, c)
			_b(p, 0, 2.74, 0, 0.36, 0.06, 0.36, Color("333338"))
		"casinha_cachorro": # 1 x 1 (porta na frente)
			var roof := Color("7a3b2a")
			_b(p, 0, 0.3, 0, 0.8, 0.6, 0.8, c)
			for i in 4:
				_b(p, 0, 0.65 + i * 0.1, 0, 0.96 - i * 0.24, 0.1, 0.96, roof.lightened(i * 0.04))
			_b(p, 0, 0.24, 0.405, 0.34, 0.4, 0.02, Color("1d1d1d"))
			_b(p, 0, 0.46, 0.405, 0.22, 0.06, 0.02, Color("1d1d1d"))
			_b(p, 0, 0.54, 0.41, 0.26, 0.07, 0.01, Color("f3e0b0"))             # plaquinha
			_b(p, 0.32, 0.03, 0.45, 0.16, 0.05, 0.1, Color("d32f2f"))           # potinho
		"escada_piscina": # 1 x 1: a parte de trás (-z) fica no deque, a frente (+z) desce na água
			for sx in [-1, 1]:
				_b(p, 0.32 * sx, 0.35, 0.18, 0.06, 0.7, 0.06, c)
				_b(p, 0.32 * sx, 0.45, -0.36, 0.06, 0.9, 0.06, c)
				_b(p, 0.32 * sx, 0.88, -0.09, 0.06, 0.06, 0.6, c)
			for y in [0.05, 0.25, 0.45]:
				_b(p, 0, y, 0.18, 0.64, 0.04, 0.16, c.darkened(0.25))
		"boia_anel": # 1 x 1: anel oitavado listrado vermelho e branco
			_b(p, 0, 0.1, 0.32, 0.3, 0.18, 0.18, c)
			_b(p, 0, 0.1, -0.32, 0.3, 0.18, 0.18, c)
			_b(p, 0.32, 0.1, 0, 0.18, 0.18, 0.3, c)
			_b(p, -0.32, 0.1, 0, 0.18, 0.18, 0.3, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.24 * sx, 0.1, 0.24 * sz, 0.2, 0.17, 0.2, Color.WHITE)
		"boia_colchao": # 1 x 2: colchão inflável com gomos e travesseiro (-z)
			_s(p, 0, 0.08, 0, 0.86, 0.16, 1.84, c, 0.04)
			for z in [-0.25, 0.15, 0.55]:
				_b(p, 0, 0.165, z, 0.8, 0.03, 0.06, c.darkened(0.2))
			_s(p, 0, 0.2, -0.7, 0.8, 0.12, 0.34, c.lightened(0.35), 0.03)
		"boia_flamingo": # 1 x 1: o pescoço fica atrás e a cabeça olha para a frente (+z)
			_s(p, 0, 0.1, 0.05, 0.72, 0.2, 0.72, c, 0.05)
			_b(p, 0.32, 0.2, 0.05, 0.1, 0.14, 0.42, c.lightened(0.2))
			_b(p, -0.32, 0.2, 0.05, 0.1, 0.14, 0.42, c.lightened(0.2))
			_b(p, 0, 0.26, 0.38, 0.3, 0.16, 0.12, c.darkened(0.1))
			_b(p, 0, 0.5, -0.24, 0.14, 0.62, 0.14, c)
			_b(p, 0, 0.82, -0.14, 0.16, 0.16, 0.34, c.lightened(0.1))
			_b(p, 0, 0.78, 0.07, 0.08, 0.08, 0.12, Color("2b2b2b"))
			_b(p, 0.081, 0.85, -0.12, 0.005, 0.04, 0.04, Color("1c1c1e"))     # olhos
			_b(p, -0.081, 0.85, -0.12, 0.005, 0.04, 0.04, Color("1c1c1e"))
		# ---------- em cima de móveis ----------
		"vaso_pequeno": # 0,5 x 0,5
			var pot2 := Color("b5654a")
			_b(p, 0, 0.07, 0, 0.2, 0.14, 0.2, pot2)
			_b(p, 0, 0.145, 0, 0.24, 0.03, 0.24, pot2.lightened(0.08))
			_s(p, 0, 0.24, 0, 0.28, 0.18, 0.28, c, 0.03)
			_s(p, 0.04, 0.36, -0.02, 0.16, 0.1, 0.16, c.lightened(0.2), 0.02)
		"livros": # 0,5 x 0,25 (pilha)
			_b(p, 0, 0.025, 0, 0.42, 0.05, 0.22, c)
			_b(p, 0, 0.025, 0.002, 0.4, 0.04, 0.22, Color("f4f1ea"))
			_b(p, 0.02, 0.075, 0, 0.38, 0.05, 0.2, Color("4a6fa5"))
			_b(p, -0.02, 0.12, 0, 0.4, 0.04, 0.21, Color("d1a54a"))
			_b(p, 0.06, 0.165, 0.0, 0.08, 0.05, 0.08, Color("f4f1ea"))         # caneca em cima
		"tv_mesa": # 1 x 0,5
			_b(p, 0, 0.02, 0, 0.32, 0.04, 0.22, c)
			_b(p, 0, 0.09, -0.02, 0.06, 0.1, 0.04, c)
			_b(p, 0, 0.4, -0.03, 0.95, 0.56, 0.05, c)
			_b(p, 0, 0.4, 0.0, 0.88, 0.49, 0.01, screen)
			_b(p, -0.24, 0.52, 0.006, 0.26, 0.16, 0.002, screen_hi)
		"abajur": # 0,5 x 0,5 (a peça 2 é a cúpula que acende)
			_b(p, 0, 0.02, 0, 0.2, 0.04, 0.2, Color("d8c8ad"))
			_b(p, 0, 0.15, 0, 0.13, 0.22, 0.13, Color("d8c8ad"))
			_b(p, 0, 0.42, 0, 0.32, 0.2, 0.32, c)
			_b(p, 0, 0.29, 0, 0.03, 0.06, 0.03, metal)
			_b(p, 0, 0.525, 0, 0.26, 0.012, 0.26, c.darkened(0.15))
		"fruteira": # 0,5 x 0,5
			_b(p, 0, 0.02, 0, 0.26, 0.04, 0.26, c.darkened(0.2))
			_b(p, 0, 0.07, 0, 0.42, 0.06, 0.42, c)
			_b(p, -0.08, 0.14, -0.05, 0.1, 0.1, 0.1, Color("c0392b"))
			_b(p, 0.08, 0.14, 0.05, 0.1, 0.1, 0.1, Color("e67e22"))
			_b(p, 0.07, 0.145, -0.08, 0.09, 0.09, 0.09, Color("7cb342"))
			_b(p, -0.05, 0.14, 0.09, 0.14, 0.07, 0.06, Color("f1c40f"))
			_b(p, 0.0, 0.22, 0.0, 0.08, 0.08, 0.08, Color("8e44ad"))
		"notebook": # 0,5 x 0,5 (tela atrás)
			_b(p, 0, 0.015, 0.05, 0.42, 0.03, 0.3, c)
			_b(p, 0, 0.031, 0.03, 0.36, 0.003, 0.14, c.darkened(0.25))
			_b(p, 0, 0.031, 0.15, 0.12, 0.003, 0.07, c.darkened(0.12))
			_b(p, 0, 0.16, -0.12, 0.42, 0.28, 0.02, c.darkened(0.4))
			_b(p, 0, 0.16, -0.108, 0.38, 0.24, 0.005, screen_hi)
		"cooktop": # 0,75 x 0,5: vidro preto, 4 bocas e os botões na frente
			_b(p, 0, 0.015, 0, 0.72, 0.03, 0.48, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.18 * sx, 0.032, -0.03 + 0.1 * sz, 0.16, 0.005, 0.16, Color("55555c"))
					_b(p, 0.18 * sx, 0.035, -0.03 + 0.1 * sz, 0.07, 0.004, 0.07, Color("8a2f2f"))
			for k in 4:
				_b(p, -0.15 + k * 0.1, 0.034, 0.19, 0.04, 0.008, 0.04, Color("c7ccd2"))
			_b(p, 0.18, 0.08, 0.07, 0.14, 0.09, 0.14, metal)                   # panelinha
			_b(p, 0.28, 0.1, 0.07, 0.1, 0.02, 0.02, dark)
		"micro_ondas": # 0,75 x 0,5 (porta na frente)
			_s(p, 0, 0.16, 0, 0.7, 0.32, 0.45, c, 0.02)
			_b(p, -0.08, 0.16, 0.226, 0.45, 0.26, 0.01, Color("2a2a2e"))
			_b(p, 0.25, 0.16, 0.226, 0.14, 0.26, 0.01, Color("9aa3ad"))
			_b(p, 0.25, 0.24, 0.232, 0.1, 0.04, 0.004, Color("6fd0ff"))
			_b(p, 0.16, 0.16, 0.235, 0.02, 0.2, 0.02, metal)
		# ---------- presos no teto (o topo do modelo encosta no teto; a peça 0 acende) ----------
		"plafon": # 0,5 x 0,5
			_b(p, 0, 0.045, 0, 0.38, 0.07, 0.38, c)
			_b(p, 0, 0.045, 0, 0.44, 0.05, 0.26, c)
			_b(p, 0, 0.045, 0, 0.26, 0.05, 0.44, c)
			_b(p, 0, 0.09, 0, 0.42, 0.02, 0.42, metal)
		"spot_teto": # 0,25 x 0,25
			_b(p, 0, 0.015, 0, 0.12, 0.02, 0.12, c)
			_b(p, 0, 0.03, 0, 0.2, 0.02, 0.2, Color("f4f1ea"))
		"trilho_spots": # 1,5 x 0,25
			_b(p, 0, 0.02, 0.02, 0.07, 0.02, 0.07, Color("fff0d0"))
			_b(p, 0, 0.22, 0, 1.46, 0.04, 0.06, c)
			for k in 3:
				var sx := -0.5 + k * 0.5
				_b(p, sx, 0.17, 0, 0.03, 0.08, 0.03, c)
				_b(p, sx, 0.08, 0.02, 0.11, 0.12, 0.11, c)
				if k != 1:
					_g(p, sx, 0.02, 0.02, 0.07, 0.02, 0.07, Color("fff0d0"))
		"painel_led": # 1 x 0,5
			_b(p, 0, 0.015, 0, 0.9, 0.02, 0.4, c)
			_b(p, 0, 0.04, 0, 0.98, 0.04, 0.48, Color("d9dde2"))
		"lampada_fio": # 0,25 x 0,25
			_b(p, 0, 0.06, 0, 0.1, 0.12, 0.1, Color("ffe2a8"))
			_b(p, 0, 0.15, 0, 0.06, 0.07, 0.06, c)
			_b(p, 0, 0.29, 0, 0.02, 0.22, 0.02, c)
			_b(p, 0, 0.415, 0, 0.12, 0.03, 0.12, c)
		"pendente": # 0,5 x 0,5
			_b(p, 0, 0.045, 0, 0.16, 0.08, 0.16, Color("fff0d0"))
			_b(p, 0, 0.09, 0, 0.44, 0.08, 0.44, c)
			_b(p, 0, 0.16, 0, 0.34, 0.08, 0.34, c.lightened(0.04))
			_b(p, 0, 0.22, 0, 0.2, 0.06, 0.2, c.lightened(0.08))
			_b(p, 0, 0.27, 0, 0.07, 0.05, 0.07, gold)
			_b(p, 0, 0.4, 0, 0.02, 0.24, 0.02, dark)
			_b(p, 0, 0.535, 0, 0.14, 0.03, 0.14, dark)
		"pendente_trio": # 1,5 x 0,5 (para cima da mesa ou da ilha)
			_b(p, 0, 0.035, 0, 0.12, 0.07, 0.12, Color("fff0d0"))
			for k in 3:
				var px := -0.5 + k * 0.5
				if k != 1:
					_g(p, px, 0.035, 0, 0.12, 0.07, 0.12, Color("fff0d0"))
				_b(p, px, 0.1, 0, 0.3, 0.08, 0.3, c)
				_b(p, px, 0.17, 0, 0.2, 0.07, 0.2, c.lightened(0.06))
				_b(p, px, 0.225, 0, 0.07, 0.05, 0.07, gold)
				_b(p, px, 0.37, 0, 0.018, 0.26, 0.018, dark)
			_b(p, 0, 0.52, 0, 1.3, 0.04, 0.12, dark)
		"pendente_palha": # 0,75 x 0,75
			_b(p, 0, 0.1, 0, 0.16, 0.14, 0.16, Color("ffe2a8"))
			for k in 4:
				var pw := 0.7 - k * 0.15
				for s in [-1, 1]:
					_b(p, 0, 0.04 + k * 0.075, s * pw / 2.0, pw, 0.07, 0.025, c.darkened(0.06 * (k % 2)))
					_b(p, s * pw / 2.0, 0.04 + k * 0.075, 0, 0.025, 0.07, pw, c.darkened(0.06 * (k % 2)))
			_b(p, 0, 0.315, 0, 0.24, 0.03, 0.24, c.darkened(0.2))
			_b(p, 0, 0.44, 0, 0.02, 0.24, 0.02, dark)
			_b(p, 0, 0.575, 0, 0.14, 0.03, 0.14, c.darkened(0.3))
		"lanterna_papel": # 0,75 x 0,75
			_b(p, 0, 0.24, 0, 0.56, 0.28, 0.56, c)
			_g(p, 0, 0.24, 0, 0.42, 0.44, 0.42, c.lightened(0.03))
			_g(p, 0, 0.24, 0, 0.64, 0.14, 0.42, c)
			_g(p, 0, 0.24, 0, 0.42, 0.14, 0.64, c)
			for y in [0.12, 0.2, 0.28, 0.36]:
				_b(p, 0, y, 0, 0.57, 0.008, 0.57, c.darkened(0.2))
			_b(p, 0, 0.47, 0, 0.18, 0.03, 0.18, dark)
			_b(p, 0, 0.01, 0, 0.18, 0.02, 0.18, dark)
			_b(p, 0, 0.55, 0, 0.015, 0.14, 0.015, dark)
			_b(p, 0, 0.635, 0, 0.12, 0.03, 0.12, dark)
		"lustre": # 1 x 1: dois andares de velas e pingentes
			_b(p, 0, 0.13, 0, 0.14, 0.14, 0.14, Color("fff0d0"))
			_b(p, 0, 0.03, 0, 0.06, 0.06, 0.06, Color(0.85, 0.94, 1.0, 0.6))
			_b(p, 0, 0.4, 0, 0.06, 0.4, 0.06, c)
			_b(p, 0, 0.23, 0, 0.16, 0.05, 0.16, c)
			for a in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				_b(p, a.x * 0.22, 0.22, a.y * 0.22, 0.4 if a.x != 0 else 0.035, 0.035, 0.4 if a.y != 0 else 0.035, c)
				_b(p, a.x * 0.42, 0.255, a.y * 0.42, 0.11, 0.025, 0.11, c)
				_b(p, a.x * 0.42, 0.31, a.y * 0.42, 0.04, 0.09, 0.04, Color("fbf6ea"))
				_g(p, a.x * 0.42, 0.38, a.y * 0.42, 0.03, 0.05, 0.03, Color("ffe2a8"))
				_b(p, a.x * 0.42, 0.18, a.y * 0.42, 0.04, 0.07, 0.04, Color(0.85, 0.94, 1.0, 0.6))
				var dg := Vector2(a.x - a.y, a.x + a.y) * 0.16 # o andar de cima fica nas diagonais
				_b(p, dg.x * 0.6, 0.44, dg.y * 0.6, absf(dg.x) * 1.2, 0.03, 0.03, c)
				_b(p, dg.x, 0.44, dg.y * 0.6, 0.03, 0.03, absf(dg.y) * 1.2, c)
				_b(p, dg.x, 0.49, dg.y, 0.035, 0.07, 0.035, Color("fbf6ea"))
				_g(p, dg.x, 0.545, dg.y, 0.025, 0.04, 0.025, Color("ffe2a8"))
			_b(p, 0, 0.63, 0, 0.02, 0.08, 0.02, c.darkened(0.2))
			_b(p, 0, 0.68, 0, 0.18, 0.04, 0.18, c)
		"lustre_moderno": # 1 x 1: dois anéis quadrados de luz
			_b(p, 0, 0.05, 0.42, 0.88, 0.04, 0.035, Color("fff2dc"))
			_g(p, 0, 0.05, -0.42, 0.88, 0.04, 0.035, Color("fff2dc"))
			for s in [-1, 1]:
				_g(p, 0.42 * s, 0.05, 0, 0.035, 0.04, 0.88, Color("fff2dc"))
				_b(p, 0, 0.09, 0.42 * s, 0.9, 0.04, 0.05, c)
				_b(p, 0.42 * s, 0.09, 0, 0.05, 0.04, 0.9, c)
				_g(p, 0.25 * s, 0.24, 0, 0.03, 0.035, 0.54, Color("fff2dc"))
				_g(p, 0, 0.24, 0.25 * s, 0.54, 0.035, 0.03, Color("fff2dc"))
				_b(p, 0.25 * s, 0.275, 0, 0.045, 0.035, 0.55, c)
				_b(p, 0, 0.275, 0.25 * s, 0.55, 0.035, 0.045, c)
				_b(p, 0.42 * s, 0.35, 0.42 * s, 0.012, 0.5, 0.012, metal)
				_b(p, -0.25 * s, 0.44, 0.25 * s, 0.012, 0.32, 0.012, metal)
			_b(p, 0, 0.595, 0, 0.9, 0.02, 0.04, c)
			_b(p, 0, 0.595, 0, 0.04, 0.02, 0.9, c)
			_b(p, 0, 0.625, 0, 0.2, 0.03, 0.2, c)
		"lustre_roda": # 1,25 x 1,25: roda de carroça com lampiões
			_b(p, 0, 0.1, 0, 0.12, 0.12, 0.12, Color("ffd98a"))
			for s in [-1, 1]:
				_b(p, 0, 0.2, 0.52 * s, 0.72, 0.07, 0.07, c)
				_b(p, 0.52 * s, 0.2, 0, 0.07, 0.07, 0.72, c)
				for t in [-1, 1]: # cantos da roda (oitavada)
					_b(p, 0.44 * s, 0.2, 0.44 * t, 0.2, 0.07, 0.2, c)
					_b(p, 0.44 * s, 0.27, 0.44 * t, 0.09, 0.02, 0.09, dark)
					_g(p, 0.44 * s, 0.33, 0.44 * t, 0.06, 0.1, 0.06, Color("ffd98a"))
			_b(p, 0, 0.2, 0, 1.0, 0.04, 0.06, c.darkened(0.12))
			_b(p, 0, 0.2, 0, 0.06, 0.04, 1.0, c.darkened(0.12))
			_b(p, 0, 0.2, 0, 0.16, 0.1, 0.16, c.darkened(0.2))
			_b(p, 0, 0.41, 0, 0.03, 0.34, 0.03, dark)
			_b(p, 0, 0.6, 0, 0.16, 0.04, 0.16, dark)
		"ventilador_teto": # 1,5 x 1,5
			_b(p, 0, 0.05, 0, 0.2, 0.1, 0.2, Color("fff4dc"))
			_b(p, 0, 0.16, 0, 0.22, 0.12, 0.22, metal)
			for s in [-1, 1]:
				_b(p, 0.16 * s, 0.15, 0, 0.14, 0.015, 0.05, metal)
				_b(p, 0.46 * s, 0.155, 0, 0.5, 0.018, 0.16, c)
				_b(p, 0, 0.15, 0.16 * s, 0.05, 0.015, 0.14, metal)
				_b(p, 0, 0.155, 0.46 * s, 0.16, 0.018, 0.5, c)
			_b(p, 0, 0.28, 0, 0.04, 0.14, 0.04, metal)
			_b(p, 0, 0.36, 0, 0.16, 0.04, 0.16, metal)
		"globo_discoteca": # 0,5 x 0,5
			_b(p, 0, 0.17, 0, 0.26, 0.26, 0.26, c)
			_b(p, 0, 0.17, 0, 0.34, 0.16, 0.16, c.lightened(0.1))
			_b(p, 0, 0.17, 0, 0.16, 0.34, 0.16, c.lightened(0.1))
			_b(p, 0, 0.17, 0, 0.16, 0.16, 0.34, c.lightened(0.1))
			var bright := [Color("ff6fbf"), Color("6fd0ff"), Color("ffe066"), Color("9dff8a")]
			for k in 12: # espelhinhos coloridos
				var fx := -0.09 + (k % 3) * 0.09
				var fy := 0.09 + (k / 3) * 0.055
				_g(p, fx, fy, 0.172 if absf(fx) < 0.01 and absf(fy - 0.17) < 0.08 else 0.132, 0.035, 0.03, 0.006, bright[k % 4])
				_g(p, 0.172 if absf(fx) < 0.01 and absf(fy - 0.17) < 0.08 else 0.132, fy, fx, 0.006, 0.03, 0.035, bright[(k + 1) % 4])
			_b(p, 0, 0.4, 0, 0.02, 0.13, 0.02, dark)
			_b(p, 0, 0.475, 0, 0.12, 0.03, 0.12, dark)
		# ---------- presos na parede (a parede fica em -z; a frente em +z) ----------
		"arandela": # 0,5 x 0,25 (a peça 2 é a cúpula que acende)
			_b(p, 0, 0.1, -0.11, 0.14, 0.2, 0.03, Color("6b4f33"))
			_b(p, 0, 0.12, -0.05, 0.04, 0.04, 0.1, Color("6b4f33"))
			_b(p, 0, 0.12, 0.03, 0.2, 0.15, 0.16, c)
			_b(p, 0, 0.2, 0.03, 0.16, 0.015, 0.12, c.darkened(0.15))
		"armario_parede": # 1 x 0,5
			_b(p, 0, 0.27, 0, 0.96, 0.54, 0.48, c)
			_b(p, 0, 0.55, 0, 0.98, 0.02, 0.5, c.lightened(0.1))
			for sx in [-1, 1]:
				_b(p, 0.24 * sx, 0.27, 0.245, 0.45, 0.5, 0.01, c.darkened(0.15))
				_b(p, 0.04 * sx, 0.12, 0.25, 0.03, 0.1, 0.02, Color("7d8590"))
		"tv_parede": # 1,5 x 0,25
			_b(p, 0, 0.3, -0.08, 1.45, 0.6, 0.06, c)
			_b(p, 0, 0.3, -0.045, 1.35, 0.52, 0.01, screen)
			_b(p, -0.35, 0.42, -0.039, 0.4, 0.18, 0.002, screen_hi)
		"quadro": # 1 x 0,25
			_b(p, 0, 0.25, -0.1, 0.8, 0.5, 0.04, Color("8a6a46"))
			_b(p, 0, 0.25, -0.078, 0.68, 0.38, 0.01, c)
			_b(p, -0.1, 0.17, -0.072, 0.42, 0.12, 0.005, Color("5a9a58"))
			_b(p, 0.12, 0.13, -0.072, 0.4, 0.06, 0.005, Color("4a8a48"))
			_b(p, 0.18, 0.33, -0.072, 0.1, 0.1, 0.005, Color("f1c40f"))
		"prateleira": # 1 x 0,25 (com livros e um vasinho)
			_b(p, -0.35, 0.06, -0.08, 0.04, 0.12, 0.08, c.darkened(0.3))
			_b(p, 0.35, 0.06, -0.08, 0.04, 0.12, 0.08, c.darkened(0.3))
			_b(p, 0, 0.14, 0, 0.95, 0.04, 0.24, c)
			_b(p, -0.3, 0.25, 0, 0.07, 0.18, 0.16, Color("b94a48"))
			_b(p, -0.21, 0.24, 0, 0.07, 0.16, 0.16, Color("4a6fa5"))
			_b(p, -0.12, 0.25, 0, 0.07, 0.18, 0.16, Color("d1a54a"))
			_b(p, 0.25, 0.21, 0, 0.12, 0.1, 0.12, Color("eef1f4"))
			_s(p, 0.25, 0.3, 0, 0.16, 0.1, 0.16, Color("5aa860"), 0.02)
		"espelho": # 0,5 x 0,25
			_b(p, 0, 0.35, -0.1, 0.44, 0.7, 0.03, c)
			_b(p, 0, 0.35, -0.083, 0.38, 0.64, 0.005, Color("d6eef8"))
			_b(p, -0.08, 0.45, -0.08, 0.06, 0.3, 0.002, Color("f2fbff"))
		"relogio": # 0,5 x 0,25
			_b(p, 0, 0.13, -0.1, 0.26, 0.26, 0.04, c)
			_b(p, 0, 0.13, -0.1, 0.3, 0.18, 0.04, c)
			_b(p, 0, 0.13, -0.1, 0.18, 0.3, 0.04, c)
			_b(p, 0, 0.13, -0.078, 0.22, 0.22, 0.005, Color.WHITE)
			_b(p, 0, 0.16, -0.074, 0.02, 0.08, 0.003, Color("2b2b2b"))
			_b(p, 0.03, 0.13, -0.074, 0.07, 0.02, 0.003, Color("2b2b2b"))
		# ---------- itens novos (gerados) ----------
		"laranjeira": # árvore de fruta 2x2
			_tree(p, Color("3f8f3a"), 1.05, 0.9, Color("e67e22"), 0.14)
		"macieira": # árvore de fruta 2x2
			_tree(p, Color("4f9a58"), 1.1, 1.0, Color("c0392b"), 0.14)
		"mangueira": # árvore de fruta 2x2
			_tree(p, Color("2f7d32"), 1.22, 1.1, Color("f4b400"), 0.16)
		"limoeiro": # árvore de fruta 2x2
			_tree(p, Color("3e8e41"), 0.95, 0.8, Color("cddc39"), 0.12)
		"jabuticabeira": # frutas no tronco
			_tree(p, Color("2e6b2f"), 1.05, 1.0)
			_b(p, 0.16, 0.25, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, -0.16, 0.35, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.3, 0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.2, -0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0.16, 0.45, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, -0.16, 0.55, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.5, 0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.4, -0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0.16, 0.65, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, -0.16, 0.75, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.7, 0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.6, -0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0.16, 0.85, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, -0.16, 0.95, 0, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.9, 0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
			_b(p, 0, 0.8, -0.16, 0.07, 0.07, 0.07, Color("2b1d2e"))
		"bananeira": # folhas largas e um cacho
			_b(p, 0, 0.9, 0, 0.25, 1.8, 0.25, Color("8fae5b"))
			_b(p, 0.6, 1.85, 0, 1, 0.05, 0.3, Color("6aa84f"))
			_b(p, -0.6, 1.85, 0, 1, 0.05, 0.3, Color("6aa84f"))
			_b(p, 0, 1.85, 0.6, 0.3, 0.05, 1, Color("6aa84f"))
			_b(p, 0, 1.85, -0.6, 0.3, 0.05, 1, Color("6aa84f"))
			_b(p, 0.35, 2.05, 0, 0.6, 0.05, 0.25, Color("7cb85f"))
			_b(p, -0.35, 2.05, 0, 0.6, 0.05, 0.25, Color("7cb85f"))
			_b(p, 0.2, 1.45, 0.12, 0.18, 0.35, 0.18, Color("f1c40f"))
			_b(p, 0.2, 1.2, 0.12, 0.08, 0.14, 0.08, Color("8e2b5f"))
		"coqueiro": # tronco alto
			_b(p, 0, 0.6, 0, 0.25, 1.2, 0.25, Color("9b7653"))
			_b(p, 0.05, 1.7, 0, 0.22, 1, 0.22, Color("8a6a46"))
			_b(p, 0.55, 2.25, 0, 1, 0.05, 0.25, Color("4f9a58"))
			_b(p, -0.55, 2.25, 0, 1, 0.05, 0.25, Color("4f9a58"))
			_b(p, 0, 2.25, 0.55, 0.25, 0.05, 1, Color("4f9a58"))
			_b(p, 0, 2.25, -0.55, 0.25, 0.05, 1, Color("4f9a58"))
			_b(p, 0.4, 2.18, 0.4, 0.45, 0.05, 0.45, Color("6aa84f"))
			_b(p, -0.4, 2.18, -0.4, 0.45, 0.05, 0.45, Color("6aa84f"))
			_b(p, 0.4, 2.18, -0.4, 0.45, 0.05, 0.45, Color("6aa84f"))
			_b(p, -0.4, 2.18, 0.4, 0.45, 0.05, 0.45, Color("6aa84f"))
			_b(p, 0.13, 2.08, 0.13, 0.14, 0.14, 0.14, Color("6b4a2b"))
			_b(p, -0.13, 2.08, 0.13, 0.14, 0.14, 0.14, Color("6b4a2b"))
			_b(p, 0.13, 2.08, -0.13, 0.14, 0.14, 0.14, Color("6b4a2b"))
			_b(p, -0.13, 2.08, -0.13, 0.14, 0.14, 0.14, Color("6b4a2b"))
		"morangueiro": # canteiro
			_b(p, 0, 0.08, 0, 0.9, 0.16, 0.9, Color("5b4636"))
			_b(p, -0.22, 0.22, -0.22, 0.3, 0.12, 0.3, Color("3f8f3a"))
			_b(p, -0.22, 0.22, 0.22, 0.3, 0.12, 0.3, Color("3f8f3a"))
			_b(p, 0.22, 0.22, -0.22, 0.3, 0.12, 0.3, Color("3f8f3a"))
			_b(p, 0.22, 0.22, 0.22, 0.3, 0.12, 0.3, Color("3f8f3a"))
			_b(p, 0.38, 0.2, 0.1, 0.07, 0.07, 0.07, Color("e53935"))
			_b(p, -0.38, 0.2, -0.1, 0.07, 0.07, 0.07, Color("e53935"))
			_b(p, 0.1, 0.2, 0.38, 0.07, 0.07, 0.07, Color("e53935"))
			_b(p, -0.1, 0.2, -0.38, 0.07, 0.07, 0.07, Color("e53935"))
			_b(p, 0.38, 0.2, -0.3, 0.07, 0.07, 0.07, Color("e53935"))
			_b(p, -0.3, 0.2, 0.38, 0.07, 0.07, 0.07, Color("e53935"))
		"tomateiro": # com tutor
			_b(p, 0, 0.05, 0, 0.5, 0.1, 0.5, Color("5b4636"))
			_b(p, 0, 0.7, 0, 0.04, 1.3, 0.04, Color("a07a4a"))
			_b(p, 0, 0.65, 0, 0.45, 0.9, 0.45, Color("3f8f3a"))
			_b(p, 0.25, 0.5, 0, 0.12, 0.12, 0.12, Color("d32f2f"))
			_b(p, -0.25, 0.7, 0.05, 0.12, 0.12, 0.12, Color("d32f2f"))
			_b(p, 0, 0.85, 0.25, 0.12, 0.12, 0.12, Color("d32f2f"))
			_b(p, 0.05, 0.45, -0.25, 0.12, 0.12, 0.12, Color("d32f2f"))
			_b(p, -0.2, 0.95, -0.15, 0.12, 0.12, 0.12, Color("d32f2f"))
		"abacaxizeiro":
			_b(p, 0, 0.25, 0, 0.8, 0.06, 0.12, Color("5b8f3a"))
			_b(p, 0, 0.25, 0, 0.12, 0.06, 0.8, Color("5b8f3a"))
			_b(p, 0, 0.33, 0, 0.55, 0.05, 0.1, Color("6aa84f"))
			_b(p, 0, 0.33, 0, 0.1, 0.05, 0.55, Color("6aa84f"))
			_b(p, 0, 0.45, 0, 0.18, 0.28, 0.18, Color("d4a017"))
			_b(p, 0, 0.66, 0, 0.12, 0.14, 0.12, Color("5b8f3a"))
		"pimenteira":
			_b(p, 0, 0.35, 0, 0.5, 0.5, 0.5, Color("3f8f3a"))
			_b(p, 0, 0.65, 0, 0.3, 0.2, 0.3, Color("4f9a58"))
			_b(p, 0.27, 0.35, 0.1, 0.05, 0.12, 0.05, Color("e53935"))
			_b(p, -0.27, 0.45, -0.05, 0.05, 0.12, 0.05, Color("e53935"))
			_b(p, 0.05, 0.4, 0.27, 0.05, 0.12, 0.05, Color("e53935"))
			_b(p, -0.1, 0.3, -0.27, 0.05, 0.12, 0.05, Color("e53935"))
			_b(p, 0.15, 0.6, 0.17, 0.05, 0.12, 0.05, Color("e53935"))
		"pe_maconha": # folhas em cruz, de baixo para cima
			_b(p, 0, 0.65, 0, 0.05, 1.3, 0.05, Color("4a7a2a"))
			_b(p, 0, 0.3, 0, 0.9, 0.04, 0.12, Color("3f8f3a"))
			_b(p, 0, 0.3, 0, 0.12, 0.04, 0.9, Color("3f8f3a"))
			_b(p, 0, 0.55, 0, 0.75, 0.04, 0.12, Color("357a31"))
			_b(p, 0, 0.55, 0, 0.12, 0.04, 0.75, Color("357a31"))
			_b(p, 0, 0.8, 0, 0.6, 0.04, 0.12, Color("3f8f3a"))
			_b(p, 0, 0.8, 0, 0.12, 0.04, 0.6, Color("3f8f3a"))
			_b(p, 0, 1.05, 0, 0.42, 0.04, 0.12, Color("357a31"))
			_b(p, 0, 1.05, 0, 0.12, 0.04, 0.42, Color("357a31"))
			_b(p, 0, 1.25, 0, 0.25, 0.04, 0.12, Color("3f8f3a"))
			_b(p, 0, 1.25, 0, 0.12, 0.04, 0.25, Color("3f8f3a"))
			_b(p, 0, 1.38, 0, 0.12, 0.16, 0.12, Color("8bc34a"))
		"estufa": # barraca com luz roxa, aberta na frente
			_b(p, 0, 0.9, -0.45, 0.9, 1.8, 0.03, Color("2b2b2b"))
			_b(p, 0.45, 0.9, 0, 0.03, 1.8, 0.9, Color("2b2b2b"))
			_b(p, -0.45, 0.9, 0, 0.03, 1.8, 0.9, Color("2b2b2b"))
			_b(p, 0, 1.8, 0, 0.93, 0.03, 0.93, Color("2b2b2b"))
			_b(p, 0.44, 0.9, 0.45, 0.03, 1.8, 0.03, Color("2b2b2b"))
			_b(p, -0.44, 0.9, 0.45, 0.03, 1.8, 0.03, Color("2b2b2b"))
			_b(p, 0, 1.72, 0.45, 0.9, 0.12, 0.05, Color("3a3a3e"))
			_b(p, 0, 1.74, 0, 0.6, 0.04, 0.6, Color("c77dff"))
			_b(p, 0, 0.01, 0, 0.85, 0.02, 0.85, Color("c7ccd2"))
			_b(p, 0, 0.12, 0, 0.3, 0.24, 0.3, Color("1c1c1e"))
			_b(p, 0, 0.59, 0, 0.05, 0.7, 0.05, Color("4a7a2a"))
			_b(p, 0, 0.44, 0, 0.55, 0.04, 0.12, Color("3f8f3a"))
			_b(p, 0, 0.44, 0, 0.12, 0.04, 0.55, Color("3f8f3a"))
			_b(p, 0, 0.64, 0, 0.4, 0.04, 0.12, Color("357a31"))
			_b(p, 0, 0.64, 0, 0.12, 0.04, 0.4, Color("357a31"))
			_b(p, 0, 0.81, 0, 0.25, 0.04, 0.12, Color("3f8f3a"))
			_b(p, 0, 0.81, 0, 0.12, 0.04, 0.25, Color("3f8f3a"))
			_b(p, 0, 0.92, 0, 0.12, 0.16, 0.12, Color("8bc34a"))
		"gol": # 3 x 1: traves brancas na frente (+z) e rede de fios atrás, dos lados e em cima
			_b(p, 1.45, 0.6, 0.4, 0.1, 1.2, 0.1, Color("f4f6f8"))
			_b(p, -1.45, 0.6, 0.4, 0.1, 1.2, 0.1, Color("f4f6f8"))
			_b(p, 0, 1.2, 0.4, 3, 0.1, 0.1, Color("f4f6f8"))
			_b(p, 1.45, 0.6, -0.45, 0.05, 1.2, 0.05, Color("f4f6f8"))
			_b(p, -1.45, 0.6, -0.45, 0.05, 1.2, 0.05, Color("f4f6f8"))
			_b(p, 0, 1.2, -0.45, 2.95, 0.05, 0.05, Color("f4f6f8"))
			_b(p, 1.45, 1.2, 0, 0.05, 0.05, 0.9, Color("f4f6f8"))
			_b(p, -1.45, 1.2, 0, 0.05, 0.05, 0.9, Color("f4f6f8"))
			_b(p, -1.2, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, -0.9, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, -0.6, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, -0.3, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 0, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 0.3, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 0.6, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 0.9, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 1.2, 0.6, -0.45, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 0, 0.3, -0.45, 2.9, 0.02, 0.02, Color("dcdcdc"))
			_b(p, 0, 0.6, -0.45, 2.9, 0.02, 0.02, Color("dcdcdc"))
			_b(p, 0, 0.9, -0.45, 2.9, 0.02, 0.02, Color("dcdcdc"))
			_b(p, -1.45, 0.6, -0.15, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, -1.45, 0.6, 0.15, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, -1.45, 0.3, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -1.45, 0.6, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -1.45, 0.9, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 1.45, 0.6, -0.15, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 1.45, 0.6, 0.15, 0.02, 1.2, 0.02, Color("dcdcdc"))
			_b(p, 1.45, 0.3, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 1.45, 0.6, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 1.45, 0.9, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -1.2, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -0.9, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -0.6, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, -0.3, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 0, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 0.3, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 0.6, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 0.9, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
			_b(p, 1.2, 1.2, 0, 0.02, 0.02, 0.85, Color("dcdcdc"))
		"bola_futebol":
			_b(p, 0, 0.1, 0, 0.2, 0.2, 0.2, Color("f4f6f8"))
			_b(p, 0, 0.1, 0.101, 0.07, 0.07, 0.003, Color("2b2b2e"))
			_b(p, 0, 0.201, 0, 0.07, 0.003, 0.07, Color("2b2b2e"))
			_b(p, 0.101, 0.1, 0, 0.003, 0.07, 0.07, Color("2b2b2e"))
			_b(p, -0.101, 0.1, 0, 0.003, 0.07, 0.07, Color("2b2b2e"))
			_b(p, 0, 0.1, -0.101, 0.07, 0.07, 0.003, Color("2b2b2e"))
		"cesta_basquete": # tabela virada para a frente
			_b(p, 0, 0.1, -0.3, 0.5, 0.2, 0.4, Color("2b2b2e"))
			_b(p, 0, 1.4, -0.35, 0.1, 2.6, 0.1, Color("7d8590"))
			_b(p, 0, 2.6, -0.15, 0.08, 0.08, 0.4, Color("7d8590"))
			_b(p, 0, 2.9, 0.05, 0.9, 0.6, 0.04, Color("f4f6f8"))
			_b(p, 0, 2.8, 0.072, 0.3, 0.22, 0.005, Color("d32f2f"))
			_b(p, 0, 2.6, 0.42, 0.3, 0.02, 0.02, Color("e67e22"))
			_b(p, 0, 2.6, 0.12, 0.3, 0.02, 0.02, Color("e67e22"))
			_b(p, 0.14, 2.6, 0.27, 0.02, 0.02, 0.3, Color("e67e22"))
			_b(p, -0.14, 2.6, 0.27, 0.02, 0.02, 0.3, Color("e67e22"))
			_b(p, 0.12, 2.47, 0.4, 0.015, 0.26, 0.015, Color("f4f6f8"))
			_b(p, -0.12, 2.47, 0.4, 0.015, 0.26, 0.015, Color("f4f6f8"))
			_b(p, 0.12, 2.47, 0.14, 0.015, 0.26, 0.015, Color("f4f6f8"))
			_b(p, -0.12, 2.47, 0.14, 0.015, 0.26, 0.015, Color("f4f6f8"))
		"rede_volei":
			_b(p, 2.9, 1.2, 0, 0.1, 2.4, 0.1, Color("7d8590"))
			_b(p, -2.9, 1.2, 0, 0.1, 2.4, 0.1, Color("7d8590"))
			_b(p, 0, 1.95, 0, 5.7, 0.8, 0.01, Color("2b2b2b"))
			_b(p, 0, 2.38, 0, 5.7, 0.06, 0.03, Color("f4f6f8"))
			_b(p, 0, 1.55, 0, 5.7, 0.02, 0.02, Color("f4f6f8"))
		"pole_dance":
			_b(p, 0, 0.02, 0, 0.5, 0.04, 0.5, Color("d6d9dd"))
			_b(p, 0, 1.3, 0, 0.06, 2.6, 0.06, Color("d6d9dd"))
			_b(p, 0, 2.6, 0, 0.3, 0.03, 0.3, Color("d6d9dd"))
		"videogame": # console e controle
			_b(p, 0, 0.04, -0.05, 0.3, 0.08, 0.2, Color("1c1c1e"))
			_b(p, 0, 0.081, -0.05, 0.26, 0.002, 0.16, Color("2e86c1"))
			_b(p, 0, 0.015, 0.15, 0.14, 0.03, 0.07, Color("f4f6f8"))
			_b(p, -0.04, 0.032, 0.15, 0.025, 0.005, 0.025, Color("2b2b2e"))
			_b(p, 0.04, 0.032, 0.15, 0.025, 0.005, 0.025, Color("d32f2f"))
		"hidromassagem":
			_b(p, 0, 0.15, 0, 1.8, 0.3, 1.8, Color("f4f6f8"))
			_b(p, 0, 0.35, 0.9, 2, 0.7, 0.2, Color("f4f6f8"))
			_b(p, 0, 0.35, -0.9, 2, 0.7, 0.2, Color("f4f6f8"))
			_b(p, 0.9, 0.35, 0, 0.2, 0.7, 1.6, Color("f4f6f8"))
			_b(p, -0.9, 0.35, 0, 0.2, 0.7, 1.6, Color("f4f6f8"))
			_w(p, 0, 0.62, 0, 1.6, 0.03, 1.6, c)
			_b(p, 0, 0.1, 0, 2.04, 0.2, 2.04, Color("8a6a46"))
			_b(p, 0.4, 0.64, 0.4, 0.14, 0.01, 0.14, Color("e8f8ff"))
			_b(p, -0.4, 0.64, 0.4, 0.14, 0.01, 0.14, Color("e8f8ff"))
			_b(p, 0.4, 0.64, -0.4, 0.14, 0.01, 0.14, Color("e8f8ff"))
			_b(p, -0.4, 0.64, -0.4, 0.14, 0.01, 0.14, Color("e8f8ff"))
			_b(p, 0, 0.64, 0, 0.14, 0.01, 0.14, Color("e8f8ff"))
		"ofuro": # banheira de madeira
			_b(p, 0, 0.05, 0, 1.4, 0.1, 1.4, Color("8a6a46"))
			_b(p, 0, 0.45, 0.69, 1.5, 0.8, 0.12, Color("a77b4d"))
			_b(p, 0, 0.45, -0.69, 1.5, 0.8, 0.12, Color("a77b4d"))
			_b(p, 0.69, 0.45, 0, 0.12, 0.8, 1.26, Color("a77b4d"))
			_b(p, -0.69, 0.45, 0, 0.12, 0.8, 1.26, Color("a77b4d"))
			_w(p, 0, 0.72, 0, 1.26, 0.03, 1.26, c)
			_b(p, 0, 0.25, 0.7, 1.54, 0.05, 0.13, Color("4a3a2a"))
			_b(p, 0, 0.25, -0.7, 1.54, 0.05, 0.13, Color("4a3a2a"))
			_b(p, 0.7, 0.25, 0, 0.13, 0.05, 1.3, Color("4a3a2a"))
			_b(p, -0.7, 0.25, 0, 0.13, 0.05, 1.3, Color("4a3a2a"))
			_b(p, 0, 0.65, 0.7, 1.54, 0.05, 0.13, Color("4a3a2a"))
			_b(p, 0, 0.65, -0.7, 1.54, 0.05, 0.13, Color("4a3a2a"))
			_b(p, 0.7, 0.65, 0, 0.13, 0.05, 1.3, Color("4a3a2a"))
			_b(p, -0.7, 0.65, 0, 0.13, 0.05, 1.3, Color("4a3a2a"))
		"varal":
			_b(p, 1.4, 0.8, 0, 0.06, 1.6, 0.06, Color("9aa3ad"))
			_b(p, -1.4, 0.8, 0, 0.06, 1.6, 0.06, Color("9aa3ad"))
			_b(p, 0, 1.55, 0.15, 2.8, 0.01, 0.01, Color("f4f6f8"))
			_b(p, 0, 1.55, -0.15, 2.8, 0.01, 0.01, Color("f4f6f8"))
			_b(p, -0.9, 1.33, 0.15, 0.35, 0.42, 0.02, Color("e53935"))
			_b(p, -0.3, 1.33, 0.15, 0.35, 0.42, 0.02, Color("2e86c1"))
			_b(p, 0.3, 1.33, 0.15, 0.35, 0.42, 0.02, Color("f1c40f"))
			_b(p, 0.9, 1.33, 0.15, 0.35, 0.42, 0.02, Color("27ae60"))
			_b(p, -0.6, 1.28, -0.15, 0.55, 0.52, 0.02, Color("f48fb1"))
			_b(p, 0.6, 1.28, -0.15, 0.55, 0.52, 0.02, Color("ecf0f1"))
		"cachoeira_piscina": # pedras no deque (-z) e a água caindo para a piscina (+z)
			_b(p, 0, 0.5, -0.3, 0.9, 1, 0.35, Color("8e9399"))
			_b(p, 0, 1.03, -0.05, 0.5, 0.06, 0.3, Color("7d8187"))
			_w(p, 0, 0.55, 0.12, 0.45, 0.8, 0.03, Color(0.56, 0.83, 1.0, 0.7), true)
			_b(p, 0, 0.05, 0.25, 0.5, 0.06, 0.2, Color("e8f8ff"))
			_b(p, -0.35, 0.2, -0.05, 0.2, 0.4, 0.3, Color("8e9399"))
			_b(p, 0.35, 0.25, -0.05, 0.2, 0.5, 0.3, Color("7d8187"))
		"churrasqueira_grande": # fogo à esquerda, bancada à direita
			_b(p, 0, 0.4, 0.1, 1.9, 0.8, 0.7, Color("a85a45"))
			_b(p, 0, 0.82, 0.1, 1.95, 0.04, 0.75, Color("6a6f78"))
			_b(p, -0.45, 1.05, -0.15, 0.9, 0.5, 0.2, Color("a85a45"))
			_b(p, -0.88, 1.05, 0.05, 0.06, 0.5, 0.3, Color("a85a45"))
			_b(p, -0.02, 1.05, 0.05, 0.06, 0.5, 0.3, Color("a85a45"))
			_b(p, -0.45, 0.9, 0.1, 0.7, 0.02, 0.5, Color("2b2b2e"))
			_b(p, -0.45, 0.86, 0.05, 0.6, 0.03, 0.4, Color("e8572a"))
			_b(p, -0.45, 1.4, -0.05, 0.9, 0.2, 0.6, Color("8f4a38"))
			_b(p, -0.45, 1.9, -0.2, 0.35, 0.9, 0.3, Color("8f4a38"))
			_b(p, 0.5, 0.4, 0.455, 0.8, 0.6, 0.02, Color("8f4a38"))
			_b(p, 0.55, 0.845, 0.1, 0.3, 0.01, 0.2, Color("aab4bf"))
		"som_torre":
			_b(p, 0, 0.55, 0, 0.35, 1.1, 0.4, Color("1c1c1e"))
			_b(p, 0, 0.85, 0.205, 0.2, 0.2, 0.01, Color("55555c"))
			_b(p, 0, 0.45, 0.205, 0.25, 0.25, 0.01, Color("55555c"))
			_b(p, 0, 1, 0.205, 0.1, 0.1, 0.01, Color("9aa3ad"))
			_b(p, 0, 0.02, 0, 0.4, 0.04, 0.45, Color("2b2b2e"))
		"whisky": # com um copo
			_b(p, 0, 0.12, 0, 0.07, 0.2, 0.07, Color("b5651d"))
			_b(p, 0, 0.25, 0, 0.03, 0.06, 0.03, Color("b5651d"))
			_b(p, 0, 0.29, 0, 0.035, 0.02, 0.035, Color("2b2b2e"))
			_b(p, 0, 0.12, 0.036, 0.06, 0.08, 0.002, Color("f3e0b0"))
			_b(p, 0.08, 0.03, 0.06, 0.05, 0.06, 0.05, Color("e8f8ff"))
			_b(p, 0.08, 0.02, 0.06, 0.04, 0.03, 0.04, Color("c98b3b"))
		"baseado": # pequenininho
			_b(p, 0, 0.008, 0, 0.18, 0.016, 0.03, Color("f4f1ea"))
			_b(p, 0.095, 0.008, 0, 0.02, 0.017, 0.032, Color("e8572a"))
			_b(p, -0.095, 0.008, 0, 0.02, 0.016, 0.028, Color("c9b48a"))
		"bong": # de vidro
			_b(p, 0, 0.04, 0, 0.12, 0.08, 0.12, Color("9fd8e8"))
			_b(p, 0, 0.2, 0, 0.06, 0.3, 0.06, Color("9fd8e8"))
			_b(p, 0, 0.36, 0, 0.08, 0.02, 0.08, Color("9fd8e8"))
			_b(p, 0.06, 0.09, 0.03, 0.09, 0.02, 0.02, Color("7fb8c8"))
			_b(p, 0.1, 0.11, 0.03, 0.03, 0.03, 0.03, Color("7fb8c8"))
			_b(p, 0, 0.05, 0, 0.1, 0.04, 0.1, Color("6fa86f"))
		"cachorro": # olhando para a frente (+z)
			_b(p, 0, 0.32, 0, 0.3, 0.25, 0.6, c)
			_b(p, 0.1, 0.1, 0.22, 0.08, 0.2, 0.08, c.darkened(0.15))
			_b(p, -0.1, 0.1, 0.22, 0.08, 0.2, 0.08, c.darkened(0.15))
			_b(p, 0.1, 0.1, -0.22, 0.08, 0.2, 0.08, c.darkened(0.15))
			_b(p, -0.1, 0.1, -0.22, 0.08, 0.2, 0.08, c.darkened(0.15))
			_b(p, 0, 0.48, 0.33, 0.24, 0.22, 0.22, c)
			_b(p, 0, 0.44, 0.47, 0.12, 0.1, 0.08, c.darkened(0.3))
			_b(p, 0, 0.46, 0.515, 0.04, 0.03, 0.01, Color("2b2b2e"))
			_b(p, 0.1, 0.6, 0.3, 0.06, 0.1, 0.06, c.darkened(0.35))
			_b(p, -0.1, 0.6, 0.3, 0.06, 0.1, 0.06, c.darkened(0.35))
			_b(p, 0, 0.45, -0.33, 0.05, 0.15, 0.05, c)
			for sx in [-1, 1]: # olhinhos
				_b(p, 0.06 * sx, 0.52, 0.442, 0.04, 0.04, 0.006, Color("1c1c1e"))
			if accent_override != "": # pelagem de duas cores
				var acc := Color(accent_override)
				if acc.get_luminance() > c.get_luminance(): # peito, patas e focinho claros
					_b(p, 0, 0.3, 0.301, 0.2, 0.18, 0.01, acc)
					_b(p, 0, 0.47, 0.442, 0.07, 0.14, 0.006, acc)
					for sx in [-1, 1]:
						for sz in [-1, 1]:
							_b(p, 0.1 * sx, 0.035, 0.22 * sz, 0.085, 0.07, 0.085, acc)
				else: # manchas (dálmata, malhado)
					for sp in [[0.07, -0.12, 0.13], [-0.06, 0.1, 0.1], [0.02, -0.25, 0.09], [-0.08, -0.04, 0.07]]:
						_b(p, sp[0], 0.447, sp[1], sp[2], 0.008, sp[2], acc)
					for sp in [[1, 0.05, 0.12], [-1, -0.14, 0.1], [1, -0.2, 0.08]]:
						_b(p, 0.151 * sp[0], 0.32, sp[1], 0.006, 0.09, sp[2], acc)
					_b(p, 0.07, 0.53, 0.443, 0.07, 0.08, 0.006, acc)
		"gato":
			_b(p, 0, 0.18, 0, 0.18, 0.14, 0.4, c)
			_b(p, 0.06, 0.06, 0.13, 0.05, 0.12, 0.05, c)
			_b(p, -0.06, 0.06, 0.13, 0.05, 0.12, 0.05, c)
			_b(p, 0.06, 0.06, -0.13, 0.05, 0.12, 0.05, c)
			_b(p, -0.06, 0.06, -0.13, 0.05, 0.12, 0.05, c)
			_b(p, 0, 0.3, 0.24, 0.16, 0.14, 0.14, c)
			_b(p, 0.05, 0.39, 0.24, 0.04, 0.05, 0.04, c.darkened(0.2))
			_b(p, -0.05, 0.39, 0.24, 0.04, 0.05, 0.04, c.darkened(0.2))
			_b(p, 0, 0.3, 0.312, 0.1, 0.03, 0.005, Color("3d6b4a"))
			_b(p, 0, 0.3, -0.25, 0.04, 0.25, 0.04, c.darkened(0.1))
			if accent_override != "":
				var acc2 := Color(accent_override)
				if acc2.get_luminance() > c.get_luminance(): # frajola: peito e patinhas brancas
					_b(p, 0, 0.17, 0.201, 0.12, 0.1, 0.006, acc2)
					_b(p, 0, 0.27, 0.311, 0.07, 0.06, 0.006, acc2)
					for sx in [-1, 1]:
						for sz in [-1, 1]:
							_b(p, 0.06 * sx, 0.02, 0.13 * sz, 0.055, 0.04, 0.055, acc2)
				elif c.get_luminance() > 0.75 and acc2.get_luminance() < 0.35: # siamês: pontas escuras
					_b(p, 0, 0.3, 0.313, 0.12, 0.1, 0.006, acc2)
					for sx in [-1, 1]:
						_b(p, 0.05 * sx, 0.39, 0.24, 0.045, 0.055, 0.045, acc2)
						for sz in [-1, 1]:
							_b(p, 0.06 * sx, 0.02, 0.13 * sz, 0.055, 0.04, 0.055, acc2)
					_b(p, 0, 0.3, -0.25, 0.045, 0.25, 0.045, acc2)
				else: # tigrado: listras nas costas e no rabo
					for k in 4:
						_b(p, 0, 0.251, -0.14 + k * 0.09, 0.185, 0.008, 0.035, acc2)
					for k in 3:
						_b(p, 0, 0.22 + k * 0.08, -0.25, 0.045, 0.025, 0.045, acc2)
					_b(p, 0, 0.371, 0.24, 0.03, 0.006, 0.1, acc2)
		"pote_racao":
			_b(p, -0.12, 0.03, 0, 0.2, 0.06, 0.2, Color("d32f2f"))
			_b(p, 0.12, 0.03, 0, 0.2, 0.06, 0.2, Color("2e86c1"))
			_b(p, -0.12, 0.065, 0, 0.16, 0.01, 0.16, Color("8a5a2b"))
			_b(p, 0.12, 0.065, 0, 0.16, 0.01, 0.16, Color("8fd3ff"))
		"brinquedo_cachorro":
			_b(p, 0, 0.03, 0, 0.3, 0.05, 0.07, Color("f3e0b0"))
			_b(p, 0.15, 0.03, 0.04, 0.06, 0.06, 0.06, Color("f3e0b0"))
			_b(p, 0.15, 0.03, -0.04, 0.06, 0.06, 0.06, Color("f3e0b0"))
			_b(p, -0.15, 0.03, 0.04, 0.06, 0.06, 0.06, Color("f3e0b0"))
			_b(p, -0.15, 0.03, -0.04, 0.06, 0.06, 0.06, Color("f3e0b0"))
		"tapete": # camada própria: dá para pôr móveis em cima
			_b(p, 0, 0.055, 0, 2.9, 0.02, 1.9, c)
			_b(p, 0, 0.066, 0, 2.6, 0.004, 1.6, c.lightened(0.25))
			_b(p, 0, 0.069, 0, 2.3, 0.004, 1.3, c.darkened(0.1))
		"tapete_redondo":
			_b(p, 0, 0.055, 0, 1.9, 0.02, 1.9, c)
			_b(p, 0, 0.066, 0, 1.6, 0.004, 1.6, c.lightened(0.25))
			_b(p, 0, 0.069, 0, 1.3, 0.004, 1.3, c.darkened(0.1))
		"tapete_banheiro":
			_b(p, 0, 0.055, 0, 0.9, 0.02, 0.4, c)
			_b(p, 0, 0.066, 0, 0.6, 0.004, 0.1, c.lightened(0.25))
			_b(p, 0, 0.069, 0, 0.3, 0.004, 0.06, c.darkened(0.1))
		"puff":
			_s(p, 0, 0.2, 0, 0.6, 0.4, 0.6, c, 0.06)
			_b(p, 0, 0.2, 0, 0.61, 0.03, 0.61, c.darkened(0.15))
			_b(p, 0, 0.405, 0, 0.06, 0.01, 0.06, c.darkened(0.2))
		"ventilador":
			_b(p, 0, 0.03, 0, 0.4, 0.06, 0.3, Color("9aa3ad"))
			_b(p, 0, 0.45, -0.04, 0.05, 0.8, 0.05, Color("9aa3ad"))
			_b(p, 0, 0.95, -0.05, 0.14, 0.14, 0.18, Color("9aa3ad"))
			_b(p, 0, 0.95, 0.06, 0.45, 0.45, 0.04, c)
			_b(p, 0, 0.95, 0.065, 0.4, 0.08, 0.045, Color("7d8590"))
			_b(p, 0, 0.95, 0.065, 0.08, 0.4, 0.045, Color("7d8590"))
		"cama_redonda": # oitavada (duas caixas cruzadas)
			_b(p, 0, 0.18, 0, 1.9, 0.3, 1.3, Color("5a4a6a"))
			_b(p, 0, 0.18, 0, 1.3, 0.3, 1.9, Color("5a4a6a"))
			_b(p, 0, 0.4, 0, 1.8, 0.16, 1.2, Color("f1ece4"))
			_b(p, 0, 0.4, 0, 1.2, 0.16, 1.8, Color("f1ece4"))
			_b(p, 0, 0.49, 0.3, 1.5, 0.07, 0.9, c)
			_b(p, 0, 0.49, 0.3, 1, 0.07, 1.2, c)
			_b(p, -0.35, 0.52, -0.6, 0.5, 0.1, 0.25, Color("f4f6f8"))
			_b(p, 0.35, 0.52, -0.6, 0.5, 0.1, 0.25, Color("f4f6f8"))
		"mesa_jantar": # 4 x 1,5
			_b(p, 0, 0.73, 0, 3.9, 0.06, 1.4, c)
			_b(p, 1.8, 0.35, 0.6, 0.1, 0.7, 0.1, c.darkened(0.3))
			_b(p, -1.8, 0.35, 0.6, 0.1, 0.7, 0.1, c.darkened(0.3))
			_b(p, 1.8, 0.35, -0.6, 0.1, 0.7, 0.1, c.darkened(0.3))
			_b(p, -1.8, 0.35, -0.6, 0.1, 0.7, 0.1, c.darkened(0.3))
		"sofa_l": # 3 x 2: chaise na direita (na frente)
			var leg := Color("3b2a1e")
			var dk := c.darkened(0.12)
			for lp in [[-1.4, -0.84], [-1.4, -0.16], [1.4, -0.84], [1.4, 0.86], [0.64, 0.86]]:
				_b(p, lp[0], 0.05, lp[1], 0.07, 0.1, 0.07, leg)
			_b(p, 0, 0.21, -0.48, 2.96, 0.22, 0.84, dk)
			_b(p, 1.04, 0.21, 0.45, 0.88, 0.22, 1.0, dk)
			_s(p, 0, 0.52, -0.86, 2.96, 0.6, 0.14, c.darkened(0.2), 0.03)
			for x in [-0.832, 0.122]:
				_s(p, x, 0.39, -0.4, 0.93, 0.15, 0.64, c.lightened(0.12), 0.03)
			_s(p, 0.955, 0.39, 0.11, 0.67, 0.15, 1.66, c.lightened(0.12), 0.03)
			for x in [-0.873, 0.0, 0.873]:
				_s(p, x, 0.6, -0.72, 0.83, 0.34, 0.16, c.lightened(0.04), 0.03)
			_s(p, -1.4, 0.4, -0.48, 0.18, 0.5, 0.84, dk, 0.04)
			_s(p, 1.4, 0.4, 0.02, 0.18, 0.5, 1.84, dk, 0.04)
			_s(p, -1.1, 0.6, -0.6, 0.26, 0.24, 0.1, c.lightened(0.45), 0.03)
			_s(p, 1.1, 0.6, -0.6, 0.26, 0.24, 0.1, c.lightened(0.45), 0.03)
			_b(p, 0.95, 0.475, 0.55, 0.6, 0.02, 0.5, c.darkened(0.3))          # manta dobrada
		"poltrona_moderna":
			_s(p, 0, 0.35, 0.05, 0.75, 0.12, 0.7, c, 0.03)
			_s(p, 0, 0.42, 0.07, 0.62, 0.06, 0.6, c.lightened(0.15), 0.02)
			_s(p, 0, 0.65, -0.3, 0.75, 0.5, 0.1, c.darkened(0.1), 0.03)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.32 * sx, 0.15, 0.28 * sz, 0.04, 0.3, 0.04, Color("2b2b2e"))
				_b(p, 0.32 * sx, 0.3, 0, 0.04, 0.03, 0.56, Color("2b2b2e"))
		"mesa_lateral":
			_b(p, 0, 0.5, 0, 0.45, 0.04, 0.45, c)
			_b(p, 0, 0.25, 0, 0.06, 0.48, 0.06, Color("2b2b2e"))
			_b(p, 0, 0.02, 0, 0.3, 0.04, 0.3, Color("2b2b2e"))
		"aparador": # suspenso em pés finos
			_b(p, 0, 0.55, -0.05, 1.9, 0.45, 0.45, c)
			_b(p, -0.47, 0.55, 0.176, 0.9, 0.38, 0.01, c.darkened(0.2))
			_b(p, 0.47, 0.55, 0.176, 0.9, 0.38, 0.01, c.darkened(0.2))
			_b(p, 0.85, 0.17, 0.12, 0.04, 0.34, 0.04, Color("2b2b2e"))
			_b(p, -0.85, 0.17, 0.12, 0.04, 0.34, 0.04, Color("2b2b2e"))
			_b(p, 0.85, 0.17, -0.22, 0.04, 0.34, 0.04, Color("2b2b2e"))
			_b(p, -0.85, 0.17, -0.22, 0.04, 0.34, 0.04, Color("2b2b2e"))
		"tv_parede_grande": # 2,5 tiles
			_b(p, 0, 0.42, -0.08, 2.4, 0.84, 0.06, c)
			_b(p, 0, 0.42, -0.045, 2.3, 0.76, 0.01, Color("3a5a78"))
		"espelho_grande": # de corpo inteiro
			_b(p, 0, 0.7, -0.1, 0.9, 1.4, 0.03, c)
			_b(p, 0, 0.7, -0.083, 0.82, 1.32, 0.005, Color("d6eef8"))
		"gabinete_banheiro": # cuba à esquerda
			_b(p, 0, 0.4, -0.2, 1.9, 0.8, 0.55, c)
			_b(p, 0, 0.82, -0.2, 2, 0.04, 0.6, Color("f4f6f8"))
			_b(p, -0.4, 0.85, -0.2, 0.5, 0.04, 0.38, Color("f4f6f8"))
			_b(p, -0.4, 0.871, -0.2, 0.4, 0.005, 0.28, Color("c7ccd2"))
			_b(p, -0.4, 0.95, -0.42, 0.04, 0.16, 0.04, Color("d6d9dd"))
			_b(p, -0.47, 0.4, 0.085, 0.9, 0.7, 0.02, c.darkened(0.15))
			_b(p, 0.47, 0.4, 0.085, 0.9, 0.7, 0.02, c.darkened(0.15))
		"toalheiro": # toalha pendurada
			_b(p, 0, 0.45, -0.05, 0.7, 0.03, 0.05, Color("d6d9dd"))
			_b(p, 0.33, 0.45, -0.1, 0.03, 0.03, 0.08, Color("d6d9dd"))
			_b(p, -0.33, 0.45, -0.1, 0.03, 0.03, 0.08, Color("d6d9dd"))
			_b(p, 0, 0.25, -0.04, 0.5, 0.42, 0.03, c)
		"armario_espelho":
			_b(p, 0, 0.35, -0.05, 0.7, 0.7, 0.15, c)
			_b(p, 0, 0.35, 0.026, 0.66, 0.66, 0.005, Color("d6eef8"))
		"cesto_roupa":
			_b(p, 0, 0.25, 0, 0.4, 0.5, 0.4, c)
			for y in [0.1, 0.25, 0.4]:
				_b(p, 0, y, 0, 0.41, 0.025, 0.41, c.darkened(0.15))
			_b(p, 0, 0.51, 0, 0.42, 0.03, 0.42, c.darkened(0.2))
			_b(p, 0.08, 0.54, 0.05, 0.15, 0.05, 0.1, Color("2e86c1"))
			_b(p, -0.12, 0.45, 0.2, 0.1, 0.16, 0.02, Color("e57373"))
		"chuveiro": # 0,5 x 0,25 na parede: registro, cano subindo, braço e a ducha
			_b(p, 0, 0.3, -0.115, 0.16, 0.16, 0.02, c)                  # espelho do registro
			_b(p, 0, 0.3, -0.09, 0.06, 0.06, 0.05, c.darkened(0.12))   # registro
			_b(p, 0.03, 0.3, -0.06, 0.1, 0.03, 0.03, c)                 # alavanca
			_b(p, 0, 0.62, -0.1, 0.045, 0.6, 0.045, c)                  # cano
			_b(p, 0, 0.92, -0.105, 0.06, 0.06, 0.05, c.darkened(0.12)) # cotovelo
			_b(p, 0, 0.92, -0.03, 0.045, 0.045, 0.16, c)                # braço
			_b(p, 0, 0.895, 0.06, 0.05, 0.06, 0.05, c.darkened(0.12))  # junta
			_b(p, 0, 0.86, 0.11, 0.3, 0.05, 0.2, c)                     # ducha (oitavada)
			_b(p, 0, 0.86, 0.11, 0.2, 0.05, 0.3, c)
			_b(p, 0, 0.833, 0.11, 0.2, 0.005, 0.14, c.darkened(0.35))  # furinhos
			_b(p, 0, 0.833, 0.11, 0.14, 0.006, 0.2, c.darkened(0.35))
			_b(p, 0.17, 0.4, -0.09, 0.12, 0.02, 0.07, c)                # saboneteira
			_b(p, 0.17, 0.425, -0.09, 0.07, 0.03, 0.045, Color("f8bbd0"))
		"canto_alemao": # 2 x 2: banco em L (atrás e à esquerda) com encosto estofado e a mesa
			var cushion := Color(accent_override if accent_override != "" else "c0504d")
			_b(p, 0, 0.2, -0.75, 2, 0.4, 0.5, c)                                # banco de trás
			_b(p, -0.75, 0.2, 0.25, 0.5, 0.4, 1.5, c)                           # banco da esquerda
			_b(p, 0, 0.03, -0.53, 2, 0.06, 0.04, c.darkened(0.25))              # rodapés
			_b(p, -0.53, 0.03, 0.25, 0.04, 0.06, 1.5, c.darkened(0.25))
			_s(p, 0.04, 0.45, -0.74, 1.88, 0.08, 0.46, cushion, 0.02)          # assentos
			_s(p, -0.74, 0.45, 0.27, 0.46, 0.08, 1.42, cushion, 0.02)
			_b(p, 0, 0.7, -0.96, 2, 0.6, 0.08, c)                               # encostos
			_b(p, -0.96, 0.7, 0.04, 0.08, 0.6, 1.84, c)
			_s(p, 0.06, 0.72, -0.88, 1.8, 0.4, 0.08, cushion.darkened(0.1), 0.02)
			_s(p, -0.88, 0.72, 0.08, 0.08, 0.4, 1.7, cushion.darkened(0.1), 0.02)
			_b(p, 0, 1.01, -0.96, 2.04, 0.04, 0.12, c.lightened(0.1))
			_b(p, -0.96, 1.01, 0.04, 0.12, 0.04, 1.88, c.lightened(0.1))
			for k in 4: # listras do xadrez
				_b(p, -0.6 + k * 0.45, 0.495, -0.74, 0.05, 0.005, 0.44, cushion.lightened(0.35))
				_b(p, -0.74, 0.495, -0.2 + k * 0.38, 0.44, 0.005, 0.05, cushion.lightened(0.35))
			_b(p, 0.35, 0.73, 0.35, 1.25, 0.06, 1.25, c)                       # mesa
			_b(p, 0.35, 0.762, 0.35, 1.1, 0.006, 1.1, c.lightened(0.08))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.35 + 0.5 * sx, 0.35, 0.35 + 0.5 * sz, 0.08, 0.7, 0.08, c.darkened(0.25))
			_b(p, 0.35, 0.78, 0.35, 0.5, 0.01, 0.5, Color("f4f1ea"))           # toalhinha
		"hera": # 1 x 0,25 na parede: trepadeira de folhinhas cobrindo a parede
			_b(p, 0, 0.03, -0.06, 0.9, 0.06, 0.12, Color("5b4636"))
			_climber(p, c, 72, 0.98, 1.5, false, 11)
		"buganvilia": # 1 x 0,25 na parede: trepadeira cheia de flores no alto
			_b(p, 0, 0.03, -0.06, 0.9, 0.06, 0.12, Color("5b4636"))
			_climber(p, Color("3f8f3a"), 40, 0.95, 1.5, true, 37)
			for i in 26:
				var x := (_rnd(70 + i) - 0.5) * 0.95
				var y := 0.5 + sqrt(_rnd(170 + i)) * 0.95
				var sz := 0.06 + _rnd(270 + i) * 0.06
				_b(p, x, y, -0.07 + _rnd(370 + i) * 0.03, sz, sz, 0.03, c if i % 3 else c.lightened(0.25))
		"trepadeira_vaso": # 0,5 x 0,5: vaso com treliça e a planta subindo por ela
			var potc := Color("b5654a")
			_b(p, 0, 0.12, 0, 0.32, 0.24, 0.32, potc)
			_b(p, 0, 0.25, 0, 0.36, 0.04, 0.36, potc.lightened(0.08))
			_b(p, 0, 0.272, 0, 0.3, 0.01, 0.3, Color("4a3426"))
			for sx in [-1, 1]:
				_b(p, 0.13 * sx, 0.8, -0.1, 0.025, 1.1, 0.025, Color("a8794a"))
			for y in [0.5, 0.8, 1.1]:
				_b(p, 0, y, -0.1, 0.3, 0.02, 0.02, Color("a8794a"))
			var g2 := [c, c.lightened(0.12), c.darkened(0.12), c.lightened(0.22)]
			for i in 30:
				var t := _rnd(500 + i)
				var sz := 0.06 + _rnd(600 + i) * 0.07
				_b(p, (_rnd(700 + i) - 0.5) * 0.34 * (1.2 - t * 0.5), 0.3 + t * 1.05, -0.1 + (_rnd(800 + i) - 0.5) * 0.12, sz, sz * 0.85, sz * 0.6, g2[i % 4])
		"airfryer": # 0,5 x 0,5 (em cima de móveis): cesto na frente, painel e botões
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.11 * sx, 0.006, 0.11 * sz, 0.04, 0.012, 0.04, Color("1c1c1e"))
			_s(p, 0, 0.18, -0.01, 0.3, 0.34, 0.32, c, 0.035)
			_b(p, 0, 0.355, -0.01, 0.22, 0.012, 0.24, c.lightened(0.1))
			_b(p, 0, 0.11, 0.155, 0.25, 0.17, 0.02, c.darkened(0.2))          # gaveta do cesto
			_b(p, 0, 0.13, 0.19, 0.07, 0.035, 0.06, c.darkened(0.45))         # puxador
			_b(p, 0, 0.09, 0.215, 0.07, 0.08, 0.025, c.darkened(0.45))
			_b(p, 0, 0.27, 0.152, 0.2, 0.08, 0.005, Color("1c1c1e"))          # painel
			_b(p, -0.04, 0.275, 0.156, 0.07, 0.03, 0.003, Color("ff8a3d"))
			for k in 3:
				_b(p, 0.03 + k * 0.025, 0.26, 0.156, 0.015, 0.015, 0.003, Color("6fd0ff"))
		"guarda_sol": # 0,5 x 0,5 de base; a cobertura passa por cima das cadeiras e da mesa
			_b(p, 0, 0.03, 0, 0.4, 0.06, 0.4, Color("8e9399"))                 # base de concreto
			_b(p, 0, 0.08, 0, 0.28, 0.06, 0.28, Color("7d8187"))
			_b(p, 0, 0.78, 0, 0.05, 1.5, 0.05, Color("e8e2d4"))                # mastro
			for t in 3: # cobertura em degraus (cada degrau = 2 caixas cruzadas = oitavado)
				var wd := 2.3 - t * 0.7
				var col2 := c if t % 2 == 0 else Color("f4f1ea")
				_b(p, 0, 1.38 + t * 0.07, 0, wd, 0.07, wd * 0.42, col2)
				_b(p, 0, 1.38 + t * 0.07, 0, wd * 0.42, 0.07, wd, col2)
				_b(p, 0, 1.38 + t * 0.07, 0, wd * 0.74, 0.07, wd * 0.74, col2)
			for k in 8: # babadinho na beira, alternando as cores
				var a := k * TAU / 8.0
				_b(p, sin(a) * 1.08, 1.31, cos(a) * 1.08, 0.36, 0.1, 0.36, c if k % 2 == 0 else Color("f4f1ea"))
			_b(p, 0, 1.62, 0, 0.08, 0.08, 0.08, Color("e8e2d4"))
			_b(p, 0.05, 0.9, 0, 0.06, 0.03, 0.03, Color("2b2b2e"))               # manivela
		"pedras": # 1 x 1: pedras arredondadas de beira de piscina/jardim
			for st in [[-0.18, -0.1, 0.5, 0.32, 0.42], [0.22, 0.12, 0.38, 0.24, 0.34], [-0.05, 0.28, 0.3, 0.18, 0.26], [0.28, -0.25, 0.24, 0.14, 0.22]]:
				var col3 := c.lightened(_rnd(int(st[2] * 100)) * 0.15 - 0.05)
				_s(p, st[0], st[3] / 2.0, st[1], st[2], st[3], st[4], col3, 0.05)
			_b(p, -0.32, 0.05, 0.3, 0.2, 0.1, 0.18, Color("5aa860"))           # tufinho de grama
		"bancada_gourmet": # 1 x 1 (tampo em 0,84, igual à churrasqueira)
			_brick(p, 0.95, 0.84, c, top_stone)
			_brick_door(p, 0, 0.6, 0.5)
		"bancada_gourmet_dupla": # 2 x 1
			_brick(p, 1.95, 0.84, c, top_stone)
			_brick_door(p, -0.48, 0.7, 0.5)
			_brick_door(p, 0.48, 0.7, 0.5)
			_b(p, 0.45, 0.88, 0.0, 0.42, 0.04, 0.28, Color("8a5a2b"))          # tábua de corte
		"pia_gourmet": # 2 x 1: cuba de inox, torneira alta e portas
			_brick(p, 1.95, 0.84, c, top_stone)
			_b(p, -0.4, 0.843, 0.12, 0.7, 0.01, 0.5, Color("b8c0c8"))
			_b(p, -0.4, 0.846, 0.12, 0.6, 0.005, 0.4, Color("6f7780"))
			_b(p, -0.4, 0.95, -0.16, 0.05, 0.22, 0.05, Color("b8c0c8"))
			_b(p, -0.4, 1.06, -0.06, 0.05, 0.05, 0.22, Color("b8c0c8"))
			_b(p, -0.4, 1.02, 0.04, 0.05, 0.08, 0.05, Color("b8c0c8"))
			_brick_door(p, -0.48, 0.7, 0.5)
			_brick_door(p, 0.48, 0.7, 0.5)
		"frigobar_gourmet": # 1 x 1: frigobar de porta de vidro embutido na bancada
			_brick(p, 0.95, 0.84, c, top_stone)
			_b(p, 0, 0.42, 0.458, 0.7, 0.62, 0.02, Color("cfd6dd"))
			_b(p, 0, 0.43, 0.47, 0.6, 0.5, 0.005, Color("2a3a48"))
			for k in 5: # latinhas e garrafas lá dentro
				_b(p, -0.22 + k * 0.11, 0.34, 0.468, 0.06, 0.14, 0.004, [Color("c0392b"), Color("f1c40f"), Color("27ae60"), Color("2e86c1"), Color("e67e22")][k])
				_b(p, -0.22 + k * 0.11, 0.56, 0.468, 0.05, 0.18, 0.004, Color("6b8e23").lightened(k * 0.08))
			_b(p, 0.32, 0.43, 0.48, 0.03, 0.4, 0.03, Color("8a929c"))
		"forno_pizza": # 1 x 1: base de tijolo, cúpula em degraus com a boca acesa (peça 0) e chaminé
			_b(p, 0, 0.96, 0.356, 0.26, 0.11, 0.02, Color("ff9a3a"))           # fogo (acende à noite)
			_brick(p, 0.95, 0.84, c, top_stone)
			for t in 4:
				var wd2 := 0.9 - t * 0.18
				_b(p, 0, 0.9 + t * 0.12, 0.05, wd2, 0.12, wd2 * 0.85, c.darkened(0.08 * t))
			_b(p, 0, 1.0, 0.31, 0.44, 0.3, 0.06, c.darkened(0.25))             # arco da boca
			_b(p, 0, 1.0, 0.345, 0.32, 0.22, 0.02, Color("1d1d1d"))
			_b(p, 0, 1.55, -0.1, 0.16, 0.5, 0.16, c.darkened(0.2))             # chaminé
			_b(p, 0, 1.82, -0.1, 0.22, 0.05, 0.22, c.darkened(0.35))
			_b(p, 0.32, 0.88, 0.32, 0.06, 0.02, 0.36, Color("8a5a2b"))         # pá de pizza
			_b(p, 0.32, 0.88, 0.08, 0.2, 0.02, 0.16, Color("c9a574"))
		"calopsita": # 0,25 x 0,25 (em cima de móveis)
			_bird(p, 0, 0, 0, 1.0, c, Color(accent_override) if accent_override != "" else Color("f4e27a"))
		"gaiola_calopsita": # 0,75 x 0,75: pedestal com a gaiola e a calopsita dentro
			_b(p, 0, 0.02, 0, 0.5, 0.04, 0.5, Color("2b2b2e"))
			_b(p, 0, 0.42, 0, 0.05, 0.8, 0.05, Color("2b2b2e"))
			_cage(p, 0, 0.82, 0, 0.55, 0.55, c)
			_bird(p, 0.02, 0.82 + 0.06 + 0.55 * 0.4 + 0.008, 0.0, 0.85, Color("9aa0a8"))
		"poleiro_calopsita": # 0,5 x 0,5: poleiro em T com potinhos, brinquedo e a calopsita
			_b(p, 0, 0.03, 0, 0.4, 0.06, 0.4, Color("8a5a2b"))
			_b(p, 0, 0.065, 0, 0.36, 0.01, 0.36, Color("e6d7b8"))
			_b(p, 0, 0.5, 0, 0.04, 0.9, 0.04, Color("a8794a"))
			_b(p, 0, 0.95, 0, 0.46, 0.035, 0.035, Color("a8794a"))
			for sx in [-1, 1]:
				_b(p, 0.2 * sx, 0.98, 0, 0.07, 0.04, 0.07, Color("e53935") if sx < 0 else Color("2e86c1"))
			_b(p, 0.1, 0.86, 0.0, 0.006, 0.16, 0.006, Color("8a8a8a"))                # brinquedo pendurado
			_b(p, 0.1, 0.77, 0.0, 0.05, 0.05, 0.05, Color("f1c40f"))
			_b(p, 0.1, 0.72, 0.0, 0.04, 0.04, 0.04, Color("e53935"))
			_bird(p, -0.05, 0.968, 0.0, 1.0, c, Color(accent_override) if accent_override != "" else Color("f4e27a"))
		"gaiola_mesa": # 0,5 x 0,5 (em cima de móveis): gaiolinha com a calopsita
			_cage(p, 0, 0, 0, 0.4, 0.38, c)
			_bird(p, 0.0, 0.06 + 0.38 * 0.4 + 0.008, 0.0, 0.7, Color("9aa0a8"))
		"ninho_calopsita": # 0,5 x 0,25 na parede: caixinha de ninho de madeira
			_b(p, 0, 0.16, -0.02, 0.3, 0.32, 0.2, c)
			_b(p, 0, 0.34, -0.02, 0.36, 0.04, 0.26, c.darkened(0.2))
			_b(p, 0, 0.2, 0.081, 0.1, 0.1, 0.005, Color("1d1d1d"))                    # buraquinho
			_b(p, 0, 0.12, 0.11, 0.12, 0.015, 0.06, c.darkened(0.25))                  # poleirinho
			_bird(p, 0.08, 0.12, 0.15, 0.6, Color("9aa0a8"))
		"alpiste": # 0,25 x 0,25 (em cima de móveis): pacote de sementes e um potinho
			_b(p, -0.03, 0.08, -0.02, 0.1, 0.16, 0.06, Color("f1c40f"))
			_b(p, -0.03, 0.09, 0.011, 0.07, 0.06, 0.003, Color("2e86c1"))
			_b(p, 0.06, 0.02, 0.05, 0.08, 0.04, 0.08, Color("e53935"))
			_b(p, 0.06, 0.042, 0.05, 0.06, 0.005, 0.06, Color("d9c27a"))
		# ---------- BAR ----------
		"balcao_bar": # 3 x 1 (tampo em 0,98): frente com painéis e apoio de pé dourado; prateleira atrás
			var bar_top := Color(accent_override if accent_override != "" else "3b2a1e")
			_b(p, 0, 0.05, -0.02, 2.9, 0.1, 0.7, dark)
			_b(p, 0, 0.5, -0.05, 3.0, 0.82, 0.7, c)
			for k in 6:
				_b(p, -1.25 + k * 0.5, 0.5, 0.305, 0.42, 0.62, 0.02, c.darkened(0.15))
			_b(p, 0, 0.95, 0.03, 3.06, 0.06, 0.94, bar_top)
			_b(p, 0, 0.18, 0.43, 2.9, 0.035, 0.035, gold)
			for x in [-1.3, 0.0, 1.3]:
				_b(p, x, 0.15, 0.37, 0.03, 0.08, 0.12, gold)
			_b(p, 0, 0.62, -0.42, 2.9, 0.03, 0.14, c.darkened(0.2))
			for k in 8:
				_b(p, -1.2 + k * 0.34, 0.7, -0.42, 0.06, 0.12, 0.06, Color(0.85, 0.93, 1.0, 0.5))
		"banqueta_bar": # 0,5 x 0,5: banqueta alta giratória com encostinho
			_b(p, 0, 0.02, 0, 0.34, 0.04, 0.34, metal)
			_b(p, 0, 0.35, 0, 0.05, 0.62, 0.05, metal)
			_b(p, 0, 0.27, 0, 0.32, 0.025, 0.06, metal)
			_b(p, 0, 0.27, 0, 0.06, 0.025, 0.32, metal)
			_s(p, 0, 0.68, 0, 0.38, 0.08, 0.26, c, 0.02)
			_s(p, 0, 0.68, 0, 0.26, 0.08, 0.38, c, 0.02)
			_b(p, 0, 0.77, -0.15, 0.04, 0.12, 0.03, metal)
			_s(p, 0, 0.86, -0.16, 0.3, 0.14, 0.05, c, 0.015)
		"prateleira_bar": # 2 x 1: armário embaixo, espelho e prateleiras de garrafas em cima
			_b(p, 0, 0.42, -0.1, 2, 0.84, 0.6, c)
			for sx in [-1, 1]:
				_b(p, 0.5 * sx, 0.42, 0.205, 0.92, 0.7, 0.02, c.darkened(0.15))
			_b(p, 0, 0.86, -0.08, 2.04, 0.04, 0.66, top_stone)
			_b(p, 0, 1.2, -0.42, 2, 0.64, 0.05, c.darkened(0.25))
			_b(p, 0, 1.2, -0.39, 1.8, 0.56, 0.01, Color("c9dde8"))                    # espelho
			for y in [1.02, 1.3]:
				_b(p, 0, y, -0.3, 1.9, 0.02, 0.2, Color(0.85, 0.93, 1.0, 0.5))
				_bottles(p, -0.85, 0.85, y + 0.01, -0.3, int(y * 10))
			_bottles(p, -0.85, 0.85, 0.88, -0.28, 3)
			_b(p, 0, 1.55, -0.3, 2.04, 0.06, 0.3, c.darkened(0.2))
		"chopeira": # 0,5 x 0,25 (em cima de móveis): torre com duas torneiras
			_b(p, 0, 0.01, 0.04, 0.4, 0.02, 0.14, Color("2b2b2e"))
			_b(p, 0, 0.022, 0.04, 0.36, 0.006, 0.1, metal)
			_b(p, 0, 0.18, -0.04, 0.12, 0.32, 0.1, metal)
			_b(p, 0, 0.26, -0.009, 0.1, 0.1, 0.005, c)
			for sx in [-1, 1]:
				_b(p, 0.1 * sx, 0.28, -0.02, 0.1, 0.03, 0.03, metal)
				_b(p, 0.14 * sx, 0.24, 0.0, 0.025, 0.06, 0.025, metal)
				_b(p, 0.14 * sx, 0.35, -0.02, 0.03, 0.12, 0.03, Color("1c1c1e") if sx < 0 else c)
		"barril_chope": # 0,5 x 0,5: barril de inox
			_b(p, 0, 0.27, 0, 0.36, 0.5, 0.28, metal)
			_b(p, 0, 0.27, 0, 0.28, 0.5, 0.36, metal)
			for y in [0.07, 0.47]:
				_b(p, 0, y, 0, 0.38, 0.04, 0.3, metal.darkened(0.2))
				_b(p, 0, y, 0, 0.3, 0.04, 0.38, metal.darkened(0.2))
			_b(p, 0, 0.55, 0, 0.08, 0.06, 0.08, Color("2b2b2e"))
			_b(p, 0, 0.27, 0.181, 0.14, 0.1, 0.005, c)
		"mesa_bistro": # 0,75 x 0,75 (tampo em 0,86): mesinha alta redonda
			_b(p, 0, 0.02, 0, 0.42, 0.04, 0.42, dark)
			_b(p, 0, 0.44, 0, 0.06, 0.8, 0.06, dark)
			_b(p, 0, 0.84, 0, 0.7, 0.04, 0.42, c)
			_b(p, 0, 0.84, 0, 0.42, 0.04, 0.7, c)
			_b(p, 0, 0.84, 0, 0.6, 0.04, 0.6, c)
			_b(p, 0, 0.3, 0, 0.36, 0.025, 0.04, dark)
		"letreiro_neon": # 1,5 x 0,25 na parede: placa "BAR" em neon (a peça 0 acende)
			_g(p, 0.0, 0.11, -0.08, 0.9, 0.03, 0.03, c)                                # sublinhado (acende e ilumina)
			_b(p, 0, 0.3, -0.11, 1.4, 0.5, 0.03, Color("1c1c22"))
			# letras B, A, R feitas de tubos (cada uma num quadrado 0,26 x 0,32)
			var segs := {"B": [[0, 0, 0, 1], [0, 1, 0.8, 1], [0, 0.5, 0.8, 0.5], [0, 0, 0.8, 0], [0.8, 0.5, 0.8, 1], [0.8, 0, 0.8, 0.5]],
				"A": [[0, 0, 0, 1], [0, 1, 1, 1], [1, 0, 1, 1], [0, 0.5, 1, 0.5]],
				"R": [[0, 0, 0, 1], [0, 1, 0.9, 1], [0.9, 0.55, 0.9, 1], [0, 0.55, 0.9, 0.55], [0.4, 0.55, 1, 0]]}
			var lx := -0.36
			for ch in ["B", "A", "R"]:
				for sg in segs[ch]:
					var x0: float = lx + sg[0] * 0.2
					var y0: float = 0.16 + sg[1] * 0.3
					var x1: float = lx + sg[2] * 0.2
					var y1: float = 0.16 + sg[3] * 0.3
					var dx := absf(x1 - x0)
					var dy := absf(y1 - y0)
					_g(p, (x0 + x1) / 2.0, (y0 + y1) / 2.0, -0.08, maxf(dx, 0.035), maxf(dy, 0.035), 0.03, c.lightened(0.3))
				lx += 0.3
			_b(p, 0.52, 0.32, -0.08, 0.14, 0.2, 0.03, Color("ffd36a"))                   # copinho de chope
			_b(p, 0.52, 0.44, -0.08, 0.16, 0.05, 0.03, Color("f4f1ea"))
		"alvo_dardos": # 0,5 x 0,25 na parede: armarinho aberto com o alvo e dardos
			_b(p, 0, 0.25, -0.1, 0.46, 0.5, 0.04, c)
			for sx in [-1, 1]:
				_b(p, 0.32 * sx, 0.25, -0.02, 0.2, 0.5, 0.02, c.darkened(0.15))
			_b(p, 0, 0.25, -0.075, 0.38, 0.38, 0.02, Color("1c1c1e"))
			_b(p, 0, 0.25, -0.064, 0.3, 0.3, 0.005, Color("2e7d32"))
			_b(p, 0, 0.25, -0.062, 0.22, 0.22, 0.005, Color("f4e8c8"))
			_b(p, 0, 0.25, -0.06, 0.14, 0.14, 0.005, Color("c62828"))
			_b(p, 0, 0.25, -0.058, 0.05, 0.05, 0.005, Color("2e7d32"))
			for dt in [[0.03, 0.27], [-0.06, 0.2], [0.08, 0.3]]:
				_b(p, dt[0], dt[1], -0.03, 0.012, 0.012, 0.06, Color("e53935"))
		"jukebox": # 1 x 1: arco colorido no alto (a peça 0 acende), discos e caixa de som
			_b(p, 0, 1.05, 0.25, 0.6, 0.08, 0.02, Color("ffb347"))                     # faixa de luz (acende)
			_b(p, 0, 0.5, -0.05, 0.8, 1.0, 0.6, c)
			for t in 3:
				_b(p, 0, 1.02 + t * 0.08, -0.05, 0.8 - t * 0.2, 0.08, 0.6, c.lightened(0.1 * t))
			_b(p, 0, 0.78, 0.252, 0.5, 0.3, 0.005, Color(0.85, 0.93, 1.0, 0.4))         # vidro dos discos
			for k in 5:
				_b(p, -0.16 + k * 0.08, 0.76, 0.2, 0.06, 0.22, 0.01, Color("1c1c1e"))
			for k in 4:
				_b(p, 0, 0.18 + k * 0.06, 0.252, 0.5, 0.025, 0.005, Color("1c1c1e"))     # grade do som
			for sx in [-1, 1]:
				_g(p, 0.36 * sx, 0.6, 0.252, 0.06, 0.9, 0.005, [Color("e53935"), Color("4fc3f7")][(sx + 1) / 2])
			_b(p, 0, 0.55, 0.26, 0.4, 0.06, 0.03, Color("d6d9dd"))                     # botões
		"caixa_registradora": # 0,5 x 0,5 (em cima de móveis)
			_b(p, 0, 0.04, 0.02, 0.36, 0.08, 0.34, Color("2b2b2e"))
			_b(p, 0, 0.05, 0.19, 0.3, 0.05, 0.005, Color("55555c"))
			_b(p, 0, 0.12, -0.02, 0.32, 0.08, 0.24, c)
			for k in 3:
				for j in 3:
					_b(p, -0.06 + k * 0.06, 0.165, 0.04 - j * 0.05, 0.04, 0.01, 0.035, Color("f4f1ea"))
			_b(p, 0, 0.24, -0.1, 0.22, 0.14, 0.04, c)
			_b(p, 0, 0.25, -0.078, 0.18, 0.08, 0.005, Color("6fd0ff"))
		"drinks": # 0,5 x 0,25 (em cima de móveis): martini, caipirinha e caneca de chope
			_b(p, -0.15, 0.005, 0, 0.06, 0.01, 0.06, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, -0.15, 0.05, 0, 0.012, 0.08, 0.012, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, -0.15, 0.1, 0, 0.05, 0.02, 0.05, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, -0.15, 0.12, 0, 0.09, 0.03, 0.09, Color("f8bbd0"))
			_b(p, -0.12, 0.14, 0.02, 0.02, 0.02, 0.02, Color("7cb342"))
			_b(p, 0.0, 0.06, 0, 0.07, 0.12, 0.07, Color(0.85, 0.93, 1.0, 0.55))
			_b(p, 0.0, 0.05, 0, 0.06, 0.08, 0.06, Color("c5e1a5"))
			_b(p, 0.02, 0.13, 0.01, 0.01, 0.06, 0.01, Color("e53935"))
			_b(p, 0.15, 0.07, 0, 0.08, 0.14, 0.08, Color("ffb300"))
			_b(p, 0.15, 0.15, 0, 0.085, 0.03, 0.085, Color("fffdf2"))
			_b(p, 0.2, 0.07, 0, 0.02, 0.08, 0.04, Color(0.85, 0.93, 1.0, 0.6))
		"balde_cerveja": # 0,25 x 0,25 (em cima de móveis): balde com gelo e long necks
			_b(p, 0, 0.07, 0, 0.18, 0.14, 0.18, metal)
			_b(p, 0, 0.14, 0, 0.16, 0.01, 0.16, Color("e8f8ff"))
			for k in 4:
				var bx := -0.04 + (k % 2) * 0.08
				var bz := -0.04 + (k / 2) * 0.08
				_b(p, bx, 0.17, bz, 0.035, 0.08, 0.035, Color("4e342e") if k % 2 == 0 else Color("2e7d32"))
				_b(p, bx, 0.23, bz, 0.018, 0.05, 0.018, Color("f1c40f"))
		"adega_vinho": # 1 x 1: grade de madeira com garrafas deitadas
			_b(p, 0, 0.7, -0.3, 0.9, 1.4, 0.06, c.darkened(0.2))
			for sx in [-1, 1]:
				_b(p, 0.44 * sx, 0.7, -0.05, 0.04, 1.4, 0.55, c)
			for k in 7:
				_b(p, 0, 0.1 + k * 0.2, -0.05, 0.88, 0.03, 0.55, c)
				for j in 4:
					var wine: Color = [Color("5c1a2b"), Color("2e4a1e"), Color("7a2e3a"), Color("c9a03b")][(k + j) % 4]
					_b(p, -0.3 + j * 0.2, 0.18 + k * 0.2, 0.08, 0.1, 0.1, 0.3, wine)
					_b(p, -0.3 + j * 0.2, 0.18 + k * 0.2, 0.24, 0.04, 0.04, 0.03, Color("d4b24a"))
		# ---------- RESTAURANTE ----------
		"mesa_restaurante": # 1 x 1 (tampo em 0,76): mesa de dois lugares com toalha
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.34 * sx, 0.36, 0.34 * sz, 0.05, 0.72, 0.05, dark)
			_b(p, 0, 0.74, 0, 0.84, 0.04, 0.84, c)
			for sx in [-1, 1]:
				_b(p, 0, 0.64, 0.43 * sx, 0.86, 0.22, 0.01, c)
				_b(p, 0.43 * sx, 0.64, 0, 0.01, 0.22, 0.86, c)
			_b(p, 0, 0.761, 0, 0.5, 0.004, 0.5, Color(accent_override if accent_override != "" else "c0392b"))
		"mesa_redonda": # 2 x 2 (tampo em 0,76): mesa redonda de 4 lugares com toalha até o chão
			_b(p, 0, 0.74, 0, 1.7, 0.04, 1.0, c)
			_b(p, 0, 0.74, 0, 1.0, 0.04, 1.7, c)
			_b(p, 0, 0.74, 0, 1.45, 0.04, 1.45, c)
			_b(p, 0, 0.38, 0, 1.6, 0.7, 0.9, c.darkened(0.04))
			_b(p, 0, 0.38, 0, 0.9, 0.7, 1.6, c.darkened(0.04))
			_b(p, 0, 0.38, 0, 1.35, 0.7, 1.35, c.darkened(0.04))
			_b(p, 0, 0.761, 0, 0.9, 0.004, 0.9, Color(accent_override if accent_override != "" else "f4e6c8"))
		"cadeira_bistro": # 1 x 1: cadeira de bistrô de ferro
			for sx in [-1, 1]:
				_b(p, 0.2 * sx, 0.22, 0.22, 0.035, 0.44, 0.035, dark)
				_b(p, 0.2 * sx, 0.45, -0.18, 0.035, 0.9, 0.035, dark)
			_b(p, 0, 0.46, 0.03, 0.5, 0.05, 0.42, c)
			_b(p, 0, 0.46, 0.03, 0.42, 0.05, 0.5, c)
			_b(p, 0, 0.78, -0.18, 0.44, 0.1, 0.035, dark)
			for x in [-0.1, 0.0, 0.1]:
				_b(p, x, 0.64, -0.18, 0.025, 0.28, 0.025, dark)
			_b(p, 0, 0.15, 0.02, 0.4, 0.025, 0.025, dark)
		"arranjo_mesa": # 0,25 x 0,25 (em cima de móveis): vela, florzinha e saleiro
			_b(p, -0.05, 0.03, 0, 0.05, 0.06, 0.05, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, -0.05, 0.04, 0, 0.03, 0.05, 0.03, Color("f4f1ea"))
			_b(p, -0.05, 0.075, 0, 0.008, 0.02, 0.008, Color("ffb347"))
			_b(p, 0.05, 0.05, 0.02, 0.04, 0.1, 0.04, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, 0.05, 0.12, 0.02, 0.006, 0.08, 0.006, Color("3f8f3a"))
			_b(p, 0.05, 0.17, 0.02, 0.04, 0.04, 0.04, c)
			_b(p, 0.0, 0.025, -0.07, 0.025, 0.05, 0.025, Color("f4f1ea"))
			_b(p, 0.04, 0.025, -0.07, 0.025, 0.05, 0.025, Color("2b2b2e"))
		"prato_comida": # 0,5 x 0,25 (em cima de móveis): prato feito, talheres e taça
			_b(p, 0, 0.01, 0, 0.22, 0.02, 0.18, Color("f4f6f8"))
			_b(p, 0, 0.01, 0, 0.18, 0.021, 0.22, Color("f4f6f8"))
			_b(p, -0.03, 0.03, 0.0, 0.08, 0.03, 0.06, Color("6d3b22"))
			_b(p, 0.05, 0.03, -0.03, 0.06, 0.02, 0.06, Color("7cb342"))
			_b(p, 0.05, 0.03, 0.04, 0.05, 0.03, 0.04, Color("f1c40f"))
			_b(p, -0.15, 0.006, 0, 0.015, 0.006, 0.16, metal)
			_b(p, 0.15, 0.006, 0, 0.015, 0.006, 0.16, metal)
			_b(p, 0.19, 0.06, -0.08, 0.012, 0.1, 0.012, Color(0.85, 0.93, 1.0, 0.6))
			_b(p, 0.19, 0.12, -0.08, 0.05, 0.05, 0.05, Color(0.55, 0.1, 0.18, 0.7))
		"pizza_servida": # 0,5 x 0,5 (em cima de móveis): tábua com pizza
			_b(p, 0, 0.01, 0, 0.42, 0.02, 0.42, Color("a8794a"))
			_b(p, 0, 0.026, 0, 0.36, 0.012, 0.26, Color("e8b45a"))
			_b(p, 0, 0.026, 0, 0.26, 0.012, 0.36, Color("e8b45a"))
			_b(p, 0, 0.03, 0, 0.3, 0.008, 0.3, Color("d84315"))
			for k in 7:
				var px := (_rnd(900 + k) - 0.5) * 0.24
				var pz := (_rnd(950 + k) - 0.5) * 0.24
				_b(p, px, 0.037, pz, 0.04, 0.008, 0.04, Color("f4f1ea") if k % 2 else Color("8e2b2b"))
		"quadro_cardapio": # 0,5 x 0,5: cavalete de calçada com o cardápio de giz
			_b(p, 0, 0.42, 0.06, 0.44, 0.8, 0.04, c)
			_b(p, 0, 0.44, 0.083, 0.36, 0.66, 0.005, Color("2d3b33"))
			for k in 6:
				_b(p, -0.04 + (k % 2) * 0.03, 0.66 - k * 0.09, 0.087, 0.2 + (k % 3) * 0.04, 0.02, 0.003, Color("f4f1ea"))
			_b(p, 0, 0.42, -0.16, 0.44, 0.8, 0.04, c)
			_b(p, 0, 0.82, -0.05, 0.44, 0.04, 0.2, c.darkened(0.2))
		"recepcao_restaurante": # 1 x 1: púlpito da recepção com livro de reservas e luminária
			_b(p, 0, 0.05, 0, 0.6, 0.1, 0.5, c.darkened(0.2))
			_b(p, 0, 0.5, 0, 0.5, 0.82, 0.4, c)
			_b(p, 0, 0.5, 0.201, 0.38, 0.6, 0.005, c.darkened(0.15))
			_b(p, 0, 0.93, 0.02, 0.6, 0.04, 0.48, c.darkened(0.25))
			_b(p, 0, 0.96, 0.03, 0.3, 0.02, 0.22, Color("7a2e3a"))
			_b(p, 0, 0.972, 0.03, 0.27, 0.004, 0.19, Color("f4f1ea"))
			_b(p, 0.22, 1.05, -0.12, 0.02, 0.16, 0.02, gold)
			_b(p, 0.22, 1.15, -0.08, 0.1, 0.06, 0.1, Color("f4e3b1"))
		"fogao_industrial": # 2 x 1 (tampo em 0,88): seis bocas, dois fornos e panelas
			_b(p, 0, 0.05, 0, 1.9, 0.1, 0.8, dark)
			_b(p, 0, 0.47, 0, 2, 0.74, 0.86, c)
			_b(p, 0, 0.86, 0, 2, 0.04, 0.86, Color("323236"))
			for k in 3:
				for j in 2:
					_b(p, -0.62 + k * 0.62, 0.885, -0.18 + j * 0.36, 0.3, 0.02, 0.3, Color("1c1c1e"))
					_b(p, -0.62 + k * 0.62, 0.895, -0.18 + j * 0.36, 0.12, 0.01, 0.12, Color("4a4a50"))
			for sx in [-1, 1]:
				_b(p, 0.48 * sx, 0.42, 0.432, 0.86, 0.5, 0.02, c.darkened(0.12))
				_b(p, 0.48 * sx, 0.7, 0.45, 0.6, 0.04, 0.04, metal)
			for k in 6:
				_b(p, -0.75 + k * 0.3, 0.8, 0.44, 0.06, 0.06, 0.03, Color("1c1c1e"))
			_b(p, 0, 1.0, -0.41, 2, 0.24, 0.04, c)
			_b(p, -0.62, 0.99, 0.18, 0.26, 0.2, 0.26, metal)                           # panelão
			_b(p, 0.62, 0.92, -0.18, 0.26, 0.04, 0.26, Color("2b2b2e"))                # frigideira
			_b(p, 0.62, 0.92, 0.05, 0.04, 0.03, 0.22, Color("2b2b2e"))
		"bancada_inox": # 2 x 1 (tampo em 0,86): bancada de preparo com prateleira embaixo
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.92 * sx, 0.42, 0.38 * sz, 0.05, 0.84, 0.05, metal)
			_b(p, 0, 0.84, 0, 2, 0.04, 0.86, c)
			_b(p, 0, 0.88, -0.42, 2, 0.08, 0.02, c)
			_b(p, 0, 0.18, 0, 1.86, 0.03, 0.78, c)
			_b(p, -0.5, 0.28, 0, 0.3, 0.18, 0.3, metal.darkened(0.1))
			_b(p, 0.3, 0.24, 0.05, 0.5, 0.1, 0.35, Color("f4f6f8"))
			_b(p, 0.4, 0.87, 0.1, 0.4, 0.02, 0.28, Color("f4f1ea"))                    # tábua
		"coifa_inox": # 2 x 0,5 na parede: coifa em degraus com o duto subindo
			_b(p, 0, 0.08, 0.0, 1.95, 0.16, 0.48, c)
			_b(p, 0, 0.22, -0.06, 1.4, 0.14, 0.36, c)
			_b(p, 0, 0.34, -0.1, 0.8, 0.12, 0.26, c)
			_b(p, 0, 0.6, -0.12, 0.4, 0.42, 0.22, c.darkened(0.08))
			_b(p, 0, 0.0, 0.0, 1.8, 0.01, 0.42, Color("3a3d44"))
		"vitrine_doces": # 2 x 1: vitrine refrigerada com bolos e tortas
			_b(p, 0, 0.35, 0, 2, 0.7, 0.8, c)
			_b(p, 0, 0.35, 0.401, 1.9, 0.5, 0.01, c.darkened(0.15))
			_b(p, 0, 0.72, 0, 2, 0.04, 0.8, metal)
			_b(p, 0, 1.0, 0.05, 1.96, 0.52, 0.7, Color(0.85, 0.93, 1.0, 0.3))
			_b(p, 0, 1.27, 0, 2, 0.04, 0.8, metal)
			_b(p, 0, 0.98, 0, 1.9, 0.015, 0.6, Color(0.85, 0.93, 1.0, 0.45))
			var cakes := [Color("f8bbd0"), Color("6d3b22"), Color("fff3c4"), Color("e57373"), Color("c5e1a5")]
			for k in 5:
				_b(p, -0.76 + k * 0.38, 0.8, 0.05, 0.22, 0.12, 0.22, cakes[k])
				_b(p, -0.76 + k * 0.38, 0.87, 0.05, 0.2, 0.02, 0.2, Color("f4f1ea"))
				_b(p, -0.76 + k * 0.38, 1.04, 0.0, 0.2, 0.08, 0.16, cakes[(k + 2) % 5])
				_b(p, -0.76 + k * 0.38, 1.09, 0.0, 0.03, 0.03, 0.03, Color("c62828"))
		# ---------- ESCOLA ----------
		"carteira_escolar": # 1 x 1: mesinha com a cadeira presa (aluno senta olhando para +z)
			var frame2 := Color("4f5560")
			for sx in [-1, 1]:
				_b(p, 0.26 * sx, 0.3, 0.18, 0.03, 0.6, 0.03, frame2)
				_b(p, 0.22 * sx, 0.2, -0.22, 0.03, 0.4, 0.03, frame2)
				_b(p, 0.24 * sx, 0.02, 0.0, 0.03, 0.03, 0.8, frame2)
			_b(p, 0, 0.61, 0.17, 0.64, 0.035, 0.42, c)
			_b(p, 0, 0.5, 0.17, 0.56, 0.02, 0.34, frame2)                             # porta-livros
			_b(p, 0.08, 0.53, 0.17, 0.3, 0.04, 0.24, Color("4a6fa5"))
			_b(p, 0, 0.39, -0.22, 0.44, 0.03, 0.36, c)
			_b(p, 0, 0.6, -0.4, 0.44, 0.22, 0.03, c)
			_b(p, 0, 0.5, -0.39, 0.03, 0.2, 0.03, frame2)
			_b(p, -0.15, 0.64, 0.2, 0.18, 0.02, 0.24, Color("f4f1ea"))                 # caderno
			_b(p, 0.12, 0.64, 0.24, 0.12, 0.008, 0.012, Color("f1c40f"))               # lápis
		"mesa_infantil": # 2 x 2: mesa redonda baixinha com quatro cadeirinhas coloridas
			_b(p, 0, 0.42, 0, 1.0, 0.04, 0.6, c)
			_b(p, 0, 0.42, 0, 0.6, 0.04, 1.0, c)
			_b(p, 0, 0.42, 0, 0.86, 0.04, 0.86, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.28 * sx, 0.2, 0.28 * sz, 0.05, 0.4, 0.05, c.darkened(0.2))
			var kid := [Color("e53935"), Color("1e88e5"), Color("fdd835"), Color("43a047")]
			var spots := [[0, 0.72, 0.0], [0, -0.72, PI], [0.72, 0, PI / 2], [-0.72, 0, -PI / 2]]
			for k in 4:
				var sp: Array = spots[k]
				var dirv := Vector2(sin(sp[2]), cos(sp[2]))
				var cx: float = sp[0]
				var cz: float = sp[1]
				_b(p, cx, 0.25, cz, 0.3, 0.04, 0.3, kid[k])
				for sx in [-1, 1]:
					for sz in [-1, 1]:
						_b(p, cx + 0.12 * sx, 0.12, cz + 0.12 * sz, 0.03, 0.24, 0.03, kid[k].darkened(0.2))
				_b(p, cx + dirv.x * 0.14, 0.4, cz + dirv.y * 0.14, 0.3 if dirv.x == 0 else 0.03, 0.26, 0.03 if dirv.x == 0 else 0.3, kid[k])
			for k in 3: # lápis de cor e folha
				_b(p, -0.1 + k * 0.06, 0.445, 0.1, 0.012, 0.012, 0.12, kid[k])
			_b(p, 0.15, 0.442, -0.1, 0.24, 0.004, 0.18, Color("f4f1ea"))
		"mesa_professor": # 2 x 1 (tampo em 0,75): mesa com gaveteiro, maçã e livros
			_b(p, 0, 0.72, 0, 2, 0.06, 0.9, c)
			_b(p, -0.93, 0.345, 0, 0.06, 0.69, 0.84, c.darkened(0.2))
			_b(p, 0.62, 0.345, 0, 0.6, 0.69, 0.84, c.darkened(0.08))
			for y in [0.13, 0.35, 0.57]:
				_b(p, 0.62, y, 0.425, 0.52, 0.19, 0.02, c.darkened(0.2))
				_b(p, 0.62, y, 0.44, 0.14, 0.03, 0.02, metal)
			_b(p, -0.2, 0.45, -0.4, 1.4, 0.4, 0.03, c.darkened(0.2))
			_b(p, 0.6, 0.79, 0.1, 0.09, 0.08, 0.09, Color("c62828"))                   # maçã
			_b(p, 0.6, 0.845, 0.1, 0.012, 0.03, 0.012, Color("5c3b26"))
			for k in 3:
				_b(p, -0.6, 0.775 + k * 0.045, -0.15, 0.36 - k * 0.04, 0.04, 0.26, [Color("4a6fa5"), Color("b94a48"), Color("5b8a5b")][k])
			_b(p, 0.2, 0.8, -0.2, 0.08, 0.1, 0.08, Color("f1c40f"))                    # porta-lápis
		"lousa": # 3 x 0,25 na parede: quadro verde de giz com bandeja
			_b(p, 0, 0.5, -0.1, 2.9, 1.0, 0.04, Color("8a5a2b"))
			_b(p, 0, 0.5, -0.078, 2.76, 0.88, 0.005, c)
			for k in 4:
				_b(p, -0.8 + (k % 2) * 0.2, 0.82 - k * 0.14, -0.074, 0.9 - k * 0.1, 0.03, 0.003, Color("f4f1ea"))
			_b(p, 0.6, 0.55, -0.074, 0.5, 0.03, 0.003, Color("fff59d"))
			_b(p, 0.6, 0.4, -0.074, 0.3, 0.03, 0.003, Color("f4f1ea"))
			_b(p, 0, 0.01, -0.05, 2.8, 0.03, 0.08, Color("8a5a2b"))
			_b(p, 0.4, 0.04, -0.05, 0.18, 0.04, 0.06, Color("3a3d44"))                 # apagador
			_b(p, -0.3, 0.035, -0.05, 0.08, 0.015, 0.015, Color("f4f1ea"))
		"quadro_branco": # 2 x 0,25 na parede: quadro branco com rabiscos de caneta
			_b(p, 0, 0.45, -0.1, 1.9, 0.9, 0.04, Color("b8c0c8"))
			_b(p, 0, 0.45, -0.078, 1.82, 0.82, 0.005, Color("fbfbfb"))
			var mk := [Color("1e88e5"), Color("e53935"), Color("2b2b2e"), Color("43a047")]
			for k in 5:
				_b(p, -0.5 + (k % 2) * 0.15, 0.75 - k * 0.12, -0.074, 0.6 - k * 0.06, 0.025, 0.003, mk[k % 4])
			_b(p, 0.55, 0.5, -0.074, 0.3, 0.3, 0.003, Color("e3f2fd"))
			_b(p, 0.55, 0.5, -0.073, 0.22, 0.025, 0.003, mk[1])
			_b(p, 0, 0.0, -0.06, 1.7, 0.025, 0.06, Color("b8c0c8"))
			for k in 3:
				_b(p, 0.3 + k * 0.1, 0.02, -0.06, 0.08, 0.02, 0.02, mk[k])
		"mapa_mundi": # 1,5 x 0,25 na parede
			_b(p, 0, 0.4, -0.1, 1.45, 0.8, 0.03, Color("8a5a2b"))
			_b(p, 0, 0.4, -0.083, 1.38, 0.72, 0.005, Color("6fb2e6"))
			for ct in [[-0.45, 0.55, 0.3, 0.22], [-0.38, 0.28, 0.18, 0.28], [0.0, 0.52, 0.22, 0.2], [0.05, 0.3, 0.18, 0.24], [0.4, 0.5, 0.42, 0.22], [0.5, 0.22, 0.16, 0.12]]:
				_b(p, ct[0], ct[1], -0.079, ct[2], ct[3], 0.004, Color("8bc34a") if ct[1] > 0.4 else Color("f4d03f"))
		"mural_cortica": # 1 x 0,25 na parede: com bilhetes presos
			_b(p, 0, 0.3, -0.1, 0.95, 0.6, 0.03, Color("8a5a2b"))
			_b(p, 0, 0.3, -0.083, 0.86, 0.52, 0.005, Color("c9a06a"))
			var notes := [Color("fff59d"), Color("f8bbd0"), Color("b3e5fc"), Color("f4f1ea"), Color("c5e1a5")]
			for k in 6:
				var nx := -0.3 + (k % 3) * 0.3 + (_rnd(k + 40) - 0.5) * 0.06
				var ny := 0.4 - (k / 3) * 0.22
				_b(p, nx, ny, -0.079, 0.16, 0.14, 0.004, notes[k % 5])
				_b(p, nx, ny + 0.055, -0.076, 0.02, 0.02, 0.006, Color("e53935"))
		"cartaz_alfabeto": # 2 x 0,25 na parede: letrinhas coloridas
			var lc := [Color("e53935"), Color("fb8c00"), Color("fdd835"), Color("43a047"), Color("1e88e5"), Color("8e24aa")]
			for k in 8:
				_b(p, -0.84 + k * 0.24, 0.12, -0.1, 0.2, 0.22, 0.03, lc[k % 6])
				_b(p, -0.84 + k * 0.24, 0.12, -0.084, 0.08, 0.12, 0.004, Color("f4f1ea"))
		"armario_escolar": # 2 x 1: quatro armários (lockers) com respiros e números
			_b(p, 0, 0.73, -0.05, 2, 1.46, 0.7, c.darkened(0.1))
			for k in 4:
				var lxx := -0.75 + k * 0.5
				_b(p, lxx, 0.75, 0.305, 0.46, 1.36, 0.02, c)
				for v in 3:
					_b(p, lxx, 1.3 - v * 0.06, 0.318, 0.3, 0.02, 0.005, c.darkened(0.3))
				_b(p, lxx + 0.15, 0.75, 0.32, 0.04, 0.12, 0.02, metal)
				_b(p, lxx, 1.1, 0.318, 0.1, 0.06, 0.005, Color("f4f1ea"))
		"globo": # 0,25 x 0,25 (em cima de móveis): globo terrestre
			_b(p, 0, 0.015, 0, 0.12, 0.03, 0.12, Color("8a5a2b"))
			_b(p, 0, 0.08, 0, 0.02, 0.1, 0.02, Color("d4b24a"))
			_b(p, 0, 0.2, 0, 0.18, 0.13, 0.13, Color("4f8fd0"))
			_b(p, 0, 0.2, 0, 0.13, 0.18, 0.13, Color("4f8fd0"))
			_b(p, 0, 0.2, 0, 0.13, 0.13, 0.18, Color("4f8fd0"))
			_b(p, 0.05, 0.24, 0.07, 0.07, 0.06, 0.03, Color("7cb342"))
			_b(p, -0.07, 0.18, -0.03, 0.03, 0.08, 0.07, Color("7cb342"))
			_b(p, 0.0, 0.15, 0.08, 0.05, 0.05, 0.02, Color("f4d03f"))
		"microscopio": # 0,25 x 0,25 (em cima de móveis)
			_b(p, 0, 0.015, 0.01, 0.14, 0.03, 0.16, Color("f4f6f8"))
			_b(p, 0, 0.12, -0.05, 0.04, 0.2, 0.05, Color("f4f6f8"))
			_b(p, 0, 0.09, 0.02, 0.1, 0.012, 0.1, Color("2b2b2e"))
			_b(p, 0, 0.2, 0.0, 0.04, 0.12, 0.04, Color("2b2b2e"))
			_b(p, 0, 0.27, -0.02, 0.03, 0.06, 0.03, Color("2b2b2e"))
			_b(p, 0, 0.14, 0.02, 0.025, 0.04, 0.025, metal)
		"mochila": # 0,5 x 0,25: mochila escolar
			_s(p, 0, 0.18, 0, 0.3, 0.36, 0.16, c, 0.03)
			_b(p, 0, 0.13, 0.085, 0.22, 0.16, 0.02, c.darkened(0.15))
			_b(p, 0, 0.38, 0, 0.12, 0.04, 0.04, c.darkened(0.3))
			_b(p, 0, 0.3, 0.081, 0.24, 0.015, 0.005, Color("fdd835"))
		"bebedouro": # 0,5 x 0,5: bebedouro de inox
			_b(p, 0, 0.4, -0.05, 0.36, 0.8, 0.3, metal)
			_b(p, 0, 0.84, 0.0, 0.42, 0.08, 0.4, metal.lightened(0.1))
			_b(p, 0, 0.885, 0.02, 0.32, 0.01, 0.3, metal.darkened(0.2))
			_b(p, 0.08, 0.92, 0.02, 0.03, 0.05, 0.03, metal.darkened(0.3))
			_b(p, 0, 0.6, 0.101, 0.1, 0.06, 0.02, Color("1e88e5"))
		"estante_infantil": # 2 x 1 (tampo em 0,62): estante baixa com cestos e livros
			_b(p, 0, 0.31, -0.25, 2, 0.62, 0.04, c.darkened(0.15))
			for sx in [-1, 0, 1]:
				_b(p, 0.98 * sx, 0.31, 0, 0.04, 0.62, 0.5, c)
			for y in [0.02, 0.31, 0.6]:
				_b(p, 0, y, 0, 2, 0.04, 0.5, c)
			var bins := [Color("e53935"), Color("1e88e5"), Color("fdd835"), Color("43a047")]
			for k in 4:
				_b(p, -0.72 + k * 0.48, 0.15, 0.04, 0.38, 0.22, 0.38, bins[k])
			for k in 14: # livrinhos
				var bh := 0.16 + _rnd(120 + k) * 0.08
				_b(p, -0.85 + k * 0.125, 0.33 + bh / 2.0, 0.0, 0.09, bh, 0.3, bins[k % 4].lightened(0.2 * (k % 2)))
		# ---------- ESCRITÓRIO ----------
		"mesa_escritorio": # 2 x 1 (tampo em 0,75): pés de metal, gaveteiro e calha de cabos
			_b(p, 0, 0.73, 0, 2, 0.04, 0.85, c)
			for sx in [-1, 1]:
				_b(p, 0.92 * sx, 0.36, 0, 0.05, 0.72, 0.75, dark)
			_b(p, 0, 0.6, -0.38, 1.8, 0.2, 0.03, dark)
			_b(p, 0.55, 0.3, 0.05, 0.42, 0.56, 0.6, Color("d6d9dd"))
			for y in [0.15, 0.32, 0.48]:
				_b(p, 0.55, y, 0.355, 0.38, 0.14, 0.01, Color("c3c7cc"))
				_b(p, 0.55, y + 0.04, 0.362, 0.12, 0.02, 0.01, dark)
		"mesa_escritorio_l": # 2 x 2 (tampo em 0,75): mesa em L
			_b(p, 0, 0.73, -0.55, 2, 0.04, 0.85, c)
			_b(p, -0.58, 0.73, 0.43, 0.8, 0.04, 1.1, c)
			for lp in [[0.92, -0.9], [0.92, -0.2], [-0.92, -0.9], [-0.92, 0.92], [-0.24, 0.92]]:
				_b(p, lp[0], 0.36, lp[1], 0.05, 0.72, 0.05, dark)
			_b(p, 0.1, 0.55, -0.95, 1.6, 0.3, 0.03, dark)
			_b(p, -0.58, 0.3, 0.5, 0.42, 0.56, 0.5, Color("d6d9dd"))
		"cadeira_escritorio": # 1 x 1: cadeira giratória com rodinhas, encosto de tela e braços
			for k in 5:
				var a := k * TAU / 5.0
				_b(p, sin(a) * 0.16, 0.05, cos(a) * 0.16, 0.06 if absf(sin(a)) < 0.5 else 0.3, 0.04, 0.3 if absf(sin(a)) < 0.5 else 0.06, dark)
				_b(p, sin(a) * 0.3, 0.025, cos(a) * 0.3, 0.05, 0.05, 0.05, Color("1c1c1e"))
			_b(p, 0, 0.25, 0, 0.06, 0.36, 0.06, metal)
			_s(p, 0, 0.46, 0.02, 0.5, 0.08, 0.48, c, 0.02)
			_b(p, 0, 0.62, -0.22, 0.05, 0.25, 0.04, dark)
			_s(p, 0, 0.82, -0.25, 0.46, 0.5, 0.05, c.darkened(0.15), 0.02)
			for sx in [-1, 1]:
				_b(p, 0.26 * sx, 0.58, 0.0, 0.04, 0.2, 0.04, dark)
				_b(p, 0.26 * sx, 0.68, 0.02, 0.06, 0.03, 0.26, dark)
		"mesa_reuniao": # 4 x 2 (tampo em 0,75): mesa comprida de pontas arredondadas
			_b(p, 0, 0.73, 0, 3.6, 0.04, 1.5, c)
			_b(p, 0, 0.73, 0, 3.9, 0.04, 1.0, c)
			_b(p, 0, 0.73, 0, 3.8, 0.04, 1.3, c)
			for sx in [-1, 1]:
				_b(p, 1.1 * sx, 0.36, 0, 0.12, 0.72, 0.5, dark)
				_b(p, 1.1 * sx, 0.02, 0, 0.5, 0.04, 0.9, dark)
			_b(p, 0, 0.755, 0, 0.3, 0.01, 0.12, metal)                              # tomadas no meio
			_b(p, 0.8, 0.77, 0.1, 0.22, 0.03, 0.16, Color("f4f1ea"))                   # papéis
			_b(p, -0.9, 0.79, -0.2, 0.08, 0.1, 0.08, Color("f4f1ea"))                  # caneca
		"arquivo": # 1 x 1 (tampo em 1,0): arquivo de aço de quatro gavetas
			_b(p, 0, 0.49, -0.05, 0.6, 0.98, 0.7, c)
			_b(p, 0, 0.99, -0.05, 0.62, 0.02, 0.72, c.darkened(0.1))
			for k in 4:
				var y := 0.13 + k * 0.24
				_b(p, 0, y, 0.305, 0.54, 0.21, 0.02, c.lightened(0.05))
				_b(p, 0, y + 0.03, 0.32, 0.18, 0.025, 0.02, metal.darkened(0.2))
				_b(p, 0, y - 0.04, 0.318, 0.12, 0.05, 0.005, Color("f4f1ea"))
		"impressora": # 1 x 1: multifuncional de escritório com gavetas de papel
			_b(p, 0, 0.3, 0, 0.78, 0.6, 0.66, c)
			for y in [0.12, 0.3]:
				_b(p, 0, y, 0.335, 0.7, 0.14, 0.02, c.darkened(0.1))
				_b(p, 0, y + 0.03, 0.35, 0.3, 0.02, 0.01, dark)
			_b(p, 0, 0.68, -0.03, 0.78, 0.16, 0.6, c.lightened(0.05))
			_b(p, 0, 0.8, -0.05, 0.72, 0.06, 0.56, dark)
			_b(p, 0.22, 0.73, 0.28, 0.26, 0.1, 0.06, dark)
			_b(p, 0.22, 0.75, 0.315, 0.16, 0.05, 0.005, Color("6fd0ff"))
			_b(p, -0.15, 0.53, 0.3, 0.32, 0.02, 0.1, Color("f4f1ea"))
		"bebedouro_galao": # 0,5 x 0,5: bebedouro com galão azul
			_b(p, 0, 0.42, 0, 0.32, 0.84, 0.32, c)
			_b(p, 0, 0.6, 0.161, 0.2, 0.18, 0.005, c.darkened(0.15))
			_b(p, -0.05, 0.62, 0.17, 0.04, 0.04, 0.03, Color("1e88e5"))
			_b(p, 0.05, 0.62, 0.17, 0.04, 0.04, 0.03, Color("e53935"))
			_b(p, 0, 0.5, 0.15, 0.2, 0.02, 0.06, dark)
			_b(p, 0, 1.05, 0, 0.26, 0.38, 0.26, Color(0.45, 0.72, 0.95, 0.65))
			_b(p, 0, 1.05, 0, 0.2, 0.38, 0.3, Color(0.45, 0.72, 0.95, 0.65))
			_b(p, 0, 0.86, 0, 0.1, 0.04, 0.1, Color("1e88e5"))
			_b(p, 0.2, 0.7, 0.0, 0.06, 0.2, 0.06, Color("f4f1ea"))                    # copinhos
		"estacao_trabalho": # 2 x 2: baia com divisórias, mesa em L, monitor e bilhetes
			var part2 := Color(accent_override if accent_override != "" else "7d8ea0")
			_b(p, 0, 0.62, -0.97, 2, 1.24, 0.05, part2)
			_b(p, -0.97, 0.62, 0.0, 0.05, 1.24, 1.9, part2)
			_b(p, 0, 1.25, -0.97, 2.02, 0.03, 0.07, metal)
			_b(p, -0.97, 1.25, 0.0, 0.07, 0.03, 1.92, metal)
			_b(p, 0.05, 0.73, -0.6, 1.8, 0.04, 0.7, c)
			_b(p, -0.6, 0.73, 0.35, 0.7, 0.04, 1.2, c)
			for lp in [[0.9, -0.3], [-0.3, 0.9]]:
				_b(p, lp[0], 0.36, lp[1], 0.05, 0.72, 0.05, dark)
			_b(p, 0.2, 0.765, -0.75, 0.2, 0.03, 0.14, dark)
			_b(p, 0.2, 0.83, -0.78, 0.04, 0.1, 0.03, dark)
			_b(p, 0.2, 1.0, -0.78, 0.6, 0.34, 0.03, Color("1c1f26"))
			_b(p, 0.2, 1.0, -0.763, 0.54, 0.28, 0.004, screen_hi)
			_b(p, 0.2, 0.76, -0.45, 0.44, 0.02, 0.14, Color("d6d9dd"))
			for k in 4:
				_b(p, -0.6 + k * 0.18, 1.0 - (k % 2) * 0.15, -0.94, 0.14, 0.12, 0.005, [Color("fff59d"), Color("f8bbd0"), Color("b3e5fc"), Color("c5e1a5")][k])
			_b(p, -0.55, 0.81, 0.6, 0.08, 0.12, 0.08, Color("4f9a58"))                 # plantinha
		"armario_pastas": # 2 x 1: estante alta com pastas coloridas
			_b(p, 0, 0.73, -0.42, 2, 1.46, 0.05, c.darkened(0.15))
			for sx in [-1, 1]:
				_b(p, 0.97 * sx, 0.73, 0, 0.06, 1.46, 0.85, c)
			for y in [0.03, 0.38, 0.73, 1.08, 1.44]:
				_b(p, 0, y, 0, 1.9, 0.04, 0.85, c)
			var binder := [Color("1e88e5"), Color("e53935"), Color("43a047"), Color("fdd835"), Color("2b2b2e"), Color("8e24aa")]
			for r in 4:
				for k in 9:
					_b(p, -0.82 + k * 0.2, 0.2 + r * 0.35, 0.05, 0.12, 0.28, 0.5, binder[(k + r) % 6])
					_b(p, -0.82 + k * 0.2, 0.22 + r * 0.35, 0.302, 0.08, 0.08, 0.005, Color("f4f1ea"))
		"telefone": # 0,25 x 0,25 (em cima de móveis)
			_b(p, 0, 0.025, 0.01, 0.16, 0.05, 0.18, c)
			_b(p, 0, 0.065, -0.03, 0.16, 0.03, 0.05, c)
			for k in 3:
				for j in 3:
					_b(p, -0.035 + k * 0.035, 0.052, 0.06 - j * 0.03, 0.025, 0.006, 0.02, Color("d6d9dd"))
			_b(p, 0, 0.065, 0.06, 0.1, 0.012, 0.02, Color("6fd0ff"))
		"luminaria_mesa": # 0,25 x 0,25 (em cima de móveis): luminária de braço (a peça 2 acende)
			_b(p, 0, 0.012, 0, 0.12, 0.024, 0.12, c)
			_b(p, 0, 0.14, -0.02, 0.02, 0.24, 0.02, c)
			_b(p, 0, 0.27, 0.04, 0.08, 0.04, 0.1, Color("fff3c4"))
			_b(p, 0, 0.29, 0.04, 0.1, 0.04, 0.12, c)
			_b(p, 0, 0.26, 0.0, 0.02, 0.02, 0.1, c)
		"porta_documentos": # 0,5 x 0,25 (em cima de móveis): bandejas empilhadas com papéis
			for k in 3:
				_b(p, 0, 0.02 + k * 0.06, 0, 0.34, 0.012, 0.22, c)
				_b(p, 0, 0.035 + k * 0.06, 0, 0.3, 0.012 + k * 0.004, 0.2, Color("f4f1ea"))
			for sx in [-1, 1]:
				_b(p, 0.17 * sx, 0.08, 0, 0.012, 0.16, 0.22, c)
		"fragmentadora": # 0,5 x 0,25: fragmentadora de papel
			_b(p, 0, 0.22, 0, 0.36, 0.44, 0.2, c)
			_b(p, 0, 0.46, 0, 0.38, 0.06, 0.22, Color("2b2b2e"))
			_b(p, 0, 0.495, 0, 0.26, 0.01, 0.02, Color("1c1c1e"))
			_b(p, 0, 0.2, 0.101, 0.26, 0.24, 0.005, Color(0.85, 0.93, 1.0, 0.5))
			_b(p, 0, 0.12, 0.09, 0.24, 0.1, 0.01, Color("f4f1ea"))
		"coluna": # 1/4 x 1/4, da altura de uma parede média (o 3D estica até a parede)
			_b(p, 0, 0.05, 0, 0.24, 0.1, 0.24, c.darkened(0.12))
			_b(p, 0, 0.8, 0, 0.19, 1.5, 0.19, c)
			_b(p, 0, 1.56, 0, 0.24, 0.08, 0.24, c.darkened(0.12))
		"coluna_redonda": # cilindro de mentira: caixa chanfrada (octógono visto de cima)
			_s(p, 0, 0.05, 0, 0.25, 0.1, 0.25, c.darkened(0.12), 0.05)
			_s(p, 0, 0.8, 0, 0.2, 1.5, 0.2, c, 0.06)
			_s(p, 0, 1.56, 0, 0.25, 0.08, 0.25, c.darkened(0.12), 0.05)
		"coluna_classica": # 1/2 x 1/2: base em degraus, fuste com caneluras e capitel
			_b(p, 0, 0.04, 0, 0.48, 0.08, 0.48, c.darkened(0.1))
			_b(p, 0, 0.12, 0, 0.4, 0.08, 0.4, c.darkened(0.05))
			_s(p, 0, 0.83, 0, 0.3, 1.34, 0.3, c, 0.07)
			for k in 4: # caneluras (sulcos verticais)
				var a := k * PI / 2.0
				_b(p, sin(a) * 0.152, 0.83, cos(a) * 0.152, 0.03 if k % 2 == 0 else 0.004, 1.2, 0.004 if k % 2 == 0 else 0.03, c.darkened(0.18))
			_b(p, 0, 1.52, 0, 0.4, 0.06, 0.4, c.darkened(0.05))
			_b(p, 0, 1.57, 0, 0.48, 0.06, 0.48, c.darkened(0.1))
		"coluna_madeira": # pilar de madeira com mão-francesa em cima
			_b(p, 0, 0.04, 0, 0.24, 0.08, 0.24, Color("6b6f75"))
			_b(p, 0, 0.8, 0, 0.17, 1.5, 0.17, c)
			_b(p, 0, 1.56, 0, 0.22, 0.08, 0.22, c.darkened(0.2))
		"escada_l": # 2 x 2: sobe pela coluna da esquerda, patamar no fundo, vira para a direita
			var H := BuildData.LEVEL_H
			_flight(p, Vector2(-0.5, 1.0), Vector2(-0.5, 0.0), 0.92, 0.0, H * 0.45, 5, c)
			_b(p, -0.5, H * 0.5 / 2.0, -0.5, 0.96, H * 0.5, 0.96, c.darkened(0.05))     # patamar
			_b(p, -0.5, H * 0.5 + 0.012, -0.5, 0.97, 0.025, 0.97, c.darkened(0.18))
			_flight(p, Vector2(0.0, -0.5), Vector2(1.0, -0.5), 0.92, H * 0.5, H, 5, c)
		"escada_u": # 2 x 3: sobe pela esquerda até o patamar do fundo e volta pela direita
			var H := BuildData.LEVEL_H
			_flight(p, Vector2(-0.5, 1.5), Vector2(-0.5, -0.5), 0.92, 0.0, H * 0.47, 6, c)
			_b(p, 0, H * 0.5 / 2.0, -1.0, 1.96, H * 0.5, 0.96, c.darkened(0.05))         # patamar
			_b(p, 0, H * 0.5 + 0.012, -1.0, 1.97, 0.025, 0.97, c.darkened(0.18))
			_flight(p, Vector2(0.5, -0.5), Vector2(0.5, 1.5), 0.92, H * 0.5, H, 6, c)
		"escada_larga": # 2 x 3: reta e larga
			_flight(p, Vector2(0, 1.5), Vector2(0, -1.5), 1.9, 0.0, BuildData.LEVEL_H, 10, c)
		"escada_moderna": # 1 x 3: degraus flutuando presos numa viga lateral, sem corrimão
			var H := BuildData.LEVEL_H
			var n := 10
			for k in n:
				var hk := (k + 1) * H / n
				var zk := 1.5 - 3.0 * (k + 0.5) / n
				_b(p, 0.05, hk - 0.03, zk, 0.8, 0.06, 3.0 / n - 0.03, c)
			for k in 6: # viga em degraus (do lado esquerdo)
				var t0 := float(k) / 6.0
				_b(p, -0.42, H * (t0 + 1.0 / 12.0), 1.5 - 3.0 * (t0 + 1.0 / 12.0), 0.08, H / 6.0 + 0.1, 0.55, Color("2b2b2e"))
		"escada_caracol": # 2 x 2: degraus em volta de um mastro, subindo em espiral
			var H := BuildData.LEVEL_H
			var n := 12
			_b(p, 0, H / 2.0 + 0.3, 0, 0.12, H + 0.6, 0.12, Color("4f5560"))           # mastro
			for k in n:
				var a := TAU * k / n
				var hk := (k + 1) * H / n
				var r := 0.5
				_b(p, sin(a) * r, hk - 0.03, cos(a) * r, 0.62, 0.06, 0.62, c if k % 2 == 0 else c.lightened(0.06))
				_b(p, sin(a) * 0.92, hk + 0.45, cos(a) * 0.92, 0.035, 0.9, 0.035, Color("2b2b2e"))  # balaústre
				_b(p, sin(a) * 0.92, hk + 0.9, cos(a) * 0.92, 0.12, 0.035, 0.12, Color("2b2b2e"))   # corrimão
		"escada": # 1 x 3: sobe da frente (+z) para trás até a altura de um andar, com corrimão
			var n := 10
			var rail := Color("2b2b2e")
			for k in n:
				var hk := (k + 1) * BuildData.LEVEL_H / n
				var zk := 1.5 - 3.0 * (k + 0.5) / n
				_b(p, 0, hk / 2.0, zk, 0.9, hk, 3.0 / n, c if k % 2 == 0 else c.lightened(0.06))
				_b(p, 0, hk + 0.012, zk + 0.02, 0.92, 0.025, 3.0 / n, c.darkened(0.18))
				for sx in [-1, 1]:
					_b(p, 0.44 * sx, hk + 0.62, zk, 0.04, 0.04, 3.0 / n + 0.01, rail)
					if k % 3 == 0 or k == n - 1:
						_b(p, 0.44 * sx, hk + 0.31, zk, 0.035, 0.62, 0.035, rail)
		"lixeira":
			_b(p, 0, 0.15, 0, 0.2, 0.3, 0.2, c)
			_b(p, 0, 0.31, 0, 0.22, 0.02, 0.22, c.darkened(0.2))
			_b(p, 0, 0.33, -0.08, 0.06, 0.02, 0.04, c.darkened(0.3))
			_b(p, 0, 0.02, 0.11, 0.08, 0.02, 0.04, Color("2b2b2e"))
		# ---------- móveis novos (inspirados no The Sims) ----------
		"aquario": # 2 x 1: móvel, tanque de vidro com água, cascalho, plantas e peixinhos
			_b(p, 0, 0.3, 0, 1.8, 0.6, 0.6, c)
			_b(p, 0, 0.61, 0, 1.84, 0.03, 0.64, c.lightened(0.1))
			for sx in [-1, 1]:
				_b(p, 0.45 * sx, 0.3, 0.301, 0.84, 0.5, 0.01, c.darkened(0.15))
				_b(p, 0.06 * sx, 0.3, 0.31, 0.03, 0.12, 0.02, metal)
			_b(p, 0, 0.66, 0, 1.7, 0.06, 0.5, Color("d8c39a"))                 # cascalho
			_b(p, 0.5, 0.71, -0.1, 0.24, 0.06, 0.16, Color("8e9399"))          # pedra
			_b(p, -0.4, 0.71, 0.0, 0.3, 0.06, 0.16, Color("9b5b3c"))           # baú do tesouro
			_b(p, -0.4, 0.75, 0.0, 0.26, 0.03, 0.14, gold)
			for pl in [[-0.7, 0.3, -0.12], [-0.62, 0.22, -0.18], [0.7, 0.36, -0.1], [0.62, 0.26, 0.05], [0.15, 0.2, -0.18]]:
				_b(p, pl[0], 0.69 + pl[1] / 2.0, pl[2], 0.05, pl[1], 0.05, Color("3f9a4a"))
			for f in [[-0.2, 0.95, 0.05, "ff8a3d"], [0.3, 1.02, -0.05, "f4d03f"], [0.0, 0.84, 0.1, "4fc3f7"]]:
				_b(p, f[0], f[1], f[2], 0.12, 0.07, 0.04, Color(f[3]))
				_b(p, f[0] - 0.08, f[1], f[2], 0.04, 0.09, 0.03, Color(f[3]).darkened(0.2))
			_w(p, 0, 0.92, 0, 1.7, 0.54, 0.5, Color(0.3, 0.68, 0.9, 0.35), true) # água
			for sx in [-1, 1]:                                                  # cantoneiras
				for sz in [-1, 1]:
					_b(p, 0.88 * sx, 0.93, 0.27 * sz, 0.03, 0.6, 0.03, dark)
			_b(p, 0, 1.24, 0, 1.8, 0.05, 0.58, dark)                            # tampa com luz
			_b(p, 0, 1.215, 0, 1.6, 0.01, 0.4, Color("e8f8ff"))
		"mesa_xadrez": # 1 x 1: mesinha com tabuleiro e peças
			_b(p, 0, 0.03, 0, 0.42, 0.06, 0.42, c.darkened(0.3))
			_b(p, 0, 0.32, 0, 0.1, 0.54, 0.1, c.darkened(0.3))
			_b(p, 0, 0.61, 0, 0.76, 0.04, 0.76, c)
			_b(p, 0, 0.632, 0, 0.6, 0.004, 0.6, Color("6b4a2b"))
			for i in 8:
				for j in 8:
					if (i + j) % 2 == 0:
						_b(p, -0.245 + i * 0.07, 0.636, -0.245 + j * 0.07, 0.07, 0.004, 0.07, Color("efe4cf"))
			for i in 8:
				_b(p, -0.245 + i * 0.07, 0.66, 0.175, 0.03, 0.045, 0.03, Color("f6f4ee"))
				_b(p, -0.245 + i * 0.07, 0.66, -0.175, 0.03, 0.045, 0.03, Color("2b2b2e"))
			for k in [[-0.245, 0.07], [0.245, 0.07], [-0.035, 0.11], [0.035, 0.12]]:
				_b(p, k[0], 0.638 + k[1] / 2.0, 0.245, 0.045, k[1], 0.045, Color("f6f4ee"))
				_b(p, k[0], 0.638 + k[1] / 2.0, -0.245, 0.045, k[1], 0.045, Color("2b2b2e"))
		"relogio_pendulo": # 0,5 x 0,5: relógio de chão com pêndulo
			_b(p, 0, 0.08, 0, 0.44, 0.16, 0.36, c.darkened(0.15))
			_b(p, 0, 0.6, 0, 0.36, 0.88, 0.3, c)
			_b(p, 0, 0.6, 0.151, 0.22, 0.7, 0.005, Color("2a2015"))
			_b(p, 0, 0.74, 0.156, 0.015, 0.4, 0.005, gold)
			_b(p, 0, 0.5, 0.158, 0.09, 0.09, 0.008, gold)
			_b(p, 0, 1.2, 0, 0.42, 0.32, 0.34, c)
			_b(p, 0, 1.2, 0.171, 0.26, 0.26, 0.005, Color("f4f1ea"))
			_b(p, 0, 1.23, 0.175, 0.015, 0.08, 0.004, dark)
			_b(p, 0.03, 1.2, 0.175, 0.07, 0.015, 0.004, dark)
			_b(p, 0, 1.39, 0, 0.46, 0.06, 0.38, c.darkened(0.15))
			_b(p, 0, 1.45, 0, 0.1, 0.06, 0.1, gold)
		"som": # 1 x 0,5: aparelho de som com duas caixas
			for sx in [-1, 1]:
				_b(p, 0.36 * sx, 0.3, 0, 0.26, 0.6, 0.38, c)
				_b(p, 0.36 * sx, 0.2, 0.191, 0.18, 0.18, 0.005, dark)
				_b(p, 0.36 * sx, 0.2, 0.195, 0.07, 0.07, 0.005, metal)
				_b(p, 0.36 * sx, 0.46, 0.191, 0.08, 0.08, 0.005, dark)
			_b(p, 0, 0.12, 0, 0.42, 0.24, 0.36, dark)
			_b(p, 0, 0.31, 0, 0.4, 0.14, 0.34, Color("3a3d44"))
			_b(p, 0, 0.32, 0.171, 0.2, 0.05, 0.004, Color("6fd0ff"))
			_b(p, 0, 0.16, 0.181, 0.3, 0.02, 0.005, Color("55555c"))           # gaveta do CD
			_b(p, 0.14, 0.08, 0.185, 0.06, 0.06, 0.01, metal)
			_b(p, 0, 0.39, 0, 0.36, 0.02, 0.3, Color("1c1c1e"))                # toca-discos
			_b(p, -0.03, 0.405, 0, 0.22, 0.01, 0.22, Color("111113"))
			_b(p, -0.03, 0.41, 0, 0.06, 0.01, 0.06, Color("e53935"))
		"poltrona_reclinavel": # 1 x 1: com o apoio de pés aberto
			_b(p, 0, 0.18, -0.08, 0.86, 0.28, 0.7, c.darkened(0.12))
			_s(p, 0, 0.38, -0.02, 0.58, 0.14, 0.56, c.lightened(0.1), 0.03)
			_s(p, 0, 0.62, -0.36, 0.6, 0.6, 0.16, c, 0.04)
			_s(p, 0, 0.86, -0.3, 0.5, 0.16, 0.12, c.lightened(0.15), 0.03)
			for sx in [-1, 1]:
				_s(p, 0.36 * sx, 0.4, -0.08, 0.16, 0.5, 0.72, c.darkened(0.12), 0.04)
			_s(p, 0, 0.3, 0.38, 0.56, 0.1, 0.24, c.lightened(0.05), 0.03)
			_b(p, 0, 0.17, 0.33, 0.06, 0.2, 0.04, dark)
			_b(p, 0.45, 0.35, 0.05, 0.02, 0.1, 0.03, dark)
		"cabideiro": # 0,5 x 0,5: com casaco, cachecol e chapéu
			_b(p, 0, 0.03, 0, 0.36, 0.04, 0.06, c)
			_b(p, 0, 0.03, 0, 0.06, 0.04, 0.36, c)
			_b(p, 0, 0.7, 0, 0.05, 1.36, 0.05, c)
			_b(p, 0, 1.3, 0, 0.26, 0.03, 0.03, c)
			_b(p, 0, 1.3, 0, 0.03, 0.03, 0.26, c)
			_b(p, 0.1, 1.05, 0.02, 0.06, 0.44, 0.22, Color("4a6fa5"))
			_b(p, 0.12, 0.88, 0.02, 0.08, 0.12, 0.24, Color("4a6fa5").darkened(0.1))
			_b(p, -0.06, 1.12, 0, 0.04, 0.32, 0.1, Color("c0392b"))
			_b(p, 0, 1.37, 0, 0.26, 0.02, 0.26, Color("3a3d44"))
			_b(p, 0, 1.42, 0, 0.17, 0.09, 0.17, Color("3a3d44"))
		"cavalete": # 1 x 1: tela com uma paisagem pela metade
			for sx in [-1, 1]:
				_b(p, 0.25 * sx, 0.65, 0.05, 0.04, 1.3, 0.04, wood)
			_b(p, 0, 0.6, -0.25, 0.04, 1.2, 0.04, wood)
			_b(p, 0, 0.35, -0.1, 0.04, 0.03, 0.34, wood)
			_b(p, 0, 1.25, 0.05, 0.56, 0.04, 0.04, wood)
			_b(p, 0, 0.5, 0.09, 0.62, 0.03, 0.1, wood)
			_b(p, 0, 0.88, 0.05, 0.64, 0.7, 0.03, Color("f4f1ea"))
			_b(p, 0, 1.0, 0.068, 0.58, 0.36, 0.005, Color("8ec5e8"))
			_b(p, -0.08, 0.72, 0.068, 0.42, 0.26, 0.005, Color("7cb342"))
			_b(p, 0.16, 1.08, 0.072, 0.1, 0.1, 0.004, Color("f1c40f"))
			_b(p, -0.15, 0.525, 0.09, 0.16, 0.02, 0.09, Color("d8b48a"))       # paleta
			for k in 3:
				_b(p, -0.2 + k * 0.05, 0.537, 0.09, 0.03, 0.006, 0.03, [Color("e53935"), Color("1e88e5"), Color("fdd835")][k])
			_b(p, 0.15, 0.52, 0.09, 0.2, 0.015, 0.015, Color("6b4a2b"))         # pincel
		"telescopio": # 1 x 1: tripé e tubo inclinado em degraus
			for lg in [[0, -0.22], [0.2, 0.12], [-0.2, 0.12]]:
				_b(p, lg[0], 0.2, lg[1], 0.05, 0.4, 0.05, dark)
				_b(p, lg[0] * 0.5, 0.55, lg[1] * 0.5, 0.05, 0.4, 0.05, dark)
			_b(p, 0, 0.78, 0, 0.14, 0.08, 0.14, dark)
			_b(p, -0.24, 0.88, 0, 0.3, 0.16, 0.16, c)                          # tubo subindo para a direita
			_b(p, 0.02, 0.98, 0, 0.3, 0.19, 0.19, c)
			_b(p, 0.28, 1.08, 0, 0.3, 0.22, 0.22, c)
			_b(p, 0.44, 1.08, 0, 0.04, 0.25, 0.25, dark)
			_b(p, 0.462, 1.08, 0, 0.005, 0.16, 0.16, Color("8fd3ff"))
			_b(p, -0.42, 0.84, 0, 0.07, 0.07, 0.07, dark)
			_b(p, 0.04, 1.1, 0.13, 0.24, 0.05, 0.05, dark)
			_b(p, 0.02, 0.98, 0, 0.08, 0.21, 0.21, gold)
		"lava_loucas": # 1 x 1 (tampo em 0,845)
			_cabinet(p, 0.95, c, top_stone, 0.845)
			_b(p, 0, 0.42, 0.415, 0.88, 0.62, 0.02, c.lightened(0.04))
			_b(p, 0, 0.74, 0.418, 0.88, 0.1, 0.02, dark)
			_b(p, 0.28, 0.74, 0.43, 0.14, 0.03, 0.004, Color("6fd0ff"))
			for k in 3:
				_b(p, -0.3 + k * 0.08, 0.74, 0.43, 0.04, 0.03, 0.006, metal)
			_b(p, 0, 0.62, 0.44, 0.6, 0.04, 0.04, metal)
		"cafeteira": # 0,5 x 0,5: máquina de espresso com xícara
			_b(p, 0, 0.02, 0.02, 0.32, 0.04, 0.34, dark)
			_b(p, 0, 0.2, -0.09, 0.3, 0.36, 0.14, c)
			_s(p, 0, 0.36, 0, 0.3, 0.08, 0.32, c, 0.015)
			_b(p, 0, 0.29, 0.05, 0.07, 0.06, 0.07, metal)
			_b(p, 0.11, 0.29, 0.05, 0.12, 0.02, 0.02, dark)
			_b(p, 0, 0.08, 0.05, 0.08, 0.08, 0.08, Color("f4f1ea"))
			_b(p, 0, 0.12, 0.05, 0.06, 0.005, 0.06, Color("5d3a1a"))
			_b(p, 0.09, 0.37, 0.161, 0.05, 0.03, 0.004, Color("6fd0ff"))
		"torradeira": # 0,5 x 0,25: com uma torrada pulando
			_s(p, 0, 0.1, 0, 0.3, 0.2, 0.18, c, 0.02)
			for sz in [-1, 1]:
				_b(p, 0, 0.201, 0.04 * sz, 0.22, 0.005, 0.03, dark)
			_b(p, -0.02, 0.24, -0.04, 0.16, 0.08, 0.02, Color("d9a35b"))
			_b(p, -0.02, 0.24, -0.04, 0.14, 0.06, 0.022, Color("e8c48a"))
			_b(p, 0.16, 0.12, 0, 0.02, 0.03, 0.05, dark)
		"liquidificador": # 0,25 x 0,25: copo de vidro com vitamina
			_b(p, 0, 0.05, 0, 0.14, 0.1, 0.14, c)
			_b(p, 0, 0.06, 0.071, 0.06, 0.02, 0.005, metal)
			_b(p, 0, 0.15, 0, 0.1, 0.1, 0.1, Color("f48fb1"))
			_b(p, 0, 0.21, 0, 0.12, 0.22, 0.12, glass)
			_b(p, 0, 0.33, 0, 0.13, 0.02, 0.13, dark)
		"banqueta": # 0,5 x 0,5: banqueta alta (para ilha e balcão)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.14 * sx, 0.3, 0.14 * sz, 0.035, 0.6, 0.035, metal)
				_b(p, 0, 0.2, 0.14 * sx, 0.3, 0.025, 0.025, metal)
				_b(p, 0.14 * sx, 0.2, 0, 0.025, 0.025, 0.3, metal)
			_s(p, 0, 0.63, 0, 0.38, 0.07, 0.38, c, 0.02)
		"beliche": # 1 x 2: duas camas, escadinha nos pés
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.46 * sx, 0.75, 0.96 * sz, 0.07, 1.5, 0.07, wood)
				_b(p, 0.46 * sx, 1.24, 0, 0.04, 0.06, 1.86, wood)              # grade de cima
			for lv in [[0.17, c], [0.92, c.lightened(0.25)]]:
				var y0: float = lv[0]
				_b(p, 0, y0, 0, 0.96, 0.1, 1.9, wood)
				_s(p, 0, y0 + 0.12, 0, 0.9, 0.14, 1.84, Color("f4f1ea"), 0.03)
				_s(p, 0, y0 + 0.16, 0.33, 0.94, 0.12, 1.24, lv[1], 0.03)
				_s(p, 0, y0 + 0.24, -0.68, 0.6, 0.1, 0.3, Color.WHITE, 0.03)
				_b(p, 0, y0 + 0.28, -0.96, 0.88, 0.3, 0.04, wood)
			for y in [0.5, 0.7, 0.9, 1.1, 1.3]:
				_b(p, 0, y, 0.98, 0.86, 0.04, 0.04, wood)
		"berco": # 1 x 1: grades, colchão, ursinho e móbile
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.42 * sx, 0.42, 0.3 * sz, 0.06, 0.84, 0.06, top_light)
				_b(p, 0, 0.8, 0.3 * sx, 0.84, 0.04, 0.04, top_light)
				_b(p, 0.42 * sx, 0.58, 0, 0.03, 0.44, 0.56, top_light)
				for i in 7:
					_b(p, -0.36 + i * 0.12, 0.58, 0.3 * sx, 0.025, 0.42, 0.025, top_light)
			_b(p, 0, 0.3, 0, 0.84, 0.06, 0.6, top_light.darkened(0.08))
			_s(p, 0, 0.37, 0, 0.8, 0.08, 0.56, Color("f4f1ea"), 0.02)
			_b(p, 0.12, 0.42, 0, 0.5, 0.03, 0.56, c)
			_b(p, -0.25, 0.47, 0, 0.12, 0.14, 0.1, Color("a0703f"))             # ursinho
			_b(p, -0.25, 0.58, 0, 0.1, 0.09, 0.09, Color("a0703f"))
			_b(p, -0.25, 0.575, 0.046, 0.04, 0.03, 0.005, Color("d8b48a"))
			_b(p, -0.38, 1.0, 0, 0.02, 0.4, 0.02, top_light)                    # móbile
			_b(p, -0.22, 1.19, 0, 0.32, 0.02, 0.02, top_light)
			_b(p, -0.12, 1.12, 0, 0.005, 0.12, 0.005, dark)
			_b(p, -0.12, 1.05, 0, 0.07, 0.07, 0.07, Color("f1c40f"))
			_b(p, -0.3, 1.12, 0, 0.005, 0.12, 0.005, dark)
			_b(p, -0.3, 1.05, 0, 0.07, 0.07, 0.07, Color("4fc3f7"))
		"penteadeira": # 2 x 1 (tampo em 0,76): espelho de três folhas
			for sx in [-1, 1]:
				_b(p, 0.62 * sx, 0.45, 0, 0.5, 0.54, 0.56, c.darkened(0.04))
				for y in [0.33, 0.55]:
					_b(p, 0.62 * sx, y, 0.285, 0.44, 0.18, 0.02, c.darkened(0.12))
					_b(p, 0.62 * sx, y, 0.3, 0.06, 0.04, 0.02, gold)
				_b(p, 0.62 * sx, 0.09, 0, 0.46, 0.18, 0.5, c.darkened(0.2))
			_b(p, 0, 0.74, 0, 1.8, 0.04, 0.6, c)
			_b(p, 0, 0.66, 0.29, 0.6, 0.1, 0.02, c.darkened(0.12))
			_b(p, 0, 1.16, -0.26, 0.86, 0.76, 0.05, c)
			_b(p, 0, 1.16, -0.232, 0.74, 0.64, 0.005, Color("d6eef8"))
			for sx in [-1, 1]:
				_b(p, 0.56 * sx, 1.08, -0.22, 0.24, 0.6, 0.04, c)
				_b(p, 0.56 * sx, 1.08, -0.198, 0.18, 0.52, 0.005, Color("d6eef8"))
			_b(p, 0.4, 0.8, 0.0, 0.05, 0.08, 0.05, Color("f8bbd0"))
			_b(p, 0.5, 0.79, 0.06, 0.05, 0.06, 0.05, Color("b39ddb"))
			_b(p, -0.45, 0.775, 0.05, 0.16, 0.03, 0.1, Color("e8e2d4"))
		"cama_dossel": # 2 x 2: cama de casal com colunas, dossel e cortinas
			_bed(p, 2.0, c, wood)
			var curtain := c.lightened(0.45)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.98 * sx, 0.78, 0.98 * sz, 0.08, 1.56, 0.08, wood)
					_b(p, 0.9 * sx, 0.9, 0.97 * sz, 0.12, 1.16, 0.04, curtain)
				_b(p, 0, 1.54, 0.98 * sx, 2.02, 0.06, 0.08, wood)
				_b(p, 0.98 * sx, 1.54, 0, 0.08, 0.06, 2.02, wood)
				_b(p, 0, 1.44, 0.99 * sx, 1.92, 0.12, 0.02, curtain)
				_b(p, 0.99 * sx, 1.44, 0, 0.02, 0.12, 1.92, curtain)
			_b(p, 0, 1.56, 0, 1.9, 0.02, 1.9, Color(curtain, 0.45))                # véu (transparente)
		"caixa_brinquedos": # 0,75 x 0,5: baú aberto com bola, bloco e ursinho
			_b(p, 0, 0.17, 0, 0.66, 0.34, 0.4, c)
			_b(p, 0, 0.17, 0.201, 0.66, 0.06, 0.005, Color("f1c40f"))
			_b(p, 0, 0.5, -0.21, 0.68, 0.34, 0.03, c.darkened(0.1))
			_b(p, -0.15, 0.36, 0, 0.13, 0.13, 0.13, Color("e53935"))
			_b(p, 0.1, 0.37, 0.06, 0.1, 0.1, 0.1, Color("4fc3f7"))
			_b(p, 0.18, 0.4, -0.06, 0.1, 0.1, 0.1, Color("a0703f"))
			_b(p, 0.18, 0.47, -0.06, 0.04, 0.04, 0.12, Color("a0703f"))
		"casa_bonecas": # 1 x 1: casinha em miniatura
			var walls := Color("f3e0b0")
			_b(p, 0, 0.02, 0, 0.84, 0.04, 0.64, Color("7cb342"))
			_b(p, 0, 0.33, -0.05, 0.7, 0.58, 0.42, walls)
			for i in 4:
				_b(p, 0, 0.66 + i * 0.08, -0.05, 0.8 - i * 0.22, 0.08, 0.5, c.lightened(i * 0.05))
			_b(p, 0, 0.33, 0.162, 0.72, 0.02, 0.005, walls.darkened(0.15))
			for sx in [-1, 1]:
				_b(p, 0.18 * sx, 0.48, 0.162, 0.12, 0.12, 0.005, Color("8fd3ff"))
				_b(p, 0.2 * sx, 0.2, 0.162, 0.12, 0.12, 0.005, Color("8fd3ff"))
			_b(p, 0, 0.15, 0.162, 0.12, 0.2, 0.005, Color("8a5a2b"))
			_b(p, 0.22, 0.86, -0.1, 0.08, 0.14, 0.08, walls.darkened(0.25))   # chaminé
		"banheira_vitoriana": # 2 x 1: banheira de pé com espuma
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.72 * sx, 0.06, 0.26 * sz, 0.1, 0.12, 0.1, gold)
			_s(p, 0, 0.36, 0, 1.8, 0.48, 0.8, c, 0.06)
			_b(p, 0, 0.615, 0, 1.84, 0.03, 0.84, Color("f4f6f8"))
			for sx in [-1, 1]:
				_s(p, 0.84 * sx, 0.66, 0, 0.16, 0.12, 0.84, Color("f4f6f8"), 0.03)
			_w(p, 0, 0.635, 0, 1.6, 0.012, 0.64, Color("8fd3ff"))
			for b in [[0.3, 0.1, 0.16], [0.1, -0.12, 0.12], [-0.2, 0.05, 0.18], [0.45, -0.15, 0.1]]:
				_b(p, b[0], 0.66, b[1], b[2], b[2] * 0.4, b[2], Color.WHITE)
			_b(p, 0, 0.72, -0.38, 0.05, 0.2, 0.05, gold)
			_b(p, 0, 0.8, -0.3, 0.05, 0.05, 0.16, gold)
		"sinuca": # 3 x 2: mesa de sinuca com bolas e taco
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 1.3 * sx, 0.26, 0.78 * sz, 0.16, 0.52, 0.16, wood)
			_b(p, 0, 0.58, 0, 2.9, 0.18, 1.9, wood)
			_b(p, 0, 0.68, 0, 2.6, 0.02, 1.6, c)
			for sz in [-1, 1]:
				_b(p, 0, 0.71, 0.85 * sz, 2.84, 0.06, 0.2, wood.darkened(0.1))
			for sx in [-1, 1]:
				_b(p, 1.35 * sx, 0.71, 0, 0.2, 0.06, 1.5, wood.darkened(0.1))
			for pk in [[-1.33, -0.83], [0.0, -0.83], [1.33, -0.83], [-1.33, 0.83], [0.0, 0.83], [1.33, 0.83]]:
				_b(p, pk[0], 0.742, pk[1], 0.12, 0.005, 0.12, Color("111113"))
			var ballc := [Color("f4d03f"), Color("1e5aa8"), Color("c0392b"), Color("6c3483"), Color("e67e22"), Color("1e8449"), Color("7b241c"), Color("111113"), Color("f4d03f").lightened(0.3), Color("1e5aa8").lightened(0.3)]
			var bi := 0
			for row in 4:
				for k in row + 1:
					_b(p, 0.5 + row * 0.07, 0.725, (k - row / 2.0) * 0.08, 0.065, 0.065, 0.065, ballc[bi % ballc.size()])
					bi += 1
			_b(p, -0.6, 0.725, 0, 0.065, 0.065, 0.065, Color("fbfaf6"))
			_b(p, -0.3, 0.71, 0.35, 1.3, 0.025, 0.025, Color("d8b48a"))
			_b(p, -0.98, 0.71, 0.35, 0.06, 0.03, 0.03, Color("3b2a1e"))
		"fliperama": # 1 x 1: máquina de arcade
			_b(p, 0, 0.45, 0, 0.66, 0.9, 0.7, c)
			_b(p, 0, 1.15, -0.12, 0.66, 0.5, 0.46, c)
			_b(p, 0, 1.43, -0.04, 0.66, 0.1, 0.62, c.darkened(0.2))
			_b(p, 0, 1.43, 0.272, 0.56, 0.07, 0.005, Color("ffd36a"))
			_b(p, 0, 0.95, 0.22, 0.66, 0.08, 0.3, dark)
			_b(p, -0.12, 1.02, 0.24, 0.03, 0.08, 0.03, dark)
			_b(p, -0.12, 1.07, 0.24, 0.06, 0.06, 0.06, Color("e53935"))
			_b(p, 0.08, 1.0, 0.24, 0.05, 0.02, 0.05, Color("4fc3f7"))
			_b(p, 0.18, 1.0, 0.2, 0.05, 0.02, 0.05, Color("f1c40f"))
			_b(p, 0.18, 1.0, 0.28, 0.05, 0.02, 0.05, Color("66bb6a"))
			_b(p, 0, 1.17, 0.112, 0.5, 0.38, 0.005, Color("1b1b3a"))
			_b(p, -0.1, 1.22, 0.116, 0.06, 0.06, 0.003, Color("f1c40f"))
			for k in 4:
				_b(p, -0.02 + k * 0.05, 1.22, 0.116, 0.015, 0.015, 0.003, Color("fbfaf6"))
			_b(p, 0.14, 1.1, 0.116, 0.05, 0.06, 0.003, Color("e53935"))
			_b(p, 0, 0.5, 0.351, 0.24, 0.3, 0.005, Color("1c1c1e"))
			for sx in [-1, 1]:
				_b(p, 0.05 * sx, 0.56, 0.355, 0.03, 0.06, 0.004, Color("e53935"))
				_b(p, 0.331 * sx, 0.7, 0, 0.004, 0.16, 0.66, Color("f1c40f"))
		"esteira": # 1 x 2: esteira de corrida (o painel fica atrás)
			_b(p, 0, 0.1, 0.15, 0.66, 0.14, 1.6, dark)
			_b(p, 0, 0.175, 0.2, 0.5, 0.01, 1.4, Color("1c1c1e"))
			for sx in [-1, 1]:
				_b(p, 0.3 * sx, 0.18, 0.2, 0.06, 0.02, 1.4, c)
				_b(p, 0.3 * sx, 0.6, -0.7, 0.06, 0.9, 0.06, c)
				_b(p, 0.3 * sx, 0.95, -0.5, 0.05, 0.05, 0.4, c)
			_b(p, 0, 1.08, -0.72, 0.62, 0.14, 0.14, c.darkened(0.2))
			_b(p, 0, 1.1, -0.648, 0.3, 0.08, 0.005, Color("6fd0ff"))
			_b(p, 0, 0.14, -0.78, 0.7, 0.2, 0.3, c)
			_b(p, 0.2, 1.17, -0.72, 0.08, 0.12, 0.08, Color("4fc3f7"))          # garrafinha
		"musculacao": # 1 x 2: banco de supino com barra e anilhas
			_s(p, 0, 0.4, 0.2, 0.3, 0.08, 1.1, c, 0.02)
			for z in [-0.2, 0.65]:
				_b(p, 0, 0.18, z, 0.08, 0.36, 0.08, dark)
				_b(p, 0, 0.02, z, 0.5, 0.04, 0.06, dark)
			for sx in [-1, 1]:
				_b(p, 0.35 * sx, 0.5, -0.45, 0.06, 1.0, 0.06, dark)
				_b(p, 0.35 * sx, 0.88, -0.4, 0.06, 0.04, 0.1, dark)
				_b(p, 0.42 * sx, 0.92, -0.4, 0.05, 0.3, 0.3, Color("1c1c1e"))
				_b(p, 0.36 * sx, 0.92, -0.4, 0.04, 0.22, 0.22, Color("e53935"))
			_b(p, 0, 0.02, -0.45, 0.8, 0.04, 0.3, dark)
			_b(p, 0, 0.92, -0.4, 0.98, 0.03, 0.03, metal)
			_b(p, 0.32, 0.05, 0.75, 0.18, 0.03, 0.03, metal)                    # halteres
			for sx in [-1, 1]:
				_b(p, 0.32 + 0.08 * sx, 0.05, 0.75, 0.04, 0.1, 0.1, Color("1c1c1e"))
		"computador": # 1 x 0,5 (em cima de móveis): monitor, teclado e gabinete
			_b(p, -0.05, 0.015, -0.1, 0.2, 0.03, 0.12, dark)
			_b(p, -0.05, 0.08, -0.12, 0.04, 0.1, 0.03, dark)
			_b(p, -0.05, 0.25, -0.12, 0.52, 0.3, 0.03, Color("1c1f26"))
			_b(p, -0.05, 0.25, -0.103, 0.47, 0.26, 0.004, screen_hi)
			_b(p, -0.2, 0.3, -0.1, 0.08, 0.06, 0.003, Color("fbfaf6"))          # janelinha na tela
			_b(p, -0.05, 0.01, 0.1, 0.4, 0.02, 0.12, Color("d6d9dd"))
			_b(p, 0.24, 0.01, 0.1, 0.04, 0.02, 0.07, Color("d6d9dd"))
			_b(p, 0.38, 0.17, -0.06, 0.16, 0.34, 0.34, c)
			_b(p, 0.38, 0.28, 0.111, 0.08, 0.01, 0.004, Color("4fc3f7"))
		"flamingo_jardim": # 0,5 x 0,5: flamingo de plástico
			_b(p, 0, 0.18, 0, 0.02, 0.36, 0.02, Color("3a3a3a"))
			_b(p, 0.04, 0.3, 0.01, 0.02, 0.12, 0.02, Color("3a3a3a"))
			_s(p, 0, 0.44, 0, 0.14, 0.14, 0.28, c, 0.02)
			_b(p, 0, 0.47, -0.17, 0.08, 0.06, 0.08, c.darkened(0.1))
			_b(p, 0, 0.6, 0.12, 0.04, 0.24, 0.04, c)
			_b(p, 0, 0.73, 0.15, 0.07, 0.07, 0.1, c)
			_b(p, 0, 0.71, 0.22, 0.03, 0.04, 0.05, Color("f4f1ea"))
			_b(p, 0, 0.7, 0.25, 0.03, 0.03, 0.02, dark)
		"gnomo": # 0,5 x 0,5: gnomo de jardim
			for sx in [-1, 1]:
				_b(p, 0.05 * sx, 0.03, 0.02, 0.07, 0.06, 0.1, Color("4a3426"))
			_b(p, 0, 0.15, 0, 0.18, 0.18, 0.14, c)
			_b(p, 0, 0.12, 0, 0.186, 0.03, 0.146, dark)
			_b(p, 0, 0.12, 0.074, 0.04, 0.03, 0.004, gold)
			_b(p, 0, 0.29, 0, 0.12, 0.1, 0.12, Color("f2c9a0"))
			_b(p, 0, 0.29, 0.07, 0.03, 0.03, 0.03, Color("e8a07a"))
			_b(p, 0, 0.24, 0.05, 0.13, 0.1, 0.04, Color("f4f1ea"))
			for i in 4:
				_b(p, 0, 0.36 + i * 0.055, 0, 0.14 - i * 0.033, 0.055, 0.14 - i * 0.033, Color("d32f2f"))
		"fonte": # 2 x 2: chafariz de três andares
			var water := Color("4fb3e8")
			var falling := Color(0.72, 0.9, 1.0, 0.5)
			for sz in [-1, 1]:
				_b(p, 0, 0.2, 0.82 * sz, 1.8, 0.4, 0.16, c)
				_b(p, 0.82 * sz, 0.2, 0, 0.16, 0.4, 1.48, c)
				_b(p, 0, 0.42, 0.82 * sz, 1.86, 0.04, 0.22, c.lightened(0.1))
				_b(p, 0.82 * sz, 0.42, 0, 0.22, 0.04, 1.42, c.lightened(0.1))
			_b(p, 0, 0.05, 0, 1.5, 0.1, 1.5, c.darkened(0.2))
			_w(p, 0, 0.3, 0, 1.5, 0.02, 1.5, water)
			_b(p, 0, 0.55, 0, 0.2, 0.6, 0.2, c)
			_s(p, 0, 0.88, 0, 0.8, 0.12, 0.8, c, 0.03)
			_w(p, 0, 0.945, 0, 0.66, 0.01, 0.66, water)
			_b(p, 0, 1.08, 0, 0.12, 0.3, 0.12, c)
			_s(p, 0, 1.25, 0, 0.36, 0.08, 0.36, c, 0.02)
			_w(p, 0, 1.29, 0, 0.26, 0.01, 0.26, water)
			_b(p, 0, 1.35, 0, 0.06, 0.12, 0.06, c)
			_w(p, 0, 1.43, 0, 0.1, 0.06, 0.1, falling, true)
			for sz in [-1, 1]:
				_w(p, 0, 0.6, 0.41 * sz, 0.5, 0.56, 0.01, falling, true)
				_w(p, 0.41 * sz, 0.6, 0, 0.01, 0.56, 0.5, falling, true)
		"banco_jardim": # 2 x 1: banco de praça com ripas de madeira
			for sx in [-1, 1]:
				_b(p, 0.85 * sx, 0.22, 0.05, 0.06, 0.44, 0.5, dark)
				_b(p, 0.85 * sx, 0.56, 0.05, 0.08, 0.04, 0.5, dark)
				_b(p, 0.85 * sx, 0.65, -0.22, 0.06, 0.5, 0.06, dark)
			for i in 4:
				_b(p, 0, 0.42, -0.15 + i * 0.12, 1.8, 0.04, 0.09, c)
			for i in 3:
				_b(p, 0, 0.58 + i * 0.12, -0.24, 1.8, 0.08, 0.03, c)
		"balanco": # 3 x 1: balanço com dois assentos
			_b(p, 0, 1.6, 0, 2.9, 0.08, 0.08, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 1.4 * sx, 0.28, 0.36 * sz, 0.08, 0.56, 0.08, c)
					_b(p, 1.4 * sx, 0.83, 0.22 * sz, 0.08, 0.56, 0.08, c)
					_b(p, 1.4 * sx, 1.35, 0.08 * sz, 0.08, 0.5, 0.08, c)
				_b(p, 1.4 * sx, 0.6, 0, 0.06, 0.06, 0.5, c)
			for sw in [[-0.6, Color("e53935")], [0.6, Color("fdd835")]]:
				for sx in [-1, 1]:
					_b(p, sw[0] + 0.18 * sx, 1.1, 0, 0.02, 0.98, 0.02, metal)
				_b(p, sw[0], 0.58, 0, 0.44, 0.05, 0.2, sw[1])
		"escorregador": # 1 x 3: escada atrás (-z), escorrega para a frente (+z)
			for sx in [-1, 1]:
				_b(p, 0.25 * sx, 0.55, -1.3, 0.05, 1.1, 0.05, metal)
				_b(p, 0.27 * sx, 0.55, -0.85, 0.05, 1.1, 0.05, metal)
				_b(p, 0.27 * sx, 1.35, -1.05, 0.04, 0.04, 0.5, metal)
				_b(p, 0.27 * sx, 1.24, -0.85, 0.04, 0.22, 0.04, metal)
				_b(p, 0.27 * sx, 1.24, -1.28, 0.04, 0.22, 0.04, metal)
			for y in [0.2, 0.45, 0.7, 0.95]:
				_b(p, 0, y, -1.3, 0.5, 0.04, 0.04, metal)
			_b(p, 0, 1.1, -1.05, 0.6, 0.06, 0.5, c.darkened(0.15))
			for i in 8:
				var z := -0.7 + i * 0.27
				var y := 1.05 - i * 0.13
				_b(p, 0, y, z, 0.5, 0.05, 0.3, c)
				for sx in [-1, 1]:
					_b(p, 0.26 * sx, y + 0.06, z, 0.03, 0.1, 0.3, c.darkened(0.15))
			_b(p, 0, 0.1, 1.38, 0.5, 0.04, 0.22, c)
		# ---------- kit de lojas e calçada ----------
		"mesa_cafe": # 0,75 x 0,75 (tampo em 0,74): mesinha redonda de café, pé de ferro fundido e tampo de pedra
			_cy(p, 0, 0.02, 0, 0.46, 0.04, 0.46, dark)
			_cy(p, 0, 0.07, 0, 0.3, 0.07, 0.3, dark, 0.45)
			_cy(p, 0, 0.39, 0, 0.05, 0.6, 0.05, dark)
			_cy(p, 0, 0.68, 0, 0.1, 0.06, 0.1, dark, 2.4)
			_cy(p, 0, 0.705, 0, 0.66, 0.015, 0.66, c.darkened(0.25), 1.0, 20)
			_cy(p, 0, 0.725, 0, 0.7, 0.03, 0.7, c, 1.0, 20)
		"cadeira_cafe": # 0,75 x 0,75: cadeira de café de bambu, assento e encosto trançados em duas cores
			var bam := Color("b8864b")
			var wv2 := Color("f4f1ea")
			for sx in [-1, 1]:
				_cy(p, 0.16 * sx, 0.22, 0.15, 0.04, 0.44, 0.04, bam)
				_cy(p, 0.16 * sx, 0.42, -0.16, 0.04, 0.84, 0.04, bam)
				_b(p, 0.16 * sx, 0.14, 0.0, 0.02, 0.02, 0.3, bam)
			_b(p, 0, 0.45, 0, 0.38, 0.035, 0.36, bam)
			for k in 6:
				_b(p, 0, 0.472, -0.15 + k * 0.06, 0.34, 0.01, 0.06, c if k % 2 == 0 else wv2)
			for k in 5:
				var bx := (k - 2) * 0.075
				_rb(p, bx, 0.68, -0.165 + absf(k - 2) * absf(k - 2) * 0.012, 0.075, 0.17, 0.02, c if k % 2 == 0 else wv2, Basis(Vector3.UP, -(k - 2) * 0.18))
			_b(p, 0, 0.78, -0.16, 0.38, 0.03, 0.035, bam)
			_b(p, 0, 0.58, -0.16, 0.36, 0.025, 0.03, bam)
			_b(p, 0, 0.14, 0.15, 0.3, 0.02, 0.02, bam)
		"ombrelone": # 0,5 x 0,5 de base; cobertura quadrada listrada de 2,2, com babado nos quatro lados
			_b(p, 0, 0.04, 0, 0.46, 0.08, 0.46, Color("7d8187"))
			_cy(p, 0, 0.85, 0, 0.06, 1.6, 0.06, Color("8a6a46"))
			var ang := 0.32
			for s in 4: # 4 abas inclinadas, cada uma em listras
				var rot := Basis(Vector3.UP, s * PI / 2.0)
				for k in 6:
					var along := -0.92 + k * 0.368
					var at := rot * Vector3(along, 1.47, 0.55)
					_rb(p, at.x, at.y, at.z, 0.37 * (1.0 - 0.0), 0.03, 1.15, c if k % 2 == 0 else Color("f4f1ea"), rot * Basis(Vector3.RIGHT, ang))
					var fl := rot * Vector3(along, 1.24, 1.1)
					_rb(p, fl.x, fl.y, fl.z, 0.36, 0.13 if k % 2 == 0 else 0.1, 0.02, c if k % 2 == 0 else Color("f4f1ea"), rot)
			_cy(p, 0, 1.68, 0, 0.12, 0.1, 0.12, Color("8a6a46"), 0.4)
		"banca_flores": # 2 x 1: escadinha de madeira com baldes de flores (frente +z)
			for st in 3:
				var sy := 0.18 + st * 0.28
				var sz := 0.3 - st * 0.25
				_b(p, 0, sy, sz, 1.9, 0.05, 0.26, c)
				for sx in [-1, 1]:
					_b(p, 0.93 * sx, sy / 2.0, sz, 0.05, sy, 0.26, c.darkened(0.15))
				for k in 5:
					var bx := -0.76 + k * 0.38
					_cy(p, bx, sy + 0.12, sz, 0.2, 0.2, 0.2, Color("9aa3ad"), 1.25)
					_bouquet(p, bx, sy + 0.26, sz, st * 5 + k)
		"banca_frutas": # 2 x 1: cavalete com duas fileiras de caixotes cheios de fruta e as plaquinhas de preço
			for sx in [-1, 1]:
				_b(p, 0.85 * sx, 0.31, 0.25, 0.06, 0.62, 0.06, c.darkened(0.25))
				_b(p, 0.85 * sx, 0.42, -0.25, 0.06, 0.84, 0.06, c.darkened(0.25))
			_b(p, 0, 0.63, 0.15, 1.9, 0.04, 0.55, c)
			_b(p, 0, 0.84, -0.25, 1.9, 0.04, 0.45, c)
			_b(p, 0, 0.73, -0.06, 1.9, 0.2, 0.03, c.darkened(0.1))
			for row in 2:
				var ry := 0.65 if row == 0 else 0.86
				var rz := 0.15 if row == 0 else -0.25
				for k in 4:
					var cx := -0.69 + k * 0.46
					_crate(p, cx, ry, rz, 0.42, 0.38, Color(FRUITS[(k + row * 2) % FRUITS.size()]), k + row * 4)
					if row == 0:
						_b(p, cx, ry + 0.1, rz + 0.2, 0.12, 0.08, 0.01, Color("f4f1ea"))
		"caixotes_feira": # 1 x 1: pilha de caixotes de feira, o de cima com fruta
			_crate(p, -0.18, 0.0, 0.05, 0.46, 0.4, Color("e8873a"), 1, false)
			_crate(p, 0.24, 0.0, -0.1, 0.46, 0.4, Color("7cb342"), 2)
			_crate(p, -0.16, 0.2, 0.02, 0.44, 0.38, Color("c0392b"), 3)
			_crate(p, 0.22, 0.0, 0.3, 0.4, 0.3, Color("f4c430"), 4)
		"carrinho_livros": # 1 x 0,5: carrinho de livros usados com rodinhas
			for sx in [-1, 1]:
				_cy(p, 0.38 * sx, 0.07, 0.12, 0.1, 0.1, 0.03, dark, 1.0, 10, Basis(Vector3.RIGHT, PI / 2.0))
				_cy(p, 0.38 * sx, 0.07, -0.12, 0.1, 0.1, 0.03, dark, 1.0, 10, Basis(Vector3.RIGHT, PI / 2.0))
				_b(p, 0.44 * sx, 0.42, 0, 0.04, 0.7, 0.4, c.darkened(0.15))
			_b(p, 0, 0.16, 0, 0.92, 0.04, 0.42, c)
			_b(p, 0, 0.46, 0, 0.88, 0.04, 0.4, c)
			for row in 2:
				var by := 0.18 if row == 0 else 0.48
				for k in 12:
					var bh := 0.16 + _rnd(k + row * 20) * 0.08
					_b(p, -0.38 + k * 0.069, by + bh / 2.0, 0.02, 0.06, bh, 0.28, Color(BOOKS[(k + row) % BOOKS.size()]))
			_b(p, 0, 0.82, -0.05, 0.4, 0.14, 0.02, Color("2f3a33"))
			_b(p, 0, 0.82, -0.04, 0.3, 0.03, 0.01, Color("e8e4da"))
		"hidrante": # 0,5 x 0,5: hidrante de rua com as bocas dos lados
			_cy(p, 0, 0.03, 0, 0.3, 0.06, 0.3, c.darkened(0.25))
			_cy(p, 0, 0.29, 0, 0.22, 0.46, 0.22, c)
			_cy(p, 0, 0.53, 0, 0.27, 0.04, 0.27, c.darkened(0.15))
			_sp(p, 0, 0.58, 0, 0.22, 0.17, 0.22, c)
			_cy(p, 0, 0.68, 0, 0.07, 0.05, 0.07, c.darkened(0.3), 1.0, 6)
			for sx in [-1, 1]:
				_cy(p, 0.14 * sx, 0.36, 0, 0.09, 0.1, 0.09, c.darkened(0.08), 1.0, 10, Basis(Vector3.BACK, PI / 2.0))
				_cy(p, 0.2 * sx, 0.36, 0, 0.11, 0.03, 0.11, c.darkened(0.3), 1.0, 6, Basis(Vector3.BACK, PI / 2.0))
			_cy(p, 0, 0.32, 0.14, 0.12, 0.1, 0.12, c.darkened(0.08), 1.0, 10, Basis(Vector3.RIGHT, PI / 2.0))
			_cy(p, 0, 0.32, 0.2, 0.14, 0.03, 0.14, c.darkened(0.3), 1.0, 6, Basis(Vector3.RIGHT, PI / 2.0))
		"balizador": # 0,25 x 0,25: frade de ferro fundido da calçada
			_cy(p, 0, 0.04, 0, 0.18, 0.08, 0.18, c.darkened(0.1))
			_cy(p, 0, 0.3, 0, 0.13, 0.46, 0.13, c, 0.75)
			_cy(p, 0, 0.42, 0, 0.15, 0.03, 0.15, c.lightened(0.1))
			_sp(p, 0, 0.56, 0, 0.12, 0.1, 0.12, c)
		"bicicletario": # 2 x 1: quatro arcos de aço para prender bicicleta
			_b(p, 0, 0.015, 0, 1.9, 0.03, 0.12, c.darkened(0.2))
			for k in 4:
				var bx := -0.72 + k * 0.48
				for sz in [-1, 1]:
					_cy(p, bx, 0.3, 0.2 * sz, 0.045, 0.6, 0.045, c)
				_b(p, bx, 0.62, 0, 0.045, 0.045, 0.36, c)
				for sz in [-1, 1]:
					_rb(p, bx, 0.6, 0.18 * sz, 0.045, 0.08, 0.045, c, Basis(Vector3.RIGHT, -0.6 * sz))
		"floreira_calcada": # 2 x 1: floreira grande de calçada com arbustos e flores
			_b(p, 0, 0.27, 0, 1.9, 0.54, 0.8, c)
			_b(p, 0, 0.56, 0, 1.96, 0.05, 0.86, c.lightened(0.08))
			_b(p, 0, 0.04, 0, 1.86, 0.08, 0.76, c.darkened(0.2))
			_b(p, 0, 0.555, 0, 1.8, 0.04, 0.7, Color("5a4434"))
			for k in 3:
				_sp(p, -0.6 + k * 0.6, 0.76, -0.08, 0.5, 0.42, 0.45, Color("4f8a3a").lerp(Color("6f9a4a"), _rnd(k)), 10)
			for k in 8:
				var fx := -0.82 + k * 0.235
				_sp(p, fx, 0.66, 0.24, 0.14, 0.12, 0.14, Color(FLOWERS[k % FLOWERS.size()]), 8)
		"oliveira_vaso": # 1 x 1: oliveira em vaso de barro
			_cy(p, 0, 0.2, 0, 0.5, 0.4, 0.5, c, 1.2)
			_cy(p, 0, 0.42, 0, 0.62, 0.05, 0.62, c.lightened(0.08))
			_cy(p, 0, 0.42, 0, 0.56, 0.02, 0.56, Color("5a4434"))
			_cy(p, 0, 0.75, 0, 0.08, 0.7, 0.08, Color("6b5440"), 0.7)
			_rb(p, 0.08, 1.05, 0, 0.05, 0.3, 0.05, Color("6b5440"), Basis(Vector3.BACK, -0.5))
			for k in 6:
				var a := k * TAU / 6.0
				_sp(p, cos(a) * 0.22, 1.25 + _rnd(k) * 0.2, sin(a) * 0.22, 0.42, 0.3, 0.42, Color("8a9a6a").lerp(Color("a8b48a"), _rnd(k + 9)), 8)
			_sp(p, 0, 1.45, 0, 0.45, 0.32, 0.45, Color("94a676"), 8)
		"topiaria": # 0,5 x 0,5: buxinho em bola num vaso quadrado
			_b(p, 0, 0.17, 0, 0.36, 0.34, 0.36, c)
			_b(p, 0, 0.35, 0, 0.4, 0.04, 0.4, c.darkened(0.08))
			_cy(p, 0, 0.5, 0, 0.04, 0.3, 0.04, Color("6b5440"))
			_sp(p, 0, 0.78, 0, 0.42, 0.42, 0.42, Color("3f7a36"), 12)
		"banca_jornal": # 2 x 2: banca de jornal com revistas na frente e nos lados
			_b(p, 0, 0.66, -0.2, 1.8, 1.32, 1.3, c)
			_b(p, 0, 1.38, 0, 2.02, 0.08, 1.96, c.darkened(0.25))
			_b(p, 0, 1.45, 0, 1.8, 0.06, 1.7, c.darkened(0.35))
			_b(p, 0, 1.2, 0.46, 1.8, 0.22, 0.03, Color("f4f1ea"))
			for k in 7:
				_b(p, -0.6 + k * 0.2, 1.2, 0.48, 0.12 + _rnd(k) * 0.05, 0.08, 0.01, c.darkened(0.3))
			_b(p, 0, 0.92, 0.46, 1.5, 0.36, 0.01, Color("3a2e24"))
			_b(p, 0, 0.72, 0.62, 1.7, 0.04, 0.3, Color("a8794a"))
			for k in 5:
				_b(p, -0.6 + k * 0.3, 0.76, 0.62, 0.22, 0.03, 0.28, Color("e8e4da"))
			for sx in [-1, 1]:
				_b(p, 0.88 * sx, 0.66, 0.6, 0.06, 1.32, 0.06, c.darkened(0.25))
			for row in 2:
				for k in 8:
					_rb(p, -0.77 + k * 0.22, 0.25 + row * 0.24, 0.48, 0.17, 0.22, 0.02, Color(MAGS[(k + row * 3) % MAGS.size()]), Basis(Vector3.RIGHT, -0.15))
				for sx in [-1, 1]:
					for k in 5:
						_rb(p, 0.915 * sx, 0.3 + row * 0.3, -0.7 + k * 0.24, 0.02, 0.24, 0.18, Color(MAGS[(k + row + 2) % MAGS.size()]), Basis(Vector3.BACK, 0.12 * sx))
		"relogio_rua": # 1 x 1: relógio de rua de ferro, mostrador dos dois lados
			_b(p, 0, 0.06, 0, 0.42, 0.12, 0.42, c.darkened(0.1))
			_cy(p, 0, 0.2, 0, 0.26, 0.18, 0.26, c, 0.6)
			_cy(p, 0, 0.95, 0, 0.09, 1.4, 0.09, c)
			_cy(p, 0, 1.68, 0, 0.16, 0.06, 0.16, c)
			_cy(p, 0, 1.95, 0, 0.5, 0.16, 0.5, c, 1.0, 16, Basis(Vector3.RIGHT, PI / 2.0))
			for s in [-1, 1]:
				_cy(p, 0, 1.95, 0.085 * s, 0.42, 0.01, 0.42, Color("f4f1ea"), 1.0, 16, Basis(Vector3.RIGHT, PI / 2.0))
				_b(p, 0.0, 2.02, 0.092 * s, 0.02, 0.15, 0.006, dark)
				_b(p, 0.05, 1.95, 0.092 * s, 0.11, 0.02, 0.006, dark)
				for h in 12:
					var ha := h * TAU / 12.0
					_b(p, sin(ha) * 0.17, 1.95 + cos(ha) * 0.17, 0.092 * s, 0.015, 0.015, 0.004, dark)
			_sp(p, 0, 2.25, 0, 0.08, 0.1, 0.08, gold)
		"caixa_postal": # 0,5 x 0,5: caixa de correio de rua, com a boca das cartas
			_cy(p, 0, 0.3, 0, 0.12, 0.6, 0.12, c.darkened(0.3))
			_b(p, 0, 0.82, 0, 0.42, 0.5, 0.36, c)
			_cy(p, 0, 1.07, 0, 0.42, 0.36, 0.2, c, 1.0, 14, Basis(Vector3.BACK, PI / 2.0))
			_b(p, 0, 0.96, 0.18, 0.24, 0.035, 0.02, dark)
			_b(p, 0, 0.72, 0.181, 0.2, 0.12, 0.005, Color("2e4a6b"))
			_b(p, 0, 0.6, 0, 0.44, 0.03, 0.38, c.darkened(0.15))
		"aquecedor_externo": # 0,5 x 0,5: aquecedor de varanda (a grade acende e esquenta a luz)
			_b(p, 0, 1.55, 0, 0.18, 0.16, 0.18, Color("ff9a4a"))
			_cy(p, 0, 0.04, 0, 0.42, 0.08, 0.42, c, 0.8)
			_cy(p, 0, 0.3, 0, 0.3, 0.45, 0.3, c, 0.8)
			_cy(p, 0, 1.0, 0, 0.06, 1.1, 0.06, c)
			_cy(p, 0, 1.68, 0, 0.8, 0.12, 0.8, c, 0.15, 16)
			_cy(p, 0, 1.77, 0, 0.1, 0.06, 0.1, c)
		"divisoria_cafe": # 2 x 1: cerquinha de varanda de café, com lona e jardineira em cima
			for sx in [-1, 0, 1]:
				_b(p, 0.92 * sx, 0.4, 0, 0.07, 0.8, 0.07, c.darkened(0.3))
			_b(p, 0, 0.4, 0, 1.8, 0.56, 0.02, c)
			for k in 5:
				_b(p, -0.72 + k * 0.36, 0.4, 0.012, 0.14, 0.56, 0.004, Color("f4f1ea"))
			_b(p, 0, 0.84, 0, 1.9, 0.12, 0.22, Color("8a6a46"))
			for k in 9:
				_sp(p, -0.84 + k * 0.21, 0.94, 0, 0.2, 0.14, 0.2, Color("4f8a3a") if k % 2 == 0 else Color(FLOWERS[k % FLOWERS.size()]), 8)
		"cardapio_pedestal": # 0,5 x 0,5: púlpito de cardápio com a luzinha em cima (a peça 0 acende)
			_b(p, 0, 1.24, 0.02, 0.12, 0.05, 0.08, Color("ffe2a8"))
			_cy(p, 0, 0.03, 0, 0.36, 0.06, 0.36, dark)
			_cy(p, 0, 0.5, 0, 0.05, 0.9, 0.05, dark)
			_rb(p, 0, 1.0, 0.04, 0.42, 0.5, 0.04, c, Basis(Vector3.RIGHT, -0.45))
			_rb(p, 0, 1.0, 0.065, 0.34, 0.42, 0.005, Color("f4ecd8"), Basis(Vector3.RIGHT, -0.45))
			for k in 5:
				_rb(p, -0.03 + (k % 2) * 0.03, 1.12 - k * 0.06, 0.07 + k * 0.026, 0.2, 0.015, 0.004, Color("6b4a2b"), Basis(Vector3.RIGHT, -0.45))
			_b(p, 0, 1.28, -0.12, 0.02, 0.06, 0.2, dark)
		"expositor_paes": # 2 x 1: expositor de padaria, três prateleiras inclinadas com cestos de pão
			for sx in [-1, 1]:
				_b(p, 0.94 * sx, 0.72, 0, 0.06, 1.44, 0.6, c.darkened(0.15))
			_b(p, 0, 1.42, 0, 1.94, 0.05, 0.64, c)
			for st in 3:
				var sy := 0.3 + st * 0.42
				_rb(p, 0, sy, 0.02, 1.82, 0.04, 0.56, c, Basis(Vector3.RIGHT, 0.22))
				for k in 4:
					var bx := -0.66 + k * 0.44
					_rb(p, bx, sy + 0.07, 0.04, 0.38, 0.1, 0.4, Color("c49a5a"), Basis(Vector3.RIGHT, 0.22))
					for q in 3:
						var bread := Color("c98a42").lerp(Color("e0b070"), _rnd(st * 12 + k * 3 + q))
						if (st + k) % 3 == 0: # baguetes
							_rb(p, bx - 0.1 + q * 0.1, sy + 0.14, 0.02, 0.06, 0.06, 0.36, bread, Basis(Vector3.RIGHT, 0.22))
						else:
							_sp(p, bx - 0.11 + q * 0.11, sy + 0.15, 0.04 - q * 0.04, 0.13, 0.08, 0.1, bread, 8)
		"balcao_loja": # 2 x 1 (tampo em 0,85): balcão de loja de madeira almofadada
			_b(p, 0, 0.41, -0.02, 1.96, 0.82, 0.86, c)
			_b(p, 0, 0.84, 0, 2.02, 0.04, 0.96, c.darkened(0.2))
			_b(p, 0, 0.04, 0.02, 1.96, 0.08, 0.86, c.darkened(0.3))
			for k in 4:
				_b(p, -0.72 + k * 0.48, 0.44, 0.415, 0.38, 0.6, 0.02, c.lightened(0.08))
				_b(p, -0.72 + k * 0.48, 0.44, 0.425, 0.32, 0.54, 0.01, c.darkened(0.08))
		"estante_mercearia": # 2 x 1: estante de mercearia com potes, latas e pacotes
			_b(p, 0, 0.75, -0.24, 1.96, 1.5, 0.04, c.darkened(0.2))
			for sx in [-1, 1]:
				_b(p, 0.96 * sx, 0.75, -0.02, 0.05, 1.5, 0.48, c)
			_b(p, 0, 1.52, -0.02, 2.0, 0.06, 0.5, c)
			for st in 4:
				var sy := 0.1 + st * 0.36
				_b(p, 0, sy, -0.02, 1.88, 0.03, 0.46, c)
				for k in 9:
					var gx := -0.8 + k * 0.2
					var r := _rnd(st * 9 + k)
					match (st + k) % 3:
						0: # pote de vidro com tampa
							_cy(p, gx, sy + 0.1, 0.02, 0.13, 0.17, 0.13, Color(JARS[(k + st) % JARS.size()]))
							_cy(p, gx, sy + 0.2, 0.02, 0.14, 0.03, 0.14, gold)
						1: # latas
							_cy(p, gx - 0.04, sy + 0.07, 0.04, 0.08, 0.12, 0.08, Color(TINS[(k + st) % TINS.size()]))
							_cy(p, gx + 0.05, sy + 0.07, 0.0, 0.08, 0.12, 0.08, Color(TINS[(k + st + 1) % TINS.size()]))
						_: # pacote
							_b(p, gx, sy + 0.11 + r * 0.03, 0.02, 0.15, 0.2 + r * 0.06, 0.08, Color(TINS[(k * 2 + st) % TINS.size()]).lightened(0.2))
		"arara_roupas": # 2 x 1: arara de roupas de rodinha, cabides com roupas de várias cores
			for sx in [-1, 1]:
				_cy(p, 0.9 * sx, 0.72, 0, 0.04, 1.34, 0.04, metal)
				_b(p, 0.9 * sx, 0.06, 0, 0.06, 0.04, 0.5, metal)
				for sz in [-1, 1]:
					_sp(p, 0.9 * sx, 0.03, 0.23 * sz, 0.06, 0.06, 0.06, dark)
			_cy(p, 0, 1.38, 0, 0.035, 1.84, 0.035, metal, 1.0, 8, Basis(Vector3.BACK, PI / 2.0))
			for k in 11:
				var hx := -0.76 + k * 0.152
				var cc := Color(CLOTHES[k % CLOTHES.size()])
				_b(p, hx, 1.33, 0, 0.012, 0.08, 0.012, dark)
				_b(p, hx, 1.3, 0, 0.02, 0.025, 0.34, dark)
				_rb(p, hx, 1.0 - (k % 3) * 0.06, 0, 0.06, 0.58 + (k % 3) * 0.12, 0.38, cc, Basis(Vector3.BACK, 0.06 * ((k % 2) * 2 - 1)))
		"manequim": # 0,5 x 0,5: manequim de vitrine vestido
			_cy(p, 0, 0.02, 0, 0.36, 0.04, 0.36, dark)
			_cy(p, 0, 0.35, 0, 0.03, 0.66, 0.03, dark)
			_cy(p, 0, 0.88, 0, 0.36, 0.46, 0.22, c, 0.62)
			_cy(p, 0, 1.2, 0, 0.26, 0.2, 0.17, Color("e8dcc4"), 0.7)
			_cy(p, 0, 1.34, 0, 0.06, 0.08, 0.06, Color("e8dcc4"))
			_sp(p, 0, 1.43, 0, 0.13, 0.15, 0.13, Color("e8dcc4"))
			_cy(p, 0, 0.98, 0, 0.22, 0.07, 0.16, c.darkened(0.2), 1.0)
		"carrinho_sorvete": # 2 x 1: carrinho de sorvete com guarda-sol listrado
			_b(p, 0, 0.55, 0, 1.3, 0.6, 0.7, Color("f4f1ea"))
			_b(p, 0, 0.55, 0.351, 1.2, 0.22, 0.01, c)
			_b(p, 0, 0.87, 0, 1.34, 0.04, 0.74, Color("cfd6dd"))
			for k in 3:
				_b(p, -0.4 + k * 0.4, 0.9, 0, 0.34, 0.02, 0.5, Color("b8c0c8"))
			for sx in [-1, 1]:
				_cy(p, 0.5 * sx, 0.18, 0.37, 0.32, 0.32, 0.05, dark, 1.0, 14, Basis(Vector3.RIGHT, PI / 2.0))
				_cy(p, 0.5 * sx, 0.18, 0.4, 0.12, 0.12, 0.02, Color("cfd6dd"), 1.0, 10, Basis(Vector3.RIGHT, PI / 2.0))
			_b(p, 0.85, 0.85, 0, 0.4, 0.03, 0.03, dark)
			_cy(p, -0.55, 1.4, -0.2, 0.04, 1.1, 0.04, Color("cfd6dd"))
			for k in 8:
				var a := k * TAU / 8.0
				_rb(p, -0.55 + sin(a) * 0.35, 1.9, -0.2 + cos(a) * 0.35, 0.36, 0.03, 0.5, c if k % 2 == 0 else Color("f4f1ea"), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.35))
			_sp(p, 0.3, 0.95, 0.05, 0.1, 0.1, 0.1, Color("f8bbd0"), 8)
			_cy(p, 0.3, 0.9, 0.05, 0.06, 0.08, 0.06, Color("d9a35a"), 0.3)
		# --- na parede (mount "wall": a parede fica em z = -0,125) ---
		"toldo": # 1 x 0,5 na parede: toldo listrado inclinado, com braços e sanefa recortada
			_awning(p, 1.0, c)
		"toldo_largo": # 2 x 0,5 na parede
			_awning(p, 2.0, c)
		"letreiro_loja": # 2 x 0,25 na parede: letreiro de madeira com letras douradas e duas luminárias (peças 0 e 1 acendem)
			for sx in [-1, 1]:
				_b(p, 0.62 * sx, 0.4, 0.13, 0.12, 0.05, 0.08, Color("ffe2a8"))
			_b(p, 0, 0.17, -0.1, 1.9, 0.34, 0.05, c)
			_b(p, 0, 0.17, -0.07, 1.8, 0.26, 0.02, c.darkened(0.25))
			_b(p, 0, 0.35, -0.09, 1.96, 0.04, 0.08, c.lightened(0.1))
			_b(p, 0, -0.01, -0.09, 1.96, 0.04, 0.08, c.lightened(0.1))
			var lx := -0.6
			for k in 8: # "letras": traços de alturas e larguras variadas
				var lw := 0.08 + _rnd(k) * 0.07
				_b(p, lx + lw / 2.0, 0.17, -0.055, lw, 0.14 if k % 3 else 0.17, 0.01, gold)
				lx += lw + 0.03
			for sx in [-1, 1]:
				_b(p, 0.62 * sx, 0.44, 0.0, 0.02, 0.02, 0.26, dark)
				_b(p, 0.62 * sx, 0.39, -0.1, 0.02, 0.1, 0.02, dark)
		"letreiro_toldo": # 2 x 0,5 na parede: fachada de loja com letreiro em cima e toldo embaixo
			_b(p, 0, 0.42, -0.1, 1.96, 0.3, 0.05, c.darkened(0.3))
			_b(p, 0, 0.42, -0.07, 1.84, 0.22, 0.02, Color("f4ecd8"))
			var lx2 := -0.62
			for k in 9:
				var lw := 0.07 + _rnd(k + 30) * 0.06
				_b(p, lx2 + lw / 2.0, 0.42, -0.055, lw, 0.12, 0.01, c.darkened(0.3))
				lx2 += lw + 0.03
			_b(p, 0, 0.59, -0.09, 2.0, 0.04, 0.09, c.darkened(0.4))
			_awning(p, 2.0, c, -0.08)
		"placa_cafe": # 0,5 x 0,25 na parede: placa de bandeira com xícara
			_hanging_sign(p, c)
			for s in [-1, 1]:
				_cy(p, 0.05 * s, 0.0, 0.25, 0.012, 0.12, 0.12, Color("f4f1ea"), 0.8, 10, Basis(Vector3.BACK, PI / 2.0))
				_b(p, 0.05 * s, 0.0, 0.33, 0.012, 0.05, 0.04, Color("f4f1ea"))
				_b(p, 0.05 * s, -0.07, 0.25, 0.012, 0.015, 0.2, Color("f4f1ea"))
		"placa_padaria": # 0,5 x 0,25 na parede: placa de bandeira com pão
			_hanging_sign(p, c)
			for s in [-1, 1]:
				_sp(p, 0.05 * s, 0.0, 0.25, 0.03, 0.1, 0.22, Color("d9a35a"), 10)
				for k in 3:
					_b(p, 0.065 * s, 0.03, 0.19 + k * 0.06, 0.01, 0.02, 0.03, Color("8a5a2b"))
		"placa_flores": # 0,5 x 0,25 na parede: placa de bandeira com flor
			_hanging_sign(p, c)
			for s in [-1, 1]:
				for k in 5:
					var a := k * TAU / 5.0
					_sp(p, 0.05 * s, 0.03 + cos(a) * 0.045, 0.25 + sin(a) * 0.045, 0.02, 0.06, 0.06, Color("e57373"), 8)
				_sp(p, 0.055 * s, 0.03, 0.25, 0.02, 0.04, 0.04, Color("fdd835"), 8)
				_b(p, 0.05 * s, -0.07, 0.25, 0.012, 0.12, 0.015, Color("4f8a3a"))
		"floreira_janela": # 1 x 0,25 na parede: floreira embaixo da janela, com gerânios caindo
			for sx in [-1, 1]:
				_b(p, 0.35 * sx, 0.0, -0.06, 0.03, 0.1, 0.13, dark)
			_b(p, 0, 0.08, -0.02, 0.92, 0.14, 0.2, Color("b5654a"))
			_b(p, 0, 0.155, -0.02, 0.96, 0.02, 0.22, Color("c47a5a"))
			for k in 7:
				var fx := -0.39 + k * 0.13
				_sp(p, fx, 0.22, -0.03, 0.16, 0.13, 0.16, Color("3f7a36").lerp(Color("5a9a4a"), _rnd(k)), 8)
				_sp(p, fx + 0.02, 0.29, 0.0, 0.08, 0.07, 0.08, c.lightened(_rnd(k + 5) * 0.15), 8)
				if k % 2 == 0:
					_b(p, fx, 0.04, 0.085, 0.05, 0.12, 0.03, Color("4f8a3a"))
		"lampiao_parede": # 0,5 x 0,25 na parede: lampião de ferro (a peça 0 acende)
			_b(p, 0, 0.0, 0.12, 0.14, 0.18, 0.14, Color("ffe2a8"))
			_b(p, 0, 0.0, -0.11, 0.12, 0.24, 0.03, c)
			_b(p, 0, 0.12, 0.0, 0.025, 0.025, 0.24, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.075 * sx, 0.0, 0.12 + 0.075 * sz, 0.02, 0.2, 0.02, c)
			_cy(p, 0, 0.13, 0.12, 0.22, 0.08, 0.22, c, 0.3, 4, Basis(Vector3.UP, PI / 4.0))
			_cy(p, 0, -0.11, 0.12, 0.16, 0.04, 0.16, c, 1.0, 4, Basis(Vector3.UP, PI / 4.0))
			_sp(p, 0, 0.19, 0.12, 0.04, 0.04, 0.04, c)
		"condensadora": # 0,75 x 0,5 na parede: ar-condicionado de fora, nas mãos-francesas, com o cano
			for sx in [-1, 1]:
				_b(p, 0.28 * sx, -0.02, 0.0, 0.03, 0.03, 0.4, dark)
				_rb(p, 0.28 * sx, -0.12, -0.04, 0.03, 0.03, 0.26, dark, Basis(Vector3.RIGHT, -0.75))
			_b(p, 0, 0.2, 0.03, 0.7, 0.4, 0.3, c)
			_cy(p, -0.08, 0.2, 0.18, 0.3, 0.02, 0.3, Color("8d939b"), 1.0, 14, Basis(Vector3.RIGHT, PI / 2.0))
			for k in 4:
				_b(p, -0.08, 0.08 + k * 0.08, 0.19, 0.3, 0.01, 0.01, Color("6f747b"))
			_b(p, 0.24, 0.2, 0.185, 0.12, 0.3, 0.01, c.darkened(0.12))
			_b(p, 0.36, 0.1, -0.06, 0.03, 0.03, 0.14, Color("e8e4da"))
			_b(p, 0.36, -0.1, -0.1, 0.03, 0.4, 0.03, Color("e8e4da"))
		"sacada_ferro": # 1 x 0,5 na parede: sacadinha de ferro com piso de pedra e mãos-francesas
			_b(p, 0, 0.03, 0.1, 1.0, 0.06, 0.46, Color("cfc8bb"))
			for sx in [-1, 1]:
				_rb(p, 0.4 * sx, -0.1, -0.03, 0.04, 0.04, 0.3, Color("cfc8bb"), Basis(Vector3.RIGHT, -0.8))
			_b(p, 0, 0.58, 0.31, 1.0, 0.04, 0.04, c)
			_b(p, 0, 0.1, 0.31, 1.0, 0.025, 0.025, c)
			for sx in [-1, 1]:
				_b(p, 0.48 * sx, 0.58, 0.1, 0.04, 0.04, 0.44, c)
				_b(p, 0.48 * sx, 0.31, 0.31, 0.04, 0.56, 0.04, c)
				for k in 4:
					_b(p, 0.48 * sx, 0.33, -0.06 + k * 0.1, 0.02, 0.48, 0.02, c)
			for k in 13:
				_b(p, -0.42 + k * 0.07, 0.33, 0.31, 0.016, 0.48, 0.016, c)
			for k in 3:
				_cy(p, -0.3 + k * 0.3, 0.33, 0.315, 0.12, 0.12, 0.016, c, 1.0, 10, Basis(Vector3.RIGHT, PI / 2.0))
			for k in 2:
				var vx := -0.32 + k * 0.64
				_cy(p, vx, 0.15, 0.12, 0.14, 0.18, 0.14, Color("b5654a"), 1.2)
				_sp(p, vx, 0.3, 0.12, 0.2, 0.16, 0.2, Color("3f7a36"), 8)
				_sp(p, vx + 0.03, 0.36, 0.14, 0.08, 0.06, 0.08, Color(FLOWERS[k + 1]), 8)
		"cardapio_parede": # 0,75 x 0,25 na parede: quadro-negro de cardápio com moldura
			_b(p, 0, 0.3, -0.1, 0.66, 0.6, 0.04, c)
			_b(p, 0, 0.3, -0.077, 0.56, 0.5, 0.01, Color("2f3a33"))
			_b(p, 0, 0.5, -0.07, 0.3, 0.05, 0.004, Color("e8e4da"))
			for k in 6:
				_b(p, -0.05 + (k % 2) * 0.04, 0.42 - k * 0.055, -0.07, 0.3 - (k % 3) * 0.06, 0.02, 0.004, Color("e8e4da") if k % 3 else Color("f4c430"))
				_b(p, 0.2, 0.42 - k * 0.055, -0.07, 0.05, 0.02, 0.004, Color("e8e4da"))
		"relogio_bandeira": # 0,5 x 0,25 na parede: relógio de dupla face saindo da parede
			_b(p, 0, 0.1, -0.11, 0.1, 0.3, 0.03, c)
			_b(p, 0, 0.18, 0.02, 0.03, 0.03, 0.26, c)
			_b(p, 0, 0.02, 0.02, 0.03, 0.03, 0.26, c)
			_cy(p, 0, 0.1, 0.32, 0.36, 0.1, 0.36, c, 1.0, 16, Basis(Vector3.BACK, PI / 2.0))
			for s in [-1, 1]:
				_cy(p, 0.052 * s, 0.1, 0.32, 0.3, 0.008, 0.3, Color("f4f1ea"), 1.0, 16, Basis(Vector3.BACK, PI / 2.0))
				_b(p, 0.058 * s, 0.14, 0.32, 0.004, 0.09, 0.015, dark)
				_b(p, 0.058 * s, 0.1, 0.35, 0.004, 0.015, 0.07, dark)
			_sp(p, 0, 0.3, 0.32, 0.05, 0.06, 0.05, gold)
		"vaso_pendurado": # 0,5 x 0,25 na parede: vaso pendurado num braço de ferro, com folhagem caindo
			_b(p, 0, 0.3, -0.11, 0.06, 0.16, 0.02, dark)
			_b(p, 0, 0.36, 0.06, 0.02, 0.02, 0.36, dark)
			_rb(p, 0, 0.27, 0.0, 0.015, 0.015, 0.26, dark, Basis(Vector3.RIGHT, 0.75))
			for k in 3:
				var a := k * TAU / 3.0
				_rb(p, cos(a) * 0.05, 0.24, 0.2 + sin(a) * 0.05, 0.006, 0.24, 0.006, dark, Basis(Vector3.FORWARD, cos(a) * 0.2) * Basis(Vector3.RIGHT, sin(a) * 0.2))
			_cy(p, 0, 0.08, 0.2, 0.2, 0.14, 0.2, c, 1.25)
			_sp(p, 0, 0.17, 0.2, 0.26, 0.12, 0.26, Color("3f7a36"), 10)
			for k in 6:
				var a := k * TAU / 6.0
				_b(p, cos(a) * 0.12, 0.04 - _rnd(k) * 0.08, 0.2 + sin(a) * 0.12, 0.05, 0.22 + _rnd(k) * 0.12, 0.05, Color("4f8a3a").lerp(Color("6f9a4a"), _rnd(k + 3)))
		"poste_barbearia": # 0,25 x 0,25 na parede: poste listrado de barbearia
			_b(p, 0, 0.2, -0.11, 0.08, 0.5, 0.02, Color("c7ccd2"))
			_cy(p, 0, -0.03, 0.02, 0.13, 0.05, 0.13, Color("c7ccd2"))
			_cy(p, 0, 0.47, 0.02, 0.13, 0.05, 0.13, Color("c7ccd2"))
			for k in 9:
				_cy(p, 0, 0.02 + k * 0.045 + 0.0225, 0.02, 0.1, 0.045, 0.1, Color(["c0392b", "f4f1ea", "2e4a8a"][k % 3]))
			_sp(p, 0, 0.53, 0.02, 0.1, 0.1, 0.1, Color("c7ccd2"))
		_:
			var sz2 := Catalog.size_tiles(type)
			var h: float = def.get("h", 0.8)
			_b(p, 0, h / 2.0, 0, sz2.x, h, sz2.y, c)
	return p


# ---------- peças redondas e inclinadas (malhas pequenas, juntadas no bloco como os modelos de arquivo) ----------

const FLOWERS := ["e57373", "f8bbd0", "fdd835", "ba68c8", "f4f1ea", "ff8a65", "f06292"]
const FRUITS := ["e8873a", "c0392b", "7cb342", "f4c430", "8e3a59", "e57373"]
const BOOKS := ["2e5a8a", "c0504d", "e6c27a", "3d6b4a", "6b4a6b", "f4f1ea", "a8473a"]
const MAGS := ["e57373", "4f7ea8", "f4c430", "f4f1ea", "7cb342", "ba68c8", "ff8a65"]
const JARS := ["c0392b", "e8873a", "f4c430", "8e3a59", "7cb342"]
const TINS := ["c0392b", "2e5a8a", "e8c14a", "3d6b4a", "f4f1ea", "a8473a"]
const CLOTHES := ["c0504d", "f4f1ea", "4f7ea8", "e6c27a", "3d6b4a", "d99aa8", "2b2b2e", "8d939b"]

static var _units := {}


## Malha unitária (lado 1, centrada na origem): "box", "cyl:lados:topo" (cilindro em pé; topo =
## raio de cima / raio de baixo, menor que 1 vira cone) ou "ball:lados". Triângulos soltos com a
## frente no sentido horário, como as malhas do jogo.
static func _unit(key: String) -> Dictionary:
	if _units.has(key):
		return _units[key]
	var tris: Array = [] # [a, b, c, na, nb, nc]
	var kind := key.get_slice(":", 0)
	if kind == "box":
		for ax in 3:
			for sg in [-1.0, 1.0]:
				var nrm := Vector3.ZERO
				nrm[ax] = sg
				var u := Vector3.ZERO
				u[(ax + 1) % 3] = 0.5
				var w := Vector3.ZERO
				w[(ax + 2) % 3] = 0.5
				var c := nrm * 0.5
				tris.append([c - u - w, c + u - w, c + u + w, nrm, nrm, nrm])
				tris.append([c - u - w, c + u + w, c - u + w, nrm, nrm, nrm])
	elif kind == "cyl":
		var n := int(key.get_slice(":", 1))
		var top := float(key.get_slice(":", 2))
		var slope := 1.0 - top
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var b0 := Vector3(cos(a0) * 0.5, -0.5, sin(a0) * 0.5)
			var b1 := Vector3(cos(a1) * 0.5, -0.5, sin(a1) * 0.5)
			var t0 := Vector3(b0.x * top, 0.5, b0.z * top)
			var t1 := Vector3(b1.x * top, 0.5, b1.z * top)
			var n0 := Vector3(cos(a0), slope * 0.5, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), slope * 0.5, sin(a1)).normalized()
			tris.append([b0, b1, t1, n0, n1, n1])
			if top > 0.0:
				tris.append([b0, t1, t0, n0, n1, n0])
				tris.append([Vector3(0, 0.5, 0), t0, t1, Vector3.UP, Vector3.UP, Vector3.UP])
			tris.append([Vector3(0, -0.5, 0), b1, b0, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
	else: # ball
		var n := int(key.get_slice(":", 1))
		var rings := maxi(3, n / 2)
		var pt := func(i: int, j: int) -> Vector3:
			var th := PI * j / rings
			var ph := TAU * i / n
			return Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) * 0.5
		for i in n:
			for j in rings:
				var a: Vector3 = pt.call(i, j)
				var b: Vector3 = pt.call(i + 1, j)
				var c: Vector3 = pt.call(i + 1, j + 1)
				var d: Vector3 = pt.call(i, j + 1)
				if j > 0:
					tris.append([a, b, c, a * 2.0, b * 2.0, c * 2.0])
				if j < rings - 1:
					tris.append([a, c, d, a * 2.0, c * 2.0, d * 2.0])
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var na: Vector3 = t[3]
		var nb: Vector3 = t[4]
		var nc: Vector3 = t[5]
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0: # a frente é no sentido horário
			v.append_array([a, c, b])
			nn.append_array([na, nc, nb])
		else:
			v.append_array([a, b, c])
			nn.append_array([na, nb, nc])
	_units[key] = {"v": v, "n": nn}
	return _units[key]


## Peça de malha: a unitária `key` esticada em w x h x d, girada por `basis`, com centro em (x, y, z).
static func _mp(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, key: String, basis := Basis.IDENTITY) -> void:
	var u := _unit(key)
	var m := basis * Basis.from_scale(Vector3(w, h, d))
	var nm := m.inverse().transposed()
	var src: PackedVector3Array = u["v"]
	var srcn: PackedVector3Array = u["n"]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	v.resize(src.size())
	n.resize(src.size())
	var box := AABB()
	for i in src.size():
		v[i] = m * src[i]
		n[i] = (nm * srcn[i]).normalized()
		box = box.expand(v[i])
	p.append([Vector3(x, y, z), box.size.max(Vector3.ONE * 0.004), col, "", {"v": v, "n": n}])


## Cilindro (ou cone, com `top` < 1) w x h x d, em pé; `basis` deita ou gira.
static func _cy(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, top := 1.0, seg := 12, basis := Basis.IDENTITY) -> void:
	_mp(p, x, y, z, w, h, d, col, "cyl:%d:%.2f" % [seg, top], basis)


## Bola (elipsoide) w x h x d.
static func _sp(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, seg := 10) -> void:
	_mp(p, x, y, z, w, h, d, col, "ball:%d" % seg)


## Caixa girada (toldos, encostos, revistas inclinadas).
static func _rb(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color, basis: Basis) -> void:
	_mp(p, x, y, z, w, h, d, col, "box", basis)


## Maço de flores num balde: folhagem e cabecinhas de uma cor.
static func _bouquet(p: Array, x: float, y: float, z: float, seed: int) -> void:
	_sp(p, x, y, z, 0.24, 0.16, 0.22, Color("4f8a3a"), 8)
	var c := Color(FLOWERS[absi(seed) % FLOWERS.size()])
	for q in 5:
		var a := q * TAU / 5.0 + seed
		_sp(p, x + cos(a) * 0.06, y + 0.08 + (q % 2) * 0.03, z + sin(a) * 0.06, 0.08, 0.07, 0.08, c.lightened((q % 3) * 0.08), 6)


## Caixote de feira (w x d, fundo na altura y) cheio da fruta `fruit` (full = false: vazio).
static func _crate(p: Array, x: float, y: float, z: float, w: float, d: float, fruit: Color, seed: int, full := true) -> void:
	var wood := Color("b08a5a")
	_b(p, x, y + 0.01, z, w, 0.02, d, wood.darkened(0.15))
	for s in [-1, 1]:
		for k in 2:
			_b(p, x, y + 0.05 + k * 0.08, z + s * (d / 2.0 - 0.01), w, 0.05, 0.02, wood)
			_b(p, x + s * (w / 2.0 - 0.01), y + 0.05 + k * 0.08, z, 0.02, 0.05, d, wood)
		_b(p, x + s * (w / 2.0 - 0.02), y + 0.09, z + (d / 2.0 - 0.02), 0.04, 0.18, 0.04, wood.darkened(0.1))
		_b(p, x + s * (w / 2.0 - 0.02), y + 0.09, z - (d / 2.0 - 0.02), 0.04, 0.18, 0.04, wood.darkened(0.1))
	if not full:
		return
	var nx := int(w / 0.1)
	var nz := int(d / 0.1)
	for i in nx:
		for j in nz:
			var r := _rnd(seed * 31 + i * 7 + j)
			_sp(p, x - w / 2.0 + 0.06 + i * (w - 0.1) / maxf(1.0, nx - 1.0), y + 0.17 + r * 0.02, z - d / 2.0 + 0.06 + j * (d - 0.1) / maxf(1.0, nz - 1.0), 0.1, 0.09, 0.1, fruit.lightened(r * 0.15), 6)


## Toldo de parede w de largura: listras inclinadas saindo da parede, sanefa recortada na ponta e
## os braços de ferro. dy sobe ou desce tudo.
static func _awning(p: Array, w: float, c: Color, dy := 0.0) -> void:
	var white := Color("f4f1ea")
	var out := 0.6
	var drop := 0.26
	var ang := atan2(drop, out)
	var slope := sqrt(out * out + drop * drop)
	var n := maxi(4, int(round(w / 0.17)))
	var sw := w / n
	for k in n:
		var sx := -w / 2.0 + sw * (k + 0.5)
		var col := c if k % 2 == 0 else white
		_rb(p, sx, 0.21 + dy, -0.125 + out / 2.0, sw, 0.025, slope, col, Basis(Vector3.RIGHT, ang))
		_b(p, sx, 0.02 + dy, -0.125 + out, sw, 0.14 if k % 2 == 0 else 0.1, 0.02, col)
	for sx in [-1, 1]:
		_rb(p, sx * (w / 2.0 - 0.04), 0.06 + dy, -0.125 + out / 2.0 - 0.02, 0.02, 0.02, out * 1.05, Color("2b2b2e"), Basis(Vector3.RIGHT, -0.15))
	_b(p, 0, 0.34 + dy, -0.11, w, 0.04, 0.04, Color("2b2b2e"))


## Placa de bandeira: braço de ferro saindo da parede e a placa pendurada, de lado para a calçada.
## O desenho de cada loja vai em cima (centro da placa em y 0, z 0,25).
static func _hanging_sign(p: Array, c: Color) -> void:
	var dark := Color("2b2b2e")
	_b(p, 0, 0.18, -0.11, 0.04, 0.18, 0.03, dark)
	_b(p, 0, 0.2, 0.08, 0.025, 0.025, 0.4, dark)
	_rb(p, 0, 0.13, -0.03, 0.015, 0.015, 0.2, dark, Basis(Vector3.RIGHT, 0.6))
	_sp(p, 0, 0.2, 0.29, 0.03, 0.03, 0.03, Color("d4b24a"), 6)
	for sz in [0.12, 0.38]:
		_b(p, 0, 0.17, sz, 0.008, 0.06, 0.008, dark)
	_b(p, 0, 0.0, 0.25, 0.06, 0.3, 0.34, c)
	_b(p, 0, 0.0, 0.25, 0.075, 0.25, 0.29, Color("f4ecd8"))
