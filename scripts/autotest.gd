extends Node
## Automatischer Testpilot. Start:
##   Godot --path . -- --autotest=orbit [--shots=/pfad] [--speed=4] [--lang=en] [--langswitch] [--showtouch]
## ISS bauen: --autotest=issbau fliegt alle fünf Teile nacheinander (--part=3: ab Teil 3; --only: nur dieser eine Teil)
## Mondlandung: --autotest=landung fliegt alle drei Teile nacheinander (--part=2: ab Teil 2; --only: nur dieser eine Teil)
## Beim Vorbeiflug (moon) wird nah am Mond auch das Wischen der Kamera geprüft (DRAGTEST).
## SpaceX-Modus: --autotest=spacex --part=1 (Landezone) oder --part=2 (Drohnenschiff);
##   --sxfail=late|noentry|noland: absichtlich falsch fliegen (MECO zu spät, ohne Bremszündung, ohne Landezündung)
## Fliegt die Mission wie ein Kind mit Knöpfen, schreibt Zustand ins Log,
## macht Bildschirmfotos (nur mit Fenster) und beendet sich mit Code 0 (geschafft) oder 1.

const P := preload("res://scripts/phys.gd")
const Missions := preload("res://scripts/missions.gd")
const Sx := preload("res://scripts/spacex.gd")

var main
var mission := ""
var shots := ""
var t := 0.0
var log_t := 0.0
var shot_n := 0
var shot_marks := {}
var hold := {}
var started := false
var done := false
var computer_only := false   # --computer: nur den Computer-Knopf drücken, sonst nichts
var show_touch := false      # --showtouch: Touch-Knöpfe auch ohne Touchscreen zeigen (für Fotos)
var lang_switch := false     # --langswitch: auf dem Titel per Taste L die Sprache wechseln (Foto) und zurück
var bau_from := 1            # --part=N: ISS bauen ab Teil N
var bau_only := false        # --only: nur einen Teil fliegen
var sx_fail := ""            # --sxfail=…: SpaceX-Modus absichtlich falsch fliegen
var bau_results := []        # Ergebnis pro geflogenem Teil
var started_part := 0.0
var drag_test := {}          # Wischen beim Mond: Kamera muss sich drehen lassen
var busy := false
var hangar_t := 0.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest="): mission = a.substr(11)
		if a.begins_with("--shots="): shots = a.substr(8)
		if a.begins_with("--speed="): Engine.time_scale = float(a.substr(8))
		if a == "--computer": computer_only = true
		if a == "--fold": fold = true   # Klapp-iPhone nachstellen: Fenstergröße wechselt alle 5 s
		if a == "--langswitch": lang_switch = true
		if a == "--showtouch": show_touch = true
		if a.begins_with("--part="): bau_from = clampi(int(a.substr(7)), 1, 5)
		if a == "--only": bau_only = true
		if a.begins_with("--sxfail="): sx_fail = a.substr(9)
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	print("AUTOTEST ", mission)

func _shot(name: String) -> void:
	if shots == "" or shot_marks.has(name) or DisplayServer.get_name() == "headless":
		shot_marks[name] = true
		return
	shot_marks[name] = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var tag := mission + (str(main.bau_part) if mission == "issbau" else (str(main.ml_part) if mission == "landung" else (str(main.sx_part) if mission == "spacex" else "")))
	img.save_png("%s/%02d_%s_%s.png" % [shots, shot_n, tag, name]); shot_n += 1

func _key(n: String, on: bool) -> void:
	if on: main.ui.touch.held[n] = true
	else: main.ui.touch.held.erase(n)

## Taste drücken und loslassen wie auf der Tastatur
func _press(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.keycode = k; e.pressed = down
		Input.parse_input_event(e)

func _tap(n: String) -> void:
	main.touch_tap(n)

func _state() -> Dictionary:
	var f = main.flight
	var o := {"t": snappedf(f.t, 0.1), "screen": main.screen, "warp": snappedf(f.warp, 0.1)}
	if f.M:
		o.phase = f.M.phase; o.asc = f.M.asc
	var v = f.vessel
	if v:
		var r: float = sqrt(v.x * v.x + v.y * v.y)
		var el := P.elements(v.x, v.y, v.vx, v.vy)
		o.alt = int(r - P.R); o.sp = int(sqrt(v.vx * v.vx + v.vy * v.vy)); o.s = v.s; o.thr = v.throttle; o.landed = v.landed; o.chute = v.chute
		o.heat = snappedf(v.heat, 0.01)
		if not el.esc:
			o.ap = int(el.ap); o.pe = int(el.pe)
	if f.pred.has("moon_min"):
		o.mmin = int(f.pred.moon_min - P.RMOON); o.back = f.pred.get("back", false); o.mhit = f.pred.has("moon_hit")
	if f.pred.has("impact"): o.imp_t = int(f.pred.impact.t - f.t)
	if f.iss and f.iss.dynamic:
		o.iss_alt = int(sqrt(f.iss.x * f.iss.x + f.iss.y * f.iss.y) - P.R)
	if f.pred.has("impact"):
		o.imp = int(rad_to_deg(f.pred.impact.phi))
	return o

var fold := false
var fold_t := 0.0
var fold_n := 0

## Klapp-iPhone Duo nachstellen: abwechselnd Außendisplay (2034×1398) und Innendisplay (2853×2007), halbe Größe
func _fold_tick(dt: float) -> void:
	fold_t += dt / maxf(Engine.time_scale, 0.001)
	if fold_t < 5.0:
		return
	fold_t = 0.0
	fold_n += 1
	var sz := Vector2i(1017, 699) if fold_n % 2 == 1 else Vector2i(1426, 1003)
	DisplayServer.window_set_size(sz)
	print("FOLD %d Fenster %s" % [fold_n, sz])
	await get_tree().process_frame
	await get_tree().process_frame
	_shot("fold%d" % fold_n)

func _process(dt: float) -> void:
	if fold:
		_fold_tick(dt)
	if mission == "" or done:
		return
	t += dt
	var f = main.flight
	if not started and t > 1.0:
		started = true
		main.ui.sci_on = true
		await _shot("title")   # erst das Titelbild fotografieren, dann zur Mission
		if lang_switch:
			_press(KEY_L)
			await get_tree().create_timer(0.5).timeout
			print("LANGSWITCH ", preload("res://scripts/lang.gd").current(), " ", main.ui.title_box.get_meta("lang_btn").text)
			await _shot("title_lang")
			_press(KEY_L)
			await get_tree().create_timer(0.3).timeout
			print("LANGSWITCH ", preload("res://scripts/lang.gd").current(), " ", main.ui.title_box.get_meta("lang_btn").text)
		var idx := 0
		for i in Missions.LIST.size():
			if Missions.LIST[i].id == mission: idx = i
		if mission == "spacex":
			Sx.test_part = clampi(bau_from, 1, Sx.COUNT)
		if mission == "issbau":
			main.progress.bau_next = bau_from
			main.ui.build_cards(main.progress.done, idx)
			await _shot("title_card")
		if mission == "landung":
			main.progress.ml_next = mini(bau_from, 3)
			main.ui.build_cards(main.progress.done, idx)
			await _shot("title_card")
		main.begin_mission(idx)
		return
	if not started:
		return
	if main.screen == "hangar":
		if not shot_marks.has("hangar"):
			hangar_t = t
		_shot("hangar")
		if t - hangar_t > 2.0:
			var need: String = Missions.LIST[main.hangar_mission].need
			main.hangar_preset(main.preset_for(need))   # immer die passende Standard-Rakete
			main.hangar_warned = true
			main.hangar_launch()
		return
	if main.screen == "result":
		if busy:
			return
		_shot("result")
		var ok: bool = main.ui.get_meta("ok", false)
		print("RESULT ", ok, " ", main.ui.r_title.text, (" (Teil %d)" % main.bau_part) if mission == "issbau" else ((" (Teil %d)" % main.ml_part) if mission == "landung" else ""))
		if mission == "landung":
			bau_results.append([main.ml_part, ok])
			if ok and main.ml_part < 3 and not bau_only:
				busy = true
				await get_tree().create_timer(1.5).timeout
				shot_marks = {}; started_part = t; busy = false
				main.result_next()
				return
			var all_ok2 := ok
			for r in bau_results:
				all_ok2 = all_ok2 and r[1]
			print("LANDUNG ", bau_results, " -> ", all_ok2)
			done = true
			get_tree().create_timer(1.0).timeout.connect(func(): get_tree().quit(0 if all_ok2 else 1))
			return
		if mission == "issbau":
			bau_results.append([main.bau_part, ok])
			if ok and main.bau_part < 5 and not bau_only:
				# nächster Teil: Fotos wieder neu, weiter wie ein Kind mit dem Weiter-Knopf
				busy = true
				await get_tree().create_timer(1.5).timeout
				shot_marks = {}; started_part = t; busy = false
				main.result_next()
				return
			var all_ok := ok
			for r in bau_results:
				all_ok = all_ok and r[1]
			print("ISSBAU ", bau_results, " -> ", all_ok)
			done = true
			get_tree().create_timer(1.0).timeout.connect(func(): get_tree().quit(0 if all_ok else 1))
			return
		done = true
		get_tree().create_timer(1.0).timeout.connect(func(): get_tree().quit(0 if ok else 1))
		return
	if main.screen != "flight" or f.M == null:
		return
	if show_touch: main.ui.touch.visible = true
	log_t -= dt
	if log_t <= 0.0:
		log_t = 2.0 / Engine.time_scale
		print("STATE ", JSON.stringify(_state()))
	if t - started_part > {"moon": 4500.0, "landung": 4500.0}.get(mission, 1500.0):
		print("TIMEOUT"); done = true; get_tree().quit(2); return
	var M = f.M
	var v = f.vessel
	var st := _state()
	# Piloten-Logik
	for n in ["fire", "warp", "left", "right", "up", "down"]:
		hold[n] = false
	if M.phase == "count" and f.countdown < 1.5: _shot("startplatz")
	if st.get("alt", 0) > 40 and st.get("alt", 0) < 400: _shot("abheben")
	match mission:
		"hop":
			if M.phase == "pad": _tap("fire")
			elif v and not v.capsule_only() and not v.all_empty(): hold.fire = true
			elif st.get("alt", 0) > P.ATM + 500: hold.warp = true
			if st.get("alt", 0) > 2000: _shot("hoch")
			if v and v.chute: _shot("fallschirm")
		"orbit", "moon", "free":
			if M.phase == "pad" and not f.auto: _tap("auto")
			if mission == "moon" and M.phase == "coast" and M.S.has("near"):
				_drag_check(f, v)
				if M.blick and M.blick.state == "behind": _shot("rueckseite")
				if M.blick and M.blick.state == "rise" and M.blick.S.has("rise_real") and Time.get_ticks_msec() / 1000.0 - M.blick.S.rise_real > 6.0:
					_shot("erdaufgang")
					if not M.blick.photos: main.touch_tap("view")   # ein Foto machen wie ein Kind
			if computer_only:
				if st.get("alt", 0) > 800: _shot("aufstieg")
				if M.asc == "orbit": _shot("orbit")
				if mission == "moon" and M.phase == "coast" and M.S.has("near"): _shot("mond")
				if mission == "moon" and v and v.heat > 0.4: _shot("gluehen")
				for n in hold: _key(n, false)
				return
			if M.asc == "coast": hold.warp = true
			if st.get("alt", 0) > 800: _shot("aufstieg")
			if M.asc == "orbit": _shot("orbit")
			if mission == "moon" and M.asc == "orbit":
				match M.phase:
					"wait", "coast", "return":
						hold.warp = not (M.phase == "return" and st.get("alt", 999999) < 7000)
					"tli", "fix":
						hold.fire = true
				if M.phase == "coast" and M.S.has("near"): _shot("mond")
				if v and v.heat > 0.4: _shot("gluehen")
		"home":
			if M.phase == "intro" and f.sas != "retro": _tap("down")
			if M.phase == "burn": hold.fire = true
			if M.phase == "fall" and st.get("alt", 0) > 6500 and not v.landed: hold.warp = true
			if v and v.heat > 0.4: _shot("gluehen")
			if v and v.chute: _shot("fallschirm")
		"iss":
			if M.phase == "turn":
				if f.sas != "retro": _tap("down")
				else: hold.fire = true
			if M.phase == "chase": hold.warp = true
			if not f.dock.is_empty() and not f.dock.done:
				_shot("andocken")
				var rel: Vector3 = f.dock.rel
				hold.left = rel.x > 0.3; hold.right = rel.x < -0.3
				hold.down = rel.y > 0.3; hold.up = rel.y < -0.3
				hold.fire = absf(rel.x) < 0.5 and absf(rel.y) < 0.5
		"issbau":
			_bau_pilot(M, v, st)
		"landung":
			_ml_pilot(M, v, st)
		"spacex":
			_sx_pilot(M, v, st)
		"issd":
			if M.phase == "decay": hold.warp = true
			if M.phase == "burn":
				_shot("bremsschiff")
				var phi := fposmod(atan2(f.iss.y, f.iss.x), TAU)
				var at_mark: bool = absf(P.ang_diff(phi, Missions.NEMO_BURN)) < 0.06 or M.S.has("burning")
				if at_mark and not M.in_zone():
					hold.fire = true; M.S.burning = true
				elif not at_mark:
					hold.warp = true
			if M.phase == "fall": hold.warp = true
			if M.phase == "air": _shot("gluehen")
			if M.phase == "pieces": _shot("truemmer")
	for n in hold:
		_key(n, hold[n])

## ISS bauen: wie ein Kind mit Knöpfen (oder nur der Computer-Knopf mit --computer). Andocken mit dem Andock-Piloten.
func _bau_pilot(M, v, st: Dictionary) -> void:
	var f = main.flight
	if not f.dock.is_empty() and not f.dock.done:
		_shot("andocken")
		_dock_pilot(f.dock)
		return
	if M.phase == "sep" and M.bau.S.get("unfold", 0.0) > 0.98: _shot("sarja")
	if M.phase == "show":
		var s_t: float = M.bau.S.get("show_t", 0.0)
		if main.bau_part == 4 and s_t > 8.0: _shot("fluegel")
		elif main.bau_part == 5 and not M.bau.S.has("fin") and s_t > 3.0: _shot("paul")
		elif main.bau_part == 5 and M.bau.S.has("fin") and s_t - M.bau.S.get("fin_t", 0.0) > 3.0: _shot("fertig")
		elif main.bau_part < 4 and s_t > 2.0: _shot("station")
	if M.phase == "chase" and v != null and M.iss_dist() < 9000.0: _shot("einholen")
	if st.get("alt", 0) > 800 and M.asc != "orbit": _shot("aufstieg")
	if computer_only:
		if M.phase == "pad" and not f.auto: _tap("auto")
		return
	if v == null:
		return
	if M.phase == "pad": _tap("fire")
	elif M.phase == "go" and M.asc in ["", "ascent"]: hold.fire = not f.cut
	elif M.asc == "coast": hold.warp = true
	elif M.asc == "circ": hold.fire = not f.cut
	elif M.phase == "chase": hold.warp = true
	elif M.phase == "turn":
		if f.sas != "retro": _tap("down")
		elif absf(P.ang_diff(atan2(v.vy, v.vx) + PI, v.hd)) < 0.15: hold.fire = true

func _dock_pilot(d: Dictionary) -> void:
	var rel: Vector3 = d.rel
	hold.left = rel.x > 0.3; hold.right = rel.x < -0.3
	hold.down = rel.y > 0.3; hold.up = rel.y < -0.3
	hold.fire = absf(rel.x) < 0.5 and absf(rel.y) < 0.5

## Vorbeiflug: Nah am Mond mit dem Finger wischen – die Kamera muss sich drehen, obwohl sie sonst den Mond hinter die Rakete legt
func _drag_check(f, v) -> void:
	if drag_test.has("done") or v == null or f.backdrop == Vector2.INF:
		return
	var rel: Vector3 = f.cam.global_position - Vector3(v.x, v.y, 0)
	if not drag_test.has("t0"):
		drag_test.t0 = t; drag_test.rel0 = rel.normalized()
		return
	var dt_: float = t - drag_test.t0
	if dt_ < 1.5:
		main.cam_drag(Vector2(14.0, 3.0))   # ein paar Bilder lang wischen
	elif dt_ > 2.5:
		var ang: float = rel.normalized().angle_to(drag_test.rel0)
		drag_test.done = true
		print("DRAGTEST ", "OK" if ang > 0.35 else "FEHLER", " Winkel=", snappedf(ang, 0.01))
		_shot("wischen")

## Mondlandung: wie ein Kind mit Knöpfen (oder nur der Computer-Knopf mit --computer)
func _ml_pilot(M, v, st: Dictionary) -> void:
	var f = main.flight
	var ml = M.ml
	var p: String = M.phase
	match ml.part:
		1:
			if st.get("alt", 0) > 800 and M.asc != "orbit": _shot("aufstieg")
			if p == "approach": _shot("mond")
			if p == "loi" and v and v.throttle > 0.0: _shot("bremsen")
			if p == "captured" and f.t - ml.S.get("cap_t", 0.0) > 2.0: _shot("eingefangen")
		2:
			if p == "intro" and t - started_part > 4.0: _shot("orbit_mond")
			if p == "undock" and ml.S.get("undock_t", 0.0) > 5.0: _shot("abkoppeln")
			if p == "brake" and f.t - ml.S.get("brake_t", 0.0) > 4.0: _shot("bremsen")
			var g: Dictionary = ml.S.get("g", {})
			if p == "descent" and g.get("alt", 9999.0) < 400.0: _shot("anflug")
			if p == "descent" and g.get("alt", 9999.0) < 18.0: _shot("staub")
			if p == "landed" and ml.S.get("land_t", 0.0) > 1.5: _shot("gelandet")
			if p == "eva":
				var e: String = ml.S.get("eva", "")
				if e == "ladder" and ml.S.eva_t > 2.5: _shot("leiter")
				if e == "hop" and ml.S.get("hop_t", -1.0) > 0.7: _shot("huepfen")
				if e == "flag" and ml.S.eva_t > 3.5: _shot("fahne")
				if e == "earth" and ml.S.eva_t > 4.0:
					_shot("erde")
					if ml.photos == 0: main.touch_tap("view")
		3:
			if p == "board" and ml.S.get("board_t", 0.0) > 2.5: _shot("rueckweg")
			if p == "ascent" and Time.get_ticks_msec() / 1000.0 - ml.S.get("lift_t", 0.0) > 2.5: _shot("start")
			if p == "ascent" and st.get("alt", 0) > 0 and ml.mrel(v)[0].length() - P.RMOON > 1500.0: _shot("aufstieg_mond")
			if p == "rdv" and ml.S.get("rdv_t", 0.0) > 8.0: _shot("andocken")
			if p == "tei": _shot("heimweg")
			if v and v.heat > 0.4: _shot("gluehen")
			if v and v.chute: _shot("fallschirm")
	if computer_only:
		if not f.auto and v != null and (p == "pad" or (ml.part > 1 and p in ["intro", "board", "wait"])):
			_tap("auto")
		return
	if v == null:
		return
	match ml.part:
		1:
			if p == "pad": _tap("fire")
			elif p == "go" and M.asc in ["", "ascent"]: hold.fire = not f.cut
			elif M.asc == "coast": hold.warp = true
			elif M.asc == "circ": hold.fire = not f.cut
			elif M.asc == "orbit":
				if p in ["wait", "coast", "approach"]: hold.warp = true
				elif p in ["tli", "loi"]: hold.fire = not f.cut
		2:
			if p == "wait": hold.warp = true
			elif p in ["brake", "descent"]: hold.fire = true
			elif p == "eva" and ml.S.get("eva", "") == "hop" and ml.S.get("hop_t", 0.0) < 0.0 and ml.S.get("idle_t", 0.0) > 0.8: _tap("fire")
		3:
			if p == "ready" and not f.speaking(): _tap("fire")
			elif p in ["ascent", "circ", "tei"]: hold.fire = not f.cut
			elif p in ["coast", "tei_wait"]: hold.warp = true
			elif p == "home": hold.warp = st.get("alt", 0) > 7000 and not v.landed

## SpaceX-Modus: wie ein Kind – Motor halten bis zum gelben Strich, loslassen, Rückflug, Bremsen, lenken, Landen
func _sx_pilot(M, v, st: Dictionary) -> void:
	var f = main.flight
	var sx = M.sx
	var alt: int = st.get("alt", 0)
	match M.phase:
		"sep":
			if f.t - sx.S.get("sep_t", f.t) > 1.2: _shot("trennung")
		"flip":
			if absf(P.ang_diff(sx.S.get("flip_hd", 0.0), v.hd if v else 0.0)) < 0.01 and f.t - sx.S.get("sep_t", 0.0) > 4.5: _shot("wende")
		"boost":
			if v and v.throttle > 0.0: _shot("rueckflug")
		"coast":
			if v and v.fins_out > 0.99:
				_shot("gitterflossen")
				if shots != "" and f.t - sx.S.get("fins", f.t) > 4.0 and not shot_marks.has("flossen_nah"):
					f.cam_dist = 20.0; f.cam_yaw = 0.9; f.cam_pitch = 0.35   # Foto: Gitterflossen von nah
					if f.t - sx.S.get("fins", f.t) > 6.0: _shot("flossen_nah")
		"entry":
			if v and v.throttle > 0.0: _shot("bremszuendung")
		"land":
			if v and v.throttle > 0.0 and alt < 400: _shot("landezuendung")
			if v and v.legs_out > 0.9 and alt < 60: _shot("landebeine")
		"down":
			if f.t - sx.S.get("down_t", f.t) > 2.0: _shot("gelandet")
			if f.t - sx.S.get("down_t", f.t) > 7.0: _shot("gelandet2")
	if M.phase == "ascent" and alt > 1200: _shot("aufstieg")
	if computer_only:
		if M.phase == "pad" and not f.auto: _tap("auto")
		return
	match M.phase:
		"pad": _tap("fire")
		"go", "ascent": hold.fire = sx.fuel_frac() > Sx.RESERVE[sx.part] + (-0.12 if sx_fail == "late" else 0.01)   # beim gelben Strich loslassen
		"boost": hold.fire = true
		"entry": hold.fire = sx_fail != "noentry"
		"land": hold.fire = sx_fail != "noland"
		"coast": hold.warp = true
		"aero":
			var miss: float = sx.pred.get("miss", 0.0)
			hold.right = miss < -25.0; hold.left = miss > 25.0
