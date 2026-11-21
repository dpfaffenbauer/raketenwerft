extends RefCounted
## Mission „Mondlandung“ – wie Apollo 11, für Paul in drei Teilen:
##   1 Flug zum Mond: Mondlande-Rakete bauen, Orbit, Start zum Mond, am Mond bremsen – „der Mond fängt uns ein“
##   2 Landung: Die Mondfähre „Adler“ koppelt ab, bremst (Motor halten) und landet sanft, Paul steigt aus,
##     hüpft (ein Sechstel so schwer), stellt die Fahne auf, Fußspuren, die Erde am schwarzen Himmel
##   3 Heimflug: Start vom Mond (die Unterstufe bleibt als Startrampe stehen), Andocken am Mutterschiff,
##     Gas geben Richtung Erde, Hitzeschild, Fallschirm, Platsch
## Der Bordcomputer kann alles allein fliegen (auch die Landung: erst bremsen, dann am „Sink-Pfad“ entlang).
## Von Hand: der Computer hält die Fähre richtig herum, Paul gibt mit dem Motor-Knopf Gas (Bremsen).
## Fortschritt: main.progress.ml_next (welcher Teil als Nächstes dran ist).
## Physik: Der Mond hat 15 km Radius und zieht etwa ein Fünftel so stark wie die Erde. Er fliegt selbst mit ~240 m/s
## um die Erde – darum rechnen Landung, Höhe und Tempo relativ zum Mond. Auf dem Mond hält surface_step die Fähre fest.

const P := preload("res://scripts/phys.gd")
const Parts := preload("res://scripts/parts.gd")
const MW := preload("res://scripts/mondwelt.gd")
const Toon := preload("res://scripts/toon.gd")
const T := preload("res://scripts/lang.gd")

const COUNT := 3
const ORB_ALT := 6000.0            # Mond-Orbit von Mutterschiff und Fähre (im Spiel 6 km, angezeigt ~160 km)
const LOI_APO := 26000.0           # „eingefangen“, wenn der höchste Punkt über dem Mond darunter liegt
const SOFT := 3.5                  # weich gelandet (m/s relativ zum Mond)
const HARD := 7.0                  # darüber: Bumm
const VMAX := 50.0                 # schnellstes Sinken beim Abstieg (m/s)
const G_MOON := P.GMM / (P.RMOON * P.RMOON)
# Teil 2 und 3: Mond und Landeplatz so gewählt, dass die Sonne flach scheint (lange Schatten)
# und die Erde ein Stück über dem Horizont steht
const MOON0 := 3.0 * PI / 180.0    # Mond-Winkel um die Erde bei t = 0
const SITE := 123.0 * PI / 180.0   # Landeplatz: Winkel um den Mond (in der Bahnebene)
const WAIT_LEAD := 0.45            # so weit (rad) vor dem Bremspunkt beginnt Teil 2
const HOPS := 3

## Die Fähre: Abstiegsstufe (Motor 11 kN) und Aufstiegsstufe (3,6 kN), Massen in Tonnen
const LM_DESIGN := {"color": 0, "payload": "lm", "stages": [{"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}, {"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}]}
const DESC := {"dry": 0.42, "fuel": 0.85, "e": {"mass": 0.0, "thrust": 11.0, "isp_sl": 100.0, "isp_vac": 100.0, "h": 0.0, "bell": 0.28, "name": "Abstieg"}}
const ASC := {"dry": 0.3, "fuel": 0.24, "e": {"mass": 0.0, "thrust": 3.6, "isp_sl": 100.0, "isp_vac": 100.0, "h": 0.0, "bell": 0.2, "name": "Aufstieg"}}
## Das Mutterschiff für den Heimflug: Service-Modul (40 kN) und die Kapsel mit Hitzeschild und Fallschirm
const CSM_DESIGN := {"color": 0, "stages": [{"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}]}
const SM := {"dry": 0.8, "fuel": 0.9, "e": {"mass": 0.0, "thrust": 40.0, "isp_sl": 105.0, "isp_vac": 105.0, "h": 0.0, "bell": 0.9, "name": "Service-Modul"}}

const FACTS := {
	"landung": ["Apollo 11 landete am 20. Juli 1969 auf dem Mond. Die Mondfähre hieß „Eagle“ – auf Deutsch Adler.",
		"Neil Armstrong und Buzz Aldrin liefen auf dem Mond herum. Michael Collins wartete oben im Mutterschiff Columbia.",
		"Auf dem Mond wiegt man nur ein Sechstel. Darum hüpften die Astronauten wie Kängurus.",
		"Auf dem Mond gibt es keine Luft: kein Fallschirm, kein Wind, und der Himmel ist schwarz.",
		"Die Fußspuren der Astronauten sind heute noch da – es gibt keinen Wind, der sie wegweht."],
	"landung1": ["Die Saturn V war die größte Rakete ihrer Zeit – so hoch wie ein Hochhaus mit 36 Stockwerken.",
		"Am Mond muss man bremsen, sonst fliegt man vorbei. Dann fängt einen die Schwerkraft des Mondes ein.",
		"Die echten Astronauten brauchten drei Tage bis zum Mond."],
	"landung2": ["Apollo 11 landete am 20. Juli 1969. Neil Armstrong sagte: „Der Adler ist gelandet.“",
		"Auf dem Mond gibt es keine Luft. Darum bremst man nur mit dem Motor – ein Fallschirm hilft nicht.",
		"Auf dem Mond wiegt man nur ein Sechstel. Darum kann man so weit hüpfen.",
		"Die Fahne hat oben eine Stange, weil auf dem Mond kein Wind weht.",
		"Die Fußspuren bleiben Millionen Jahre, weil es keinen Wind und keinen Regen gibt."],
	"landung3": ["Die untere Hälfte der Mondfähre blieb auf dem Mond stehen – sie war die Startrampe.",
		"Oben im Mond-Orbit dockten Neil und Buzz wieder am Mutterschiff an.",
		"Vom Mond aus sieht die Erde ganz klein und blau aus.",
		"Am 24. Juli 1969 landete Apollo 11 mit Fallschirmen im Pazifik."],
}
const RESULT := {1: "Der Mond hat uns eingefangen!", 2: "Du warst auf dem Mond!", 3: "Mondlandung geschafft – wieder zu Hause!"}

var M          # die Mission (missions.gd)
var f          # der Flug (flight.gd)
var part := 1
var S := {}
var photos := 0

func _init(mission, p: int) -> void:
	M = mission; f = mission.f; part = clampi(p, 1, COUNT)

func say(id: String) -> void:
	M.say(id)

## Sätze aus S.queue nacheinander. true, solange Mira spricht oder noch etwas zu sagen hat.
func _talk() -> bool:
	if f.speaking():
		return true
	var q: Array = S.get("queue", [])
	if q.size() > 0:
		say(q.pop_front())
		return true
	return false

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

# =====================================================================
#  Rechnen relativ zum Mond
# =====================================================================
## [Ort relativ zur Mondmitte, Tempo relativ zum Mond]
func mrel(v) -> Array:
	var mc := P.moon_xy(f.t)
	var mv := P.moon_vel(f.t)
	return [Vector2(v.x - mc.x, v.y - mc.y), Vector2(v.vx - mv.x, v.vy - mv.y)]

## Bahn um den Mond: Hoch- und Tiefpunkt über dem Boden, ob wir wegfliegen (esc), Umlaufzeit
static func moon_el(r: Vector2, w: Vector2) -> Dictionary:
	var rl := r.length()
	var v2 := w.length_squared()
	var E := v2 / 2.0 - P.GMM / rl
	var hh := r.x * w.y - r.y * w.x
	var e := sqrt(maxf(0.0, 1.0 + 2.0 * E * hh * hh / (P.GMM * P.GMM)))
	var a := -P.GMM / (2.0 * E) if absf(E) > 1e-9 else 1e12
	var peri := a * (1.0 - e) - P.RMOON
	if E >= 0.0:
		return {"esc": true, "apo": INF, "peri": peri, "e": e, "T": INF}
	return {"esc": false, "apo": a * (1.0 + e) - P.RMOON, "peri": peri, "e": e, "a": a, "T": TAU * sqrt(pow(a, 3.0) / P.GMM)}

## Größte Beschleunigung der gerade unteren Stufe (im Vakuum)
static func amax(v) -> float:
	if v.capsule_only() or v.st[v.s].fuel <= 0.0:
		return 0.01
	return v.st[v.s].e.thrust * 1000.0 / v.mass()

## Landeführung: Wie stark und wohin der Motor schieben soll. Erst die Bahngeschwindigkeit wegbremsen,
## dann auf einem Sink-Pfad (schnell oben, ganz langsam unten) bis zum Boden – wie ein Kran, der sanft absetzt.
static func land_guide(r: Vector2, w: Vector2, half_h: float, a_max: float) -> Dictionary:
	var rl := r.length()
	var up := r / rl
	var east := Vector2(-up.y, up.x)
	var alt := rl - P.RMOON - half_h
	var vv := w.dot(up)
	var vh := w.dot(east)
	var g := P.GMM / (rl * rl)
	var ab := maxf(0.5, 0.42 * (a_max - g))
	var sp := sqrt(2.0 * ab * maxf(alt - 0.3, 0.0))
	var vt := -(1.4 + minf(VMAX, sp))
	# auf dem Sink-Pfad wird es immer langsamer: diese Bremsung gleich mit einplanen (sonst setzt sie zu hart auf)
	var aff := ab * clampf(-vv / maxf(sp, 1.0), 0.0, 1.5) if (sp < VMAX and vv < -0.5) else 0.0
	var av := g + (vt - vv) * 1.5 + aff
	var ah := -vh * 0.5
	if alt < 30.0:   # unten: fast senkrecht, nur ein bisschen schräg
		ah = clampf(ah, -0.2 * g, 0.2 * g)
	av = clampf(av, 0.0, a_max)
	var hmax := sqrt(maxf(0.0, a_max * a_max - av * av))
	ah = clampf(ah, -hmax, hmax)
	var a := up * av + east * ah
	var thr := clampf(a.length() / a_max, 0.0, 1.0)
	var hd := atan2(a.y, a.x) if thr > 0.03 else atan2(up.y, up.x)
	return {"hd": hd, "thr": thr, "alt": alt, "vv": vv, "vh": vh, "vt": vt}

## Abstieg im Voraus durchrechnen (nur der Mond zieht): Wo und wann landet die Fähre, wenn der Computer fliegt?
static func sim_descent(r: Vector2, w: Vector2, mass: float, fuel: float, thrust: float, isp: float, half_h: float) -> Dictionary:
	var dt := 0.25
	var t := 0.0
	var hd := atan2(-w.y, -w.x)
	while t < 600.0:
		var am := thrust / mass if fuel > 0.0 else 0.0
		var g := land_guide(r, w, half_h, maxf(am, 0.01))
		if g.alt <= 0.0:
			return {"ok": true, "ang": atan2(r.y, r.x), "t": t, "fuel": fuel, "v": w.length()}
		# Lage dreht sich nicht sofort (1,1 rad/s wie im Flug)
		hd += clampf(P.ang_diff(g.hd, hd), -1.1 * dt, 1.1 * dt)
		var F: float = thrust * g.thr if fuel > 0.0 else 0.0
		var md: float = F / (isp * P.G0)
		fuel -= md * dt; mass -= md * dt
		var rl := r.length()
		var acc: Vector2 = -r / rl * (P.GMM / (rl * rl)) + Vector2(cos(hd), sin(hd)) * (F / mass)
		w += acc * dt; r += w * dt; t += dt
	return {"ok": false, "ang": atan2(r.y, r.x), "t": t, "fuel": fuel, "v": w.length()}

# =====================================================================
#  Einrichten
# =====================================================================
func setup() -> void:
	match part:
		1: _setup1()
		2: _setup2()
		3: _setup3()

## Rakete umbauen: Stufe i bekommt ein eigenes Modell und eigene Werte
func _restage(v, i: int, node: Node3D, vals: Dictionary) -> void:
	var old: Node3D = v.stage_nodes[i]
	v.stack.add_child(node)
	old.queue_free()
	v.stage_nodes[i] = node
	var sd: Dictionary = v.st[i]
	for k in vals:
		sd[k] = vals[k].duplicate() if vals[k] is Dictionary else vals[k]
	sd.fuel0 = sd.fuel
	sd.h = node.get_meta("h")

func _stack_layout(v) -> void:
	var y := 0.0
	for i in v.stage_nodes.size():
		(v.stage_nodes[i] as Node3D).position.y = y
		y += v.st[i].h
	v.cap.position.y = y
	v.relayout()

func make_lm():
	var v = f.new_vessel(LM_DESIGN)
	_restage(v, 0, MW.lm_descent(), DESC)
	_restage(v, 1, MW.lm_ascent(), ASC)
	_stack_layout(v)
	return v

func make_csm():
	var v = f.new_vessel(CSM_DESIGN)
	_restage(v, 0, MW.sm_stage(), SM)
	_stack_layout(v)
	return v

## Alle eigenen 3D-Teile hängen in der Gruppe „flight_props“: flight.clear() räumt sie weg
func _prop(n: Node3D, parent: Node = null) -> Node3D:
	n.add_to_group("flight_props")
	(parent if parent else f).add_child(n)
	return n

func _setup1() -> void:
	P.moon_theta0 = deg_to_rad(300.0)   # wie beim Vorbeiflug: das Startfenster liegt bald nach dem Orbit
	M.map_moon = true
	M.pad_flight(M.design)
	S.queue = ["pad"]
	say("ml1_intro")

## Teil 2: Die Fähre (noch am Mutterschiff) im Mond-Orbit, ein Stück vor dem Bremspunkt
func _setup2() -> void:
	P.moon_theta0 = MOON0
	f.moon_ref = true; M.asc = "orbit"; M.map_moon = false
	var v = make_lm()
	var r0 := P.RMOON + ORB_ALT
	var v0 := sqrt(P.GMM / r0)
	# Wie weit fliegt die Fähre beim Abstieg? Einmal durchrechnen, dann den Bremspunkt so legen, dass sie beim Landeplatz ankommt
	var sim := sim_descent(Vector2(r0, 0.0), Vector2(0.0, v0), v.mass(), DESC.fuel * 1000.0, DESC.e.thrust * 1000.0, DESC.e.isp_vac, v.h / 2.0)
	S.range = sim.ang
	S.start_ang = SITE - S.range
	var th: float = S.start_ang - WAIT_LEAD
	var mc := P.moon_xy(0.0)
	var mv := P.moon_vel(0.0)
	v.x = mc.x + r0 * cos(th); v.y = mc.y + r0 * sin(th)
	v.vx = mv.x - v0 * sin(th); v.vy = mv.y + v0 * cos(th)
	v.hd = th; v.landed = false; v.on_pad = false
	f.hold = v.hd; f.sas = "hold"
	MW.crater_maps(); MW.grain_map()   # Mondboden-Texturen schon jetzt rechnen (später ruckelt es sonst kurz beim Bremsen)
	# das Mutterschiff hängt oben an der Fähre (Nase an Nase)
	S.csm = _prop(MW.csm())
	S.csm_off = 0.0
	f.cam_base = 9.0; f.set_cam_mode(1); f.cam_yaw = 0.9; f.cam_pitch = 0.7; f.snap_cam()   # von oben: der Mond unten im Bild
	M.phase = "intro"
	S.queue = ["ml2_eagle"]
	say("ml2_intro")
	M.main.audio.set_music("space")
	print("ML2 range=", rad_to_deg(S.range), " t=", sim.t, " fuel=", sim.fuel, " ok=", sim.ok)

## Teil 3: Die Fähre steht noch am Landeplatz, Fahne und Fußspuren sind da, Paul kommt zurück
func _setup3() -> void:
	P.moon_theta0 = MOON0 + 0.02
	f.moon_ref = true; M.asc = "orbit"; M.map_moon = false
	var v = make_lm()
	_land_at(v, SITE)
	_build_site(SITE)
	_eva_layout()
	for p in S.prints:
		_footprint(p[0], p[1])
	var fl := MW.flag(); fl.position = S.flag_at; fl.rotation.y = PI / 2.0; S.site.add_child(fl); S.flag = fl
	_spawn_paul(S.paul_end); S.paul.rotation.y = atan2(-S.flag_at.x, -S.flag_at.z)
	# Mutterschiff auf seiner Bahn, so dass es nach dem Aufstieg in der Nähe ist
	S.csm = _prop(MW.csm()); S.csm.visible = false
	S.csm_r = P.RMOON + ORB_ALT; S.csm_w = sqrt(P.GMM / pow(S.csm_r, 3.0)); S.csm_th0 = SITE + 0.35
	M.phase = "board"; S.board_t = 0.0
	S.queue = []
	say("ml3_intro")
	M.main.audio.set_music("space")

# =====================================================================
#  Landeplatz: Boden, Ring, Staub, Paul, Fahne, Fußspuren
# =====================================================================
## Fähre auf den Mond stellen (Winkel ang um die Mondmitte)
func _land_at(v, ang: float) -> void:
	var up := Vector2(cos(ang), sin(ang))
	S.on_moon = true; S.spot = up * (P.RMOON + v.h / 2.0)
	var mc := P.moon_xy(f.t)
	var mv := P.moon_vel(f.t)
	v.x = mc.x + S.spot.x; v.y = mc.y + S.spot.y; v.vx = mv.x; v.vy = mv.y
	v.hd = ang; v.landed = true; v.on_pad = false; v.throttle = 0.0
	f.hold = ang

## Ort im Landeplatz-Koordinatensystem (wie die Fähre: y = oben, -z = vorne) -> Welt
func site_xform(ang: float) -> Transform3D:
	var mc := P.moon_xy(f.t)
	var up := Vector2(cos(ang), sin(ang))
	return Transform3D(f.basis_heading(ang), Vector3(mc.x + up.x * P.RMOON, mc.y + up.y * P.RMOON, 0))

## Boden und Landeplatz anlegen (Mitte bei ang)
func _build_site(ang: float) -> void:
	if S.has("site"):
		S.site_ang = ang
		return
	S.site_ang = ang
	S.site = _prop(Node3D.new())
	S.surf = MW.surface(); S.site.add_child(S.surf)
	S.dust = MW.dust(); _prop(S.dust)
	# beim Landen: deutlich sichtbarer Staubschleier, der flach über den Boden davonschießt
	var dd: CPUParticles3D = S.dust
	dd.scale_amount_min = 1.0; dd.scale_amount_max = 2.4
	dd.initial_velocity_min = 3.0; dd.initial_velocity_max = 9.0
	dd.radial_accel_min = 6.0; dd.radial_accel_max = 16.0
	dd.lifetime = 1.8
	var cv := Curve.new(); cv.add_point(Vector2(0, 0.8)); cv.add_point(Vector2(1, 1.8)); cv.max_value = 2.0
	dd.scale_amount_curve = cv
	var ramp := Gradient.new()
	# heller als der Boden: der aufgewirbelte Staub leuchtet in der Sonne (grau auf grau sähe man nicht)
	ramp.set_color(0, Color(1.5, 1.46, 1.4, 0.0)); ramp.set_color(1, Color(1.2, 1.17, 1.12, 0.0))
	ramp.add_point(0.1, Color(1.6, 1.56, 1.5, 0.55)); ramp.add_point(0.55, Color(1.35, 1.32, 1.27, 0.28))
	dd.color_ramp = ramp
	_place_site()

func _place_site() -> void:
	if not S.has("site"):
		return
	var xf := site_xform(S.site_ang)
	(S.site as Node3D).global_transform = xf
	var m: ShaderMaterial = S.surf.material_override
	m.set_shader_parameter("site_basis", f.basis_heading(S.site_ang))

## Wo Paul hüpft, wo die Fahne steht, wo die Fußspuren sind (in Landeplatz-Koordinaten).
## Die Erde steht in der Bahnebene, also links oder rechts (x) – Fahne und Paul kommen auf ihre Seite.
func _eva_layout() -> void:
	var xf := site_xform(S.site_ang)
	var e_loc: Vector3 = xf.basis.inverse() * (-xf.origin).normalized()
	var sgn := 1.0 if e_loc.x >= 0.0 else -1.0
	S.sgn = sgn; S.earth_loc = e_loc
	S.step_at = MW.FOOT + Vector3(0, 0, -0.35)
	S.flag_at = Vector3(sgn * 1.6, 0, -8.4)
	S.paul_end = S.flag_at + Vector3(-sgn * 0.9, 0, 0.5)
	S.hop_pts = [S.step_at]
	for k in range(1, HOPS + 1):
		S.hop_pts.append(S.step_at.lerp(S.paul_end, float(k) / HOPS) + Vector3(sgn * 0.5 * sin(k * 1.7), 0, 0))
	S.hop_pts[HOPS] = S.paul_end
	S.prints = [[S.step_at, PI]]
	for k in range(1, HOPS + 1):
		var a: Vector3 = S.hop_pts[k - 1]
		var b: Vector3 = S.hop_pts[k]
		var yaw := atan2(b.x - a.x, b.z - a.z)
		var side := Vector3(cos(yaw), 0, -sin(yaw)) * 0.13
		S.prints.append([b + side, yaw]); S.prints.append([b - side, yaw])

func _footprint(p: Vector3, yaw: float) -> void:
	var fp := MW.footprint()
	fp.position = p + Vector3(0, 0.11, 0); fp.rotation.y = yaw
	S.site.add_child(fp)

func _spawn_paul(at: Vector3) -> void:
	var paul := Toon.astronaut()
	paul.position = at
	S.site.add_child(paul)
	S.paul = paul

# =====================================================================
#  Pro Bild
# =====================================================================
func update(dt: float) -> void:
	match part:
		1: _update1(dt)
		2: _update2(dt)
		3: _update3(dt)
	if S.has("touch_evt"):
		var ev: Dictionary = S.touch_evt
		S.erase("touch_evt")
		_touchdown(ev)

## Nach der Physik (aus dem Kamera-Haken): alles, was mit dem Mond mitfliegt, an die richtige Stelle setzen
func _late(dt: float) -> void:
	_place_site()
	var v = f.vessel
	# Mutterschiff: angedockt, beim Abkoppeln, auf seiner Bahn oder beim Andocken
	if S.has("csm") and is_instance_valid(S.csm):
		_csm_visual()
	# Staub unter dem Triebwerk
	if S.has("dust") and v != null:
		var r := mrel(v)
		var alt: float = (r[0] as Vector2).length() - P.RMOON - v.h / 2.0
		var on: bool = v.firing() and alt < 45.0 and not v.landed
		var dd: CPUParticles3D = S.dust
		dd.emitting = on
		if on:
			var up := (r[0] as Vector2).normalized()
			var mc := P.moon_xy(f.t)
			var ground := Vector3(mc.x + up.x * P.RMOON, mc.y + up.y * P.RMOON, 0)
			dd.global_transform = Transform3D(f.basis_heading(atan2(up.y, up.x)), ground + Vector3(up.x, up.y, 0) * 0.6)
			dd.speed_scale = clampf(1.3 - alt / 60.0, 0.5, 1.3)
	# Landeplatz-Ring
	if S.has("marker"):
		var mk: MeshInstance3D = S.marker
		var mc2 := P.moon_xy(f.t)
		var a: float = S.mark_ang
		var u := Vector2(cos(a), sin(a))
		mk.global_transform = Transform3D(f.basis_heading(a).scaled(Vector3.ONE * 16.0), Vector3(mc2.x + u.x * (P.RMOON + 0.15), mc2.y + u.y * (P.RMOON + 0.15), 0))
	if part == 2 and S.has("paul") and is_instance_valid(S.paul):
		Toon.animate(S.paul, _now(), S.get("wave", false))

func _csm_visual() -> void:
	var n: Node3D = S.csm
	var v = f.vessel
	if S.get("csm_rails", false):
		var th: float = S.csm_th0 + S.csm_w * f.t
		var mc := P.moon_xy(f.t)
		var pos := Vector3(mc.x + cos(th) * S.csm_r, mc.y + sin(th) * S.csm_r, 0)
		n.global_transform = Transform3D(f.basis_heading(th + PI / 2.0), pos)
		return
	if v == null or not S.has("csm_off"):
		return
	# Nase an Nase mit der Fähre: Abstand csm_off entlang ihrer Längsachse, seitlich csm_lat
	var d := Vector3(cos(v.hd), sin(v.hd), 0)
	var side := Vector3(sin(v.hd), -cos(v.hd), 0)
	var top: Vector3 = Vector3(v.x, v.y, 0) + d * (v.h / 2.0 + 0.05)
	var nose: Vector3 = top + d * S.csm_off + side * S.get("csm_lat", 0.0)
	var b: Basis = f.basis_heading(v.hd + PI)
	n.global_transform = Transform3D(b, nose + d * (MW.SM_H + 2.9))

func _update1(dt: float) -> void:
	if M.phase == "pad":
		_talk()
	if M.pad_update():
		return
	if M.asc != "orbit":
		M.ascent_help(dt); return
	var v = f.vessel
	var phi: float = atan2(v.y, v.x)
	var ma := P.moon_angle(f.t)
	var mc := P.moon_xy(f.t)
	var dm: float = Vector2(v.x - mc.x, v.y - mc.y).length()
	var p: Dictionary = f.pred
	if M.phase == "go":
		M.phase = "wait"
		M.main.get_tree().create_timer(4.0).timeout.connect(func(): if M.phase == "wait": say("moon2"))
	match M.phase:
		"wait":
			var d: float = P.ang_diff(phi, M.moon_window())
			f.objective = "Warten, bis du beim grünen Pfeil bist"; f.keys_hint = [["⏩ halten", not f.inp.warp], ["Karte", false]]
			if d > -0.07 and d < 0.12:
				M.phase = "tli"; say("moon3"); f.sas = "pro"; M.main.audio.sfx("ding")
		"tli":
			f.objective = "Gas geben – der Bordcomputer sagt, wann es reicht"; f.keys_hint = [["Motor 🔥", v.throttle == 0.0]]
			var m_alt: float = p.get("moon_min", INF) - P.RMOON
			# kurz vor dem Ziel nimmt der Bordcomputer Gas weg (auch wenn Paul den Knopf hält), damit es genau passt
			f.max_throttle = 0.15 if (m_alt < 80000.0 or p.has("moon_hit")) else 1.0
			if p.has("moon_min") and not p.has("moon_hit") and v.throttle > 0.0 and ((m_alt < 26000.0 and m_alt > 7000.0 and p.get("back", false)) or (m_alt < 12000.0 and m_alt > 7000.0)):
				M.phase = "coast"; f.cut = true; say("moon4"); M.main.audio.sfx("win"); S.coast_at = f.t; f.max_throttle = 1.0
			if P.ang_diff(phi, M.moon_window()) > 0.5 and v.throttle == 0.0 and not p.get("left_earth", false):
				M.phase = "wait"
			if v.capsule_only() or v.all_empty():
				M.phase = "coast"; S.coast_at = f.t
		"coast":
			f.objective = "Auf dem Weg zum Mond (⏩ Zeitraffer)"
			f.keys_hint = [["⏩ halten", not f.inp.warp]]
			if f.t - S.get("coast_at", 0.0) > 8.0 and not S.has("c5"):
				S.c5 = true; say("moon5")
			# Kurskorrektur unterwegs macht immer der Bordcomputer (er übernimmt dafür kurz, wenn Paul selbst fliegt)
			# (bis kurz vor dem Mond: zum Einfangen soll der tiefste Punkt nicht zu tief und nicht zu hoch sein)
			if dm > 70000.0 and sqrt(v.x * v.x + v.y * v.y) - P.R > 60000.0 and not p.is_empty():
				var ma2: float = p.get("moon_min", INF) - P.RMOON
				# (mit etwas Spielraum, wenn schon einmal korrigiert wurde: sonst rechnet er ständig neu)
				var lo := 6000.0 if S.get("mcc_once", false) else 8000.0
				var hi := 27000.0 if S.get("mcc_once", false) else 24000.0
				M._auto_mcc(dt, not p.has("moon_hit") and ma2 > lo and ma2 < hi)
				if M.S.get("mcc_burn", false):
					S.mcc_once = true
			elif M.S.get("mcc_burn", false):
				M._auto_mcc(dt, true)
			_computer_helps(M.S.get("mcc_burn", false))
			if dm < 55000.0:
				M.phase = "approach"; f.moon_ref = true; M.map_moon = false
				M._auto_mcc(dt, true)
				_computer_helps(false)
				f.cam_base = 16.0; f.set_cam_mode(2)
				say("ml1_near")
		"approach", "loi":
			_loi(dt, v, dm)
		"captured":
			f.objective = "Wir fliegen um den Mond! 🌕"; f.keys_hint = []
			f.backdrop = P.moon_xy(f.t)
			f.sas = "guide"; f.guide_hd = _moon_pro(v)
			f.cam_yaw += dt * 0.05
			if not _talk() and f.t - S.cap_t > 3.0:
				M.finish(true, "🌕", RESULT[1], "landung1", 3.0)
				M.phase = "end"

## Teil 1: Am Mond bremsen, bis er uns einfängt (Bremsen im tiefsten Punkt, entgegen der Flugrichtung)
func _loi(_dt: float, v, dm: float) -> void:
	var r := mrel(v)
	var rr: Vector2 = r[0]
	var w: Vector2 = r[1]
	var el := moon_el(rr, w)
	var tpe := -rr.dot(w) / maxf(w.length_squared(), 1e-6)   # Zeit bis zum mondnächsten Punkt
	S.tpe = tpe
	var retro := atan2(-w.y, -w.x)
	f.backdrop = P.moon_xy(f.t)   # der Mond hinter der Rakete im Bild
	if M.phase == "approach":
		f.objective = "Gleich beim Mond – bereit zum Bremsen"
		f.keys_hint = [["⏩ halten", not f.inp.warp]]
		# Führt die Bahn zu nah am Mond vorbei (oder hinein), hebt der Bordcomputer sie vorher ein bisschen an
		var too_low: bool = el.peri < 6000.0 and tpe > 20.0
		if too_low or (S.get("raise", false) and el.peri < 9000.0 and tpe > 20.0):
			var out := (rr - w * (rr.dot(w) / maxf(w.length_squared(), 1e-6))).normalized()
			S.raise = true
			f.sas = "guide"; f.guide_hd = atan2(out.y, out.x); f.max_throttle = 0.2
			_computer_helps(true)
		else:
			if S.get("raise", false):
				S.raise = false; f.max_throttle = 1.0; _computer_helps(false)
			f.sas = "guide"; f.guide_hd = retro
		if tpe < 4.0:
			if S.get("raise", false):
				S.raise = false; f.max_throttle = 1.0; _computer_helps(false)
			M.phase = "loi"; say("ml1_brake"); M.main.audio.sfx("ding"); S.loi_t = f.t
		return
	f.sas = "guide"; f.guide_hd = retro
	f.objective = "Bremsen, bis der Mond uns einfängt"
	f.keys_hint = [["Motor = bremsen 🔥", v.throttle == 0.0]]
	if not el.esc and el.apo < LOI_APO and el.peri > 1500.0:
		M.phase = "captured"; f.cut = true; S.cap_t = f.t
		M.main.audio.sfx("win")
		say("ml1_captured"); S.queue = ["ml1_done"]
		f.cam_base = 14.0; f.set_cam_mode(1)
		return
	if not el.esc and el.peri <= 1500.0 and v.throttle > 0.0:
		f.cut = true   # nicht zu viel: sonst kracht es in den Mond
	var empty: bool = v.capsule_only() or v.all_empty()
	if (tpe < -40.0 and el.esc and dm > 30000.0) or (empty and v.throttle > 0.0 and not M.phase == "captured"):
		M.phase = "missed"
		say("ml1_nofuel" if empty else "ml1_missed"); M.main.audio.sfx("sad")
		M.finish(false, "🌙", "Vorbeigeflogen – nächstes Mal am Mond bremsen!", "", 6.0)

## Der Bordcomputer übernimmt kurz (z. B. für eine Kurskorrektur), auch wenn Paul selbst fliegt
func _computer_helps(on: bool) -> void:
	if on and not f.auto:
		f.auto = true; S.helper = true
	elif not on and S.get("helper", false):
		f.auto = false; S.helper = false

func _moon_pro(v) -> float:
	var w: Vector2 = mrel(v)[1]
	return atan2(w.y, w.x)

# ---------------------------------------------------------------------
#  Teil 2: Landung
# ---------------------------------------------------------------------
func _update2(dt: float) -> void:
	var v = f.vessel
	if v == null:
		return
	var r := mrel(v)
	var rr: Vector2 = r[0]
	var w: Vector2 = r[1]
	var ang := atan2(rr.y, rr.x)
	match M.phase:
		"intro":
			f.objective = "Im Orbit um den Mond 🌕"; f.keys_hint = []
			f.sas = "guide"; f.guide_hd = ang   # Beine zum Mond
			f.cam_yaw += dt * 0.06
			if not _talk():
				M.phase = "undock"; S.undock_t = 0.0
				M.main.audio.sfx("clack"); say("ml2_undock")
		"undock":
			f.objective = "Abkoppeln!"; f.sas = "guide"; f.guide_hd = ang
			S.undock_t += dt
			S.csm_off = 25.0 * smoothstep(0.0, 1.0, S.undock_t / 7.0)
			S.csm_lat = 4.0 * smoothstep(0.0, 1.0, S.undock_t / 7.0)
			if S.undock_t > 7.5:
				# ab jetzt fliegt das Mutterschiff auf seiner eigenen Kreisbahn
				var n: Node3D = S.csm
				var mc := P.moon_xy(f.t)
				var pos := n.global_position
				S.csm_r = Vector2(pos.x - mc.x, pos.y - mc.y).length()
				S.csm_w = sqrt(P.GMM / pow(S.csm_r, 3.0))
				S.csm_th0 = atan2(pos.y - mc.y, pos.x - mc.x) - S.csm_w * f.t
				S.csm_rails = true
				M.phase = "wait"; say("ml2_turn"); S.queue = ["ml_apollo11"]
		"wait":
			_talk()
			f.sas = "guide"; f.guide_hd = atan2(-w.y, -w.x)   # Motor nach vorne: zum Bremsen
			var d := P.ang_diff(ang, S.start_ang)
			f.objective = "Warten bis zum Bremspunkt (⏩ Zeitraffer)"
			f.keys_hint = [["⏩ halten", not f.inp.warp], ["Karte", false]]
			if d > -0.004 and d < 0.3:
				M.phase = "brake"; S.brake_t = f.t; f.warp = 1.0
				M.main.audio.stop_voice(); say("ml2_brake"); M.main.audio.sfx("ding")
				S.queue = []
				_predict_site(v, rr, w, true)
				f.cam_base = 9.0; f.set_cam_mode(1); f.cam_yaw = 0.6; f.cam_pitch = 0.75
		"brake", "descent":
			_descent(dt, v, rr, w)
		"landed":
			S.land_t += dt
			f.keys_hint = []; f.objective = "Der Adler ist gelandet! 🌕"
			if S.land_t > 2.0 and not _talk():
				_eva_start()
		"eva":
			_eva(dt)

## Abstieg: Der Computer hält die Fähre richtig herum und sagt, wie viel Gas nötig ist.
## Paul hält den Motor-Knopf (dann gibt die Fähre genau so viel Gas wie nötig) – lässt er los, fällt sie schneller.
func _descent(_dt: float, v, rr: Vector2, w: Vector2) -> void:
	var g := land_guide(rr, w, v.h / 2.0, amax(v))
	S.g = g
	if _now() - f.last_steer > 2.0:
		f.sas = "guide"; f.guide_hd = g.hd
	f.max_throttle = maxf(g.thr, 0.0)
	var firing: bool = v.throttle > 0.0
	var alt: float = g.alt
	var vv: float = g.vv
	if M.phase == "brake":
		f.objective = "Motor halten: bremsen! 🔥"
		f.keys_hint = [["Motor = bremsen 🔥", not firing]]
		if absf(g.vh) < 25.0:
			M.phase = "descent"
			if not f.speaking(): say("ml2_noair")
	else:
		f.objective = "Sanft landen – Motor halten 🔥"
		f.keys_hint = [["Motor = bremsen 🔥", not firing and vv < g.vt - 2.0]]
	# Landeplatz-Vorhersage ab und zu neu rechnen
	if _now() - S.get("pred_at", 0.0) > 0.5 and alt > 60.0:
		_predict_site(v, rr, w, false)
	if alt < 2200.0 and not S.has("said_target") and not f.speaking():
		S.said_target = true; say("ml2_target")
	# Mira hilft: zu schnell und kein Gas -> „Bremsen!“
	if not firing and vv < g.vt - 6.0 and alt > 5.0 and _now() - S.get("more_t", -100.0) > 6.0 and not f.speaking():
		S.more_t = _now(); say("ml2_more")
	elif firing and vv > g.vt - 2.0 and alt < 1500.0 and alt > 200.0 and not S.has("said_good") and not f.speaking():
		S.said_good = true; say("ml2_good")
	if alt < 60.0 and not S.has("said_dust"):
		S.said_dust = true
		M.main.audio.stop_voice(); say("ml2_dust")
	if alt < 250.0:
		f.cam_pitch = lerpf(f.cam_pitch, 0.12, 0.01)
	if v.all_empty() and alt > 30.0 and not S.has("said_empty"):
		S.said_empty = true; say("ml2_more")

## Wo landen wir? (Rechnen, als ob der Computer fliegt.) Boden und grünen Ring dorthin legen.
func _predict_site(v, rr: Vector2, w: Vector2, first: bool) -> void:
	S.pred_at = _now()
	var sd: Dictionary = v.st[v.s]
	var sim := sim_descent(rr, w, v.mass(), sd.fuel * 1000.0, sd.e.thrust * 1000.0, sd.e.isp_vac, v.h / 2.0)
	if not sim.ok:
		return
	S.mark_ang = sim.ang
	if first or not S.has("site"):
		_build_site(sim.ang)
		var mk := MW.marker(); _prop(mk); S.marker = mk
	elif absf(P.ang_diff(sim.ang, S.site_ang)) * P.RMOON > 2500.0 and (rr.length() - P.RMOON) > 2500.0:
		S.site_ang = sim.ang   # weit daneben und noch hoch oben: Boden mitnehmen
	var m: ShaderMaterial = S.surf.material_override
	var off := P.ang_diff(sim.ang, S.site_ang) * P.RMOON
	m.set_shader_parameter("flat_at", Vector2(-off, 0.0))

## Aufsetzen (aus der Physik gemeldet)
func _touchdown(ev: Dictionary) -> void:
	var v = f.vessel
	if not S.has("site"):
		_build_site(v.hd)
	f.lock_engine = true; f.max_throttle = 1.0; f.cut = false; v.throttle = 0.0
	M.main.audio.stop_voice()
	M.main.audio.sfx("thud"); f.shake = 1.2
	var up := Vector3(cos(v.hd), sin(v.hd), 0)
	var mc := P.moon_xy(f.t)
	MW.dust_burst(S.site, Vector3(mc.x, mc.y, 0) + up * P.RMOON, up, 0.8)
	if S.has("marker"):
		(S.marker as Node).queue_free(); S.erase("marker")
	S.land_speed = ev.speed
	# Landeplatz genau unter die Fähre
	S.site_ang = v.hd
	var m: ShaderMaterial = S.surf.material_override
	m.set_shader_parameter("flat_at", Vector2.ZERO)
	_eva_layout()
	M.phase = "landed"; S.land_t = 0.0
	if ev.speed > SOFT:
		say("ml2_hard"); S.queue = ["ml2_landed"]
	else:
		say("ml2_landed"); S.queue = []
	M.main.get_tree().create_timer(1.2).timeout.connect(func(): M.main.audio.sfx("win"))
	print("ML touchdown speed=", snappedf(ev.speed, 0.01), " tilt=", snappedf(ev.tilt, 0.01))

## Paul steigt aus: Luke, Leiter, erster Schritt, hüpfen, Fahne, Erde – dann ist Teil 2 geschafft
func _eva_start() -> void:
	M.phase = "eva"; S.eva = "hatch"; S.eva_t = 0.0; S.hops = 0; S.hop_t = -1.0
	_spawn_paul(MW.PORCH)
	S.paul.rotation.y = 0.0   # zur Fähre schauen, rückwärts die Leiter runter
	S.paul.visible = false
	say("ml2_hatch")
	M.main.audio.set_music("space")

func _eva(dt: float) -> void:
	S.eva_t += dt
	var paul: Node3D = S.paul
	f.keys_hint = []
	match S.eva:
		"hatch":
			f.objective = "Paul steigt aus 🧑‍🚀"
			if S.eva_t > 1.5:
				paul.visible = true
				var k := clampf((S.eva_t - 1.5) / 1.2, 0.0, 1.0)
				paul.position = MW.HATCH.lerp(MW.PORCH, k)
				if k >= 1.0:
					S.eva = "ladder"; S.eva_t = 0.0
		"ladder":
			var k := clampf(S.eva_t / 5.0, 0.0, 1.0)
			paul.position = MW.PORCH.lerp(MW.LADDER_TOP, clampf(k * 4.0, 0.0, 1.0)) if k < 0.25 else MW.LADDER_TOP.lerp(MW.LADDER_BOT, (k - 0.25) / 0.75)
			_climb_arms(paul, S.eva_t)
			if k >= 1.0:
				S.eva = "step"; S.eva_t = 0.0
				_climb_arms(paul, 0.0, true)
		"step":
			var k := clampf(S.eva_t / 1.4, 0.0, 1.0)
			var a := MW.LADDER_BOT
			var b: Vector3 = S.step_at
			paul.position = a.lerp(b, k) + Vector3(0, sin(k * PI) * 0.25, 0)
			paul.rotation.y = lerpf(0.0, PI, smoothstep(0.5, 1.0, k))
			if k >= 1.0 and not S.has("first_step"):
				S.first_step = true
				_footprint(S.prints[0][0], S.prints[0][1])
				M.main.audio.stop_voice(); say("ml2_step")
			if k >= 1.0 and not f.speaking() and S.eva_t > 3.0:
				S.eva = "hop"; S.eva_t = 0.0; S.idle_t = 0.0
				say("ml2_hop")
		"hop":
			f.objective = "Hüpfen! Drück den Motor-Knopf 🦘" if not f.auto else "Paul hüpft über den Mond 🦘"
			f.keys_hint = [["Motor = hüpfen", S.hop_t < 0.0]]
			if S.hop_t < 0.0:
				S.idle_t += dt
				var want: bool = f.pressed.get("fire", false) or f.inp.fire
				if f.auto and S.idle_t > 1.2:
					want = true
				if S.idle_t > 9.0:
					want = true   # wartet niemand: Paul hüpft trotzdem weiter
				if want and S.idle_t > 0.25:
					S.hop_t = 0.0; S.idle_t = 0.0
			else:
				S.hop_t += dt
				var a: Vector3 = S.hop_pts[S.hops]
				var b: Vector3 = S.hop_pts[S.hops + 1]
				var k := clampf(S.hop_t / 1.5, 0.0, 1.0)
				paul.position = a.lerp(b, k) + Vector3(0, sin(k * PI) * 0.75, 0)
				paul.rotation.y = atan2(b.x - a.x, b.z - a.z)
				paul.rotation.x = sin(k * PI) * 0.15
				if k >= 1.0:
					paul.rotation.x = 0.0
					S.hops += 1; S.hop_t = -1.0
					var pr: Array = S.prints
					_footprint(pr[S.hops * 2 - 1][0], pr[S.hops * 2 - 1][1]); _footprint(pr[S.hops * 2][0], pr[S.hops * 2][1])
					M.main.audio.sfx("thud", -12.0)
					if S.hops == 1 and not f.speaking():
						say("ml2_sixth")
					if S.hops >= HOPS:
						S.eva = "flag"; S.eva_t = 0.0
						var fl := MW.flag(); fl.position = S.flag_at - Vector3(0, 2.2, 0); fl.rotation.y = PI / 2.0
						S.site.add_child(fl); S.flag = fl
						paul.rotation.y = atan2(S.flag_at.x - paul.position.x, S.flag_at.z - paul.position.z)
						if not f.speaking(): say("ml2_flag")
						else: S.queue = ["ml2_flag"]
		"flag":
			_talk()
			f.objective = "Die Fahne aufstellen 🏳️"
			var k := clampf((S.eva_t - 1.0) / 2.0, 0.0, 1.0)
			(S.flag as Node3D).position = S.flag_at - Vector3(0, 2.2 * (1.0 - smoothstep(0.0, 1.0, k)), 0)
			if k >= 1.0 and S.eva_t > 4.0 and not f.speaking():
				S.eva = "earth"; S.eva_t = 0.0; S.wave = true
				paul.rotation.y = atan2(-1.0 * S.sgn, -0.6)   # zur Kamera drehen
				S.queue = ["ml2_prints", "ml_photo_hint"]
				say("ml2_earth")
		"earth":
			f.objective = "Die Erde am schwarzen Himmel 🌍 Tipp für ein Foto 📷"
			if not _talk() and S.eva_t > 6.0:
				S.eva = "done"; S.eva_t = 0.0
				say("ml2_done")
		"done":
			f.objective = "Du warst auf dem Mond! 🌕"
			if not f.speaking() and S.eva_t > 2.0:
				M.finish(true, "🌕", RESULT[2], "landung2", 2.5)
				S.eva = "end"

## Arme beim Klettern abwechselnd nach vorne an die Leiter (reset: wieder normal)
func _climb_arms(paul: Node3D, t: float, reset := false) -> void:
	var ar: Node3D = paul.get_meta("arm_r")
	var al: Node3D = paul.get_meta("arm_l")
	if ar: ar.rotation.x = 0.0 if reset else -1.4 + sin(t * 5.0) * 0.5
	if al: al.rotation.x = 0.0 if reset else -1.4 - sin(t * 5.0) * 0.5

# ---------------------------------------------------------------------
#  Teil 3: Heimflug
# ---------------------------------------------------------------------
func _update3(dt: float) -> void:
	var v = f.vessel
	if v == null:
		return
	var r := mrel(v)
	var rr: Vector2 = r[0]
	var w: Vector2 = r[1]
	var mc := P.moon_xy(f.t)
	var dm: float = Vector2(v.x - mc.x, v.y - mc.y).length()
	match M.phase:
		"board":
			_board(dt)
		"ready":
			_talk()
			f.objective = "Start vom Mond: Drück den Motor-Knopf 🚀"
			f.keys_hint = [["Motor = Countdown ⏱", true]]
			if (f.pressed.get("fire", false) or f.auto) and not f.speaking():
				f.start_countdown(); M.phase = "count"; f.keys_hint = [["Countdown …", false]]
		"count":
			pass
		"ascent", "coast", "circ":
			_ascent(dt, v, rr, w)
		"rdv":
			_rendezvous(dt, v)
		"tei_wait", "tei":
			_tei(dt, v, rr, w)
		"home":
			_home(dt, v, dm)

## Paul hüpft von der Fahne zurück zur Leiter und klettert hinein
func _board(dt: float) -> void:
	S.board_t += dt
	f.objective = "Paul geht zurück zur Fähre"; f.keys_hint = []
	var paul: Node3D = S.paul
	if paul == null or not is_instance_valid(paul):
		M.phase = "ready"; return
	Toon.animate(paul, _now(), false)
	var pts: Array = S.hop_pts.duplicate(); pts.reverse()
	var seg := 1.5
	var n := pts.size() - 1
	var tt: float = S.board_t - 1.0
	if tt < 0.0:
		return
	if tt < n * seg:
		var i := int(tt / seg)
		var k := (tt - i * seg) / seg
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		paul.position = a.lerp(b, k) + Vector3(0, sin(k * PI) * 0.7, 0)
		paul.rotation.y = atan2(b.x - a.x, b.z - a.z)
	elif tt < n * seg + 1.0:
		var k := tt - n * seg
		paul.position = (S.step_at as Vector3).lerp(MW.LADDER_BOT, k); paul.rotation.y = 0.0
	elif tt < n * seg + 5.0:
		var k := (tt - n * seg - 1.0) / 4.0
		paul.position = MW.LADDER_BOT.lerp(MW.LADDER_TOP, k) if k < 0.8 else MW.LADDER_TOP.lerp(MW.PORCH, (k - 0.8) / 0.2)
		_climb_arms(paul, tt)
	elif tt < n * seg + 6.2:
		paul.position = MW.PORCH.lerp(MW.HATCH, (tt - n * seg - 5.0) / 1.2)
		_climb_arms(paul, 0.0, true)
	else:
		paul.queue_free(); S.erase("paul")
		M.phase = "ready"; f.vessel.on_pad = true   # wie auf dem Startplatz: Countdown und Motor gehen
		say("ml3_ready")

## Start: die Unterstufe bleibt als Startrampe stehen
func _leave_descent() -> void:
	var v = f.vessel
	var sg: Node3D = v.stage_nodes[0]
	var gt := sg.global_transform
	(sg.get_meta("flame") as Node3D).visible = false
	sg.get_parent().remove_child(sg)
	S.site.add_child(sg); sg.global_transform = gt
	S.descent_node = sg
	v.s = 1
	v.relayout()
	var up := Vector2(cos(v.hd), sin(v.hd))
	S.spot = up * (P.RMOON + MW.DESC_H + v.h / 2.0)
	M.main.audio.sfx("clack")

func _ascent(dt: float, v, rr: Vector2, w: Vector2) -> void:
	var up := rr.normalized()
	var east := Vector2(-up.y, up.x)
	var alt := rr.length() - P.RMOON
	var el := moon_el(rr, w)
	var vr := w.dot(up)
	var tgt := ORB_ALT
	match M.phase:
		"ascent":
			f.objective = "Hoch in den Mond-Orbit! Motor halten 🔥"
			f.keys_hint = [["Motor 🔥", v.throttle == 0.0]]
			# erst senkrecht, dann immer flacher Richtung Mutterschiff (Osten)
			var k := pow(clampf((alt - MW.DESC_H - 25.0) / 900.0, 0.0, 1.0), 0.6)
			var dir := up.rotated(k * 1.45)
			if _now() - f.last_steer > 2.0:
				f.sas = "guide"; f.guide_hd = atan2(dir.y, dir.x)
			if not el.esc and el.apo >= tgt - 80.0 and alt > 300.0:
				M.phase = "coast"; f.cut = true; M.main.audio.sfx("ding"); say("ml3_coast")
				f.cam_base = 9.0; f.set_cam_mode(1)
		"coast":
			f.objective = "Bis ganz nach oben (⏩ Zeitraffer)"
			f.keys_hint = [["⏩ halten", not f.inp.warp]]
			f.sas = "guide"; f.guide_hd = atan2(east.y, east.x)
			if vr < 4.0 or el.esc:
				M.phase = "circ"; M.main.audio.sfx("ding"); say("ml3_circ")
		"circ":
			f.objective = "Nochmal Gas geben – im Kreis um den Mond 🔥"
			f.keys_hint = [["Motor 🔥", v.throttle == 0.0]]
			var hdv := east.rotated(clampf(-vr * 0.04, -0.4, 0.4))
			f.sas = "guide"; f.guide_hd = atan2(hdv.y, hdv.x)
			if not el.esc and el.peri > tgt - 1500.0:
				M.phase = "rdv"; f.cut = true; S.rdv_t = 0.0; f.sas = "hold"; f.hold = v.hd
				M.main.audio.sfx("win"); say("ml3_orbit")
				S.csm.visible = true; S.csm_rails = false; S.csm_off = 45.0; S.csm_lat = 10.0
		_:
			pass
	if v.all_empty() and M.phase in ["ascent", "circ"] and el.peri < 0.0 and not S.has("said_empty"):
		S.said_empty = true; say("ml2_more")

## Andocken am Mutterschiff (macht der Andock-Computer allein), dann umsteigen
func _rendezvous(dt: float, v) -> void:
	S.rdv_t += dt
	f.objective = "Das Mutterschiff kommt zum Andocken"; f.keys_hint = []
	f.sas = "hold"
	var k := smoothstep(0.0, 1.0, clampf((S.rdv_t - 2.0) / 9.0, 0.0, 1.0))
	S.csm_off = lerpf(45.0, 0.0, k); S.csm_lat = lerpf(10.0, 0.0, k)
	if k >= 1.0 and not S.has("docked"):
		S.docked = true; M.main.audio.sfx("dock"); f.shake = 0.6
		M.main.audio.stop_voice(); say("ml3_docked")
	if S.has("docked") and not f.speaking() and S.rdv_t > 13.0:
		_swap_to_csm(v)
		M.phase = "tei_wait"; S.tei_t = f.t; S.win_at = 0.0
		say("ml3_wait")

## Umsteigen: Die Aufstiegsstufe bleibt zurück, weiter geht es mit dem Mutterschiff
func _swap_to_csm(old) -> void:
	var d := Vector3(cos(old.hd), sin(old.hd), 0)
	var top: Vector3 = Vector3(old.x, old.y, 0) + d * (old.h / 2.0 + 0.05)
	var asc: Node3D = old.stage_nodes[old.s]
	var ap := asc.global_position
	f.add_debris(asc, ap.x, ap.y, old.vx - d.x * 0.6, old.vy - d.y * 0.6, old.hd, 0.04, 2.0, 600.0, "lm")
	old.group.queue_free()
	var v = make_csm()
	var c: Vector3 = top + d * (v.h / 2.0)
	v.x = c.x; v.y = c.y; v.vx = old.vx; v.vy = old.vy; v.hd = old.hd + PI
	v.landed = false; v.on_pad = false
	f.hold = v.hd; f.sas = "hold"
	if S.has("csm") and is_instance_valid(S.csm):
		(S.csm as Node).queue_free()
	S.erase("csm")
	f.cam_target = null; f.cam_base = 12.0; f.set_cam_mode(1)

## Gas geben Richtung Erde: Der Computer rechnet aus, an welcher Stelle der Schub uns nach Hause bringt
func _tei(dt: float, v, rr: Vector2, w: Vector2) -> void:
	var pro := atan2(w.y, w.x)
	f.sas = "guide"; f.guide_hd = pro
	var p: Dictionary = f.pred
	if M.phase == "tei_wait":
		_talk()
		f.objective = "Warten auf die richtige Stelle (⏩ Zeitraffer)"
		f.keys_hint = [["⏩ halten", not f.inp.warp]]
		if _now() - S.get("win_check", 0.0) > 0.12:
			S.win_check = _now()
			var dv := 105.0 + 25.0 * float(int((f.t - S.tei_t) / 1200.0) % 3)
			var u := w.normalized()
			var pp := P.predict(v.x, v.y, v.vx + u.x * dv, v.vy + u.y * dv, f.t, v.cd_a(), v.mass(), {"long": true, "stop_atm": true, "max_t": 9000.0})
			var good: bool = pp.get("back", false) and not pp.has("moon_hit")
			S.window = good
			if good and f.t - S.tei_t > 5.0:
				M.phase = "tei"; f.warp = 1.0; M.main.audio.stop_voice(); say("ml3_tei"); M.main.audio.sfx("ding")
		return
	f.objective = "Motor halten: auf nach Hause! 🔥"
	f.keys_hint = [["Motor 🔥", v.throttle == 0.0]]
	if p.get("back", false) and not p.has("moon_hit") and v.throttle > 0.0:
		M.phase = "home"; f.cut = true; S.home_t = f.t
		M.main.audio.sfx("win"); say("ml3_home")
	elif v.throttle == 0.0 and not f.inp.fire and not f.auto and f.t - S.get("tei_said", 0.0) > 8.0:
		S.tei_said = f.t
		if not f.speaking(): say("ml3_tei")
	if v.all_empty():
		M.phase = "home"

## Heimflug: wie beim Vorbeiflug am Mond (der Computer stellt die Bahn genau auf die Luft ein)
func _home(_dt: float, v, dm: float) -> void:
	if dm > 45000.0 and f.moon_ref:
		f.moon_ref = false; M.map_moon = true
		f.cam_base = v.h * 1.6 + 22.0; f.set_cam_mode(1)
	if f.auto:
		var el := P.elements(v.x, v.y, v.vx, v.vy)
		var hi: bool = sqrt(v.x * v.x + v.y * v.y) - P.R > 30000.0 and dm > 60000.0
		if hi and not v.capsule_only() and not v.all_empty() and el.pe > P.ATM * 0.35:
			S.pe_burn = true; f.sas = "retro"; f.max_throttle = 0.1
		elif S.get("pe_burn", false):
			S.pe_burn = false; f.max_throttle = 1.0
	f.objective = "Heimflug zur Erde (⏩ Zeitraffer)"; f.keys_hint = [["⏩ halten", not f.inp.warp]]
	var alt := sqrt(v.x * v.x + v.y * v.y) - P.R
	if alt < 40000.0 and not S.has("said_earth"):
		S.said_earth = true; say("ml3_earth")
	if v.heat > 0.35:
		f.say_once("hot")

# =====================================================================
#  Physik-Haken (aus flight.gd)
# =====================================================================
## Steht die Fähre auf dem Mond: mit dem Mond mitbewegen. Reicht der Schub, hebt sie ab.
func surface_step(v, h: float) -> bool:
	if not S.get("on_moon", false) or not is_same(v, f.vessel):
		return false
	var t1: float = f.t + h
	var mc := P.moon_xy(t1)
	var mv := P.moon_vel(t1)
	var spot: Vector2 = S.spot
	v.x = mc.x + spot.x; v.y = mc.y + spot.y; v.vx = mv.x; v.vy = mv.y
	v.hd = atan2(spot.y, spot.x)
	if v.throttle > 0.0:
		var F: float = v.thrust(0.0, h)
		v.thrust_n = F
		if F > v.mass() * G_MOON * 1.05:
			S.on_moon = false; v.landed = false; v.on_pad = false
			var up := spot.normalized()
			v.vx += up.x * 0.3; v.vy += up.y * 0.3
			f.emit_event("liftoff")
	return true

## Berührt die Fähre den Boden? Weich genug: gelandet. Zu schnell oder schief: Bumm.
func moon_touch(v, h: float) -> bool:
	if part != 2 or not is_same(v, f.vessel):
		return false
	var t1: float = f.t + h
	var mc := P.moon_xy(t1)
	var mv := P.moon_vel(t1)
	var dvec := Vector2(cos(v.hd), sin(v.hd))
	var rel := Vector2(v.x, v.y) - mc
	var bottom: Vector2 = rel - dvec * v.h / 2.0
	if bottom.length() > P.RMOON and rel.length() > P.RMOON + 1.0:
		return false
	var w := Vector2(v.vx, v.vy) - mv
	var speed := w.length()
	var up := rel.normalized()
	var tilt := absf(P.ang_diff(v.hd, atan2(up.y, up.x)))
	if speed < HARD and tilt < 0.45:
		var ang := atan2(up.y, up.x)
		v.landed = true; v.on_pad = false; v.throttle = 0.0
		S.on_moon = true; S.spot = up * (P.RMOON + v.h / 2.0)
		v.x = mc.x + S.spot.x; v.y = mc.y + S.spot.y; v.vx = mv.x; v.vy = mv.y; v.hd = ang
		S.touch_evt = {"speed": speed, "tilt": tilt, "hard": false}
	else:
		f.crash = "moon"
		S.crash_info = {"speed": speed, "tilt": tilt}
	return true

# =====================================================================
#  Ereignisse
# =====================================================================
func on(e: String, d) -> void:
	match e:
		"orbit":
			if part == 1:
				say("orbit"); M.phase = "go"
		"go":
			if part == 3:
				_leave_descent()
				M.phase = "ascent"; S.lift_t = _now()
		"liftoff":
			if part == 3:
				var v = f.vessel
				var up := Vector3(cos(v.hd), sin(v.hd), 0)
				var mc := P.moon_xy(f.t)
				MW.dust_burst(S.site, Vector3(mc.x, mc.y, 0) + up * P.RMOON, up, 1.2)
				M.main.get_tree().create_timer(2.5).timeout.connect(func(): if M.phase == "ascent": say("ml3_liftoff"))
		"landed":
			if part == 3:
				M.landed_lines(d)
				M.main.get_tree().create_timer(3.5).timeout.connect(func(): say("ml3_done"))
				M.finish(true, "🌕", RESULT[3], "landung3", 10.0)
			else:
				M.landed_lines(d); M.finish(false, "🪂", "Zurück auf der Erde – ab zum Mond beim nächsten Mal!", "", 5.0)
		"crash":
			M.main.audio.sfx("sad")
			if d == "moon":
				var v = f.vessel
				var mc := P.moon_xy(f.t)
				var up := Vector3(v.x - mc.x, v.y - mc.y, 0).normalized()
				MW.dust_burst(S.site if S.has("site") else f, Vector3(mc.x, mc.y, 0) + up * P.RMOON, up, 2.0)
				say("ml2_crash" if part == 2 else "moon_crash")
				print("ML crash ", S.get("crash_info", {}))
			else:
				say("crash")
			M.finish(false, "💥", "Bumm! Nochmal probieren", "", 4.0)
		"sunrise", "night":
			if part == 1 and M.phase in ["wait", "go", ""]:
				M.std_on(e, d)
		"staging", "capsule", "boosters", "chute":
			M.std_on(e, d)
		_:
			pass

# =====================================================================
#  Bordcomputer, Zeitraffer, Anzeige, Kamera, Karte
# =====================================================================
func auto_throttle(v) -> float:
	match part:
		1:
			if M.asc != "orbit":
				return f.autopilot_ascent(v)
			if M.phase == "tli":
				return 1.0
			if M.phase == "loi" or (M.phase == "approach" and S.get("raise", false)):
				return 1.0 if absf(P.ang_diff(f.guide_hd, v.hd)) < 0.2 else 0.0
			return 1.0 if M.S.get("mcc_burn", false) else 0.0
		2:
			if M.phase in ["brake", "descent"]:
				return 1.0 if (S.has("g") and S.g.thr > 0.02 and absf(P.ang_diff(f.guide_hd, v.hd)) < 0.6) else 0.0
			return 0.0
		3:
			match M.phase:
				"ascent", "circ":
					return 1.0
				"tei":
					return 1.0 if absf(P.ang_diff(f.guide_hd, v.hd)) < 0.15 else 0.0
				"home":
					return 1.0 if S.get("pe_burn", false) else 0.0
	return 0.0

func auto_warp() -> bool:
	match part:
		1:
			return M.phase in ["wait", "coast", "approach"]
		2:
			if M.phase == "wait":
				return true
			if M.phase in ["brake", "descent"] and S.has("g"):
				return S.g.alt > 2500.0
			return false
		3:
			if M.phase in ["coast", "tei_wait"]:
				return true
			if M.phase == "home":
				var v = f.vessel
				return sqrt(v.x * v.x + v.y * v.y) - P.R > 7000.0
	return false

func warp_cap() -> float:
	var v = f.vessel
	match part:
		1:
			if M.asc != "orbit":
				return M.ascent_warp_cap()
			match M.phase:
				"wait":
					return 1.0 if absf(P.ang_diff(atan2(v.y, v.x), M.moon_window())) < 0.35 else 100.0
				"tli", "loi", "captured", "missed", "end":
					return 1.0
				"approach":
					return 1.0 if S.get("tpe", 999.0) < 30.0 else 20.0
		2:
			match M.phase:
				"wait":
					var rr: Vector2 = mrel(v)[0]
					var d := P.ang_diff(atan2(rr.y, rr.x), S.start_ang)
					return 1.0 if d > -0.06 else 60.0
				"brake", "descent":
					return 3.0 if S.has("g") and S.g.alt > 2500.0 else 1.0
			return 1.0
		3:
			match M.phase:
				"coast":
					var r := mrel(v)
					var vr: float = (r[1] as Vector2).dot((r[0] as Vector2).normalized())
					return 1.0 if vr < 12.0 else 20.0
				"tei_wait":
					return 20.0
				"home":
					return 1e9
			return 1.0
	return 1e9

func pred_opts() -> Dictionary:
	if part == 1 and M.phase in ["tli", "coast"]:
		return {"long": true, "stop_atm": true, "max_t": 14000.0}
	if part == 3 and M.phase in ["tei", "home"]:
		return {"long": true, "stop_atm": true, "max_t": 14000.0}
	if f.moon_ref:
		return {"long": true, "max_t": 400.0}
	return {}

func hud_extra() -> String:
	return ""

## Anzeige oben rechts in Mondnähe: Höhe und Tempo über dem Mond
func hud_main() -> String:
	var v = f.vessel
	if v == null or not f.moon_ref:
		return ""
	var r := mrel(v)
	var rr: Vector2 = r[0]
	var w: Vector2 = r[1]
	var alt: float = maxf(0.0, rr.length() - P.RMOON - v.h / 2.0)
	var s := T.t("Über dem Mond  %s") % _fmt_alt(alt) + "\n" + T.t("Tempo  %s km/h") % P.fmt_kmh(0.0 if v.landed else w.length())
	if M.phase in ["brake", "descent"] and S.has("g"):
		var vv: float = S.g.vv
		var ok: bool = vv > S.g.vt - 3.0
		s += "\n" + T.t("Sinken  %s km/h") % P.fmt_kmh(maxf(0.0, -vv)) + ("  ✅" if ok else "  ⚠️")
	elif not v.landed:
		var el := moon_el(rr, w)
		if el.esc:
			s += "\n" + T.t("Fliegt am Mond vorbei!")
		else:
			s += "\n" + T.t("▲ Hochpunkt  %s") % _fmt_alt(el.apo) + "\n" + T.t("▼ Tiefpunkt  %s") % (T.t("im Mond") if el.peri < 0.0 else _fmt_alt(el.peri))
	return s

## Höhe über dem Mond in „echten“ Zahlen: unten 1:1 in Metern (die Fähre ist ja echt groß), oben wie die Bahnen (6 km ≈ 160 km)
static func _fmt_alt(m: float) -> String:
	var d := m if m < 300.0 else 300.0 + (m - 300.0) * 28.0
	if d < 1000.0:
		return "%d m" % int(round(d))
	var km := d / 1000.0
	return (T.dec1(km) if km < 10.0 else P._thousands(int(round(km)))) + " km"

## Eigene Kamera auf dem Mond: Aussteigen, Hüpfen, Fahne, Erde – und beim Start vom Mond
func camera(dt: float, drag: bool) -> bool:
	_late(dt)
	if drag:
		return false
	if part == 2 and M.phase in ["landed", "eva"]:
		return _cam_eva(dt)
	if part == 3 and (M.phase in ["board", "ready", "count"] or (M.phase == "ascent" and _now() - S.get("lift_t", 0.0) < 7.0)):
		return _cam_lift(dt)
	if part == 3 and M.phase == "rdv":
		return _cam_rdv(dt)
	return false

func _site_pt(p: Vector3) -> Vector3:
	return (S.site as Node3D).global_transform * p

func _cam_eva(dt: float) -> bool:
	if not S.has("site"):
		return false
	var sgn: float = S.get("sgn", 1.0)
	var xf: Transform3D = (S.site as Node3D).global_transform
	var up := xf.basis.y
	var pos: Vector3
	var look: Vector3
	var paul = S.get("paul")
	var stage: String = S.get("eva", "") if M.phase == "eva" else "landed"
	var e_loc: Vector3 = S.get("earth_loc", Vector3(sgn, 0.4, 0))
	match stage:
		"landed", "hatch", "ladder":
			pos = Vector3(-sgn * 4.2, 2.6, -9.5); look = Vector3(0.0, 2.0, -2.2)
		"step", "hop":
			var pp: Vector3 = paul.position if paul != null and is_instance_valid(paul) else MW.FOOT
			pos = pp + Vector3(-sgn * 4.8, 1.7, -4.2); look = pp + Vector3(sgn * 0.6, 0.7, 0.4)
		_:
			# Fahne, Paul und die Fähre vorne, die Erde am Himmel dahinter
			var fl: Vector3 = S.flag_at
			pos = fl + Vector3(-sgn * 11.0, 1.3, 1.6)
			var to_e := e_loc.normalized()
			look = pos + (to_e * 10.0).lerp(fl + Vector3(0, 0.8, 0) - pos, 0.5)
	var V := xf.origin
	MW.smooth_cam(f, S, V, xf * pos, xf * look, up, dt, 1.6)
	return true

func _cam_lift(dt: float) -> bool:
	if not S.has("site"):
		return false
	var sgn: float = S.get("sgn", 1.0)
	var xf: Transform3D = (S.site as Node3D).global_transform
	var v = f.vessel
	var pos := Vector3(-sgn * 16.0, 2.0, -22.0)
	var look := Vector3(0.0, 2.6, -1.0)
	if M.phase == "board" and S.has("paul") and is_instance_valid(S.paul):
		var pp: Vector3 = (S.paul as Node3D).position
		pos = pp + Vector3(-sgn * 5.0, 1.8, -5.0); look = pp + Vector3(sgn * 0.5, 0.8, 0.5)
	if M.phase == "ascent" and v != null:
		var vl: Vector3 = xf.affine_inverse() * Vector3(v.x, v.y, 0)
		look.y = clampf(vl.y * 0.35, 2.6, 9.0)   # Boden mit der Unterstufe bleibt im Bild, die Fähre steigt oben hinaus
	MW.smooth_cam(f, S, xf.origin, xf * pos, xf * look, xf.basis.y, dt, 2.0)
	return true

func _cam_rdv(dt: float) -> bool:
	var v = f.vessel
	if v == null:
		return false
	var V := Vector3(v.x, v.y, 0)
	var d := Vector3(cos(v.hd), sin(v.hd), 0)
	var side := Vector3(sin(v.hd), -cos(v.hd), 0)
	var pos := V + side * 22.0 + d * 10.0 + Vector3(0, 0, -16.0)
	var look := V + d * 9.0
	var mc := P.moon_xy(f.t)
	MW.smooth_cam(f, S, V, pos, look, (V - Vector3(mc.x, mc.y, 0)).normalized(), dt, 1.5)
	return true

## Foto: beim Mond und auf dem Mond
func photo() -> void:
	var v = f.vessel
	if v == null:
		return
	var mc := P.moon_xy(f.t)
	if Vector2(v.x - mc.x, v.y - mc.y).length() > 80000.0:
		return
	photos += 1
	MW.photo(M.main, photos)
	if not f.speaking():
		say(["ml_photo1", "ml_photo2", "ml_photo3"][(photos - 1) % 3])

## Karte rund um den Mond: Bahn, Landeplatz, Bremspunkt, Mutterschiff, Richtung Erde
func map_custom(c: Control, font: Font) -> bool:
	var v = f.vessel
	if v == null or not f.moon_ref:
		return false
	var r := mrel(v)
	var rr: Vector2 = r[0]
	var w: Vector2 = r[1]
	var S2 := c.size.x
	var max_r := maxf(P.RMOON * 2.0, rr.length() * 1.25)
	var sc := (S2 / 2.0 - 14.0) / max_r
	var o := c.size / 2.0
	var X := func(p: Vector2) -> Vector2: return o + Vector2(p.x, -p.y) * sc
	var sun := P.sun_dir()
	# Mond mit Tag- und Nachtseite
	c.draw_circle(o, P.RMOON * sc, Color(0.5, 0.5, 0.49))
	var sa := atan2(sun.y, sun.x)
	var night := PackedVector2Array([o])
	for i in 33:
		var a := -sa + PI / 2.0 + float(i) / 32.0 * PI
		night.append(o + Vector2(cos(a), sin(a)) * (P.RMOON * sc + 0.5))
	c.draw_colored_polygon(night, Color(0, 0, 0.03, 0.55))
	for cr in [[0.3, 0.4, 0.22], [2.1, 0.55, 0.16], [4.0, 0.35, 0.2], [5.2, 0.6, 0.12]]:
		c.draw_circle(o + Vector2(cos(cr[0]), -sin(cr[0])) * P.RMOON * sc * cr[1], P.RMOON * sc * cr[2], Color(0.4, 0.4, 0.4, 0.6))
	c.draw_string(font, o + Vector2(-40, 6), T.t("Mond"), HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1, 1, 1, 0.75))
	# Richtung Erde
	var mc := P.moon_xy(f.t)
	var ed := (-mc).normalized()
	var ep: Vector2 = o + Vector2(ed.x, -ed.y) * (S2 / 2.0 - 18.0)
	c.draw_circle(ep, 8.0, Color(0.25, 0.55, 1.0))
	c.draw_string(font, ep + Vector2(-40, -12), T.t("Erde"), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, Color(0.5, 0.75, 1.0))
	# Bahn um den Mond (nur der Mond zieht)
	if not v.landed:
		var pr := rr
		var pw := w
		var line := PackedVector2Array([X.call(pr)])
		var el := moon_el(rr, w)
		var tt: float = minf(el.T if not el.esc else 900.0, 1500.0)
		var n := 160
		var hit := false
		for i in n:
			for k in 6:
				var dt2 := tt / (n * 6.0)
				var rl := pr.length()
				pw += -pr / rl * (P.GMM / (rl * rl)) * dt2
				pr += pw * dt2
			line.append(X.call(pr))
			if pr.length() < P.RMOON:
				hit = true; break
		c.draw_polyline(line, Color(1, 0.7, 0.42) if hit else Color(0.24, 0.86, 0.52), 3.0, true)
	# Bremspunkt (Teil 2), Landeplatz, Mutterschiff
	if part == 2 and M.phase == "wait":
		_map_mark(c, o, (P.RMOON + ORB_ALT) * sc + 20.0, S.start_ang, T.t("hier bremsen"), font)
	var site_a: float = S.get("mark_ang", S.get("site_ang", SITE if part == 2 else NAN))
	if part == 3:
		site_a = SITE
	if not is_nan(site_a):
		var sp: Vector2 = X.call(Vector2(cos(site_a), sin(site_a)) * P.RMOON)
		c.draw_circle(sp, 6.0, Color(0.35, 1.0, 0.55))
		c.draw_string(font, sp + Vector2(cos(site_a), -sin(site_a)) * 16.0 + Vector2(-50, 5), T.t("Landeplatz"), HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color(0.35, 1.0, 0.55))
	if S.has("csm") and is_instance_valid(S.csm) and (S.csm as Node3D).visible:
		var cp3: Vector3 = (S.csm as Node3D).global_position
		var cp: Vector2 = X.call(Vector2(cp3.x - mc.x, cp3.y - mc.y))
		c.draw_rect(Rect2(cp - Vector2(4, 4), Vector2(8, 8)), Color(0.5, 0.89, 1.0))
		c.draw_string(font, cp + Vector2(-50, -10), "Columbia", HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color(0.5, 0.89, 1.0))
	# Fähre
	var vp: Vector2 = X.call(rr)
	var dd := Vector2(cos(v.hd), -sin(v.hd))
	var sd := Vector2(-dd.y, dd.x)
	c.draw_colored_polygon(PackedVector2Array([vp + dd * 12, vp - dd * 7 + sd * 7, vp - dd * 7 - sd * 7]), Color.WHITE)
	c.draw_arc(vp, 16 + sin(_now() * 5.0) * 3.0, 0, TAU, 24, Color(1, 1, 1, 0.55), 2.0)
	return true

func _map_mark(c: Control, o: Vector2, rr: float, a: float, text: String, font: Font) -> void:
	var p := o + Vector2(cos(a), -sin(a)) * rr
	var d := Vector2(cos(a), -sin(a))
	var side := Vector2(-d.y, d.x)
	c.draw_colored_polygon(PackedVector2Array([p - d * 4.0 + side * 10.0, p - d * 4.0 - side * 10.0, p - d * 18.0]), Color(0.24, 0.86, 0.52))
	c.draw_string(font, p + d * 16.0 - Vector2(60, -6), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color(0.24, 0.86, 0.52))
