class_name SurfaceTex
extends RefCounted
## Texturas dos pisos, do chão, das paredes e das telhas no 3D (imagens em textures/, feitas de
## materiais CC0 por tools/make_textures.py). Cada uma cobre 4x4 tiles e se repete sem emenda.
## O desenho e o relevo vêm da imagem; a cor vem da variação escolhida no catálogo.
##   textures/nome.jpg:   R = claro/escuro (0,5 = cor pura), G = quanto vira "cor do desenho", B = aspereza
##   textures/nome_n.jpg: relevo (normal map)

const DIR := "res://textures/"
const WALL_PATTERNS := ["w_plain", "w_cimento", "w_tijolo", "w_metro", "w_azulejo", "w_pedra", "w_ripado", "w_toras", "w_listras", "w_poa"]

## Comum aos três: a cor e o brilho num ponto da textura, e a direção do relevo.
const COMMON := """
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_col : source_color;
uniform vec4 line_col : source_color;

vec3 tinted(vec3 m) {
	return mix(base_col.rgb, line_col.rgb, m.g) * m.r * 2.0;
}

// n = para onde a face olha, t = direita da imagem, u = cima da imagem
vec3 bumped(vec2 uv, vec3 n, vec3 t, vec3 u) {
	vec2 b = texture(bumps, uv).rg * 2.0 - 1.0;
	return normalize(n * sqrt(max(1.0 - dot(b, b), 0.05)) + t * b.x + u * b.y);
}
"""

## Pisos e chão: presos ao mundo, vistos de cima.
const FLOOR_SHADER := """
shader_type spatial;
#COMMON
uniform float macro = 0.0; // manchas largas: escondem a repetição em gramados grandes
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = wpos.xz * 0.25; // 1 repetição a cada 4 tiles
	vec3 m = texture(mask, uv).rgb;
	vec3 c = tinted(m);
	if (macro > 0.0) {
		c *= 1.0 + macro * (textureLod(mask, wpos.zx * 0.021 + 0.3, 3.0).r + textureLod(mask, wpos.xz * 0.053, 3.0).r - 1.0);
	}
	// piso claro debaixo do sol do meio-dia estourava em branco e sumia com o desenho
	c /= 1.0 + 0.4 * pow(dot(base_col.rgb, vec3(0.3, 0.5, 0.2)), 3.0);
	// relevo do terreno: encosta virada para o "sol" clareia, a do outro lado escurece (plano = igual)
	vec3 L = normalize(vec3(-0.45, 1.0, 0.35));
	vec3 n = normalize(wnrm);
	ALBEDO = c * (n.y > 0.0 ? clamp(dot(n, L) / L.y, 0.55, 1.2) : 1.0);
	ROUGHNESS = m.b;
	SPECULAR = 0.5 * (1.0 - m.b);
	if (abs(n.y) > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(bumped(uv, n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0)), 0.0)).xyz);
	}
}
"""

## Paredes: a mesma ideia, projetada no plano da face (serve para as diagonais também).
const WALL_SHADER := """
shader_type spatial;
#COMMON
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 u = vec3(0.0, 1.0, 0.0);
	if (abs(n.y) > 0.5) {
		u = vec3(0.0, 0.0, -1.0);
	} else {
		t = normalize(vec3(-n.z, 0.0, n.x));
		t *= t.x + t.z * 1.01 < 0.0 ? -1.0 : 1.0; // os dois lados da parede andam no mesmo sentido
	}
	vec2 uv = vec2(dot(wpos, t), -dot(wpos, u)) * 0.25;
	vec3 m = texture(mask, uv).rgb;
	ALBEDO = tinted(m);
	ROUGHNESS = m.b;
	SPECULAR = 0.5 * (1.0 - m.b);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped(uv, n, t, u), 0.0)).xyz);
}
"""

## Telhas: a textura acompanha a água (UV em tiles: x ao longo do beiral, y descendo).
const ROOF_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#COMMON
uniform float snow = 0.0;
void fragment() {
	vec2 uv = UV * 0.25;
	vec3 m = texture(mask, uv).rgb;
	ALBEDO = mix(tinted(m), vec3(0.89, 0.92, 0.96), snow * (0.75 + 0.25 * m.r));
	ROUGHNESS = mix(m.b, 1.0, snow);
	SPECULAR = 0.5 * (1.0 - ROUGHNESS);
	// direção da imagem nesta face, tirada de como a UV muda na tela
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	float det = ux.x * uy.y - ux.y * uy.x;
	if (abs(det) > 1e-12) {
		vec3 t = normalize((px * uy.y - py * ux.y) * sign(det));
		vec3 down = normalize((py * ux.x - px * uy.x) * sign(det));
		NORMAL = bumped(uv, normalize(NORMAL), t, -down);
	}
}
"""

static var _shaders := {} # código -> Shader
static var _mats := {}    # "floor/id" -> material
static var _tex := {}     # caminho -> textura


static func _new_material(code: String, tex: String, base: Color, line: Color) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code.replace("#COMMON", COMMON)
		_shaders[code] = sh
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[code]
	mat.set_shader_parameter("mask", _texture(tex))
	mat.set_shader_parameter("bumps", _texture(tex + "_n"))
	mat.set_shader_parameter("base_col", base)
	mat.set_shader_parameter("line_col", line)
	return mat


## Material da telha `tex` (Catalog.ROOF_TEX) na cor dada.
static func roof_material(tex: String, color: String, snow := 0.0) -> ShaderMaterial:
	var key := "roof/%s/%s/%.1f" % [tex, color, snow]
	if not _mats.has(key):
		var base := Color.html(color)
		_mats[key] = _new_material(ROOF_SHADER, tex, base, base.darkened(0.45))
		_mats[key].set_shader_parameter("snow", snow)
	return _mats[key]


## Material de uma pintura de parede (id de Catalog.PAINTS).
static func wall_material(id: String) -> ShaderMaterial:
	var key := "paint/" + id
	if not _mats.has(key):
		var def: Dictionary = Catalog.PAINTS[id]
		_mats[key] = _new_material(WALL_SHADER, def["pattern"], Color.html(def["color"]), Color.html(def["line"]))
	return _mats[key]


## Material do piso/chão `id` (kind "floor" ou "ground"): o desenho da família + as cores da variação.
## `season` muda a cor da grama (ver season_grass).
static func material(kind: String, id: String, season := "verao") -> ShaderMaterial:
	var key := kind + "/" + id + ("/" + season if kind == "ground" else "")
	if not _mats.has(key):
		var def: Dictionary = (Catalog.FLOORS if kind == "floor" else Catalog.GROUNDS)[id]
		var base := Color.html(def["color"])
		var line: Color = Color.html(def["line"]) if String(def["line"]) != "" else base.darkened(0.3)
		if kind == "ground":
			base = season_grass(base, season)
			line = season_grass(line, season)
		_mats[key] = _new_material(FLOOR_SHADER, def["family"], base, line)
		if kind == "ground":
			_mats[key].set_shader_parameter("macro", 0.55)
	return _mats[key]


static func is_leaf(c: Color) -> bool:
	return c.h > 0.15 and c.h < 0.45 and c.s > 0.22


## Cores das copas no outono; cada árvore pega uma pela posição (o tapete de folhas embaixo
## dela, nos cenários, usa a mesma conta para combinar com a copa).
const AUTUMN_LEAVES := ["d98a32", "c65a2e", "dcae3c", "a8592d"]


static func autumn_leaf(x: float, z: float) -> Color:
	return Color(AUTUMN_LEAVES[absi(int(x * 8.0) * 73 + int(z * 8.0) * 151) % 4])


## Grama (e qualquer verde rasteiro) na estação do ano.
static func season_grass(c: Color, season: String) -> Color:
	if not is_leaf(c):
		return c
	match season:
		"primavera": return c.lerp(Color("74b04e"), 0.45)
		"outono": return c.lerp(Color("9c7f42"), 0.6)
		"inverno": return c.lerp(Color("e3e9f0"), 0.88)
	return c


static func _texture(tex: String) -> Texture2D:
	var path := DIR + tex + ".jpg"
	if not _tex.has(path):
		_tex[path] = ResourceLoader.load_threaded_get(path) if _asked.has(path) else load(path)
	return _tex[path]


static var _asked := {}


## Começa a ler todas as imagens em segundo plano (chamado ao abrir o jogo), assim o 3D abre sem travar.
static func warm_up() -> void:
	var names: Array = WALL_PATTERNS.duplicate()
	for f in Catalog.FLOOR_FAMILIES + Catalog.GROUND_FAMILIES:
		names.append(f["id"])
	for t in Catalog.ROOF_TEX:
		names.append(t[0])
	for n in names:
		for path in [DIR + n + ".jpg", DIR + n + "_n.jpg"]:
			if not _asked.has(path) and not _tex.has(path) and ResourceLoader.load_threaded_request(path) == OK:
				_asked[path] = true
