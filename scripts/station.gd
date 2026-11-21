extends RefCounted
## Die ISS zum Selberbauen (Mission „Wir bauen die ISS“): Module in echten Formen und Farben (realistischer Look,
## matte Thermodecken und Metall), die Station wächst mit jedem Teil. Leichte Geometrie, damit es auf dem iPad flüssig läuft.
##
## Modul-Koordinaten: Achse +Y, Boden bei y=0, Andock-Ende oben bei y=L (so steht das Modul auch auf der Rakete),
## Solarflügel entlang ±X.
## Stations-Koordinaten wie bei der ISS im Flug: Z = Flugrichtung, Y = nach oben (weg von der Erde), X = zur Seite.
## Mitte der Station ist die Mitte von Sarja.
##
## Die Lage jedes Moduls ergibt sich genau so wie beim Andocken (flight.dock_update): Andock-Anschluss „port“
## mit Richtung „pb“ (Basis, deren Z vom Anschluss weg zeigt). So passt das angedockte Modul exakt zur neu gebauten Station.

const Parts := preload("res://scripts/parts.gd")
const Toon := preload("res://scripts/toon.gd")
const W := preload("res://scripts/world.gd")

const COUNT := 5
## Was in Teil 1..5 hochfliegt (Schlüssel in Parts.PAYLOADS)
const KEYS := ["zarya", "unity", "zvezda", "p6", "soyuz"]
const ZARYA_L := 7.5
const UNITY_R := 1.4
const PORT_STUB := 0.35

## Andrehen beim Andocken: dreht das Modul um seine Achse, damit die Flügel zur Seite zeigen (siehe dock.roll)
static func dock_roll() -> Basis:
	return Basis(Vector3.UP, PI / 2.0)

static func _len(key: String) -> float:
	return Parts.PAYLOADS[key].h

## Anschluss für Teil 2..5: {pos, basis}
static func port_of(part: int) -> Dictionary:
	var lu := _len("unity")
	var lz := _len("zvezda")
	match part:
		2:   # vorne an Sarja
			return {"pos": Vector3(0, 0, ZARYA_L / 2.0), "basis": Basis()}
		3:   # hinten an Sarja
			return {"pos": Vector3(0, 0, -ZARYA_L / 2.0), "basis": Basis(Vector3.UP, PI)}
		4:   # oben auf Unity
			return {"pos": Vector3(0, UNITY_R + PORT_STUB, ZARYA_L / 2.0 + lu / 2.0), "basis": Basis(Vector3.RIGHT, -PI / 2.0)}
		5:   # hinten an Swesda
			return {"pos": Vector3(0, 0, -ZARYA_L / 2.0 - lz), "basis": Basis(Vector3.UP, PI)}
	return {"pos": Vector3.ZERO, "basis": Basis()}

## Lage von Modul „part“ in der Station
static func module_transform(part: int) -> Transform3D:
	if part == 1:
		# Sarja: Achse in Flugrichtung, Flügel zur Seite (so wie sie sich von der Rakete trennt)
		return Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), Vector3(0, 0, -ZARYA_L / 2.0))
	var p := port_of(part)
	var pb: Basis = p.basis
	var l := _len(KEYS[part - 1])
	return Transform3D(pb * Basis(Vector3.RIGHT, -PI / 2.0) * dock_roll() * Basis(Vector3.UP, PI / 2.0), p.pos + pb * Vector3(0, 0, l))

# ---------- Materialien: realistisch (matt bis seidig, keine Spielzeug-Glanzschicht) ----------
static var _mats := {}
static func mat(name: String) -> StandardMaterial3D:
	if _mats.is_empty():
		var defs := {
			"mli": [Color(0.84, 0.84, 0.81), 0.88, 0.0],        # weiße Thermodecke (Beta-Tuch)
			"mli2": [Color(0.76, 0.76, 0.72), 0.9, 0.0],        # etwas dunklere Deckenbahnen
			"zarya": [Color(0.58, 0.61, 0.50), 0.82, 0.05],     # Sarja: grünlich-graue Decken
			"zarya2": [Color(0.70, 0.62, 0.40), 0.7, 0.25],     # Sarja: goldfarbene Bahnen
			"soyuz": [Color(0.47, 0.50, 0.42), 0.85, 0.0],      # Sojus: grüngraue Decken
			"metal": [Color(0.63, 0.64, 0.66), 0.42, 0.65],
			"dark": [Color(0.22, 0.23, 0.25), 0.65, 0.3],
			"gold": [Color(0.66, 0.52, 0.26), 0.5, 0.6],        # Gold-Folie / Masten
			"cell_ru": [Color(0.07, 0.10, 0.22), 0.4, 0.3],     # russische Solarzellen
			"cell_us": [Color(0.05, 0.08, 0.19), 0.35, 0.35],   # amerikanische Solarzellen (Vorderseite)
			"cell_back": [Color(0.62, 0.45, 0.20), 0.6, 0.35],  # Rückseite der großen Flügel: golden
			"grid": [Color(0.30, 0.32, 0.36), 0.6, 0.4],
			"ring": [Color(0.95, 0.75, 0.2), 0.6, 0.0],         # Andock-Ziel für das Spiel (Gelb, aber matt)
		}
		for k in defs:
			var d: Array = defs[k]
			var m := StandardMaterial3D.new()
			m.albedo_color = d[0]; m.roughness = d[1]; m.metallic = d[2]
			m.metallic_specular = 0.35
			_mats[k] = m
		_mats.ring.emission_enabled = true; _mats.ring.emission = Color(0.5, 0.35, 0.0); _mats.ring.emission_energy_multiplier = 0.4
	return _mats[name]

# ---------- Bausteine ----------
static func _cyl(r: float, y0: float, y1: float, m: Material, r_top := -1.0, seg := 28) -> MeshInstance3D:
	var c := W.cyl(r if r_top < 0.0 else r_top, r, y1 - y0, m, seg)
	c.position.y = (y0 + y1) / 2.0
	return c

## Ring/Bahn aus Thermodecke etwas über dem Körper (feine Paneel-Struktur)
static func _band(r: float, y0: float, y1: float, m: Material) -> MeshInstance3D:
	return _cyl(r + 0.015, y0, y1, m)

## Kleines Rohr/Tank an der Außenseite (Richtung a um die Achse)
static func _side_cyl(a: float, rr: float, r: float, y0: float, y1: float, m: Material) -> MeshInstance3D:
	var c := _cyl(r, y0, y1, m, -1.0, 12)
	c.position += Vector3(cos(a), 0, sin(a)) * rr
	return c

## Solarflügel, der von x=0 nach außen (±X) geht: Felder mit Spalten, Rahmen, Mast. Zum Zusammenklappen: scale.x klein.
static func _wing(side: float, length: float, width: float, segs: int, cell: Material) -> Node3D:
	var w := Node3D.new()
	var boom := W.box(Vector3(0.35, 0.08, 0.08), mat("metal")); boom.position.x = side * 0.17; w.add_child(boom)
	var seg_l := (length - 0.35) / segs
	for i in segs:
		var p := W.box(Vector3(seg_l - 0.06, width, 0.04), cell)
		p.position.x = side * (0.35 + seg_l * (i + 0.5)); w.add_child(p)
	var fr := W.box(Vector3(length - 0.35, 0.05, 0.06), mat("grid")); fr.position.x = side * (0.35 + (length - 0.35) / 2.0); w.add_child(fr)
	return w

## Großer US-Flügel (P6): zwei Zellen-Bahnen links und rechts vom Mast, Zellenseite dunkelblau, Rückseite golden.
## Liegt flach in der X-Z-Ebene.
static func _big_wing(side: float, length: float) -> Node3D:
	var w := Node3D.new()
	for sz in [-1.0, 1.0]:
		# Modul-unten zeigt an der Station nach oben (zum Himmel): dort die blauen Zellen
		var front := W.box(Vector3(length, 0.03, 2.1), mat("cell_us")); front.position = Vector3(side * length / 2.0, -0.02, sz * 1.25); w.add_child(front)
		var back := W.box(Vector3(length, 0.03, 2.1), mat("cell_back")); back.position = Vector3(side * length / 2.0, 0.02, sz * 1.25); w.add_child(back)
		for i in range(1, 8):
			var gl := W.box(Vector3(0.05, 0.08, 2.12), mat("grid")); gl.position = Vector3(side * length * float(i) / 8.0, 0, sz * 1.25); w.add_child(gl)
	var mast := W.box(Vector3(length, 0.12, 0.12), mat("gold")); mast.position.x = side * length / 2.0; w.add_child(mast)
	var tip := W.box(Vector3(0.12, 0.1, 4.7), mat("metal")); tip.position.x = side * length; w.add_child(tip)
	return w

## Gitterträger (Mast) als leichter Rahmen: vier Holme und Sprossen, von y0 bis y1
static func _truss(s: float, y0: float, y1: float) -> Node3D:
	var g := Node3D.new()
	var h := y1 - y0
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var lo := W.box(Vector3(0.07, h, 0.07), mat("metal")); lo.position = Vector3(cx * s / 2.0, (y0 + y1) / 2.0, cz * s / 2.0); g.add_child(lo)
	var n := int(h / 0.8)
	for i in n + 1:
		var y := y0 + h * float(i) / n
		for d in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
			var rung := W.box(Vector3(s, 0.05, 0.05) if d.x > 0.0 else Vector3(0.05, 0.05, s), mat("gold"))
			rung.position = Vector3(0, y, 0) + (Vector3(0, 0, s / 2.0) if d.x > 0.0 else Vector3(s / 2.0, 0, 0)) * (1.0 if i % 2 == 0 else -1.0)
			g.add_child(rung)
	var core := W.box(Vector3(s * 0.55, h, s * 0.55), mat("mli2")); core.position.y = (y0 + y1) / 2.0; g.add_child(core)
	return g

## Ein Modul in Modul-Koordinaten (Maße etwa 0,6 × echte ISS). folded: Solarflügel noch zusammengeklappt.
## Meta: "wings" (Knoten zum Aufklappen über scale.x), "nose_y"/"nose_r" (wo die Spitze auf der Rakete sitzt)
static func module(key: String, folded := false) -> Node3D:
	var g := Node3D.new()
	var wings := []
	match key:
		"zarya":
			# FGB „Sarja“: dicker Heckteil mit Solarflügeln und Außentanks, schmaler Bug mit kugeligem Andockteil
			g.add_child(_cyl(0.45, 0.0, 0.12, mat("dark")))
			g.add_child(_cyl(1.23, 0.1, 4.6, mat("zarya")))
			for b in [[0.1, 0.45, "zarya2"], [1.5, 2.1, "zarya2"], [3.2, 3.5, "mli2"], [4.25, 4.6, "zarya2"]]:
				g.add_child(_band(1.23, b[0], b[1], mat(b[2])))
			for a in [0.4, 2.0, 3.55, 5.1]:
				g.add_child(_side_cyl(a, 1.36, 0.14, 0.7, 3.9, mat("mli")))
			g.add_child(_cyl(1.23, 4.6, 5.3, mat("zarya"), 0.9))
			g.add_child(_cyl(0.9, 5.3, 6.4, mat("zarya")))
			g.add_child(_band(0.9, 5.8, 6.0, mat("zarya2")))
			var sph := Toon.sphere(0.95, mat("zarya"), 24); sph.position.y = 6.7; sph.scale.y = 0.85; g.add_child(sph)
			for d in [Vector3(0, 0, 1), Vector3(0, 0, -1)]:   # zwei seitliche Andockstutzen am Kugelteil
				var stub := W.cyl(0.3, 0.32, 0.35, mat("metal"), 16)
				stub.position = d * 0.9 + Vector3(0, 6.7, 0); stub.basis = Basis(Quaternion(Vector3.UP, d)); g.add_child(stub)
			g.add_child(_cyl(0.42, 7.2, 7.5, mat("metal")))
			for sx in [-1.0, 1.0]:
				var w := _wing(sx, 5.0, 1.8, 4, mat("cell_ru")); w.position = Vector3(sx * 1.25, 1.4, 0); g.add_child(w); wings.append(w)
			var ant := W.box(Vector3(0.04, 1.4, 0.04), mat("metal")); ant.position = Vector3(0, 7.0, 0.7); ant.rotation.x = 0.5; g.add_child(ant)
			g.set_meta("nose_y", 4.6); g.set_meta("nose_r", 1.25)
		"unity":
			# Knoten 1 „Unity“: weißer Zylinder, vier Anlegestutzen rundherum, kegelförmige Adapter (PMA) an beiden Enden
			g.add_child(_cyl(0.55, 0.0, 0.15, mat("metal")))
			g.add_child(_cyl(0.95, 0.15, 0.6, mat("mli2"), 0.55))
			g.add_child(_cyl(UNITY_R, 0.6, 3.4, mat("mli")))
			for b in [[0.6, 0.75], [1.3, 1.36], [2.64, 2.7], [3.25, 3.4]]:
				g.add_child(_band(UNITY_R, b[0], b[1], mat("mli2")))
			g.add_child(_cyl(0.95, 3.4, 3.85, mat("mli2"), 0.5))
			g.add_child(_cyl(0.45, 3.85, 4.0, mat("metal")))
			# vier Anlegestutzen (CBM): hier kommen später weitere Teile dran
			for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var stub := W.cyl(0.62, 0.66, PORT_STUB, mat("metal"), 20)
				stub.position = d * (UNITY_R + PORT_STUB / 2.0 - 0.05) + Vector3(0, 2.0, 0)
				stub.basis = Basis(Quaternion(Vector3.UP, d))
				g.add_child(stub)
				var lid := W.cyl(0.5, 0.5, 0.04, mat("dark"), 20); lid.position = d * (UNITY_R + PORT_STUB - 0.03) + Vector3(0, 2.0, 0); lid.basis = stub.basis; g.add_child(lid)
			g.set_meta("nose_y", 3.4); g.set_meta("nose_r", 1.42)
		"zvezda":
			# Servicemodul „Swesda“: hinten Andockstutzen, dicker und dünner Arbeitsteil, vorne kugeliges Übergangsteil
			g.add_child(_cyl(0.42, 0.0, 0.3, mat("metal")))
			g.add_child(_cyl(0.9, 0.3, 0.9, mat("mli2"), 1.0))
			g.add_child(_cyl(1.25, 0.9, 4.4, mat("mli")))
			for b in [[0.9, 1.05], [2.0, 2.06], [3.3, 3.36], [4.25, 4.4]]:
				g.add_child(_band(1.25, b[0], b[1], mat("mli2")))
			for a in [0.8, 2.4, 3.9, 5.5]:
				g.add_child(_side_cyl(a, 1.34, 0.12, 1.2, 4.0, mat("mli2")))
			g.add_child(_cyl(1.25, 4.4, 4.9, mat("mli"), 0.88))
			g.add_child(_cyl(0.88, 4.9, 6.9, mat("mli")))
			g.add_child(_band(0.88, 5.9, 6.0, mat("mli2")))
			var sph := Toon.sphere(0.85, mat("mli"), 24); sph.position.y = 7.25; sph.scale.y = 0.85; g.add_child(sph)
			g.add_child(_cyl(0.42, 7.65, 8.0, mat("metal")))
			for sx in [-1.0, 1.0]:
				var w := _wing(sx, 6.0, 1.7, 5, mat("cell_ru")); w.position = Vector3(sx * 1.25, 2.7, 0); g.add_child(w); wings.append(w)
			var ant := W.box(Vector3(0.04, 1.6, 0.04), mat("metal")); ant.position = Vector3(0, 6.2, -0.95); ant.rotation.x = -0.6; g.add_child(ant)
			g.set_meta("nose_y", 4.4); g.set_meta("nose_r", 1.27)
		"p6":
			# Gitterträger P6 mit den zwei riesigen Solarflügeln und einem weißen Kühler (Boden = oben an der Station)
			g.add_child(_cyl(0.6, 5.75, 6.0, mat("metal")))
			g.add_child(_truss(0.9, 1.0, 5.75))
			var beam := W.box(Vector3(2.6, 0.95, 1.1), mat("mli")); beam.position.y = 0.5; g.add_child(beam)
			var beam_d := W.box(Vector3(2.62, 0.12, 1.12), mat("mli2")); beam_d.position.y = 0.5; g.add_child(beam_d)
			var rad := W.box(Vector3(0.9, 0.05, 3.0), mat("mli")); rad.position = Vector3(0, 0.95, 2.05); g.add_child(rad)
			for sx in [-1.0, 1.0]:
				var can := W.box(Vector3(0.45, 0.75, 4.7), mat("gold")); can.position = Vector3(sx * 1.32, 0.5, 0); g.add_child(can)
				var w := _big_wing(sx, 17.0); w.position = Vector3(sx * 1.32, 0.5, 0); g.add_child(w); wings.append(w)
			g.set_meta("nose_y", 2.6); g.set_meta("nose_r", 1.25)
		"soyuz":
			# Sojus: Geräteteil mit kleinen Flügeln, glockenförmige Landekapsel, Orbitalteil mit Andocksonde
			g.add_child(_cyl(0.5, 0.0, 0.15, mat("dark"), 0.7))
			g.add_child(_cyl(0.81, 0.15, 1.45, mat("mli2")))
			g.add_child(_band(0.81, 0.9, 1.0, mat("soyuz")))
			g.add_child(_cyl(0.81, 1.45, 1.55, mat("dark"), 0.66))
			g.add_child(_cyl(0.66, 1.55, 2.8, mat("soyuz"), 0.42))
			var om := Toon.sphere(0.62, mat("soyuz"), 24); om.position.y = 3.45; om.scale.y = 1.15; g.add_child(om)
			g.add_child(_cyl(0.2, 4.1, 4.4, mat("metal")))
			for sx in [-1.0, 1.0]:
				var w := _wing(sx, 2.6, 0.75, 3, mat("cell_ru")); w.position = Vector3(sx * 0.8, 0.8, 0); g.add_child(w); wings.append(w)
			g.set_meta("nose_y", 2.0); g.set_meta("nose_r", 0.85)
	for w in wings:
		w.scale.x = 0.04 if folded else 1.0
	g.set_meta("wings", wings)
	return g

## Nutzlast oben auf der Rakete: Modul (zusammengeklappt) mit Spitze und Fallschirm, Unterkante bei y=0.
## Meta wie bei der Kapsel: "chute"; dazu "nose" (Verkleidung, fliegt im Orbit weg) und "module".
static func payload(key: String) -> Node3D:
	var g := Node3D.new()
	var m := module(key, true)
	m.rotation.y = PI / 2.0
	g.add_child(m)
	var l := _len(key)
	var ny: float = m.get_meta("nose_y")
	var nr: float = m.get_meta("nose_r")
	var top := l + 1.0
	var nose := W.cyl(0.1, nr, top - ny, mat("mli"), 28); nose.position.y = (ny + top) / 2.0
	g.add_child(nose)
	var chute := Parts.make_chute(); chute.position.y = l - 2.8; g.add_child(chute)
	g.set_meta("chute", chute)
	g.set_meta("nose", nose)
	g.set_meta("module", m)
	return g

## Station mit den ersten n Teilen. port_part (2..5): Anschluss für den nächsten Teil (Meta "port"/"port_basis"
## fürs Andocken, gelber Ring, solange dort noch nichts angedockt ist). fold_last: Flügel des letzten Teils noch zu.
## Meta "unfold": Flügel zum Aufklappen, "mods": die Modul-Knoten.
static func build(n: int, port_part := 0, fold_last := false) -> Node3D:
	var g := Node3D.new()
	var body := Node3D.new(); body.name = "Body"; g.add_child(body)
	var mods := []
	var unfold := []
	for k in range(1, n + 1):
		var key: String = KEYS[k - 1]
		var m := module(key, fold_last and k == n)
		m.transform = module_transform(k)
		body.add_child(m); mods.append(m)
		if fold_last and k == n:
			unfold = m.get_meta("wings")
	if port_part >= 2:
		var p := port_of(port_part)
		g.set_meta("port", p.pos)
		g.set_meta("port_basis", p.basis)
		if port_part > n:
			var ring := Toon.torus(0.62, 0.8, mat("ring"))
			ring.basis = p.basis * Basis(Vector3.RIGHT, PI / 2.0)
			ring.position = p.pos + p.basis * Vector3(0, 0, 0.12)
			body.add_child(ring)
	g.set_meta("wings", [])     # die alte ISS dreht ihre Flügel zur Sonne – diese hier nicht
	g.set_meta("unfold", unfold)
	g.set_meta("mods", mods)
	return g

## Flügel aufklappen: k von 0 (zu) bis 1 (offen)
static func set_unfold(wings: Array, k: float) -> void:
	var e := 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)
	for w in wings:
		if is_instance_valid(w):
			w.scale.x = lerpf(0.04, 1.0, e)
