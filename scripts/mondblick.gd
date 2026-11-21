extends RefCounted
## Beim Vorbeiflug am Mond (Mission „Um den Mond herum“) gibt es viel zu sehen:
##   Mira erklärt die Krater und die Rückseite, hinter dem Mond ist Funkstille (die Erde hört uns nicht),
##   danach geht die Erde über dem Mond auf (eigene Kamera, wie das berühmte Foto von Apollo 8),
##   und mit Tippen aufs Bild macht Paul Fotos. Beim Mond läuft die Zeit langsamer.

const P := preload("res://scripts/phys.gd")
const MW := preload("res://scripts/mondwelt.gd")

var M          # die Mission (missions.gd)
var f          # der Flug (flight.gd)
var state := ""     # "" -> near -> los (gleich hinter dem Mond) -> behind -> rise (Erdaufgang) -> leave
var S := {}
var photos := 0
var queue: Array = []

func _init(mission) -> void:
	M = mission; f = mission.f

func _say(id: String) -> void:
	M.say(id)

## Sätze nacheinander, ohne Mira zu unterbrechen
func _talk() -> void:
	if queue.size() > 0 and not f.speaking():
		_say(queue.pop_front())

## Pro Bild, sobald wir nah am Mond sind (dm = Abstand zum Mondmittelpunkt)
func update(_dt: float, dm: float) -> void:
	var v = f.vessel
	if v == null:
		return
	var mc := P.moon_xy(f.t)
	var mv := P.moon_vel(f.t)
	var rel := Vector2(v.x, v.y) - mc
	var w := Vector2(v.vx, v.vy) - mv
	match state:
		"":
			state = "near"; S.near_t = f.t
			# „Gleich siehst du die Rückseite“ nur, wenn die Bahn wirklich hinter den Mond führt
			queue = ["ml_fb_craters", "ml_fb_far", "ml_photo_hint"] if f.pred.get("moon_far", false) else ["ml_fb_craters", "ml_photo_hint"]
		"near":
			_talk()
			if _far(rel, mc) and not _hidden(rel, mc) and not _hidden(rel + w * 80.0, mc):
				state = "far"; S.eu_min = _earth_up(rel, mc)   # hinter dem Mond, aber die Erde bleibt zu sehen
			elif _hidden(rel + w * 80.0, mc) and dm < 70000.0:
				state = "los"; queue = []
				if not f.speaking() or f.t - S.near_t > 20.0:
					_say("ml_fb_los")
				else:
					queue = ["ml_fb_los"]
			elif _hidden(rel, mc):
				state = "behind"; S.behind_t = f.t; queue = []
		"far":
			_talk()
			var eu := _earth_up(rel, mc)
			S.eu_min = minf(S.eu_min, eu)
			if _hidden(rel, mc):
				state = "behind"; S.behind_t = f.t; queue = []
			elif eu > S.eu_min + 0.04 and not f.speaking():
				state = "rise"; S.rise_t = f.t; S.rise_real = _now()
				_say("ml_fb_rise"); queue = ["ml_fb_apollo8", "ml_photo_hint2"]
		"los":
			_talk()
			if _hidden(rel, mc):
				state = "behind"; S.behind_t = f.t; queue = []
		"behind":
			# Funkstille: Mira hört uns nicht (auch keine Wissens-Sätze zwischendurch)
			f.sci["last"] = _now()
			if not _hidden(rel, mc):
				state = "rise"; S.rise_t = f.t; S.rise_real = _now(); S.cam_k = 0.0
				M.main.audio.sfx("beep")
				_say("ml_fb_rise"); queue = ["ml_fb_apollo8", "ml_photo_hint2"]
		"rise":
			_talk()
			if (_now() - S.rise_real > 34.0 and queue.is_empty() and not f.speaking()) or dm > 85000.0:
				state = "leave"
	# schon wieder weit weg (z. B. die Bahn führte nicht hinter den Mond): weiter nach Hause
	if state in ["near", "los", "behind", "far"] and dm > 85000.0:
		state = "leave"

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

## Verdeckt der Mond die Erde? (Punkt rel relativ zum Mond, Mondmitte mc)
func _hidden(rel: Vector2, mc: Vector2) -> bool:
	var p := mc + rel
	var pl := p.length()
	var d := p / pl
	var along := mc.dot(d)
	if along <= 0.0 or along >= pl:
		return false
	return (mc - d * along).length() < P.RMOON * 1.02

## Sind wir auf der Rückseite (von der Erde aus hinter dem Mond)?
func _far(rel: Vector2, mc: Vector2) -> bool:
	return rel.dot(mc.normalized()) > 0.0

## Wie hoch steht die Erde über dem Mondrand, von der Rakete aus gesehen? (rad, negativ = verdeckt)
func _earth_up(rel: Vector2, mc: Vector2) -> float:
	var p := mc + rel
	var to_e := (-p).normalized()
	var down := (-rel).normalized()
	return acos(clampf(to_e.dot(down), -1.0, 1.0)) - asin(clampf(P.RMOON / rel.length(), 0.0, 1.0))

## Fertig mit dem Mond? (Dann darf die Mission weiter zum Heimflug.)
func done() -> bool:
	return state == "leave" or state == ""

func objective() -> String:
	match state:
		"behind": return "📡 Funkstille hinter dem Mond …"
		"rise": return "🌍 Erdaufgang! Tipp aufs Bild für ein Foto 📷"
		"near", "los", "far": return "Beim Mond! 🌙 Tipp aufs Bild für ein Foto 📷"
	return ""

## Zeitraffer beim Mond: langsam am nächsten Punkt und beim Erdaufgang (mit ⏩ etwas schneller)
func warp_cap() -> float:
	var v = f.vessel
	if v == null:
		return 1e9
	var mc := P.moon_xy(f.t)
	var dm := Vector2(v.x - mc.x, v.y - mc.y).length()
	var near_min: float = f.pred.get("moon_min", dm) if f.pred.get("moon_min_t", 1e9) < 3000.0 else dm
	var hold: bool = f.inp.warp and not f.auto
	if state == "rise" and _now() - S.get("rise_real", 0.0) < 24.0:
		return 1.0
	if dm < near_min + 9000.0 or state in ["los", "behind", "far"]:
		return 6.0 if hold else 2.0
	if dm < 75000.0:
		return 12.0 if hold else 5.0
	return 1e9

## Erdaufgang: Kamera hinter der Rakete, Blick zur Erde, unten der Mondrand
func camera(dt: float, drag: bool) -> bool:
	if state != "rise" or drag or f.vessel == null:
		return false
	if _now() - S.get("rise_real", 0.0) > 30.0:
		return false
	var v = f.vessel
	var V := Vector3(v.x, v.y, 0)
	var mc := P.moon_xy(f.t)
	var U := (V - Vector3(mc.x, mc.y, 0)).normalized()
	var E := (-V).normalized()
	var N := Vector3(0, 0, 1)
	var dist := 45.0 + 25.0 * minf(1.0, (_now() - S.rise_real) / 30.0)
	var pos := V - E * dist + U * dist * 0.22 + N * dist * 0.3
	var look := V + E * dist * 1.5 - U * dist * 0.1
	MW.smooth_cam(f, S, V, pos, look, U, dt, 1.0)
	return true

## Foto (Tippen aufs Bild): nur nah am Mond
func photo() -> void:
	var v = f.vessel
	if v == null or state in ["", "leave"]:
		return
	photos += 1
	MW.photo(M.main, photos)
	if not f.speaking() and state != "behind":
		_say(["ml_photo1", "ml_photo2", "ml_photo3"][(photos - 1) % 3])
