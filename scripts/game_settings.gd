class_name GameSettings
extends RefCounted
## Configurações do jogo (vídeo, som, desempenho e câmera), salvas em user://settings.cfg na seção
## "config". São do jogo, não da casa: desfazer e abrir outra casa não mexem nelas.
## Uso: GameSettings.load_all() uma vez; GameSettings.get_value("chave"); GameSettings.set_value(...)
## grava. Quem aplica cada uma na cena é o main (ver Main._apply_setting).

const SECTION := "config"

## chave -> valor padrão
const DEFAULTS := {
	"tela": "janela",          # janela, cheia (sem borda, na resolução do monitor), exclusiva
	"resolucao": "1280x720",   # tamanho da janela (no modo janela)
	"interface": 1.0,          # tamanho da interface (multiplica a escala automática)
	"escala_3d": 1.0,          # resolução da cena 3D em relação à tela (menos = mais leve)
	"vsync": true,
	"fps_max": 0,              # 0 = sem limite
	"msaa": 2,                 # 0, 2 ou 4 (serrilhado nas bordas)
	"sombras": "alta",         # alta, media, desligadas
	"luz_preenchimento": true, # claridade do lado oposto ao sol (custa uns 5% de fps)
	"lampadas": 8,             # luzes de lâmpada acesas ao mesmo tempo à noite
	"transito": true,          # carros e pedestres na rua
	"passaros": true,
	"volume_geral": 1.0,       # 0..1
	"volume_efeitos": 1.0,
	"volume_ambiente": 1.0,
	"camera_vel": 1.0,         # velocidade da câmera no teclado (WASD/setas, Q/E)
}

## [largura, altura, nome]. As ultrawide (21:9 e 32:9) também valem para tela cheia: aí a
## janela é a do monitor, e a cena se abre para os lados em vez de ganhar faixas pretas.
const RESOLUTIONS := [
	[1280, 720, "16:9"], [1600, 900, "16:9"], [1920, 1080, "16:9 Full HD"], [2560, 1440, "16:9 QHD"],
	[3840, 2160, "16:9 4K"],
	[1680, 1050, "16:10"], [1920, 1200, "16:10"],
	[2560, 1080, "21:9 ultrawide"], [3440, 1440, "21:9 ultrawide"], [3840, 1600, "21:9 ultrawide"],
	[5120, 2160, "21:9 ultrawide"],
	[3840, 1080, "32:9 super ultrawide"], [5120, 1440, "32:9 super ultrawide"],
]
const SHADOW_SIZES := {"alta": 4096, "media": 2048}

static var values := {}


static func load_all() -> void:
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(Sfx.SETTINGS) != OK:
		return
	for k in DEFAULTS:
		var v = cfg.get_value(SECTION, k, DEFAULTS[k])
		if typeof(v) == typeof(DEFAULTS[k]) or (DEFAULTS[k] is float and v is int):
			values[k] = v


static func get_value(key: String):
	if values.is_empty():
		load_all()
	return values.get(key, DEFAULTS.get(key))


static func set_value(key: String, v) -> void:
	if values.is_empty():
		load_all()
	values[key] = v
	var cfg := ConfigFile.new()
	cfg.load(Sfx.SETTINGS) # tudo bem se ainda não existir
	cfg.set_value(SECTION, key, v)
	cfg.save(Sfx.SETTINGS)


## Volta tudo ao padrão (o mudo e a estação/tempo, que ficam em outras seções, não mudam).
static func reset() -> void:
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	cfg.load(Sfx.SETTINGS)
	if cfg.has_section(SECTION):
		cfg.erase_section(SECTION)
	cfg.save(Sfx.SETTINGS)


static func resolution() -> Vector2i:
	var p := str(get_value("resolucao")).split("x")
	if p.size() == 2 and p[0].is_valid_int() and p[1].is_valid_int():
		return Vector2i(int(p[0]), int(p[1]))
	return Vector2i(1280, 720)


# ---------- Aplicar ----------

## Janela, tela cheia, resolução e tamanho da interface.
static func apply_display(win: Window) -> void:
	win.content_scale_factor = float(get_value("interface"))
	if DisplayServer.get_name() == "headless":
		return # sem tela (testes): não há janela para mexer
	var mode := str(get_value("tela"))
	if mode == "janela":
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		if scr.size.x <= 0 or scr.size.y <= 0:
			return
		var want := resolution()
		var size := Vector2i(mini(want.x, scr.size.x), mini(want.y, scr.size.y)) # maior que a tela não cabe
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(scr.position + (scr.size - size) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if mode == "exclusiva" \
			else DisplayServer.WINDOW_MODE_FULLSCREEN)


## Sincronia vertical, limite de fps, serrilhado e resolução da cena 3D.
static func apply_render(win: Window) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(get_value("fps_max"))
	var m := int(get_value("msaa"))
	win.msaa_3d = Viewport.MSAA_4X if m >= 4 else (Viewport.MSAA_2X if m >= 2 else Viewport.MSAA_DISABLED)
	win.scaling_3d_scale = clampf(float(get_value("escala_3d")), 0.5, 1.0)


## O que fica na visão 3D: sombras, luz de preenchimento, lâmpadas, trânsito, pássaros e câmera.
static func apply_view(v: View3D) -> void:
	var sh := str(get_value("sombras"))
	if SHADOW_SIZES.has(sh):
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZES[sh], true)
	v.light.shadow_enabled = v.shadows and sh != "desligadas"
	v.fill_on = bool(get_value("luz_preenchimento"))
	v.lamp_limit = int(get_value("lampadas"))
	v.show_traffic = bool(get_value("transito"))
	v.show_birds = bool(get_value("passaros"))
	v.cam_speed = float(get_value("camera_vel"))
	v.refresh_lights()


## Volumes: geral no barramento Master; efeitos e ambiente no Sfx.
static func apply_audio(s: Sfx) -> void:
	var g := clampf(float(get_value("volume_geral")), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(g, 0.0001)))
	AudioServer.set_bus_mute(0, g <= 0.001)
	s.set_levels(float(get_value("volume_efeitos")), float(get_value("volume_ambiente")))
