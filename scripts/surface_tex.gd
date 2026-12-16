class_name SurfaceTex
extends RefCounted
## Texturas dos pisos e do chão no 3D, geradas por código (sem arquivos de imagem).
## Cada textura cobre 4x4 tiles (64 px por tile) e se repete sem emenda.
## O desenho depende da família (madeira, mármore, pedra...); a cor vem da variação.

const TILE := 64
const SIZE := TILE * 4 # 4 tiles por repetição

static var _cache := {}   # família -> máscara (textura)
static var _mats := {}    # "floor/id" -> material
static var _nfa: PackedByteArray
static var _nsa: PackedByteArray
static var _imgs := {}   # família -> Image pronta (feita pela thread de fundo)
static var _mutex := Mutex.new()
static var _thread: Thread

const SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_col : source_color;
uniform vec4 line_col : source_color;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 m = texture(mask, wpos.xz * 0.25).rg; // 1 repetição a cada 4 tiles, presa ao mundo
	vec3 c = mix(base_col.rgb, line_col.rgb, m.g);
	float k = (m.r - 0.5) * 2.0;
	c = k > 0.0 ? mix(c, vec3(1.0), k) : c * (1.0 + k);
	// relevo: encosta virada para o "sol" clareia, a do outro lado escurece (plano = igual)
	vec3 L = normalize(vec3(-0.45, 1.0, 0.35));
	float shade = clamp(dot(normalize(wnrm), L) / L.y, 0.55, 1.2);
	ALBEDO = c * (wnrm.y > 0.0 ? shade : 1.0);
	ROUGHNESS = 0.9;
}
"""
static var _shader: Shader

## Paredes: a mesma ideia, mas a textura é projetada no plano da face (x/y ou z/y).
const WALL_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_col : source_color;
uniform vec4 line_col : source_color;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = abs(wnrm.x) > 0.5 ? vec2(wpos.z, -wpos.y) : vec2(wpos.x, -wpos.y);
	vec2 m = texture(mask, uv * 0.25).rg;
	vec3 c = mix(base_col.rgb, line_col.rgb, m.g);
	float k = (m.r - 0.5) * 2.0;
	c = k > 0.0 ? mix(c, vec3(1.0), k) : c * (1.0 + k);
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
"""
static var _wall_shader: Shader
const WALL_PATTERNS := ["w_plain", "w_cimento", "w_tijolo", "w_metro", "w_azulejo", "w_pedra", "w_ripado", "w_listras", "w_poa"]


## Telhas: a textura acompanha a água (UV em tiles: x ao longo do beiral, y descendo).
const ROOF_SHADER := """
shader_type spatial;
render_mode specular_disabled, cull_disabled;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_col : source_color;
uniform vec4 line_col : source_color;
uniform float snow = 0.0;
void fragment() {
	vec2 m = texture(mask, UV * 0.25).rg;
	vec3 c = mix(base_col.rgb, line_col.rgb, m.g);
	float k = (m.r - 0.5) * 2.0;
	c = k > 0.0 ? mix(c, vec3(1.0), k) : c * (1.0 + k);
	ALBEDO = mix(c, vec3(0.89, 0.92, 0.96), snow * (0.75 + 0.25 * m.r));
	ROUGHNESS = 0.9;
}
"""
static var _roof_shader: Shader


## Material da telha `tex` (Catalog.ROOF_TEX) na cor dada.
static func roof_material(tex: String, color: String, snow := 0.0) -> ShaderMaterial:
	var key := "roof/%s/%s/%.1f" % [tex, color, snow]
	if not _mats.has(key):
		if _roof_shader == null:
			_roof_shader = Shader.new()
			_roof_shader.code = ROOF_SHADER
		var base := Color.html(color)
		var mat := ShaderMaterial.new()
		mat.shader = _roof_shader
		mat.set_shader_parameter("mask", get_mask(tex))
		mat.set_shader_parameter("base_col", base)
		mat.set_shader_parameter("line_col", base.darkened(0.45))
		mat.set_shader_parameter("snow", snow)
		_mats[key] = mat
	return _mats[key]


## Material de uma pintura de parede (id de Catalog.PAINTS).
static func wall_material(id: String) -> ShaderMaterial:
	var key := "paint/" + id
	if not _mats.has(key):
		if _wall_shader == null:
			_wall_shader = Shader.new()
			_wall_shader.code = WALL_SHADER
		var def: Dictionary = Catalog.PAINTS[id]
		var mat := ShaderMaterial.new()
		mat.shader = _wall_shader
		mat.set_shader_parameter("mask", get_mask(def["pattern"]))
		mat.set_shader_parameter("base_col", Color.html(def["color"]))
		mat.set_shader_parameter("line_col", Color.html(def["line"]))
		_mats[key] = mat
	return _mats[key]


## Material do piso/chão `id` (kind "floor" ou "ground"): o desenho da família + as cores da variação.
## `season` muda a cor da grama (ver season_grass).
static func material(kind: String, id: String, season := "verao") -> ShaderMaterial:
	var key := kind + "/" + id + ("/" + season if kind == "ground" else "")
	if not _mats.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var def: Dictionary = (Catalog.FLOORS if kind == "floor" else Catalog.GROUNDS)[id]
		var base := Color.html(def["color"])
		var line: Color = Color.html(def["line"]) if String(def["line"]) != "" else base.darkened(0.3)
		if kind == "ground":
			base = season_grass(base, season)
			line = season_grass(line, season)
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter("mask", get_mask(def["family"]))
		mat.set_shader_parameter("base_col", base)
		mat.set_shader_parameter("line_col", line)
		_mats[key] = mat
	return _mats[key]


static func is_leaf(c: Color) -> bool:
	return c.h > 0.15 and c.h < 0.45 and c.s > 0.22


## Grama (e qualquer verde rasteiro) na estação do ano.
static func season_grass(c: Color, season: String) -> Color:
	if not is_leaf(c):
		return c
	match season:
		"primavera": return c.lerp(Color("74b04e"), 0.45)
		"outono": return c.lerp(Color("9c7f42"), 0.6)
		"inverno": return c.lerp(Color("e3e9f0"), 0.88)
	return c


## Máscara do desenho de uma família: R = claro/escuro (0,5 = cor pura), G = quanto vira "cor do desenho".
static func get_mask(family: String) -> Texture2D:
	if not _cache.has(family):
		_mutex.lock()
		var img: Image = _imgs.get(family)
		_mutex.unlock()
		if img == null: # a thread ainda não chegou nela: faz agora
			img = _make_image(family)
		_cache[family] = ImageTexture.create_from_image(img)
	return _cache[family]


## Começa a gerar todas as máscaras em segundo plano (chamado ao abrir o jogo),
## assim o 3D abre sem travar.
static func warm_up() -> void:
	if _thread != null:
		return
	_noises()
	_thread = Thread.new()
	_thread.start(_warm_all, Thread.PRIORITY_LOW)


static var _abort := false


## Ao fechar o jogo: espera a thread terminar a máscara atual e para.
static func finish() -> void:
	if _thread != null:
		_abort = true
		_thread.wait_to_finish()
		_thread = null


static func _warm_all() -> void:
	var names: Array = []
	for f in Catalog.FLOOR_FAMILIES + Catalog.GROUND_FAMILIES:
		names.append(f["id"])
	names.append_array(WALL_PATTERNS)
	for t in Catalog.ROOF_TEX:
		names.append(t[0])
	for n in names:
		if _abort:
			return
		var img := _make_image(n)
		_mutex.lock()
		_imgs[n] = img
		_mutex.unlock()


static func _make_image(family: String) -> Image:
	_noises()
	var b := PackedByteArray()
	b.resize(SIZE * SIZE * 2)
	_make(b, family)
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, b)
	img.generate_mipmaps()
	return img


static func _noises() -> void:
	if not _nfa.is_empty():
		return
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.06
	n.fractal_octaves = 3
	var a := n.get_seamless_image(SIZE, SIZE)
	a.convert(Image.FORMAT_L8)
	_nfa = a.get_data()
	var m := FastNoiseLite.new()
	m.seed = 21
	m.frequency = 0.012
	m.fractal_octaves = 3
	var b := m.get_seamless_image(SIZE, SIZE)
	b.convert(Image.FORMAT_L8)
	_nsa = b.get_data()


## Grava um pixel: k = clarear (>0) / escurecer (<0), g = 0 cor base .. 1 cor do desenho.
static func _put(b: PackedByteArray, x: int, y: int, k: float, g: float) -> void:
	var i := (y * SIZE + x) * 2
	b[i] = clampi(int((k * 0.5 + 0.5) * 255.0), 0, 255)
	b[i + 1] = clampi(int(g * 255.0), 0, 255)


## Número "aleatório" fixo (0..1) para uma peça (tábua, placa, pedra...).
static func _h(a: int, b: int, c := 0) -> float:
	var v := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	v = (v ^ (v >> 13)) * 1274126177
	return float((v >> 8) & 0xffff) / 65535.0


static func _nf(x: int, y: int) -> float: # ruído fino, -1..1 (SIZE é potência de 2: & repete)
	return _nfa[((y & 255) << 8) | (x & 255)] / 127.5 - 1.0


static func _ns(x: int, y: int) -> float: # ruído suave, -1..1
	return _nsa[((y & 255) << 8) | (x & 255)] / 127.5 - 1.0


static func _make(b: PackedByteArray, family: String) -> void:
	var t := TILE
	match family:
		# ---------- telhas (y desce a água: a borda de baixo de cada fileira faz sombra) ----------
		"t_colonial":
			# capa e canal: colunas arredondadas, fileiras de meio tile
			for y in SIZE:
				var yin := y % 32
				for x in SIZE:
					var xin := x % 16
					var k := sin((xin + 0.5) / 16.0 * PI) * 0.34 - 0.2
					k += (_h(x / 16, y / 32, 31) - 0.5) * 0.2 + _nf(x, y) * 0.04
					_put(b, x, y, k - yin * 0.002, 0.75 if yin >= 29 or xin == 0 else 0.0)
		"t_plana":
			# telhas planas desencontradas
			for y in SIZE:
				var row := y / 32
				var yin := y % 32
				for x in SIZE:
					var xo := x + 16 * (row % 2)
					if yin >= 30 or xo % 32 < 1:
						_put(b, x, y, 0.0, 0.85)
					else:
						_put(b, x, y, (_h((xo / 32) % 8, row, 32) - 0.5) * 0.22 + (0.07 if yin < 3 else 0.0) + _nf(x, y) * 0.04, 0.0)
		"t_metal":
			# chapa com emendas em pé
			for y in SIZE:
				for x in SIZE:
					var xin := x % 32
					_put(b, x, y, 0.28 if xin < 2 else _ns(x, y) * 0.04, 0.6 if xin == 2 or xin == 3 else 0.0)
		"t_palha":
			# feixes de palha em camadas
			for y in SIZE:
				for x in SIZE:
					var yin := posmod(y + int(_h(x / 3, 0, 33) * 10.0), 64)
					var k := (_h(x, y / 24, 34) - 0.5) * 0.4 + _nf(x, y >> 2) * 0.1
					_put(b, x, y, k, 0.6 if yin >= 59 else 0.0)
		"t_lisa":
			for y in SIZE:
				for x in SIZE:
					_put(b, x, y, _nf(x, y) * 0.03, 0.0)
		# ---------- paredes (64 px = 1 tile; a parede tem 1,6 tile de altura) ----------
		"w_plain":
			for y in SIZE:
				for x in SIZE:
					_put(b, x, y, _ns(x, y) * 0.035 + _nf(x, y) * 0.015, 0.0)
		"w_cimento":
			for y in SIZE:
				for x in SIZE:
					_put(b, x, y, _ns(x * 2, y * 2) * 0.12 + _nf(x, y) * 0.05 - (0.1 if _h(x / 3, y / 3, 9) > 0.985 else 0.0), 0.0)
		"w_tijolo", "w_metro":
			# tijolinhos (ou azulejos metrô) em fileiras desencontradas, com rejunte
			var bw := 32
			var bh := 11 if family == "w_tijolo" else 16
			for y in SIZE:
				var row := y / bh
				var off := (bw / 2) * (row % 2)
				for x in SIZE:
					var col := (x + off) / bw
					var xin := (x + off) % bw
					var yin := y % bh
					if xin < 2 or yin < 2:
						_put(b, x, y, 0.0, 1.0)
					elif family == "w_tijolo":
						_put(b, x, y, (_h(col, row, 11) - 0.5) * 0.3 + _nf(x, y) * 0.08, 0.0)
					else:
						_put(b, x, y, (0.12 if yin < 4 else 0.0) + (_h(col, row, 12) - 0.5) * 0.05, 0.0)
		"w_azulejo":
			for y in SIZE:
				for x in SIZE:
					if x % 32 < 2 or y % 32 < 2:
						_put(b, x, y, 0.0, 1.0)
					else:
						_put(b, x, y, (0.1 if (x % 32) < 6 and (y % 32) < 6 else 0.0) + (_h(x / 32, y / 32, 13) - 0.5) * 0.06, 0.0)
		"w_pedra":
			_voronoi(b, 16, false)
		"w_ripado":
			# ripas de madeira em pé, com frestas escuras
			for y in SIZE:
				for x in SIZE:
					var slat := x / 12
					if x % 12 < 2:
						_put(b, x, y, -0.2, 1.0)
					else:
						var grain := sin(x * 1.7 + _nf(x, y >> 2) * 4.0 + _h(slat, 0, 14) * 8.0) * 0.05
						_put(b, x, y, (_h(slat, 1, 15) - 0.5) * 0.2 + grain, 0.0)
		"w_listras":
			for y in SIZE:
				for x in SIZE:
					var st := (x / 16) % 2
					var pin := x % 16 == 8 and st == 0
					_put(b, x, y, _nf(x, y) * 0.02, 1.0 if st == 1 else (0.5 if pin else 0.0))
		"w_poa":
			for y in SIZE:
				for x in SIZE:
					var gy := y % 21
					var ox := 10 if (y / 21) % 2 == 1 else 0
					var dx := float((x + ox) % 21) - 10.0
					var on := dx * dx + (gy - 10.0) * (gy - 10.0) < 14.0
					_put(b, x, y, _nf(x, y) * 0.02, 1.0 if on else 0.0)
		"madeira", "deck":
			# tábuas na horizontal, emendas desencontradas, veio da madeira
			var deck := family == "deck"
			var bw := 16 if not deck else 21
			for y in SIZE:
				var row := y / bw
				var yin := y % bw
				var off := int(_h(row, 1) * 128.0)
				for x in SIZE:
					var seg := (x + off) / 128
					var xin := (x + off) % 128
					if yin == 0 or (deck and yin == 1):
						_put(b, x, y, -0.25 if deck else 0.0, 1.0)
					elif xin == 0:
						_put(b, x, y, 0.0, 1.0)
					else:
						var grain := sin(y * 1.1 + _nf(x >> 2, y) * 5.0 + _h(row, seg, 3) * 9.0) * 0.06
						_put(b, x, y, (_h(row, seg) - 0.5) * 0.22 + grain + _nf(x, y) * 0.03, 0.0)
		"taco":
			# tacos: 4 tirinhas por tile, mudando de direção de tile em tile
			for y in SIZE:
				for x in SIZE:
					var tx := x / t
					var ty := y / t
					var lx := x % t
					var ly := y % t
					var horiz := (tx + ty) % 2 == 0
					var strip := (ly if horiz else lx) / 16
					var across := (ly if horiz else lx) % 16
					if across == 0 or lx == 0 or ly == 0:
						_put(b, x, y, 0.0, 1.0)
					else:
						var grain := sin(across * 1.3 + _nf(x, y) * 4.0) * 0.05
						_put(b, x, y, (_h(tx * 4 + strip, ty, 5) - 0.5) * 0.24 + grain, 0.0)
		"porcelanato":
			# placas grandes (2x2 tiles), rejunte fino, leve variação entre placas
			for y in SIZE:
				for x in SIZE:
					if x % (t * 2) == 0 or y % (t * 2) == 0:
						_put(b, x, y, 0.0, 1.0)
					else:
						_put(b, x, y, (_h(x / (t * 2), y / (t * 2), 2) - 0.5) * 0.06 + _ns(x, y) * 0.04, 0.0)
		"marmore":
			# placas de 2x2 com veios
			for y in SIZE:
				for x in SIZE:
					var k := _ns(x, y) * 0.06
					var g := 0.0
					var v := absf(sin((x + y * 0.6) * 0.035 + _ns(x, y) * 7.0 + _nf(x, y) * 1.2))
					if v < 0.07:
						g = 0.75 * (1.0 - v / 0.07)
					var v2 := absf(sin((x * 0.4 - y) * 0.05 + _ns(y, x) * 9.0))
					if v2 < 0.03:
						g = maxf(g, 0.35)
					if x % (t * 2) == 0 or y % (t * 2) == 0:
						k -= 0.12
					_put(b, x, y, k, g)
		"ladrilho":
			# ladrilho hidráulico: losango no meio, cantos redondos e moldura
			for y in SIZE:
				for x in SIZE:
					var lx := float(x % t) / t
					var ly := float(y % t) / t
					var k := _nf(x, y) * 0.03
					var g := 0.0
					var dx := absf(lx - 0.5)
					var dy := absf(ly - 0.5)
					if dx + dy < 0.3 and dx + dy >= 0.12:
						g = 1.0
					var cx := minf(lx, 1.0 - lx)
					var cy := minf(ly, 1.0 - ly)
					if cx * cx + cy * cy < 0.04:
						g = 1.0
					var edge := minf(cx, cy)
					if edge < 0.06 and edge > 0.035:
						g = maxf(g, 0.6)
					if x % t == 0 or y % t == 0:
						k -= 0.2
					_put(b, x, y, k, g)
		"pastilha":
			# pastilhas pequenas, cada uma com um tom
			for y in SIZE:
				for x in SIZE:
					if x % 16 < 2 or y % 16 < 2:
						_put(b, x, y, 0.0, 1.0)
					else:
						_put(b, x, y, (_h(x / 16, y / 16, 9) - 0.5) * 0.35, 0.0)
		"azulejo":
			# azulejos de meio tile com rejunte e um brilho no canto
			for y in SIZE:
				for x in SIZE:
					var lx := x % 32
					var ly := y % 32
					if lx < 2 or ly < 2:
						_put(b, x, y, 0.0, 1.0)
					else:
						_put(b, x, y, (_h(x / 32, y / 32, 4) - 0.5) * 0.06 + (0.04 if lx + ly < 18 else 0.0), 0.0)
		"ceramica":
			# cerâmica rústica: placas de 1 tile, tons bem diferentes e manchas
			for y in SIZE:
				for x in SIZE:
					if x % t < 3 or y % t < 3:
						_put(b, x, y, 0.0, 1.0)
					else:
						_put(b, x, y, (_h(x / t, y / t, 6) - 0.5) * 0.3 + _ns(x * 3, y * 3) * 0.1 + _nf(x, y) * 0.05, 0.0)
		"calcada":
			# placas de concreto com pontinhos
			for y in SIZE:
				for x in SIZE:
					if x % t < 2 or y % t < 2:
						_put(b, x, y, 0.0, 1.0)
					else:
						var k := _nf(x, y) * 0.08 + (_h(x / t, y / t, 8) - 0.5) * 0.06
						_put(b, x, y, k - (0.2 if _h(x, y, 1) > 0.93 else 0.0), 0.0)
		"portuguesa":
			# pedra portuguesa: pedrinhas nas duas cores formando ondas
			for y in SIZE:
				for x in SIZE:
					var wave := sin(x / float(SIZE) * TAU * 2.0) * 14.0
					var band := posmod(int(y + wave), t) < t / 2
					var k := (_h(x / 8, y / 8, 3) - 0.5) * 0.16
					if x % 8 == 0 or y % 8 == 0:
						k -= 0.3
					_put(b, x, y, k, 0.0 if band else 1.0)
		"pedra", "cascalho", "brita":
			# pedras irregulares (Voronoi): grandes na "pedra", pequenas no cascalho/brita
			_voronoi(b, 32 if family == "pedra" else (10 if family == "cascalho" else 6), family == "pedra")
		"carpete":
			for y in SIZE:
				for x in SIZE:
					_put(b, x, y, _nf(x * 3, y * 3) * 0.08 + _ns(x, y) * 0.04, 0.0)
		"grama":
			for y in SIZE:
				for x in SIZE:
					var k := _ns(x, y) * 0.12 + _nf(x * 2, y * 2) * 0.1
					var blade := _h(x, y / 3, 11)
					if blade > 0.86:
						k += 0.14
					elif blade < 0.1:
						k -= 0.14
					_put(b, x, y, k, 0.0)
		"terra":
			for y in SIZE:
				for x in SIZE:
					var k := _ns(x, y) * 0.15 + _nf(x, y) * 0.08
					_put(b, x, y, k - (0.22 if _h(x / 2, y / 2, 4) > 0.95 else 0.0), 0.0)
		"areia":
			for y in SIZE:
				for x in SIZE:
					var k := sin((y + _ns(x, y) * 30.0) * 0.25) * 0.03 + _nf(x * 4, y * 4) * 0.05
					_put(b, x, y, k - (0.08 if _h(x, y, 2) > 0.9 else 0.0), 0.0)
		"cimento":
			for y in SIZE:
				for x in SIZE:
					var k := _ns(x, y) * 0.07 + _nf(x * 3, y * 3) * 0.04
					_put(b, x, y, k - (0.15 if _h(x, y, 5) > 0.97 else 0.0), 0.0)
		"piscina":
			# reflexos de luz no fundo (ficam claros)
			for y in SIZE:
				for x in SIZE:
					var v := absf(sin(_ns(x, y) * 14.0 + _nf(x, y) * 1.5))
					var k := _ns(y, x) * 0.05
					if v < 0.12:
						k += 0.45 * (1.0 - v / 0.12)
					_put(b, x, y, k, 0.0)
		_:
			# família nova sem desenho próprio: cor com um pouco de textura
			for y in SIZE:
				for x in SIZE:
					_put(b, x, y, _nf(x, y) * 0.05, 0.0)


## Pedras irregulares: cada pixel pega o tom da pedra mais próxima; perto da divisa vira rejunte.
static func _voronoi(b: PackedByteArray, cell: int, big: bool) -> void:
	var n := SIZE / cell
	var pts := []
	for j in n:
		for i in n:
			pts.append(Vector2(i + 0.15 + _h(i, j, 1) * 0.7, j + 0.15 + _h(i, j, 2) * 0.7) * cell)
	var gap := 2.0 if big else 1.2
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x, y)
			var gi := x / cell
			var gj := y / cell
			var d1 := 1e9
			var d2 := 1e9
			var best := 0
			for dj in 3:
				for di in 3:
					var ii: int = gi + di - 1
					var jj: int = gj + dj - 1
					var idx := posmod(jj, n) * n + posmod(ii, n)
					var q: Vector2 = pts[idx]
					q += Vector2((ii - posmod(ii, n)) * cell, (jj - posmod(jj, n)) * cell) # repete sem emenda
					var d := p.distance_squared_to(q)
					if d < d1:
						d2 = d1
						d1 = d
						best = idx
					elif d < d2:
						d2 = d
			d1 = sqrt(d1)
			d2 = sqrt(d2)
			if d2 - d1 < gap:
				_put(b, x, y, 0.0, 1.0)
			else:
				var k := (_h(best, 7) - 0.5) * (0.3 if big else 0.4) + _nf(x, y) * 0.05
				_put(b, x, y, k, 0.5 if (not big and d1 > cell * 0.45) else 0.0) # vãos entre as pedrinhas
