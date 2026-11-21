extends Node
## Grafik-Qualität in Stufen (0 = sparsam … 3 = volle Pracht), passt sich selbst an:
## misst laufend, wie lange ein Bild dauert, und schaltet mit Verzögerung (Hysterese) eine Stufe runter,
## wenn es ruckelt, oder wieder hoch, wenn lange genug Luft ist.
## Startstufe nach Gerät: ältere iPads (A13 und älter) beginnen sparsam, Macs mit voller Pracht.
## Andere Skripte lesen Werte mit Q.v("name") und melden sich mit Q.listen(callable) für Änderungen an.
## Kommandozeile: --quality=N (feste Stufe, keine Anpassung), --fpslog (Messwerte auch am Mac nach user://fps.log)

const LEVELS := [
	# 0: sparsam – iPad 9 bei viel Betrieb
	{"name": "sparsam", "scale": 0.62, "msaa": 0, "shadow": 1024, "splits": 2, "shadow_dist": 260.0, "soft": 0,
	 "glow": false, "ssao": false, "particles": 0.35, "detail": 0, "scenery": 0.45, "clouds": 0.4, "atm": 3, "lights": false},
	# 1: niedrig – Startstufe für A12/A13
	{"name": "niedrig", "scale": 0.75, "msaa": 0, "shadow": 2048, "splits": 2, "shadow_dist": 420.0, "soft": 1,
	 "glow": true, "ssao": false, "particles": 0.55, "detail": 0, "scenery": 0.7, "clouds": 0.6, "atm": 4, "lights": false},
	# 2: mittel – neuere iPads, Simulator
	{"name": "mittel", "scale": 0.9, "msaa": 2, "shadow": 2048, "splits": 4, "shadow_dist": 600.0, "soft": 2,
	 "glow": true, "ssao": false, "particles": 0.8, "detail": 1, "scenery": 1.0, "clouds": 0.85, "atm": 5, "lights": true},
	# 3: hoch – Mac, M-Chips
	{"name": "hoch", "scale": 1.0, "msaa": 2, "shadow": 4096, "splits": 4, "shadow_dist": 700.0, "soft": 3,
	 "glow": true, "ssao": true, "particles": 1.0, "detail": 2, "scenery": 1.0, "clouds": 1.0, "atm": 6, "lights": true},
]

static var inst: Node = null
static var level := 3
static var max_level := 3
static var _listeners: Array[Callable] = []

var fixed := false
var _msaa_set := false
var debug := false
var log_fps := false
var _win_t := 0.0
var _win_frames := 0
var _win_ms := 0.0
var _last_us := 0
var _bad := 0
var _good := 0
var _settle := 3.0
var _blocked := {}          # Stufe -> bis wann (Sekunden) nicht mehr hochschalten
var _up_at := -100.0         # wann zuletzt hochgeschaltet wurde
var avg_ms := 16.7
var load_ms := 10.0        # gemessene Arbeit pro Bild: max(Grafikkarte, Prozessor) – unabhängig von Bildsync/Drosselung
var _win_load := 0.0
var device := ""

## Wert der aktuellen Stufe
static func v(key: String):
	return LEVELS[level][key]

## Rückruf bei jeder Stufenänderung (und einmal sofort)
static func listen(c: Callable) -> void:
	_listeners.append(c)
	c.call(level)

static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("simulator") or RenderingServer.get_current_rendering_method() != "forward_plus"

func _init() -> void:
	inst = self
	_listeners.clear()

func _ready() -> void:
	process_priority = -100
	device = RenderingServer.get_video_adapter_name()
	var model := OS.get_model_name()
	var start := 3
	if is_mobile():
		start = 2; max_level = 3
		var m := RegEx.create_from_string("A(\\d+)").search(device)
		var chip := int(m.get_string(1)) if m else 0
		if chip == 0 and model.begins_with("iPad"):
			# Modellnummer: iPad12,x = iPad 9 (A13), iPad11,x = A12 …
			var n := int(model.substr(4).get_slice(",", 0))
			chip = {11: 12, 12: 13, 13: 14, 14: 15}.get(n, 16 if n >= 15 else 12)
		if chip > 0 and chip <= 13:
			start = 1; max_level = 2
		elif chip > 0 and chip <= 15:
			start = 2; max_level = 3
		if OS.has_feature("simulator"):
			start = 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			start = clampi(int(a.substr(10)), 0, LEVELS.size() - 1); fixed = true; max_level = 3
		if a == "--fpslog":
			log_fps = true
		if a == "--qdebug":
			debug = true
	level = start
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("QUALITY %s (%s) -> Stufe %d %s" % [device, model, level, LEVELS[level].name])
	_apply()

## Stufe setzen und alles Nötige umstellen
func set_level(l: int) -> void:
	l = clampi(l, 0, LEVELS.size() - 1)
	if l == level:
		return
	print("QUALITY Stufe %d -> %d (Bild %.1f ms, Last %.1f ms)" % [level, l, avg_ms, load_ms])
	level = l
	_apply()

func _apply() -> void:
	var q: Dictionary = LEVELS[level]
	var vp := get_viewport()
	if q.scale < 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.fsr_sharpness = 0.35
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = q.scale
	# Kantenglättung nur einmal festlegen (Umschalten mitten im Flug kostet einen Ruckler)
	if not _msaa_set:
		_msaa_set = true
		vp.msaa_3d = Viewport.MSAA_2X if q.msaa == 2 else (Viewport.MSAA_4X if q.msaa == 4 else Viewport.MSAA_DISABLED)
	RenderingServer.directional_shadow_atlas_set_size(q.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q.soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(q.soft)
	for c in _listeners:
		if c.is_valid():
			c.call(level)

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us == 0:
		_last_us = now; return
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	if ms > 250.0:     # Ladepause (Bildschirmwechsel): nicht mitzählen, neu einschwingen
		_settle = 1.5; _win_t = 0.0; _win_frames = 0; _win_ms = 0.0
		return
	var dt_real := ms / 1000.0
	if _settle > 0.0:
		_settle -= dt_real; return
	var rid := get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_win_t += dt_real; _win_frames += 1; _win_ms += ms; _win_load += maxf(gpu, cpu)
	if debug and _win_frames % 30 == 0:
		print("QDBG frame=%.1f gpu=%.1f cpu_render=%.1f process=%.1f" % [ms, gpu, RenderingServer.viewport_get_measured_render_time_cpu(rid), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	if _win_t < 2.0:
		return
	avg_ms = _win_ms / _win_frames
	load_ms = _win_load / _win_frames
	_win_t = 0.0; _win_frames = 0; _win_ms = 0.0; _win_load = 0.0
	if fixed:
		return
	var tsec := now / 1.0e6
	# Mobilgerät (App im Vordergrund, Bildschirm 60 Hz): unter ~47 Bildern pro Sekunde runterschalten.
	# Am Mac drosselt das System verdeckte Fenster auf 30 Bilder – dort erst bei echtem Ruckeln (< 22) und nie unter Stufe 1.
	var mobile := is_mobile()
	var slow := avg_ms > 1000.0 / 47.0 if mobile else avg_ms > 1000.0 / 22.0
	var floor_l := 0 if mobile else 1
	if slow:
		_bad += 1; _good = 0
		if (_bad >= (2 if mobile else 3) or (mobile and avg_ms > 1000.0 / 34.0)) and level > floor_l:
			_bad = 0
			# gerade erst hochgeschaltet und schon wieder zu langsam: diese Stufe ist zu viel für das Gerät
			_blocked[level] = INF if tsec - _up_at < 15.0 else tsec + 45.0
			set_level(level - 1)
			_settle = 2.5
	elif avg_ms < 1000.0 / 57.0:
		_good += 1; _bad = 0
		if _good >= 4 and level < max_level and tsec > float(_blocked.get(level + 1, 0.0)):
			_good = 0
			set_level(level + 1)
			_up_at = tsec
			_settle = 2.5
	else:
		_bad = 0; _good = 0

## Kurzbeschreibung für das Messprotokoll
func describe() -> String:
	return "q=%d(%s) scale=%.2f avg=%.1fms load=%.1fms" % [level, LEVELS[level].name, LEVELS[level].scale, avg_ms, load_ms]
