extends RefCounted
## Mission „Wir bauen die ISS“ – fünf Teile wie beim echten Aufbau 1998 bis 2000:
##   1 Sarja (Proton-Rakete, ohne Menschen, von der Erde gesteuert): trennt sich im Orbit ab und bleibt dort
##   2 Unity (Space Shuttle): Station einholen und vorne andocken
##   3 Swesda (Wohnmodul): hinten andocken
##   4 Solarflügel (P6): oben andocken, die riesigen Flügel klappen auf
##   5 erste Mannschaft (Sojus): Paul fliegt selbst hin und schwebt hinein – Finale
## Die Station wächst sichtbar: Man fliegt immer zu der Station mit allen Teilen davor (Modelle in station.gd).
## Der Fortschritt (welcher Teil als Nächstes dran ist) steht in main.progress ("bau", "bau_next").

const P := preload("res://scripts/phys.gd")
const Parts := preload("res://scripts/parts.gd")
const Station := preload("res://scripts/station.gd")
const Toon := preload("res://scripts/toon.gd")
const T := preload("res://scripts/lang.gd")

const COUNT := 5
const LEAD := 9.0 * PI / 180.0          # so weit fliegt die Station voraus, wenn wir den Orbit erreichen
const PE_GOAL := P.ORBIT_ALT - 3000.0    # ab Teil 2: Tiefpunkt fast so hoch wie die Station
const FACT := {2: "bau_shuttle", 3: "bau_countries", 4: "bau_90", 5: "bau_40"}
const DOCKED_LINE := {2: "bau2_done", 3: "bau3_done", 4: "bau4_dock", 5: "bau5_dock"}
const RESULT := {1: "Sarja ist im Orbit!", 2: "Unity ist angedockt!", 3: "Swesda ist angedockt!", 4: "Die Solarflügel sind offen!", 5: "Die ISS ist fertig! 🎉"}
const SHOW_DIST := {2: 16.0, 3: 22.0, 4: 16.0, 5: 19.0}

var M        # die Mission (missions.gd)
var f        # der Flug (flight.gd)
var part := 1
var S := {}

func _init(mission, p: int) -> void:
	M = mission; f = mission.f; part = clampi(p, 1, COUNT)

func say(id: String) -> void:
	M.say(id)

## Was in diesem Teil hochfliegt (Schlüssel in Parts.PAYLOADS)
func payload() -> String:
	return Station.KEYS[part - 1]

## Ab wann der Aufstieg als „im Orbit“ gilt
func pe_goal() -> float:
	return P.ATM + 1500.0 if part == 1 else PE_GOAL

## Sätze aus S.queue nacheinander sagen. true, solange Mira noch spricht oder etwas zu sagen hat.
func _talk() -> bool:
	if f.speaking():
		return true
	var q: Array = S.get("queue", [])
	if q.size() > 0:
		say(q.pop_front())
		return true
	return false

# =====================================================================
#  Einrichten
# =====================================================================
func setup() -> void:
	M.design["payload"] = payload()
	M.pad_flight(M.design)
	var intro: String = {1: "bau_lego", 5: "bau5_pad"}.get(part, "")
	if intro != "":
		S.queue = ["pad"]   # erst die Einleitung, dann wie immer der Startplatz-Satz
		say(intro)

# =====================================================================
#  Pro Bild
# =====================================================================
func update(dt: float) -> void:
	if M.pad_update():
		if M.phase == "pad":
			_talk()
		else:
			S.queue = []
		return
	var v = f.vessel
	if M.asc != "orbit":
		if v != null:
			M.ascent_help(dt)
		return
	match M.phase:
		"sep":
			_sep_update(dt)
		"chase":
			var el := P.elements(v.x, v.y, v.vx, v.vy)
			f.objective = "Hol die Station ein (⏩ Zeitraffer)"; f.keys_hint = [["⏩ halten", not f.inp.warp], ["Karte", false]]
			if not el.esc and el.a > f.iss.r - 400.0 and not f.speaking():
				M.phase = "turn"; say("iss2")   # zu hoch: so holt man nicht auf, erst ein bisschen bremsen
				return
			if FACT.has(part) and not S.has("fact") and f.t - S.chase_at > 5.0 and not f.speaking():
				S.fact = true; say(FACT[part])
			if M.iss_dist() < 3800.0:
				M.phase = "near"; f.warp = 1.0; say("bau_near"); _drop_stages(); S.dock_at = f.t + 3.0
		"turn":
			var el := P.elements(v.x, v.y, v.vx, v.vy)
			f.objective = "Ein kleines bisschen bremsen"
			f.keys_hint = [["Zurück ⤺", f.sas != "retro"], ["Motor = bremsen 🔥", f.sas == "retro" and v.throttle == 0.0]]
			f.max_throttle = 0.15
			if not el.esc and el.a < f.iss.r - 1200.0:
				M.phase = "chase"; f.cut = true; f.sas = "pro"; f.max_throttle = 1.0
				M.main.audio.sfx("ding"); say("iss3")
		"near":
			f.objective = "Die Station ist ganz nah"; f.keys_hint = []
			if f.dock.is_empty() and f.t > S.dock_at:
				f.start_dock(); f.dock.roll = Station.dock_roll()
				M.phase = "dock"; f.objective = "Andocken am gelben Ring"; say("dock1")
				f.keys_hint = [["◀ ▶ ▲ ▼ zielen", true], ["Motor = langsam vor", false]]
		"docked":
			if f.t > S.show_at and not f.speaking():
				_to_show()
		"show":
			_show_update(dt)

## Teil 1: Sarja trennt sich ab und klappt ihre Flügel auf
func _sep_update(dt: float) -> void:
	f.objective = "Sarja trennt sich ab"; f.keys_hint = []
	if not S.has("sep") and f.t > S.sep_at:
		_separate()
	if not S.has("sep"):
		return
	S.unfold = minf(1.0, S.unfold + dt / 4.0)
	Station.set_unfold(f.iss.node.get_meta("unfold"), S.unfold)
	f.cam_yaw += dt * 0.1
	if S.unfold >= 1.0:
		f.objective = "Der Anfang der Raumstation!"
		if not _talk():
			M.finish(true, "🛰️", RESULT[1], "issbau1", 3.0)

func _separate() -> void:
	S.sep = true; S.unfold = 0.0
	var v = f.vessel
	var cap: Node3D = v.cap
	var l := Parts.top_h(v.design)
	var c: Vector3 = cap.global_transform * Vector3(0, l / 2.0, 0)
	var b: Dictionary = f.make_iss_body(0.0, P.ORBIT_ALT, Station.build(1, 0, true))
	b.dynamic = true; b.x = c.x; b.y = c.y; b.vx = v.vx; b.vy = v.vy; b.mass = 20000.0; b.cd_a = 30.0
	f.iss = b; f.iss_visual(b)
	_drop_nose(v)
	cap.visible = false
	# die leere Oberstufe bremst ein kleines bisschen und bleibt zurück
	var d := Vector2(cos(v.hd), sin(v.hd))
	v.vx -= d.x * 1.2; v.vy -= d.y * 1.2
	M.main.audio.sfx("clack"); f.burst_fx(c, 0.8)
	f.cam_target = b; f.cam_base = 16.0; f.set_cam_mode(1)
	S.queue = ["bau1_done", "bau_ground"]

## Die Spitze über dem Modul fliegt weg
func _drop_nose(v) -> void:
	var cap: Node3D = v.cap
	if not cap.has_meta("nose"):
		return
	var nose: Node3D = cap.get_meta("nose")
	if not is_instance_valid(nose) or nose.get_parent() != cap:
		return
	var wp := nose.global_position
	var up := Vector2(v.x, v.y).normalized()
	f.add_debris(nose, wp.x, wp.y, v.vx + up.x * 2.5, v.vy + up.y * 2.5, v.hd, 0.9, 2.0, 300.0, "nose")

## Vor dem Andocken: alle leeren Stufen weg, nur das Modul (oder die Kapsel) fliegt weiter
func _drop_stages() -> void:
	var v = f.vessel
	S.quiet = true
	for i in v.st.size():
		if v.capsule_only():
			break
		f.do_stage()
	S.quiet = false
	_drop_nose(v)

## Station auf ihre Bahn setzen: ein Stück vor uns
func _spawn_station() -> void:
	var v = f.vessel
	var phi: float = atan2(v.y, v.x)
	var b: Dictionary = f.make_iss_body(0.0, P.ORBIT_ALT, Station.build(part - 1, part))
	b.theta0 = phi + LEAD - b.w * f.t
	f.iss_rails(b, f.t)
	f.iss = b

## Angedockt: das Modul gehört jetzt zur Station (Station mit einem Teil mehr neu bauen, gleiche Lage)
func _merge() -> void:
	var old: Node3D = f.iss.node
	var nn := Station.build(part, part, part == 4)
	f.add_child(nn)
	nn.global_transform = old.global_transform
	old.queue_free()
	f.iss.node = nn
	if f.vessel != null:
		f.vessel.group.visible = false

## Nach dem Andocken: Kamera fliegt um die gewachsene Station
func _to_show() -> void:
	f.dock = {}
	if f.vessel != null:
		f.vessel.group.queue_free(); f.vessel = null
	f.cam_target = f.iss; f.cam_base = SHOW_DIST.get(part, 16.0); f.set_cam_mode(1)
	M.phase = "show"; S.show_t = 0.0
	if part == 5:
		f.cam_yaw = -1.05; f.cam_pitch = 0.2   # von hinten schauen: da sind Kapsel und Luke
		var paul := Toon.astronaut()
		paul.scale = Vector3.ONE * 0.95
		f.iss.node.add_child(paul)
		S.paul = paul

func _show_update(dt: float) -> void:
	S.show_t += dt
	f.keys_hint = []
	f.cam_yaw += dt * (0.05 if part == 5 and not S.has("fin") else 0.12)
	match part:
		4:
			var k := clampf((S.show_t - 0.5) / 6.0, 0.0, 1.0)
			Station.set_unfold(f.iss.node.get_meta("unfold"), k)
			f.cam_dist = lerpf(16.0, 52.0, smoothstep(0.0, 1.0, k))
			f.objective = "Die Solarflügel klappen auf"
			if k >= 1.0:
				if not S.has("q"):
					S.q = true; S.queue = ["bau4_done"]
				f.objective = "Die Station hat Strom!"
				if not _talk():
					M.finish(true, "☀️", RESULT[4], "issbau4", 3.0)
		5:
			_paul_update(dt)
		_:
			f.objective = "Die Station wächst!"
			if S.show_t > 2.5 and not _talk():
				M.finish(true, "🛰️", RESULT[part], "issbau%d" % part, 3.0)

## Teil 5: Paul schwebt von der Kapsel zur Luke von Swesda – dann das Finale
func _paul_update(_dt: float) -> void:
	var paul = S.get("paul")
	var k := clampf(S.show_t / 6.0, 0.0, 1.0)
	var a := Vector3(1.0, 1.4, -14.2)     # über der Sojus
	var b := Vector3(0.0, 1.35, -8.6)     # Luke oben an Swesda
	var e := smoothstep(0.0, 1.0, k)
	var tt := Time.get_ticks_msec() / 1000.0
	if paul != null and is_instance_valid(paul):
		paul.position = a.lerp(b, e) + Vector3(0, sin(tt * 2.0) * 0.12, 0)
		paul.rotation = Vector3(sin(tt * 0.9) * 0.2, PI * 0.5 + sin(tt * 0.6) * 0.3, sin(tt * 0.7) * 0.15)
		paul.scale = Vector3.ONE * maxf(0.01, 0.95 * (1.0 - smoothstep(0.85, 1.0, k)))
		Toon.animate(paul, tt, true)
	f.objective = "Paul schwebt in die Station"
	if k >= 1.0 and not S.has("fin"):
		S.fin = true
		if paul != null and is_instance_valid(paul):
			paul.queue_free()
		S.paul = null
		f.cam_base = 27.0; f.set_cam_mode(1)
		M.main.audio.sfx("win"); M.main._confetti()
		S.queue = ["bau5_done", "bau_field"]
		S.fin_t = S.show_t
	if S.has("fin"):
		f.objective = "Die ISS ist fertig! 🎉"
		if S.show_t - S.fin_t > 1.0 and not _talk():
			M.finish(true, "🎉", RESULT[5], "issbau5", 3.0)

# =====================================================================
#  Ereignisse
# =====================================================================
func on(e: String, d) -> void:
	match e:
		"orbit":
			if part < 5:
				f.sci["sci_weightless"] = true   # da schwebt niemand: in den Modulen sitzt kein Mensch
			if part == 1:
				M.phase = "sep"; f.auto = false; f.warp = 1.0; f.warp_lock = 1.0
				S.sep_at = f.t + 3.0; say("bau1_sep")
			else:
				_spawn_station()
				M.phase = "chase"; S.chase_at = f.t; say("bau_chase")
		"docked":
			M.phase = "docked"; f.keys_hint = []; M.main.audio.sfx("win")
			_merge(); say(DOCKED_LINE[part]); S.show_at = f.t + 2.5
			f.objective = "Angedockt! 🎉"
		"landed":
			M.landed_lines(d); M.finish(false, "🪂", "Zurück auf der Erde – noch mehr Tempo zur Seite!", "", 5.0)
		"staging", "capsule":
			if not S.get("quiet", false):
				M.std_on(e, d)
		_:
			M.std_on(e, d)

# =====================================================================
#  Bordcomputer, Zeitraffer, Anzeige
# =====================================================================
func auto_throttle(v) -> float:
	if M.asc != "orbit":
		var a: float = f.autopilot_ascent(v)
		if part > 1 and M.asc == "circ":
			# weiter Gas geben, bis der Tiefpunkt fast so hoch ist wie die Station
			var g: Dictionary = f.ascent_guide(v)
			if g.phase == "orbit" and g.el.pe < PE_GOAL + 500.0 and g.el.ap < P.ORBIT_ALT + 4000.0:
				f.sas = "guide"; f.guide_hd = g.hd
				return 1.0
		return a
	if M.phase == "turn":
		f.sas = "retro"
		return 1.0 if absf(P.ang_diff(atan2(v.vy, v.vx) + PI, v.hd)) < 0.15 else 0.0
	return 0.0

func auto_warp() -> bool:
	return M.asc == "orbit" and M.phase == "chase"

func warp_cap() -> float:
	if M.asc != "orbit":
		return M.ascent_warp_cap()
	if M.phase == "chase":
		return 10.0 if M.iss_dist() < 5000.0 else 100.0
	return 1.0

func hud_extra() -> String:
	if M.phase in ["chase", "turn", "near"] and f.vessel != null and f.iss != null:
		return T.t("Abstand ISS  %d km") % int(M.iss_dist() / 1000.0 * P.ALT_K)
	return ""
