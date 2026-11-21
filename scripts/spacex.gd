extends RefCounted
## Mission „SpaceX-Modus“: Die erste Stufe landet wieder – wie bei der Falcon 9 von SpaceX.
##   Teil 1: zurück zur Landezone neben dem Startplatz (mit Rückflug-Zündung, „Boostback“)
##   Teil 2: Landung auf dem Drohnenschiff draußen im Meer (kein Rückflug nötig)
## Ablauf: Start → MECO (Haupttriebwerke aus, Reserve bleibt im Tank) → Stufentrennung (die zweite Stufe fliegt
## allein weiter in den Orbit) → Wende mit Kaltgasdüsen → [Rückflug-Zündung] → Gitterflossen → Bremszündung
## gegen die Hitze → Landezündung (ein Triebwerk, fein geregelt) → Landebeine → Aufsetzen auf dem X.
## Nach der Trennung steuert man die erste Stufe (eigenes Raumschiff-Objekt aus booster.gd).
## Der Startplatz steht für diese Mission an der Küste (wie Cape Canaveral): Landezone im Inland, Schiff auf dem Meer.

const P := preload("res://scripts/phys.gd")
const Parts := preload("res://scripts/parts.gd")
const Booster := preload("res://scripts/booster.gd")
const G := preload("res://scripts/spacex_gfx.gd")
const T := preload("res://scripts/lang.gd")

const COUNT := 2
const PAD_PHI := 110.5 * PI / 180.0      # Startplatz an der Küste (die Küste beginnt bei ca. 111,6°)
const LZ_PHI := PAD_PHI - 520.0 / P.R      # Landezone: 520 m hinter dem Startplatz, an Land
const SEA_MIN := 112.8 * PI / 180.0       # so nah an der Küste darf das Schiff höchstens liegen
const SHIP_NOMINAL := 117.8 * PI / 180.0  # da landet die Stufe ungefähr, wenn alles nach Plan läuft
const FALCON := {"color": 5, "stages": [{"tanks": 5, "engine": "big", "boosters": 0, "fins": false}, {"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}]}
const RESERVE := {1: 0.33, 2: 0.22}       # so viel Treibstoff braucht die Stufe noch fürs Landen (Anteil)
const WINDOW := 0.05                      # ab Reserve + WINDOW darf man loslassen (MECO)
const LATE := 0.06                        # so weit unter der Reserve: zu spät
const ENG3 := 0.45      # Rückflug- und Bremszündung: drei Triebwerke
const ENG1 := 0.6       # Landezündung: nur das mittlere Triebwerk, zwischen 40 und 100 % regelbar
const ENTRY_ALT := 3300.0
const ENTRY_K := 0.6    # Bremszündung: bis auf 60 % des Tempos abbremsen
const IGN := 0.8        # Landezündung, wenn das Triebwerk schon 80 % geben müsste
const TD_V := 2.0       # Aufsetz-Tempo, auf das der Computer zielt
const HEAT0 := 2.0e6
const HEAT_MAX := 9.5e6 # ohne Bremszündung wird die Stufe zu heiß
const V_OK := 6.0       # weich genug (senkrecht, m/s)
const H_OK := 3.0       # seitlich
const TILT_OK := 0.18   # ca. 10°
const LZ_OK := 26.0     # Radius der Landezone, in dem man auf dem X steht
const DECK_OK := 15.0   # halbe Decklänge, in der man auf dem Schiff steht
const RESULT := {1: "Die Stufe ist gelandet!", 2: "Gelandet auf dem Schiff!"}
const STEPS := {1: ["Start", "MECO", "Trennung", "Wende", "Rückflug", "Bremsen", "Landen"], 2: ["Start", "MECO", "Trennung", "Wende", "Bremsen", "Landen"]}

var M        # die Mission (missions.gd)
var f        # der Flug (flight.gd)
var part := 1
var S := {}
var B = null          # die erste Stufe nach der Trennung (booster.gd)
var lz: Node3D
var ship: Node3D
var ship_phi := SHIP_NOMINAL
var pred := {}        # Vorausschau der Landung (was passiert, wenn der Computer ab jetzt fliegt)
var pred_at := -1.0

func _init(mission, p: int) -> void:
	M = mission; f = mission.f; part = clampi(p, 1, COUNT)

# =====================================================================
#  Fortschritt (welcher Teil als Nächstes dran ist) und Welt
# =====================================================================
const SAVE := "user://spacex.cfg"
static var test_part := 0   # Testpilot (--part=N): diesen Teil fliegen, ohne die Datei zu lesen

static func next_part() -> int:
	if test_part > 0:
		return test_part
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		return clampi(int(cfg.get_value("spacex", "next", 1)), 1, COUNT)
	return 1

static func set_next(n: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("spacex", "next", clampi(n, 1, COUNT))
	cfg.save(SAVE)

## Teil geschafft: Teil 2 ist dran; nach Teil 2 gibt es den Stern und es geht wieder bei Teil 1 los
func done() -> void:
	set_next(2 if part == 1 else 1)
	if part == COUNT:
		M.main.mark_done("spacex")

static func _surface(phi: float, h := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), phi - PI / 2.0), Vector3(cos(phi), sin(phi), 0) * (P.R + h))

## Startplatz an die Küste stellen, Landezone und Schiff aufbauen
static func place_world(world: Node3D) -> Array:
	var pad: Node3D = world.pad
	if not pad.has_meta("sx_home"):
		pad.set_meta("sx_home", pad.transform)
	pad.transform = _surface(PAD_PHI)
	var lz_n: Node3D = world.get_node_or_null("SxLZ")
	if lz_n == null:
		lz_n = G.build_lz(); world.add_child(lz_n)
	lz_n.transform = _surface(LZ_PHI, 0.0)
	lz_n.visible = true
	var sh: Node3D = world.get_node_or_null("SxShip")
	if sh == null:
		sh = G.build_droneship(); world.add_child(sh)
	return [lz_n, sh]

## Rauch beim Landen dünner machen (sonst verschwindet die Stufe in ihrer eigenen Wolke); 1.0 = wie immer
static func smoke_amount(flight: Node, k: float) -> void:
	if flight == null:
		return
	for n in ["smoke", "launch_cloud"]:
		var p = flight.get(n)
		if p is Object and "amount_ratio" in p:
			p.amount_ratio = k if n == "smoke" else minf(1.0, k * 2.0)

## Für alle anderen Missionen: Startplatz zurück, Landezone und Schiff weg (missions.gd ruft das bei jedem Flug)
static func reset_world(world: Node3D, flight: Node = null) -> void:
	smoke_amount(flight, 1.0)
	if world == null or world.pad == null:
		return
	if world.pad.has_meta("sx_home"):
		world.pad.transform = world.pad.get_meta("sx_home")
		world.pad.remove_meta("sx_home")
	for n in ["SxLZ", "SxShip"]:
		var nd: Node3D = world.get_node_or_null(n)
		if nd:
			nd.visible = false

func say(id: String) -> void:
	M.say(id)

## Sätze aus S.queue nacheinander sagen. true, solange Mira noch spricht oder etwas zu sagen hat.
func _talk() -> bool:
	if f.speaking():
		return true
	var q: Array = S.get("queue", [])
	if q.size() > 0:
		say(q.pop_front())
		return true
	return false

## Sätze, die warten können (Wissen): kommen, wenn Mira gerade nichts sagt
func _later(ids: Array) -> void:
	var q: Array = S.get("queue", [])
	q.append_array(ids)
	S.queue = q

# =====================================================================
#  Einrichten
# =====================================================================
func setup() -> void:
	var nodes := place_world(M.main.world)
	lz = nodes[0]; ship = nodes[1]
	ship.visible = part == 2
	_place_ship(SHIP_NOMINAL)
	var d := FALCON.duplicate(true)
	M.design = d
	M.pad_flight(d)
	var v = f.vessel
	v.x = cos(PAD_PHI) * (P.R + v.h / 2.0); v.y = sin(PAD_PHI) * (P.R + v.h / 2.0); v.hd = PAD_PHI
	f.hold = PAD_PHI; f.sas = "hold"
	f.snap_cam()
	# Falcon-Look: weiß, mit eingeklappten Gitterflossen und Landebeinen
	G.paint_falcon(v.stage_nodes)
	G.add_grid_fins(v.stage_nodes[0])
	G.add_legs(v.stage_nodes[0])
	for k in ["sci_meco", "sci_vac", "sci_blackout", "sci_weightless"]:
		f.sci[k] = true   # das erklärt Mira hier selbst
	M.phase = "pad"
	S.queue = ["sx_why", "pad"]
	say("sx_intro1" if part == 1 else "sx_intro2")

func _place_ship(phi: float) -> void:
	ship_phi = phi
	if ship:
		var u := Vector3(cos(phi), sin(phi), 0)
		var e := Vector3(-u.y, u.x, 0)
		ship.global_transform = Transform3D(Basis(e, u, Vector3(0, 0, -1)), u * P.R)

func target_phi() -> float:
	return LZ_PHI if part == 1 else ship_phi

## Höhe der Landefläche über dem Meeresspiegel (Deck schaukelt mit den Wellen)
func surface_h() -> float:
	return 0.0 if part == 1 else G.DECK_H + _bob()

func _bob() -> float:
	return sin(f.t * 0.8) * 0.18

func _pitch() -> float:
	return sin(f.t * 0.45) * 0.012

# =====================================================================
#  Physik-Hilfen (gleiche Formeln wie flight.gd / vessel.gd)
# =====================================================================
func _mdot() -> float:
	var e: Dictionary = B.st[0].e if B else Parts.ENGINES.big
	return e.thrust * 1000.0 / (e.isp_vac * P.G0)

func _thrust(thr: float, alt: float) -> float:
	var e: Dictionary = Parts.ENGINES.big
	var p := P.rho(alt) / P.RHO0
	return _mdot() * thr * (e.isp_vac + (e.isp_sl - e.isp_vac) * p) * P.G0

## Wie stark (Anteil am Landetriebwerk) müsste jetzt gebremst werden, um genau auf der Landefläche anzuhalten?
## Bremsen entlang der Flugbahn (wie eine Schwerkraftkurve rückwärts). gnd: Höhe der Unterkante über dem Mittelpunkt.
func _need(x: float, y: float, vx: float, vy: float, m: float, gnd: float) -> float:
	var r := sqrt(x * x + y * y)
	var alt := r - P.R - gnd
	var sp := sqrt(vx * vx + vy * vy)
	var vr := (x * vx + y * vy) / r
	var sg := maxf(0.05, -vr / maxf(sp, 0.1))
	var d := maxf(0.3, alt - 0.3) / sg
	var a := maxf(0.0, sp * sp - TD_V * TD_V) / (2.0 * d) + P.G0 * sg
	return a / (_thrust(ENG1, r - P.R) / m)

## Ausrichtung beim Landen: erst gegen die Flugrichtung, ganz unten senkrecht (seitliches Tempo wegnehmen)
func _land_hd(x: float, y: float, vx: float, vy: float, alt_b: float, steer: float, xe: float) -> float:
	var up := atan2(y, x)
	var sp := sqrt(vx * vx + vy * vy)
	if sp < 6.0 or alt_b < 15.0:
		var vh := (-y * vx + x * vy) / sqrt(x * x + y * y)
		return up - clampf(0.08 * vh + 0.002 * xe, -0.25, 0.25)
	return atan2(vy, vx) + PI + steer

## Vorausschau: Wo und wie kommt die Stufe auf, wenn der Bordcomputer ab jetzt fliegt?
## (Bremszündung, Gitterflossen, Landezündung – ohne seitliches Lenken.)
func _predict(phase: String) -> Dictionary:
	var x: float = B.x
	var y: float = B.y
	var vx: float = B.vx
	var vy: float = B.vy
	var fuel: float = B.st[0].fuel
	var dry: float = B.st[0].dry
	var gnd: float = B.h / 2.0 + surface_h()
	var ph := phase
	if ph in ["flip", "boost", "sep"]:
		ph = "coast"
	var ev: float = S.get("entry_v", -1.0)
	var mdot := _mdot()
	var cda: float = Booster.CD_FINS
	var heat := 0.0
	var tt := 0.0
	var tphi := target_phi()
	for i in 6000:
		var r := sqrt(x * x + y * y)
		var alt := r - P.R
		if alt - gnd <= 0.0:
			return {"phi": atan2(y, x), "sp": sqrt(vx * vx + vy * vy), "fuel": fuel, "heat": heat, "t": tt,
				"miss": P.ang_diff(atan2(y, x), tphi) * P.R, "n": i}
		var h := 0.1 if alt - gnd > 300.0 else 0.04
		var sp := sqrt(vx * vx + vy * vy)
		var vr := (x * vx + y * vy) / r
		var m := (dry + fuel) * 1000.0
		var thr := 0.0
		var hd := atan2(vy, vx) + PI
		if ph == "coast" and vr < -25.0 and alt < ENTRY_ALT:
			ph = "entry"
			if ev < 0.0:
				ev = sp * ENTRY_K
		if ph == "entry":
			thr = ENG3
			if sp <= ev or alt < 1700.0:
				ph = "aero"
		if ph == "aero" and vr < 0.0 and _need(x, y, vx, vy, m, gnd) >= IGN:
			ph = "land"
		if ph == "land":
			var n := _need(x, y, vx, vy, m, gnd)
			thr = ENG1 * clampf(n, 0.4, 1.0)
			if n < 0.3 or (vr > -0.5 and alt - gnd > 1.0):
				thr = 0.0
			hd = _land_hd(x, y, vx, vy, alt - gnd, 0.0, 0.0)
		if fuel <= 0.0:
			thr = 0.0
		var g := P.GM / (r * r * r)
		var ax := -x * g
		var ay := -y * g
		if thr > 0.0:
			var F := _thrust(thr, alt)
			fuel = maxf(0.0, fuel - mdot * thr * h / 1000.0)
			ax += F / m * cos(hd); ay += F / m * sin(hd)
		var rr := P.rho(alt)
		if rr > 0.0:
			var k := 0.5 * rr * sp * cda / m
			ax -= k * vx; ay -= k * vy
			heat += maxf(0.0, sqrt(rr) * sp * sp * sp - HEAT0) * h
		vx += ax * h; vy += ay * h
		x += vx * h; y += vy * h
		tt += h
	return {}

## Vorausschau, aber höchstens alle paar Zehntelsekunden Flugzeit (kostet Rechenzeit)
func _update_pred(phase: String, every := 0.15) -> void:
	var now: float = f.t
	if now - pred_at < every and now >= pred_at and not pred.is_empty():
		return
	pred_at = now
	var t0 := Time.get_ticks_usec()
	pred = _predict(phase)
	var us := Time.get_ticks_usec() - t0
	if us > S.get("pred_us", 0):
		S.pred_us = us; S.pred_ph = phase + " n=" + str(pred.get("n", -1))

# =====================================================================
#  Pro Bild
# =====================================================================
func update(dt: float) -> void:
	_ship_motion()
	if B == null:
		var v = f.vessel
		if v and v.on_pad:
			v.hd = PAD_PHI   # flight.gd hält die Rakete am Startplatz bei 90° senkrecht – hier steht sie an der Küste
		if M.pad_update():
			if M.phase == "pad":
				_talk()
			else:
				S.queue = []
			return
		if v == null:
			return
		if M.phase in ["go", "ascent"]:
			_ascent(dt)
		elif M.phase == "meco":
			v.throttle = 0.0
			f.keys_hint = []; f.objective = "Brennschluss – gleich Stufentrennung"
			if f.t - S.meco_t > 2.2:
				_separate()
		return
	_upper(dt)
	_booster(dt)

## Schiff schaukelt auf den Wellen
func _ship_motion() -> void:
	if ship == null or not ship.visible:
		return
	var body: Node3D = ship.get_node("Body")
	body.position.y = _bob()
	body.rotation.z = _pitch()
	body.rotation.x = sin(f.t * 0.6) * 0.022

# ---------------------------------------------------------------------
#  Aufstieg und MECO
# ---------------------------------------------------------------------
func fuel_frac() -> float:
	var v = B if B else f.vessel
	if v == null:
		return 0.0
	return v.st[0].fuel / v.st[0].fuel0

func _ascent(_dt: float) -> void:
	var v = f.vessel
	if v.landed:
		return
	M.phase = "ascent"
	var g: Dictionary = f.ascent_guide(v)
	f.guide_hd = g.hd; f.show_guide = true
	var alt: float = sqrt(v.x * v.x + v.y * v.y) - P.R
	var fr := fuel_frac()
	var res: float = RESERVE[part]
	var thr: bool = v.throttle > 0.0
	if thr:
		S.burned = true
	var open := fr <= res + WINDOW
	if alt > 300.0 and not S.has("fuel_said"):
		S.fuel_said = true; say("sx_fuel")
	if open:
		f.objective = "Jetzt loslassen! Der Rest ist fürs Landen"
		f.keys_hint = [["Motor loslassen", thr]]
		if not S.has("now_said"):
			S.now_said = true; say("sx_meco_now"); M.main.audio.sfx("ding")
	else:
		f.objective = "Gas geben bis zum gelben Strich am Tank"
		f.keys_hint = [["Motor halten 🔥", not thr]]
	if fr < res - LATE and not S.has("late_said"):
		S.late_said = true; say("sx_late")
	if not thr and alt > 400.0 and S.has("burned"):
		if open:
			_meco()
		elif f.t - S.get("early_at", -100.0) > 9.0:
			S.early_at = f.t; say("sx_early")
	if fr <= 0.005:
		_meco()

func _meco() -> void:
	var v = f.vessel
	M.phase = "meco"; S.meco_t = f.t
	S.late = fuel_frac() < RESERVE[part] - 0.02
	v.throttle = 0.0; f.cut = true; f.show_guide = false; f.sas = "hold"; f.hold = v.hd
	M.main.ui.big_msg("MECO!", true); M.main.audio.sfx("ding")
	if not S.get("late", false):
		say("sx_meco")

# ---------------------------------------------------------------------
#  Stufentrennung: die erste Stufe wird zum eigenen Raumschiff, die zweite fliegt allein weiter
# ---------------------------------------------------------------------
func _separate() -> void:
	var v = f.vessel
	var sd0: Dictionary = v.st[0]
	var bd := {"color": FALCON.color, "stages": [FALCON.stages[0].duplicate()]}
	var b = Booster.new(bd, f)
	b.st[0].fuel = sd0.fuel
	b.relayout()
	var d := Vector2(cos(v.hd), sin(v.hd))
	var bottom: Vector2 = Vector2(v.x, v.y) - d * v.h / 2.0
	var c: Vector2 = bottom + d * b.h / 2.0
	b.x = c.x; b.y = c.y; b.vx = v.vx; b.vy = v.vy; b.hd = v.hd
	b.landed = false; b.on_pad = false; b.throttle = 0.0; b.g_max = v.g_max
	# die zweite Stufe mit der Kapsel fliegt allein weiter (vereinfacht: ohne eigene Bahnrechnung)
	var old0: Node3D = v.stage_nodes[0]
	old0.queue_free()
	var top_c: Vector2 = bottom + d * (b.h + (v.h - b.h) / 2.0)
	var up_d: Dictionary = f.add_debris(v.group, top_c.x, top_c.y, v.vx + d.x * 3.0, v.vy + d.y * 3.0, v.hd, 0.0, 1.0, 3500.0, "upper")
	up_d.survive = true
	S.upper = up_d; S.upper_flame = v.stage_nodes[1].get_meta("flame") if v.stage_nodes.size() > 1 else null
	B = b
	f.vessel = b
	b.group.global_transform = Transform3D(f.basis_heading(b.hd), Vector3(b.x, b.y, 0))
	f.pred = {}; f.cut = true; f.sas = "hold"; f.hold = b.hd; f.show_guide = false
	f.max_throttle = 1.0
	M.main.audio.sfx("clack"); f.shake = maxf(f.shake, 0.6)
	f.burst_fx(Vector3(c.x + d.x * b.h / 2.0, c.y + d.y * b.h / 2.0, 0), 1.2)
	M.main.ui.big_msg("Stufentrennung!", true)
	f.cam_base = b.h * 1.25 + 16.0; f.cam_dist = f.cam_base * 2.2
	S.sep_t = f.t; S.flip_hd = b.hd
	M.phase = "sep"
	S.queue = []
	say("sx_sep")
	for k in ["sci_newton", "sci_g", "sci_light", "sci_turn", "sci_maxq"]:
		f.sci[k] = true

func _upper(dt: float) -> void:
	if not S.has("upper"):
		return
	var u: Dictionary = S.upper
	if not u.alive:
		return
	var age: float = f.t - S.sep_t
	var fl = S.get("upper_flame")
	if age > 1.2:   # die zweite Stufe zündet ihr Triebwerk
		var k: float = dt * f.warp
		var d := Vector2(cos(u.hd), sin(u.hd))
		u.vx += d.x * 16.0 * k; u.vy += d.y * 16.0 * k
		var horiz: float = atan2(u.y, u.x) + PI / 2.0
		u.hd += clampf(P.ang_diff(horiz, u.hd), -0.05 * k, 0.05 * k)
		if fl and is_instance_valid(fl):
			fl.visible = true
			fl.scale = Vector3(2.0, randf_range(16.0, 19.0), 2.0)
	if age > 45.0:
		u.alive = false; (u.node as Node3D).visible = false

# ---------------------------------------------------------------------
#  Die erste Stufe fliegt zurück
# ---------------------------------------------------------------------
func _booster(dt: float) -> void:
	var b = B
	if b == null or S.has("over"):
		_after(dt)
		return
	var x: float = b.x
	var y: float = b.y
	var r := sqrt(x * x + y * y)
	var alt := r - P.R
	var up := atan2(y, x)
	var sp: float = sqrt(b.vx * b.vx + b.vy * b.vy)
	var vr: float = (x * b.vx + y * b.vy) / r
	var vh: float = (-y * b.vx + x * b.vy) / r
	var m: float = b.mass()
	var gnd: float = b.h / 2.0 + surface_h()
	var alt_b := alt - gnd
	var retro: float = atan2(b.vy, b.vx) + PI
	var want: bool = b.throttle > 0.0      # Motor-Knopf (oder Bordcomputer) will Schub
	var steer_in := (1.0 if f.inp.right else 0.0) - (1.0 if f.inp.left else 0.0)
	var k: float = dt * f.warp
	f.drop_timer = 0.0
	# Hitze beim Zurückfallen in die Luft
	var rr := P.rho(alt)
	var heat_rate := maxf(0.0, sqrt(rr) * sp * sp * sp - HEAT0)
	S.heat = S.get("heat", 0.0) + heat_rate * k
	_glow(heat_rate)
	if not S.has("touch"):
		S.last = {"vr": vr, "vh": vh, "tilt": P.ang_diff(b.hd, up), "miss": P.ang_diff(up, target_phi()) * P.R}
	var thr := 0.0
	var hd_target: float = b.hd
	var turn_rate := 1.6
	b.cold_gas(false)
	match M.phase:
		"sep":
			f.objective = "Stufentrennung"; f.keys_hint = []
			if f.t - S.sep_t > 2.5:
				M.phase = "flip"; say("sx_flip")
		"flip":
			f.objective = "Die Stufe dreht sich um"; f.keys_hint = []
			var tgt: float = (up - PI / 2.0 + 0.2) if part == 1 else retro
			S.flip_hd = S.flip_hd + clampf(P.ang_diff(tgt, S.flip_hd), -0.5 * k, 0.5 * k)
			hd_target = S.flip_hd; turn_rate = 99.0
			b.cold_gas(true)
			if absf(P.ang_diff(tgt, S.flip_hd)) < 0.03:
				if part == 1:
					M.phase = "boost"; S.boost_at = f.t; say("sx_boost")
				else:
					_fins_out()
					_update_pred("coast", 0.0)
					if not pred.is_empty():
						_place_ship(maxf(pred.phi, SEA_MIN))
		"boost":
			hd_target = up - PI / 2.0 + 0.2; turn_rate = 1.0
			_update_pred("boost", 0.0 if pred.get("miss", 99999.0) < 900.0 else 0.25)   # kurz vor dem Ziel jedes Bild
			var miss: float = pred.get("miss", 99999.0)
			f.objective = "Rückflug: Motor halten, bis das Kreuz bei der Landezone ist"
			f.keys_hint = [["Motor halten 🔥", not want]]
			if want:
				thr = ENG3 * (0.35 if miss < 450.0 else 1.0)   # kurz vor dem Ziel ganz fein
			elif f.t - S.get("nag_at", S.boost_at) > 10.0:
				S.nag_at = f.t; say("sx_noboost")
			if miss <= 0.0:
				M.phase = "coast"; f.cut = true; thr = 0.0
				M.main.audio.sfx("ding"); say("sx_boost_ok"); _fins_out()
			elif vr < 0.0 and alt < ENTRY_ALT + 200.0:
				M.phase = "coast"; _fins_out()   # zu lange gewartet: weiter ohne Rückflug
		"coast":
			hd_target = retro if sp > 15.0 else b.hd; turn_rate = 0.8
			b.cold_gas(absf(P.ang_diff(retro, b.hd)) > 0.25)
			f.objective = "Die Stufe fällt zurück (⏩ Zeitraffer)"
			f.keys_hint = [["⏩ halten", not f.inp.warp]]
			if not S.has("facts_said"):
				S.facts_said = true
				_later(["sx_2015"] if part == 1 else ["sx_ship", "sx_ship2016"])
			_talk_quiet()
			if vr < -25.0 and alt < ENTRY_ALT:
				M.phase = "entry"; S.entry_v = sp * ENTRY_K; S.entry_at = f.t
				f.warp = 1.0; f.cut = false; S.queue = []   # wer den Motor schon hält, bremst sofort
				say("sx_entry")
		"entry":
			# Bremszündung gegen die Flugrichtung; der Computer lenkt dabei ein wenig aufs Ziel
			_update_pred("entry")
			var emiss: float = pred.get("miss", 0.0)
			hd_target = retro + clampf(-emiss * 0.003, -0.25, 0.25); turn_rate = 1.5
			f.objective = "Bremszündung: Motor halten!"
			f.keys_hint = [["Motor halten 🔥", not want]]
			if want and absf(P.ang_diff(hd_target, b.hd)) < 0.2:   # erst zünden, wenn die Stufe richtig herum zeigt
				thr = ENG3
			if heat_rate > 4.0e6 and not want and f.t - S.get("hot_at", -100.0) > 8.0:
				S.hot_at = f.t; say("sx_hot")
			if sp <= S.entry_v:
				S.entry_done = true; M.phase = "aero"; f.cut = true; thr = 0.0
				M.main.audio.sfx("ding"); say("sx_entry_ok"); _reaim_ship()
			elif alt < 1700.0:
				S.entry_done = sp <= S.entry_v * 1.15   # nur ein bisschen gebremst zählt nicht
				M.phase = "aero"; _reaim_ship()
		"aero":
			smoke_amount(f, 0.07)
			_update_pred("aero")
			var miss: float = pred.get("miss", 0.0)
			var auto_cmd := clampf(-miss / 60.0, -1.0, 1.0)
			var cmd := steer_in if steer_in != 0.0 else (auto_cmd if f.auto else auto_cmd * 0.5)
			var q := 0.5 * rr * sp * sp
			var lift := cmd * minf(3.0, q * Booster.CD_FINS * 0.4 / m)
			var e := Vector2(-sin(up), cos(up))
			b.vx += e.x * lift * k; b.vy += e.y * lift * k
			hd_target = retro + cmd * 0.18; turn_rate = 1.2
			f.objective = "Lenk mit ◀ ▶ aufs Ziel"
			var side := "▶" if miss < 0.0 else "◀"
			f.keys_hint = [[side + " lenken", absf(miss) > LZ_OK * 0.7 and steer_in == 0.0]]
			if not S.has("steer_said") and f.t - S.get("entry_at", f.t) > 4.0 and not f.speaking():
				S.steer_said = true; say("sx_steer")
			if vr < 0.0 and _need(x, y, b.vx, b.vy, m, gnd) >= IGN:
				print("SPACEX ignition alt=", int(alt_b), " sp=", int(sp), " vh=", snappedf(vh, 0.1), " miss=", snappedf(miss, 0.1), " fuel=", snappedf(b.st[0].fuel, 0.01))
				M.phase = "land"; say("sx_land_now"); f.cut = false
				M.main.ui.big_msg("JETZT!", true); M.main.audio.sfx("beep_hi")
		"land":
			_update_pred("land", 0.1)
			var n := _need(x, y, b.vx, b.vy, m, gnd)
			var miss: float = pred.get("miss", 0.0)
			var steer := clampf(-miss * 0.004, -0.22, 0.22) + steer_in * 0.12
			f.objective = "Landen: Motor halten!"
			f.keys_hint = [["Motor halten 🔥", not want]]
			if want:
				thr = ENG1 * clampf(n, 0.4, 1.0)
				if n < 0.3 or (vr > -0.5 and alt_b > 1.0):
					thr = 0.0   # der Computer wartet einen Moment
				if not S.has("thr_said") and thr > 0.0 and alt_b < 900.0 and not f.speaking():
					S.thr_said = true; say("sx_throttle")
			hd_target = _land_hd(x, y, b.vx, b.vy, alt_b, steer, P.ang_diff(up, target_phi()) * P.R)
			turn_rate = 1.4
	# Landebeine kurz vor dem Aufsetzen
	if M.phase in ["aero", "land"] and alt_b < 170.0 and not S.has("legs"):
		S.legs = f.t; say("sx_legs"); M.main.audio.sfx("clack")
	if S.has("legs"):
		b.set_legs(minf(1.0, (f.t - S.legs) / 1.6))
	if S.has("fins"):
		b.set_fins(minf(1.0, (f.t - S.fins) / 1.5))
	# Fluglage: die Stufe dreht sich selbst (ab der Trennung steuert diese Mission die Lage);
	# flight.gd soll danach einfach diese Lage halten
	b.hd += clampf(P.ang_diff(hd_target, b.hd), -turn_rate * dt, turn_rate * dt)
	f.sas = "hold"; f.hold = b.hd
	if b.st[0].fuel <= 0.0:
		thr = 0.0
		if not S.has("empty_said") and M.phase in ["boost", "entry", "land"]:
			S.empty_said = true; S.out_of_fuel = true
	b.throttle = thr
	if OS.is_debug_build() and M.phase != S.get("dbg_ph", ""):   # Testprotokoll: jede neue Phase
		S.dbg_ph = M.phase
		var pp := _predict(M.phase)
		print("SPACEX phase ", M.phase, " t=", snappedf(f.t, 0.1), " alt=", int(alt), " sp=", int(sp), " vh=", snappedf(vh, 0.1), " pmiss=", snappedf(pp.get("miss", 0.0), 0.1), " fuel=", snappedf(b.st[0].fuel, 0.01))
	# zu heiß ohne Bremszündung: die Stufe zerbricht
	if S.heat > HEAT_MAX and not S.get("entry_done", false) and not S.has("touch"):
		S.why = "hot"; f.crash = "ground"; S.over = true
		return
	# Aufsetzen auf dem schaukelnden Deck (Wasser und Land erkennt flight.gd selbst)
	if part == 2 and M.phase in ["aero", "land"] and vr < 0.0:
		var along: float = P.ang_diff(up, ship_phi) * P.R
		if absf(along) < G.DECK_LEN / 2.0 and alt - b.h / 2.0 <= surface_h() + along * sin(_pitch()):
			_touchdown(sqrt(vr * vr + vh * vh), along)
	_camera(alt_b, dt)

## Bei langen Wartezeiten: Wissens-Sätze, wenn Mira gerade nichts sagt
func _talk_quiet() -> void:
	if not f.speaking():
		_talk()

## Teil 2: Das Schiff wartet dort, wo die Stufe nach der Bremszündung herunterkommt (nur auf dem Meer)
func _reaim_ship() -> void:
	if part != 2:
		return
	_update_pred("aero", 0.0)
	if not pred.is_empty():
		_place_ship(maxf(pred.phi, SEA_MIN))
		pred = {}

func _fins_out() -> void:
	if not S.has("fins"):
		S.fins = f.t; say("sx_fins"); M.main.audio.sfx("clack")
	if M.phase != "boost":
		M.phase = "coast"

## Glühen bei großer Hitze (eigener Effekt, flight.gd rechnet Hitze nur für Kapseln)
func _glow(rate: float) -> void:
	var b = B
	if not S.has("plasma"):
		S.plasma = Parts.make_plasma(); f.add_child(S.plasma)
	var pl: MeshInstance3D = S.plasma
	var h := clampf(rate / 6.0e6, 0.0, 1.0)
	pl.visible = h > 0.03 and b.group.visible and f.warp <= 4.0
	if not pl.visible:
		return
	var va: float = atan2(b.vy, b.vx)
	var len := 8.0 + h * 26.0
	var dir := Vector3(cos(va), sin(va), 0)
	pl.global_transform = Transform3D(f.basis_heading(va) * Basis.from_scale(Vector3(3.2 + h * 2.0, len, 3.2 + h * 2.0)), Vector3(b.x, b.y, 0) + dir * (b.h * 0.5 - len * 0.5 + 1.0))
	pl.material_override.set_shader_parameter("power", h)

## Kamera: beim Landen so weit weg und schräg von oben, dass das Ziel unten mit im Bild ist
func _camera(alt_b: float, _dt: float) -> void:
	if f.dragging:
		return
	if M.phase in ["aero", "land"] and alt_b < 1400.0:
		f.cam_dist = clampf(alt_b * 0.75, 48.0, 700.0)
		f.cam_pitch = lerpf(0.12, 0.5, clampf(alt_b / 600.0, 0.0, 1.0))
		f.cam_yaw = 0.35
	elif M.phase in ["sep"]:
		f.cam_dist = f.cam_base * 2.2

# ---------------------------------------------------------------------
#  Aufsetzen und Ergebnis
# ---------------------------------------------------------------------
## Gelandet (auf dem Schiff: von hier; an Land/Wasser: Ereignis „landed“ von flight.gd)
func _touchdown(speed: float, along := 0.0) -> void:
	if S.has("touch"):
		return
	S.touch = true
	var b = B
	var L: Dictionary = S.get("last", {})
	var vr: float = absf(L.get("vr", speed))
	var vh: float = absf(L.get("vh", 0.0))
	var tilt: float = absf(L.get("tilt", 0.0))
	var miss: float = absf(L.get("miss", 0.0)) if part == 1 else absf(along)
	b.throttle = 0.0
	var soft := vr <= V_OK and vh <= H_OK and tilt <= TILT_OK
	var on_target := miss <= (LZ_OK if part == 1 else DECK_OK)
	print("SPACEX touchdown part=", part, " vr=", snappedf(vr, 0.01), " vh=", snappedf(vh, 0.01), " tilt=", snappedf(rad_to_deg(tilt), 0.1), " miss=", snappedf(miss, 0.1), " fuel=", snappedf(b.st[0].fuel, 0.001), " heat=", snappedf(S.get("heat", 0.0) / 1e6, 0.01), " pred_max_ms=", S.get("pred_us", 0) / 1000.0, " (", S.get("pred_ph", ""), ")")
	if part == 2 and absf(along) < G.DECK_LEN / 2.0:
		S.on_deck = along
		b.landed = true; b.vx = 0.0; b.vy = 0.0
		_ride_deck()
	if soft and on_target:
		S.over = true; M.phase = "down"
		M.main.audio.sfx("thud"); f.shake = 0.6
		M.main.audio.sfx("win")
		S.queue = ["sx_reuse"]
		say("sx_landed" if part == 1 else "sx_landed_ship")
		f.objective = "Gelandet! 🎉"; f.keys_hint = []
		S.down_t = f.t
		return
	if soft and part == 1:
		# weich, aber neben dem X: kein Bumm, aber nicht geschafft
		S.over = true; M.phase = "down"; S.why = "miss"
		say("sx_fail_miss"); M.main.audio.sfx("sad")
		M.finish(false, "🎯", "Knapp daneben – lande auf dem X!", "", 6.0)
		return
	if soft:
		S.why = "miss"; S.over = true; f.crash = "ground"
		return
	S.why = "fuel" if S.get("out_of_fuel", false) or S.get("late", false) else ("tilt" if (vr <= V_OK and (vh > H_OK or tilt > TILT_OK)) else "fast")
	S.over = true
	f.crash = "ground"

func _ride_deck() -> void:
	if not S.has("on_deck") or B == null:
		return
	var along: float = S.on_deck
	var phi := ship_phi + along / P.R
	var u := Vector2(cos(phi), sin(phi))
	var hh: float = G.DECK_H + _bob() + along * sin(_pitch()) + B.h / 2.0
	B.x = u.x * (P.R + hh); B.y = u.y * (P.R + hh); B.vx = 0.0; B.vy = 0.0
	B.hd = phi - _pitch()

## Nach dem Aufsetzen: Kamera kreist, Mira erzählt, dann das Ergebnis
func _after(dt: float) -> void:
	if B:
		B.throttle = 0.0
		if S.has("legs"):
			B.set_legs(minf(1.0, (f.t - S.legs) / 1.6))
		if S.has("on_deck") and B.group.visible:
			_ride_deck()
	if M.phase == "down" and S.has("down_t"):
		f.cam_yaw += dt * 0.12
		f.cam_dist = lerpf(f.cam_dist, 70.0, minf(1.0, dt * 0.8)); f.cam_pitch = lerpf(f.cam_pitch, 0.25, minf(1.0, dt * 0.8))
		if f.t - S.down_t > 2.0 and not _talk():
			M.finish(true, "🎯", RESULT[part], "spacex%d" % part, 2.5)

# =====================================================================
#  Ereignisse
# =====================================================================
func on(e: String, d) -> void:
	match e:
		"landed":
			if B == null:   # die ganze Rakete ist wieder runtergefallen (nie getrennt)
				M.landed_lines(d); M.finish(false, "🪂", "Nochmal probieren!", "", 5.0)
				return
			if d.sea:
				f.world.ship.visible = false   # kein Bergungsschiff: die Stufe kippt im Wasser um
				S.why = "water"; S.touch = true; S.over = true; f.crash = "ground"
				return
			_touchdown(d.speed)
		"crash":
			M.main.audio.sfx("sad")
			var why: String = S.get("why", "fast")
			if why != "hot":
				if S.get("late", false) or (B and S.get("out_of_fuel", false)):
					why = "fuel"   # MECO zu spät: Reserve war zu klein
				elif B and not S.get("entry_done", false) and S.has("entry_v"):
					why = "brake"  # ohne Bremszündung
			if part == 2 and why in ["fast", "tilt", "miss"] and B:
				# schnell durchs Deck bis ins Wasser: zählt die Stelle, nicht wer es zuerst bemerkt hat
				why = "water" if absf(P.ang_diff(atan2(B.y, B.x), ship_phi) * P.R) > G.DECK_LEN / 2.0 else why
			S.over = true
			var line: String = {"hot": "sx_fail_hot", "fuel": "sx_fail_fuel", "brake": "sx_fail_brake", "water": "sx_fail_water", "tilt": "sx_fail_tilt", "miss": "sx_fail_miss"}.get(why, "sx_fail_fast")
			say(line)
			var title: String = {"hot": "Zu heiß! Vorher bremsen", "fuel": "Treibstoff alle – früher MECO!", "brake": "Zu schnell – erst bremsen!", "water": "Platsch – neben dem Schiff", "tilt": "Umgekippt – ganz gerade landen!"}.get(why, "Bumm! Nochmal probieren")
			M.finish(false, "💥", title, "", 6.0)
		"staging", "capsule", "boosters", "chute", "space", "sunrise", "night", "liftoff", "go", "debris":
			pass
		_:
			pass

# =====================================================================
#  Bordcomputer, Zeitraffer, Anzeige
# =====================================================================
func can_stage() -> bool:
	return false   # Stufentrennung macht hier die Mission selbst (nach MECO)

func auto_throttle(v) -> float:
	if B == null:
		if v.on_pad:
			return 1.0
		if M.phase in ["go", "ascent"]:
			var g: Dictionary = f.ascent_guide(v)
			f.sas = "guide"; f.guide_hd = g.hd
			return 1.0 if fuel_frac() > RESERVE[part] else 0.0
		return 0.0
	match M.phase:
		"boost", "entry", "land":
			return 1.0
	return 0.0

func auto_warp() -> bool:
	return B != null and M.phase == "coast"

func warp_cap() -> float:
	if B == null:
		return 2.0 if M.phase in ["ascent", "go"] else 1.0
	match M.phase:
		"coast":
			var alt: float = sqrt(B.x * B.x + B.y * B.y) - P.R
			var vr: float = (B.x * B.vx + B.y * B.vy) / sqrt(B.x * B.x + B.y * B.y)
			return 1.0 if (vr < 0.0 and alt < ENTRY_ALT + 500.0) else 6.0
		"down":
			return 1.0
	return 1.0

func hud_extra() -> String:
	if B == null or S.has("over"):
		return ""
	var dist: float = absf(P.ang_diff(atan2(B.y, B.x), target_phi())) * P.R
	var name := "Landezone" if part == 1 else "Schiff"
	if M.phase in ["land", "down"]:
		return ""   # beim Landen zeigt der Zielanzeiger (X) genauer, wo es hingeht
	return T.t("🎯 " + name + "  %s km") % T.dec1(dist / 1000.0 * P.ALT_K)

## Text im Stufen-Feld: Treibstoff und Ablauf zum Abhaken
func hud_stages() -> String:
	var steps: Array = STEPS[part]
	var cur := _step_index()
	var s := "⛽ %d %%\n" % int(round(fuel_frac() * 100.0))
	for i in steps.size():
		var mark := "✅" if i < cur else ("▶" if i == cur else "   ")
		s += "%s %s\n" % [mark, T.t(steps[i])]
	return s.strip_edges()

func _step_index() -> int:
	var ph: String = M.phase
	var order := {"pad": 0, "count": 0, "go": 0, "ascent": 0, "meco": 1, "sep": 2, "flip": 3}
	if order.has(ph):
		return order[ph]
	var base := 4 if part == 1 else 3   # Teil 1 hat zusätzlich den Rückflug
	match ph:
		"boost": return 4
		"coast", "entry": return base + 1
		"aero", "land": return base + 2
		"down": return 99
	return 0

## Zeichnung im Cockpit: Tank mit gelbem Reserve-Strich, beim Landen ein Zielanzeiger
func hud_draw(c: Control, font: Font) -> void:
	var panel: Control = M.main.ui.hud_box.get_meta("stages_panel")
	if panel == null or not panel.visible:
		return
	var pr := panel.get_rect()
	var o := Vector2(pr.end.x + 10.0, pr.position.y)
	var box := Rect2(o, Vector2(150, 236))
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.06, 0.13, 0.74); sb.set_corner_radius_all(18)
	c.draw_style_box(sb, box)
	var g := Rect2(o + Vector2(18, 34), Vector2(30, 150))
	c.draw_string(font, o + Vector2(10, 24), "⛽", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	c.draw_rect(g, Color(0.1, 0.12, 0.2))
	var fr := clampf(fuel_frac(), 0.0, 1.0)
	var res: float = RESERVE[part]
	var fh := g.size.y * fr
	var col := Color(0.3, 0.85, 0.5) if fr > res - 0.01 else Color(1.0, 0.55, 0.25)
	c.draw_rect(Rect2(g.position + Vector2(0, g.size.y - fh), Vector2(g.size.x, fh)), col)
	c.draw_rect(g, Color(1, 1, 1, 0.5), false, 2.0)
	var ry := g.position.y + g.size.y * (1.0 - res)
	var sun := Color(1.0, 0.82, 0.25)
	c.draw_line(Vector2(g.position.x - 6, ry), Vector2(g.end.x + 8, ry), sun, 4.0)
	c.draw_string(font, Vector2(g.end.x + 10, ry + 6), T.t("Landen"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, sun)
	if B == null and M.phase in ["ascent", "go"] and fr <= res + WINDOW:
		var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		c.draw_rect(g.grow(4), Color(sun, blink), false, 3.0)
	# Hitze (beim Zurückfallen)
	if B != null and not S.has("over") and M.phase in ["coast", "entry", "aero"]:
		var hk := clampf(S.get("heat", 0.0) / HEAT_MAX, 0.0, 1.0)
		c.draw_string(font, o + Vector2(118, 24), "🔥", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		var hb := Rect2(o + Vector2(122, 34), Vector2(14, 150))
		c.draw_rect(hb, Color(0.1, 0.12, 0.2))
		c.draw_rect(Rect2(hb.position + Vector2(0, hb.size.y * (1.0 - hk)), Vector2(hb.size.x, hb.size.y * hk)), Color(1.0, 0.35, 0.2).lerp(Color(1, 0.9, 0.4), 1.0 - hk))
		c.draw_rect(hb, Color(1, 1, 1, 0.4), false, 1.5)
	# Zielanzeiger: Wo kommt die Stufe auf? (X = Ziel, Punkt = Vorausschau)
	if B != null and not S.has("over") and M.phase in ["aero", "land"] and not pred.is_empty():
		var ty := o.y + 208.0
		var cx := o.x + 75.0
		c.draw_line(Vector2(o.x + 10, ty), Vector2(o.x + 140, ty), Color(1, 1, 1, 0.5), 2.0)
		var miss: float = pred.get("miss", 0.0)
		var ok := absf(miss) < (LZ_OK if part == 1 else DECK_OK) * 0.8
		var xc := Color(0.24, 0.86, 0.52) if ok else Color(1.0, 0.82, 0.25)
		c.draw_line(Vector2(cx - 7, ty - 7), Vector2(cx + 7, ty + 7), xc, 4.0)
		c.draw_line(Vector2(cx + 7, ty - 7), Vector2(cx - 7, ty + 7), xc, 4.0)
		# Bildschirm: rechts = weiter in Flugrichtung
		var px := cx + 60.0 * tanh(miss / 150.0)
		c.draw_circle(Vector2(px, ty - 14), 6.0, Color.WHITE if not ok else xc)
		c.draw_line(Vector2(px, ty - 8), Vector2(px, ty - 2), Color.WHITE, 2.0)

## Karte: Landezone und Schiff markieren
func map_draw(c: Control, X: Callable, s: float) -> void:
	var font := c.get_theme_default_font()
	var pts := [[LZ_PHI, "Landezone"]] if part == 1 else [[ship_phi, "Schiff"]]
	for p in pts:
		var a: float = p[0]
		var q: Vector2 = X.call(cos(a) * P.R, sin(a) * P.R)
		var col := Color(1.0, 0.82, 0.25)
		c.draw_line(q - Vector2(5, 5), q + Vector2(5, 5), col, 3.0); c.draw_line(q + Vector2(5, -5), q - Vector2(5, -5), col, 3.0)
		var off := Vector2(cos(a), -sin(a)) * 20.0
		c.draw_string(font, q + off - Vector2(50, -6), T.t(p[1]), HORIZONTAL_ALIGNMENT_CENTER, 100, 14, col)
