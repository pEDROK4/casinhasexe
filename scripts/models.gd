class_name Models
extends RefCounted
## Modelos 3D "quadradões" dos móveis: cada um é uma lista de caixas [centro, tamanho, cor].
## Coordenadas locais: origem no centro da base do móvel, y para cima, e a FRENTE é +z
## (o lado "para baixo" no 2D). Largura x profundidade = tamanho do móvel em tiles.
## Para criar/ajustar um móvel, mexa só aqui.


static func _b(p: Array, x: float, y: float, z: float, w: float, h: float, d: float, col: Color) -> void:
	p.append([Vector3(x, y, z), Vector3(w, h, d), col])


static func height(type: String) -> float:
	var top := 0.1
	for part in parts(type):
		top = maxf(top, part[0].y + part[1].y / 2.0)
	return top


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


static func _build(type: String, col_override := "", accent_override := "") -> Array:
	var def: Dictionary = Catalog.OBJECTS[type]
	var c := Color.html(col_override if col_override != "" else def["color"])
	var p: Array = []
	# cor de detalhe da variação: substitui a madeira e os tampos (quando o móvel tem)
	var wood := Color(accent_override if accent_override != "" else "8a6a46")
	var top_stone := Color(accent_override if accent_override != "" else "6a6f78")
	var top_light := Color(accent_override if accent_override != "" else "f2efe8")
	var white := Color("eef1f4")
	match type:
		"sofa": # 2 x 1
			_b(p, 0, 0.2, 0.05, 2, 0.4, 0.9, c)                  # base
			_b(p, 0, 0.5, 0.12, 1.6, 0.14, 0.72, c.lightened(0.2)) # assento
			_b(p, 0, 0.62, -0.38, 2, 0.62, 0.24, c.darkened(0.25)) # encosto
			_b(p, -0.9, 0.45, 0.05, 0.2, 0.5, 0.9, c.darkened(0.25)) # braços
			_b(p, 0.9, 0.45, 0.05, 0.2, 0.5, 0.9, c.darkened(0.25))
		"cama": # 1 x 2 (cabeceira em -z)
			_b(p, 0, 0.18, 0, 1, 0.3, 2, wood)
			_b(p, 0, 0.4, 0.06, 0.92, 0.16, 1.84, Color("f1ece4"))   # colchão
			_b(p, 0, 0.5, 0.4, 0.94, 0.07, 1.1, c)                    # coberta
			_b(p, 0, 0.52, -0.68, 0.7, 0.1, 0.34, Color.WHITE)        # travesseiro
			_b(p, 0, 0.55, -0.97, 1, 0.75, 0.06, wood)                # cabeceira
		"mesa": # 2 x 2
			_b(p, 0, 0.72, 0, 2, 0.08, 2, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.88 * sx, 0.34, 0.88 * sz, 0.12, 0.68, 0.12, c.darkened(0.3))
		"planta": # 1 x 1
			_b(p, 0, 0.16, 0, 0.4, 0.32, 0.4, Color("b5654a"))        # vaso
			_b(p, 0, 0.33, 0, 0.34, 0.03, 0.34, Color("4a3426"))      # terra
			_b(p, 0, 0.62, 0, 0.5, 0.55, 0.5, c)                      # folhagem
			_b(p, 0, 0.95, 0, 0.32, 0.3, 0.32, c.lightened(0.2))
			_b(p, 0.22, 0.72, 0.1, 0.25, 0.2, 0.25, c.darkened(0.15))
			_b(p, -0.2, 0.78, -0.1, 0.22, 0.2, 0.22, c.darkened(0.1))
		"vaso": # privada, 1 x 1
			_b(p, 0, 0.2, 0.12, 0.46, 0.4, 0.6, white)                # louça
			_b(p, 0, 0.42, 0.12, 0.5, 0.04, 0.62, Color("dfe3e8"))    # assento
			_b(p, 0, 0.55, -0.3, 0.5, 0.62, 0.2, white)               # caixa acoplada
			_b(p, 0, 0.88, -0.3, 0.1, 0.03, 0.1, Color("9aa3ad"))     # botão
		"banheira": # 2 x 1
			var shell := Color("f4f6f8")
			_b(p, 0, 0.1, 0, 1.8, 0.2, 0.8, shell)
			_b(p, 0, 0.27, 0.45, 2, 0.54, 0.1, shell)
			_b(p, 0, 0.27, -0.45, 2, 0.54, 0.1, shell)
			_b(p, 0.95, 0.27, 0, 0.1, 0.54, 0.8, shell)
			_b(p, -0.95, 0.27, 0, 0.1, 0.54, 0.8, shell)
			_b(p, 0, 0.4, 0, 1.76, 0.03, 0.76, c)                     # água
			_b(p, -0.8, 0.66, -0.4, 0.08, 0.24, 0.08, Color("aab2ba")) # torneira
		"tv": # 1 x 1
			_b(p, 0, 0.22, 0, 0.9, 0.44, 0.5, Color("6b4f33"))        # rack
			_b(p, 0, 0.5, 0, 0.15, 0.1, 0.1, Color("20242c"))
			_b(p, 0, 0.78, 0, 0.85, 0.5, 0.08, Color("20242c"))       # tela
			_b(p, 0, 0.78, 0.045, 0.76, 0.42, 0.01, Color("3a5a78"))
		"fogao": # 1 x 1
			_b(p, 0, 0.45, 0, 0.9, 0.9, 0.9, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.2 * sx, 0.915, 0.2 * sz, 0.26, 0.03, 0.26, Color("2a2a2e")) # bocas
			_b(p, 0, 0.4, 0.455, 0.7, 0.42, 0.03, c.darkened(0.25))   # porta do forno
			_b(p, 0, 0.42, 0.475, 0.5, 0.22, 0.01, Color("2a2a2e"))   # visor
			_b(p, -0.25, 0.8, 0.46, 0.06, 0.06, 0.04, Color("2a2a2e"))
			_b(p, 0.25, 0.8, 0.46, 0.06, 0.06, 0.04, Color("2a2a2e"))
		"geladeira": # 1 x 1
			_b(p, 0, 0.9, 0, 0.9, 1.8, 0.85, c)
			_b(p, 0, 1.2, 0.43, 0.86, 0.03, 0.02, Color("7d8590"))    # divisão das portas
			_b(p, 0.34, 1.5, 0.45, 0.04, 0.35, 0.04, Color("7d8590")) # puxadores
			_b(p, 0.34, 0.85, 0.45, 0.04, 0.35, 0.04, Color("7d8590"))
		"estante": # 2 x 1
			_b(p, 0, 0.85, -0.42, 2, 1.7, 0.06, wood)
			_b(p, -0.97, 0.85, 0, 0.06, 1.7, 0.9, wood)
			_b(p, 0.97, 0.85, 0, 0.06, 1.7, 0.9, wood)
			for y in [0.03, 0.5, 0.95, 1.4, 1.68]:
				_b(p, 0, y, 0, 1.88, 0.05, 0.88, wood.lightened(0.1))
			var cols := [Color("b94a48"), Color("4a6fa5"), Color("d1a54a"), Color("5b8a5b"), Color("8a5a9a")]
			var books := [[0.5, [-0.75, 0.12, 0.34], [-0.55, 0.1, 0.3], [-0.38, 0.14, 0.36], [0.4, 0.12, 0.3], [0.58, 0.1, 0.34]],
				[0.95, [-0.6, 0.12, 0.32], [-0.42, 0.14, 0.36], [0.1, 0.1, 0.3], [0.7, 0.12, 0.34]],
				[1.4, [-0.3, 0.12, 0.3], [0.2, 0.14, 0.34], [0.38, 0.1, 0.3]]]
			var k := 0
			for shelf in books:
				for i in range(1, shelf.size()):
					var bk: Array = shelf[i]
					_b(p, bk[0], shelf[0] + 0.025 + bk[2] / 2.0, 0.0, bk[1], bk[2], 0.5, cols[k % cols.size()])
					k += 1
		"carro": # 2 x 3 (frente em +z)
			_b(p, 0, 0.4, 0, 1.8, 0.5, 3, c)                          # carroceria
			_b(p, 0, 0.88, -0.2, 1.62, 0.3, 1.62, Color("8fbfe0"))    # vidros
			_b(p, 0, 1.06, -0.2, 1.6, 0.08, 1.6, c)                   # teto
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.93 * sx, 0.22, 0.95 * sz, 0.2, 0.44, 0.44, Color("1c1c1e")) # rodas
				_b(p, 0.6 * sx, 0.45, 1.51, 0.3, 0.14, 0.03, Color("ffe9a8"))           # faróis
				_b(p, 0.6 * sx, 0.45, -1.51, 0.3, 0.12, 0.03, Color("a02020"))          # lanternas
		"poltrona": # 1 x 1
			_b(p, 0, 0.18, 0, 0.9, 0.36, 0.9, c)
			_b(p, 0, 0.42, 0.1, 0.66, 0.12, 0.62, c.lightened(0.2))
			_b(p, 0, 0.6, -0.36, 0.9, 0.6, 0.18, c.darkened(0.25))
			_b(p, -0.4, 0.42, 0.02, 0.12, 0.4, 0.8, c.darkened(0.25))
			_b(p, 0.4, 0.42, 0.02, 0.12, 0.4, 0.8, c.darkened(0.25))
		"sofa3": # 3 x 1
			_b(p, 0, 0.2, 0.05, 3, 0.4, 0.9, c)
			for sx in [-1, 0, 1]:
				_b(p, 0.95 * sx, 0.5, 0.12, 0.9, 0.14, 0.72, c.lightened(0.2))
			_b(p, 0, 0.62, -0.38, 3, 0.62, 0.24, c.darkened(0.25))
			_b(p, -1.4, 0.45, 0.05, 0.2, 0.5, 0.9, c.darkened(0.25))
			_b(p, 1.4, 0.45, 0.05, 0.2, 0.5, 0.9, c.darkened(0.25))
		"mesa_centro": # 2 x 1
			_b(p, 0, 0.38, 0, 1.8, 0.06, 0.8, c)
			_b(p, 0, 0.14, 0, 1.6, 0.04, 0.6, c.darkened(0.2))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.82 * sx, 0.18, 0.32 * sz, 0.08, 0.36, 0.08, c.darkened(0.3))
		"rack": # 2 x 1
			_b(p, 0, 0.3, 0, 2, 0.6, 0.7, c)
			_b(p, -0.5, 0.3, 0.355, 0.9, 0.5, 0.02, c.darkened(0.25))
			_b(p, 0.5, 0.3, 0.355, 0.9, 0.5, 0.02, c.darkened(0.25))
			_b(p, 0, 0.62, 0, 2.05, 0.04, 0.75, c.lightened(0.15))
		"luminaria": # 1 x 1
			_b(p, 0, 0.03, 0, 0.35, 0.06, 0.35, Color("333338"))
			_b(p, 0, 0.8, 0, 0.06, 1.5, 0.06, Color("333338"))
			_b(p, 0, 1.55, 0, 0.42, 0.32, 0.42, c)
		"piano": # 2 x 1 (teclado na frente)
			_b(p, 0, 0.55, -0.15, 2, 1.1, 0.5, c)
			_b(p, 0, 0.74, 0.28, 1.9, 0.06, 0.4, c)
			_b(p, 0, 0.78, 0.3, 1.7, 0.03, 0.3, Color("f4f4f4"))
			for sx in [-1, 1]:
				_b(p, 0.9 * sx, 0.36, 0.28, 0.1, 0.72, 0.36, c.lightened(0.1))
		"lareira": # 2 x 1 (abertura na frente)
			_b(p, 0, 0.6, -0.12, 2, 1.2, 0.66, c)
			_b(p, 0, 0.36, 0.22, 0.9, 0.62, 0.02, Color("1d1d1d"))
			_b(p, 0, 0.2, 0.2, 0.55, 0.25, 0.1, Color("e8872a"))
			_b(p, 0, 1.24, -0.05, 2.2, 0.08, 0.9, c.darkened(0.25))
		"cadeira": # 1 x 1
			_b(p, 0, 0.45, 0.05, 0.62, 0.06, 0.62, c)
			_b(p, 0, 0.78, -0.26, 0.62, 0.5, 0.06, c.darkened(0.15))
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.26 * sx, 0.22, 0.05 + 0.26 * sz, 0.06, 0.44, 0.06, c.darkened(0.3))
		"pia": # 2 x 1 (cuba na esquerda)
			_b(p, 0, 0.4, 0, 2, 0.8, 0.9, c)
			_b(p, 0, 0.82, 0, 2.02, 0.05, 0.95, top_stone)
			_b(p, -0.45, 0.85, 0.02, 0.7, 0.03, 0.55, Color("aab4bf"))
			_b(p, -0.45, 1.0, -0.3, 0.06, 0.3, 0.06, Color("c7ccd2"))
			_b(p, -0.45, 1.13, -0.2, 0.06, 0.05, 0.25, Color("c7ccd2"))
			_b(p, -0.5, 0.4, 0.455, 0.9, 0.7, 0.02, c.darkened(0.15))
			_b(p, 0.5, 0.4, 0.455, 0.9, 0.7, 0.02, c.darkened(0.15))
		"balcao": # 1 x 1
			_b(p, 0, 0.4, 0, 0.95, 0.8, 0.9, c)
			_b(p, 0, 0.82, 0, 1, 0.05, 0.95, top_stone)
			_b(p, 0, 0.4, 0.455, 0.8, 0.7, 0.02, c.darkened(0.15))
		"armario": # 1 x 1
			_b(p, 0, 0.9, -0.12, 0.95, 1.8, 0.7, c)
			_b(p, 0, 0.9, 0.24, 0.9, 1.7, 0.02, c.darkened(0.15))
			_b(p, 0.35, 0.9, 0.26, 0.04, 0.3, 0.03, Color("7d8590"))
		"ilha": # 3 x 1
			_b(p, 0, 0.4, 0, 2.9, 0.8, 0.85, c)
			_b(p, 0, 0.85, 0, 3, 0.06, 1, top_light)
			for sx in [-1, 0, 1]:
				_b(p, 0.95 * sx, 0.4, 0.43, 0.8, 0.7, 0.02, c.darkened(0.15))
		"cama_casal": # 2 x 2 (cabeceira em -z)
			var wd := wood
			_b(p, 0, 0.18, 0, 2, 0.3, 2, wd)
			_b(p, 0, 0.4, 0.06, 1.9, 0.16, 1.84, Color("f1ece4"))
			_b(p, 0, 0.5, 0.4, 1.94, 0.07, 1.1, c)
			_b(p, -0.5, 0.52, -0.68, 0.7, 0.1, 0.34, Color.WHITE)
			_b(p, 0.5, 0.52, -0.68, 0.7, 0.1, 0.34, Color.WHITE)
			_b(p, 0, 0.55, -0.97, 2, 0.75, 0.06, wd)
		"guarda_roupa": # 2 x 1
			_b(p, 0, 0.95, 0, 2, 1.9, 0.8, c)
			_b(p, -0.5, 0.95, 0.405, 0.95, 1.8, 0.02, c.darkened(0.2))
			_b(p, 0.5, 0.95, 0.405, 0.95, 1.8, 0.02, c.darkened(0.2))
			_b(p, -0.08, 0.95, 0.43, 0.04, 0.3, 0.03, Color("d4b24a"))
			_b(p, 0.08, 0.95, 0.43, 0.04, 0.3, 0.03, Color("d4b24a"))
		"criado": # 1 x 1
			_b(p, 0, 0.25, 0, 0.62, 0.5, 0.62, c)
			_b(p, 0, 0.32, 0.315, 0.5, 0.2, 0.02, c.darkened(0.2))
			_b(p, 0, 0.32, 0.34, 0.1, 0.04, 0.03, Color("d4b24a"))
		"comoda": # 2 x 1
			_b(p, 0, 0.4, 0, 1.9, 0.8, 0.7, c)
			for sx in [-1, 1]:
				_b(p, 0.46 * sx, 0.6, 0.355, 0.85, 0.28, 0.02, c.darkened(0.2))
				_b(p, 0.46 * sx, 0.25, 0.355, 0.85, 0.28, 0.02, c.darkened(0.2))
			_b(p, 0, 0.82, 0, 2, 0.05, 0.78, c.lightened(0.15))
		"escrivaninha": # 2 x 1
			_b(p, 0, 0.72, 0, 2, 0.06, 0.9, c)
			_b(p, -0.92, 0.36, 0, 0.08, 0.72, 0.85, c.darkened(0.25))
			_b(p, 0.92, 0.36, 0, 0.08, 0.72, 0.85, c.darkened(0.25))
			_b(p, 0, 0.95, -0.3, 0.6, 0.4, 0.05, Color("20242c"))
			_b(p, 0, 0.95, -0.27, 0.54, 0.34, 0.01, Color("3a5a78"))
			_b(p, 0, 0.77, 0.12, 0.5, 0.03, 0.18, Color("9aa3ad"))
		"pia_banheiro": # 1 x 1
			_b(p, 0, 0.3, -0.12, 0.24, 0.6, 0.24, c)
			_b(p, 0, 0.78, -0.08, 0.64, 0.16, 0.5, c)
			_b(p, 0, 0.88, -0.06, 0.5, 0.03, 0.38, Color("d6dde3"))
			_b(p, 0, 0.98, -0.3, 0.05, 0.16, 0.05, Color("aab2ba"))
		"box": # 1 x 1 (frente aberta)
			_b(p, 0, 0.05, 0, 0.95, 0.1, 0.95, Color("f2f4f6"))
			_b(p, -0.46, 0.95, 0, 0.04, 1.8, 0.95, c)
			_b(p, 0, 0.95, -0.46, 0.95, 1.8, 0.04, c)
			_b(p, 0, 1.7, -0.34, 0.16, 0.04, 0.16, Color("aab2ba"))
			_b(p, 0, 1.2, -0.43, 0.04, 1.0, 0.04, Color("aab2ba"))
		"lavadora": # 1 x 1
			_b(p, 0, 0.45, 0, 0.9, 0.9, 0.85, c)
			_b(p, 0, 0.42, 0.435, 0.5, 0.5, 0.03, Color("7ea3b8"))
			_b(p, 0, 0.82, 0.435, 0.8, 0.1, 0.03, Color("b8c0c8"))
		"arvore": # 2 x 2
			_b(p, 0, 0.6, 0, 0.3, 1.2, 0.3, Color("6b4a2b"))
			_b(p, 0, 1.5, 0, 1.5, 0.8, 1.5, c)
			_b(p, 0, 2.1, 0, 1.1, 0.7, 1.1, c.lightened(0.12))
			_b(p, 0, 2.6, 0, 0.6, 0.5, 0.6, c.lightened(0.25))
		"arbusto": # 1 x 1
			_b(p, 0, 0.35, 0, 0.85, 0.7, 0.85, c)
			_b(p, 0, 0.75, 0, 0.6, 0.3, 0.6, c.lightened(0.15))
			_b(p, 0.28, 0.5, 0.2, 0.3, 0.3, 0.3, c.darkened(0.12))
		"churrasqueira": # 1 x 1: base de tijolo, bancada, fogo, coifa e chaminé
			var brick := c
			_b(p, 0, 0.4, 0.1, 0.9, 0.8, 0.7, brick)                        # base
			_b(p, 0, 0.82, 0.1, 0.95, 0.04, 0.75, Color("6a6f78"))          # bancada de granito
			_b(p, 0, 1.05, -0.15, 0.9, 0.5, 0.2, brick)                    # fundo do fogo
			_b(p, 0.42, 1.05, 0.05, 0.06, 0.5, 0.3, brick)                 # laterais
			_b(p, -0.42, 1.05, 0.05, 0.06, 0.5, 0.3, brick)
			_b(p, 0, 0.9, 0.1, 0.7, 0.02, 0.5, Color("2b2b2e"))             # grelha
			_b(p, 0, 0.86, 0.05, 0.6, 0.03, 0.4, Color("e8572a"))           # brasa
			_b(p, 0, 1.4, -0.05, 0.9, 0.2, 0.6, brick.darkened(0.15))      # coifa
			_b(p, 0, 1.9, -0.2, 0.35, 0.9, 0.3, brick.darkened(0.15))      # chaminé
			_b(p, 0, 0.4, 0.455, 0.6, 0.5, 0.02, brick.darkened(0.25))     # portinha da lenha
		"espreguicadeira": # 1 x 2 (cabeceira em -z)
			_b(p, 0, 0.2, 0.2, 0.7, 0.05, 1.25, Color("b88a56"))
			_b(p, 0, 0.26, 0.2, 0.62, 0.08, 1.2, c)
			_b(p, 0, 0.36, -0.7, 0.62, 0.12, 0.55, c.darkened(0.12))
			for sx in [-1, 1]:
				_b(p, 0.3 * sx, 0.1, 0.7, 0.05, 0.2, 0.05, Color("b88a56"))
				_b(p, 0.3 * sx, 0.1, -0.2, 0.05, 0.2, 0.05, Color("b88a56"))
		"mesa_piquenique": # 2 x 2
			_b(p, 0, 0.75, 0, 2, 0.06, 0.8, c)
			_b(p, 0, 0.42, -0.75, 2, 0.08, 0.3, c.darkened(0.12))
			_b(p, 0, 0.42, 0.75, 2, 0.08, 0.3, c.darkened(0.12))
			for sx in [-1, 1]:
				_b(p, 0.8 * sx, 0.38, 0, 0.08, 0.76, 1.7, c.darkened(0.3))
		"caixa_correio": # 1 x 1
			_b(p, 0, 0.5, 0, 0.08, 1.0, 0.08, Color("6b4a2b"))
			_b(p, 0, 1.12, 0, 0.36, 0.3, 0.5, c)
			_b(p, 0.2, 1.22, 0, 0.03, 0.2, 0.06, Color("f1c40f"))
		"poste": # 1 x 1
			_b(p, 0, 0.1, 0, 0.3, 0.2, 0.3, Color("333338"))
			_b(p, 0, 1.3, 0, 0.08, 2.4, 0.08, Color("333338"))
			_b(p, 0, 2.6, 0, 0.3, 0.2, 0.3, c)
			_b(p, 0, 2.74, 0, 0.36, 0.06, 0.36, Color("333338"))
		"casinha_cachorro": # 1 x 1 (porta na frente)
			_b(p, 0, 0.3, 0, 0.8, 0.6, 0.8, c)
			_b(p, 0, 0.7, 0, 0.96, 0.12, 0.96, Color("7a3b2a"))
			_b(p, 0, 0.82, 0, 0.7, 0.12, 0.7, Color("7a3b2a"))
			_b(p, 0, 0.26, 0.405, 0.34, 0.44, 0.02, Color("1d1d1d"))
		"escada_piscina": # 1 x 1: a parte de trás (-z) fica no deque, a frente (+z) desce na água
			for sx in [-1, 1]:
				_b(p, 0.32 * sx, 0.35, 0.18, 0.06, 0.7, 0.06, c)    # tubo que entra na água
				_b(p, 0.32 * sx, 0.45, -0.36, 0.06, 0.9, 0.06, c)   # tubo no deque
				_b(p, 0.32 * sx, 0.88, -0.09, 0.06, 0.06, 0.6, c)   # curva de cima
			for y in [0.05, 0.25, 0.45]:
				_b(p, 0, y, 0.18, 0.64, 0.04, 0.16, c.darkened(0.25)) # degraus
		"boia_anel": # 1 x 1: anel listrado vermelho e branco
			_b(p, 0, 0.1, 0.32, 0.82, 0.18, 0.18, c)
			_b(p, 0, 0.1, -0.32, 0.82, 0.18, 0.18, c)
			_b(p, 0.32, 0.1, 0, 0.18, 0.18, 0.46, Color.WHITE)
			_b(p, -0.32, 0.1, 0, 0.18, 0.18, 0.46, Color.WHITE)
			_b(p, 0, 0.1, 0.32, 0.22, 0.19, 0.19, Color.WHITE)
			_b(p, 0, 0.1, -0.32, 0.22, 0.19, 0.19, Color.WHITE)
		"boia_colchao": # 1 x 2: colchão inflável com gomos e travesseiro (-z)
			_b(p, 0, 0.08, 0, 0.86, 0.16, 1.84, c)
			for z in [-0.25, 0.15, 0.55]:
				_b(p, 0, 0.165, z, 0.86, 0.03, 0.08, c.darkened(0.2))
			_b(p, 0, 0.2, -0.7, 0.8, 0.12, 0.34, c.lightened(0.35))
		"boia_flamingo": # 1 x 1: o pescoço fica atrás e a cabeça olha para a frente (+z)
			_b(p, 0, 0.1, 0.05, 0.72, 0.2, 0.72, c)                    # corpo
			_b(p, 0.32, 0.2, 0.05, 0.1, 0.14, 0.42, c.lightened(0.2))  # asas
			_b(p, -0.32, 0.2, 0.05, 0.1, 0.14, 0.42, c.lightened(0.2))
			_b(p, 0, 0.26, 0.38, 0.3, 0.16, 0.12, c.darkened(0.1))     # rabo
			_b(p, 0, 0.5, -0.24, 0.14, 0.62, 0.14, c)                  # pescoço
			_b(p, 0, 0.82, -0.14, 0.16, 0.16, 0.34, c.lightened(0.1))  # cabeça
			_b(p, 0, 0.78, 0.07, 0.08, 0.08, 0.12, Color("2b2b2b"))     # bico
		# ---------- em cima de móveis ----------
		"vaso_pequeno": # 0,5 x 0,5
			_b(p, 0, 0.08, 0, 0.22, 0.16, 0.22, Color("b5654a"))
			_b(p, 0, 0.165, 0, 0.18, 0.01, 0.18, Color("4a3426"))
			_b(p, 0, 0.26, 0, 0.3, 0.2, 0.3, c)
			_b(p, 0, 0.39, 0, 0.18, 0.1, 0.18, c.lightened(0.2))
		"livros": # 0,5 x 0,25 (pilha)
			_b(p, 0, 0.025, 0, 0.42, 0.05, 0.22, c)
			_b(p, 0.02, 0.075, 0, 0.38, 0.05, 0.2, Color("4a6fa5"))
			_b(p, -0.02, 0.12, 0, 0.4, 0.04, 0.21, Color("d1a54a"))
		"tv_mesa": # 1 x 0,5
			_b(p, 0, 0.02, 0, 0.32, 0.04, 0.22, c)
			_b(p, 0, 0.09, -0.02, 0.06, 0.1, 0.04, c)
			_b(p, 0, 0.4, -0.03, 0.95, 0.56, 0.05, c)
			_b(p, 0, 0.4, 0.0, 0.88, 0.49, 0.01, Color("3a5a78"))
		"abajur": # 0,5 x 0,5
			_b(p, 0, 0.03, 0, 0.22, 0.06, 0.22, Color("6b4f33"))
			_b(p, 0, 0.2, 0, 0.04, 0.3, 0.04, Color("6b4f33"))
			_b(p, 0, 0.44, 0, 0.32, 0.2, 0.32, c)
		"fruteira": # 0,5 x 0,5
			_b(p, 0, 0.05, 0, 0.42, 0.1, 0.42, c)
			_b(p, -0.08, 0.14, -0.05, 0.1, 0.1, 0.1, Color("c0392b"))
			_b(p, 0.08, 0.14, 0.05, 0.1, 0.1, 0.1, Color("e67e22"))
			_b(p, 0.07, 0.145, -0.08, 0.09, 0.09, 0.09, Color("7cb342"))
			_b(p, -0.05, 0.14, 0.09, 0.14, 0.07, 0.06, Color("f1c40f"))
		"notebook": # 0,5 x 0,5 (tela atrás)
			_b(p, 0, 0.015, 0.05, 0.42, 0.03, 0.3, c)
			_b(p, 0, 0.16, -0.12, 0.42, 0.28, 0.02, c.darkened(0.4))
			_b(p, 0, 0.16, -0.108, 0.38, 0.24, 0.005, Color("3a5a78"))
		"cooktop": # 0,75 x 0,5: vidro preto, 4 bocas e os botões na frente
			_b(p, 0, 0.015, 0, 0.72, 0.03, 0.48, c)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_b(p, 0.18 * sx, 0.032, -0.03 + 0.1 * sz, 0.16, 0.005, 0.16, Color("55555c"))   # boca
					_b(p, 0.18 * sx, 0.035, -0.03 + 0.1 * sz, 0.07, 0.004, 0.07, Color("8a2f2f"))   # centro
			for k in 4:
				_b(p, -0.15 + k * 0.1, 0.034, 0.19, 0.04, 0.008, 0.04, Color("c7ccd2"))        # botões
		"micro_ondas": # 0,75 x 0,5 (porta na frente)
			_b(p, 0, 0.16, 0, 0.7, 0.32, 0.45, c)
			_b(p, -0.08, 0.16, 0.226, 0.45, 0.26, 0.01, Color("2a2a2e"))
			_b(p, 0.25, 0.16, 0.226, 0.14, 0.26, 0.01, Color("9aa3ad"))
		# ---------- presos na parede (a parede fica em -z; a frente em +z) ----------
		"arandela": # 0,5 x 0,25
			_b(p, 0, 0.1, -0.11, 0.14, 0.2, 0.03, Color("6b4f33"))
			_b(p, 0, 0.12, -0.05, 0.04, 0.04, 0.1, Color("6b4f33"))
			_b(p, 0, 0.12, 0.03, 0.2, 0.15, 0.16, c)
		"armario_parede": # 1 x 0,5
			_b(p, 0, 0.27, 0, 0.96, 0.54, 0.48, c)
			_b(p, -0.24, 0.27, 0.245, 0.45, 0.5, 0.01, c.darkened(0.15))
			_b(p, 0.24, 0.27, 0.245, 0.45, 0.5, 0.01, c.darkened(0.15))
			_b(p, -0.04, 0.12, 0.25, 0.03, 0.1, 0.02, Color("7d8590"))
			_b(p, 0.04, 0.12, 0.25, 0.03, 0.1, 0.02, Color("7d8590"))
		"tv_parede": # 1,5 x 0,25
			_b(p, 0, 0.3, -0.08, 1.45, 0.6, 0.06, c)
			_b(p, 0, 0.3, -0.045, 1.35, 0.52, 0.01, Color("3a5a78"))
		"quadro": # 1 x 0,25
			_b(p, 0, 0.25, -0.1, 0.8, 0.5, 0.04, Color("8a6a46"))
			_b(p, 0, 0.25, -0.078, 0.68, 0.38, 0.01, c)
			_b(p, -0.1, 0.17, -0.072, 0.42, 0.12, 0.005, Color("5a9a58"))
			_b(p, 0.18, 0.33, -0.072, 0.1, 0.1, 0.005, Color("f1c40f"))
		"prateleira": # 1 x 0,25 (com livros e um vasinho)
			_b(p, -0.35, 0.06, -0.08, 0.04, 0.12, 0.08, c.darkened(0.3))
			_b(p, 0.35, 0.06, -0.08, 0.04, 0.12, 0.08, c.darkened(0.3))
			_b(p, 0, 0.14, 0, 0.95, 0.04, 0.24, c)
			_b(p, -0.3, 0.25, 0, 0.07, 0.18, 0.16, Color("b94a48"))
			_b(p, -0.21, 0.24, 0, 0.07, 0.16, 0.16, Color("4a6fa5"))
			_b(p, -0.12, 0.25, 0, 0.07, 0.18, 0.16, Color("d1a54a"))
			_b(p, 0.25, 0.22, 0, 0.12, 0.12, 0.12, Color("eef1f4"))
		"espelho": # 0,5 x 0,25
			_b(p, 0, 0.35, -0.1, 0.44, 0.7, 0.03, c)
			_b(p, 0, 0.35, -0.083, 0.38, 0.64, 0.005, Color("d6eef8"))
		"relogio": # 0,5 x 0,25
			_b(p, 0, 0.13, -0.1, 0.26, 0.26, 0.04, c)
			_b(p, 0, 0.13, -0.078, 0.22, 0.22, 0.005, Color.WHITE)
			_b(p, 0, 0.16, -0.074, 0.02, 0.08, 0.003, Color("2b2b2b"))
			_b(p, 0.03, 0.13, -0.074, 0.07, 0.02, 0.003, Color("2b2b2b"))
		# ---------- itens novos (gerados) ----------
		"laranjeira": # árvore de fruta 2x2
			_b(p, 0, 0.45, 0, 0.3, 0.9, 0.3, Color("7a5230"))
			_b(p, 0, 1.3, 0, 1.6, 0.8, 1.6, Color("3f8f3a"))
			_b(p, 0, 1.9, 0, 1.152, 0.6, 1.152, Color("3f8f3a").lightened(0.12))
			_b(p, 0, 2.3, 0, 0.64, 0.35, 0.64, Color("3f8f3a").lightened(0.22))
			_b(p, 0.84, 1.2, 0.3, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, -0.84, 1.45, -0.25, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, 0.3, 1.35, 0.84, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, -0.35, 1.15, -0.84, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, 0.84, 1.5, -0.4, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, -0.84, 1.2, 0.35, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, 0.616, 1.9, 0, 0.14, 0.14, 0.14, Color("e67e22"))
			_b(p, 0, 1.95, -0.616, 0.14, 0.14, 0.14, Color("e67e22"))
		"macieira": # árvore de fruta 2x2
			_b(p, 0, 0.5, 0, 0.3, 1, 0.3, Color("7a5230"))
			_b(p, 0, 1.4, 0, 1.7, 0.8, 1.7, Color("4f9a58"))
			_b(p, 0, 2, 0, 1.224, 0.6, 1.224, Color("4f9a58").lightened(0.12))
			_b(p, 0, 2.4, 0, 0.68, 0.35, 0.68, Color("4f9a58").lightened(0.22))
			_b(p, 0.89, 1.3, 0.3, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, -0.89, 1.55, -0.25, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, 0.3, 1.45, 0.89, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, -0.35, 1.25, -0.89, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, 0.89, 1.6, -0.4, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, -0.89, 1.3, 0.35, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, 0.652, 2, 0, 0.14, 0.14, 0.14, Color("c0392b"))
			_b(p, 0, 2.05, -0.652, 0.14, 0.14, 0.14, Color("c0392b"))
		"mangueira": # árvore de fruta 2x2
			_b(p, 0, 0.55, 0, 0.3, 1.1, 0.3, Color("7a5230"))
			_b(p, 0, 1.5, 0, 1.9, 0.8, 1.9, Color("2f7d32"))
			_b(p, 0, 2.1, 0, 1.368, 0.6, 1.368, Color("2f7d32").lightened(0.12))
			_b(p, 0, 2.5, 0, 0.76, 0.35, 0.76, Color("2f7d32").lightened(0.22))
			_b(p, 0.99, 1.4, 0.3, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, -0.99, 1.65, -0.25, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, 0.3, 1.55, 0.99, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, -0.35, 1.35, -0.99, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, 0.99, 1.7, -0.4, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, -0.99, 1.4, 0.35, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, 0.724, 2.1, 0, 0.12, 0.18, 0.12, Color("f4b400"))
			_b(p, 0, 2.15, -0.724, 0.12, 0.18, 0.12, Color("f4b400"))
		"limoeiro": # árvore de fruta 2x2
			_b(p, 0, 0.4, 0, 0.3, 0.8, 0.3, Color("7a5230"))
			_b(p, 0, 1.2, 0, 1.4, 0.8, 1.4, Color("3e8e41"))
			_b(p, 0, 1.8, 0, 1.008, 0.6, 1.008, Color("3e8e41").lightened(0.12))
			_b(p, 0, 2.2, 0, 0.56, 0.35, 0.56, Color("3e8e41").lightened(0.22))
			_b(p, 0.74, 1.1, 0.3, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, -0.74, 1.35, -0.25, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, 0.3, 1.25, 0.74, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, -0.35, 1.05, -0.74, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, 0.74, 1.4, -0.4, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, -0.74, 1.1, 0.35, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, 0.544, 1.8, 0, 0.12, 0.12, 0.12, Color("cddc39"))
			_b(p, 0, 1.85, -0.544, 0.12, 0.12, 0.12, Color("cddc39"))
		"jabuticabeira": # frutas no tronco
			_b(p, 0, 0.5, 0, 0.3, 1, 0.3, Color("7a5230"))
			_b(p, 0, 1.4, 0, 1.6, 0.8, 1.6, Color("2e6b2f"))
			_b(p, 0, 2, 0, 1.152, 0.6, 1.152, Color("2e6b2f").lightened(0.12))
			_b(p, 0, 2.4, 0, 0.64, 0.35, 0.64, Color("2e6b2f").lightened(0.22))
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
			_b(p, 0, 0.62, 0, 1.6, 0.03, 1.6, c)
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
			_b(p, 0, 0.72, 0, 1.26, 0.03, 1.26, c)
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
			_b(p, 0, 0.55, 0.12, 0.45, 0.8, 0.03, Color("8fd3ff"))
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
			_b(p, 0, 0.069, 0, 0.3, 0.004, -0.2, c.darkened(0.1))
		"puff":
			_b(p, 0, 0.2, 0, 0.6, 0.4, 0.6, c)
			_b(p, 0, 0.41, 0, 0.55, 0.03, 0.55, c.lightened(0.2))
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
		"sofa_l": # chaise na direita
			_b(p, 0, 0.2, -0.45, 3, 0.4, 0.9, c)
			_b(p, 1.05, 0.2, 0.45, 0.9, 0.4, 0.9, c)
			_b(p, -0.5, 0.5, -0.4, 1.9, 0.14, 0.72, c.lightened(0.18))
			_b(p, 1, 0.5, 0.05, 0.9, 0.14, 1.6, c.lightened(0.18))
			_b(p, 0, 0.62, -0.88, 3, 0.62, 0.24, c.darkened(0.2))
			_b(p, -1.4, 0.45, -0.45, 0.2, 0.5, 0.9, c.darkened(0.2))
		"poltrona_moderna":
			_b(p, 0, 0.35, 0.05, 0.75, 0.12, 0.7, c)
			_b(p, 0, 0.65, -0.3, 0.75, 0.5, 0.1, c.darkened(0.1))
			_b(p, 0.32, 0.15, 0.28, 0.04, 0.3, 0.04, Color("2b2b2e"))
			_b(p, -0.32, 0.15, 0.28, 0.04, 0.3, 0.04, Color("2b2b2e"))
			_b(p, 0.32, 0.15, -0.28, 0.04, 0.3, 0.04, Color("2b2b2e"))
			_b(p, -0.32, 0.15, -0.28, 0.04, 0.3, 0.04, Color("2b2b2e"))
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
			_b(p, 0, 0.51, 0, 0.42, 0.03, 0.42, c.darkened(0.15))
			_b(p, 0.08, 0.54, 0.05, 0.15, 0.05, 0.1, Color("2e86c1"))
		"lixeira":
			_b(p, 0, 0.15, 0, 0.2, 0.3, 0.2, c)
			_b(p, 0, 0.31, 0, 0.22, 0.02, 0.22, c.darkened(0.2))
		_:
			var sz2 := Catalog.size_tiles(type)
			var h: float = def.get("h", 0.8)
			_b(p, 0, h / 2.0, 0, sz2.x, h, sz2.y, c)
	return p
