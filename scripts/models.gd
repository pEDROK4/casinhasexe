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


static func _build(type: String, col_override := "") -> Array:
	var def: Dictionary = Catalog.OBJECTS[type]
	var c := Color.html(col_override if col_override != "" else def["color"])
	var p: Array = []
	var wood := Color("8a6a46")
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
			_b(p, 0, 0.82, 0, 2.02, 0.05, 0.95, Color("6a6f78"))
			_b(p, -0.45, 0.85, 0.02, 0.7, 0.03, 0.55, Color("aab4bf"))
			_b(p, -0.45, 1.0, -0.3, 0.06, 0.3, 0.06, Color("c7ccd2"))
			_b(p, -0.45, 1.13, -0.2, 0.06, 0.05, 0.25, Color("c7ccd2"))
			_b(p, -0.5, 0.4, 0.455, 0.9, 0.7, 0.02, c.darkened(0.15))
			_b(p, 0.5, 0.4, 0.455, 0.9, 0.7, 0.02, c.darkened(0.15))
		"balcao": # 1 x 1
			_b(p, 0, 0.4, 0, 0.95, 0.8, 0.9, c)
			_b(p, 0, 0.82, 0, 1, 0.05, 0.95, Color("6a6f78"))
			_b(p, 0, 0.4, 0.455, 0.8, 0.7, 0.02, c.darkened(0.15))
		"armario": # 1 x 1
			_b(p, 0, 0.9, -0.12, 0.95, 1.8, 0.7, c)
			_b(p, 0, 0.9, 0.24, 0.9, 1.7, 0.02, c.darkened(0.15))
			_b(p, 0.35, 0.9, 0.26, 0.04, 0.3, 0.03, Color("7d8590"))
		"ilha": # 3 x 1
			_b(p, 0, 0.4, 0, 2.9, 0.8, 0.85, c)
			_b(p, 0, 0.85, 0, 3, 0.06, 1, Color("f2efe8"))
			for sx in [-1, 0, 1]:
				_b(p, 0.95 * sx, 0.4, 0.43, 0.8, 0.7, 0.02, c.darkened(0.15))
		"cama_casal": # 2 x 2 (cabeceira em -z)
			var wd := Color("8a6a46")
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
		"churrasqueira": # 1 x 1
			_b(p, 0, 0.4, 0.1, 0.9, 0.8, 0.6, c)
			_b(p, 0, 1.0, -0.25, 0.5, 1.4, 0.3, c.darkened(0.1))
			_b(p, 0, 0.82, 0.1, 0.8, 0.04, 0.5, Color("2a2a2e"))
			_b(p, 0, 0.62, 0.38, 0.5, 0.3, 0.02, Color("e8872a"))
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
		_:
			var sz2 := Catalog.size_tiles(type)
			var h: float = def.get("h", 0.8)
			_b(p, 0, h / 2.0, 0, sz2.x, h, sz2.y, c)
	return p
