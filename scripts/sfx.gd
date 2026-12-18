class_name Sfx
extends Node
## Sons do modo construção, gerados por código (sem arquivos de áudio), como as texturas.
## Uso: sfx.play("place"). Cada som é sintetizado uma vez no começo e tocado por um
## pequeno grupo de players (vários podem soar juntos), com o tom variando um pouquinho
## para não ficar repetitivo. O mudo fica salvo em user://settings.cfg.

const RATE := 22050
const VOICES := 8
const SETTINGS := "user://settings.cfg"
## Intervalo mínimo entre dois toques do mesmo som (arrastando o pincel, por exemplo).
const MIN_GAP := {"floor": 0.07, "paint": 0.08, "place": 0.05, "erase": 0.06, "wall": 0.04}

var muted := false
const BASE_DB := -6.0     # efeitos no volume 100%
const AMBIENT_DB := -22.0 # chuva no volume 100%
var volume_db := BASE_DB
var ambient_level := 1.0 # 0..1, das configurações
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1903
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))


func play(name: String) -> void:
	if muted or volume_db < -70.0 or not _streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < float(MIN_GAP.get(name, 0.03)):
		return
	_last[name] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = _rng.randf_range(0.93, 1.07)
	p.play()


var _loop: AudioStreamPlayer # som de fundo (chuva)


## Som contínuo de fundo: "chuva" ou "" (nada).
func ambient(name: String) -> void:
	if name == "":
		if _loop != null:
			_loop.stop()
		return
	if _loop == null:
		_loop = AudioStreamPlayer.new()
		_loop.volume_db = _level_db(AMBIENT_DB, ambient_level)
		add_child(_loop)
		var w := _make(3.0, func(_t: float, s: Dictionary) -> float: return _noise(s, 0.25) * 0.8)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = w.data.size() / 2
		_loop.stream = w
	_loop.stream_paused = muted
	if not _loop.playing:
		_loop.play()


## Volumes das configurações (0..1): efeitos e som de fundo.
func set_levels(effects: float, ambient_vol: float) -> void:
	volume_db = _level_db(BASE_DB, effects)
	ambient_level = ambient_vol
	if _loop != null:
		_loop.volume_db = _level_db(AMBIENT_DB, ambient_vol)


static func _level_db(base: float, level: float) -> float:
	return base + linear_to_db(maxf(clampf(level, 0.0, 1.0), 0.0001))


func set_muted(on: bool) -> void:
	muted = on
	if _loop != null:
		_loop.stream_paused = on
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS) # tudo bem se ainda não existir
	cfg.set_value("audio", "muted", on)
	cfg.save(SETTINGS)


# ---------- Síntese ----------

func _build() -> void:
	# colocar móvel: "tum" de madeira (grave que desce) com um clique no começo
	_streams["place"] = _make(0.15, func(t: float, s: Dictionary) -> float:
		var f := lerpf(170.0, 85.0, minf(t / 0.12, 1.0))
		return _tone(s, f) * exp(-t * 28.0) * 0.75 + _noise(s, 0.6) * exp(-t * 400.0) * 0.35)
	# parede: batida seca de tijolo
	_streams["wall"] = _make(0.11, func(t: float, s: Dictionary) -> float:
		return _noise(s, 0.35) * exp(-t * 45.0) * 0.55 + _tone(s, 310.0) * exp(-t * 40.0) * 0.4)
	# telhado: batida mais grave e abafada (telha)
	_streams["roof"] = _make(0.16, func(t: float, s: Dictionary) -> float:
		return _noise(s, 0.18) * exp(-t * 30.0) * 0.6 + _tone(s, 190.0) * exp(-t * 26.0) * 0.4)
	# piso e chão: "fsst" curto
	_streams["floor"] = _make(0.08, func(t: float, s: Dictionary) -> float:
		return _noise(s, 0.15) * sin(PI * t / 0.08) * 0.4)
	# pintura: pincelada (ruído macio que sobe e desce)
	_streams["paint"] = _make(0.17, func(t: float, s: Dictionary) -> float:
		var env := sqrt(maxf(sin(PI * t / 0.17), 0.0))
		return _noise(s, 0.07) * env * (0.8 + 0.2 * sin(TAU * 18.0 * t)) * 0.55)
	# demolir / apagar: esfarelado com um grave por baixo
	_streams["erase"] = _make(0.22, func(t: float, s: Dictionary) -> float:
		var grains := 0.55 + 0.45 * sin(TAU * 33.0 * t)
		return _noise(s, 0.5) * exp(-t * 14.0) * grains * 0.5 + _tone(s, 72.0) * exp(-t * 18.0) * 0.45)
	# pegar móvel (Mover): sobe
	_streams["lift"] = _make(0.08, func(t: float, s: Dictionary) -> float:
		return _tone(s, lerpf(300.0, 620.0, t / 0.08)) * sin(PI * t / 0.08) * 0.35)
	# foto: dois cliques do obturador
	_streams["photo"] = _make(0.16, func(t: float, s: Dictionary) -> float:
		return _noise(s, 0.7) * (exp(-t * 160.0) + (exp(-(t - 0.08) * 130.0) if t > 0.08 else 0.0)) * 0.6)
	# girar: cliquezinho
	_streams["rotate"] = _make(0.035, func(t: float, s: Dictionary) -> float:
		return _tone(s, 1400.0) * exp(-t * 120.0) * 0.35)
	# escolher item / botões
	_streams["ui"] = _make(0.03, func(t: float, s: Dictionary) -> float:
		return _tone(s, 1750.0) * exp(-t * 150.0) * 0.25)
	# não pode: zumbido baixinho de dois tons
	_streams["bad"] = _make(0.17, func(t: float, s: Dictionary) -> float:
		var sq := signf(_tone(s, 165.0)) * 0.5 + signf(sin(TAU * 176.0 * t)) * 0.5
		return sq * minf(1.0, (0.17 - t) * 30.0) * minf(1.0, t * 200.0) * 0.16)
	# desfazer / refazer: varrida para baixo / para cima
	_streams["undo"] = _make(0.09, func(t: float, s: Dictionary) -> float:
		return _tone(s, lerpf(700.0, 420.0, t / 0.09)) * sin(PI * t / 0.09) * 0.3)
	_streams["redo"] = _make(0.09, func(t: float, s: Dictionary) -> float:
		return _tone(s, lerpf(420.0, 700.0, t / 0.09)) * sin(PI * t / 0.09) * 0.3)


## Gera um som de `dur` segundos; fn(t, estado) devolve a amostra (-1..1).
func _make(dur: float, fn: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var st := {"phase": 0.0, "lp": 0.0}
	for i in n:
		var t := float(i) / RATE
		var v := clampf(fn.call(t, st), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Senoide com fase acumulada (a frequência pode mudar sem estalar).
func _tone(st: Dictionary, freq: float) -> float:
	st["phase"] = fmod(st["phase"] + TAU * freq / RATE, TAU)
	return sin(st["phase"])


## Ruído passado num filtro simples: alpha pequeno = mais abafado.
func _noise(st: Dictionary, alpha: float) -> float:
	st["lp"] = lerpf(st["lp"], _rng.randf_range(-1.0, 1.0), alpha)
	return st["lp"] * (1.0 / sqrt(alpha)) * 0.5
