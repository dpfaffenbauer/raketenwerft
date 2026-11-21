extends RefCounted
## 3D-Teile für den SpaceX-Modus: Gitterflossen, Landebeine, Kaltgasdüsen, Falcon-Lackierung,
## Drohnenschiff (wie „Of Course I Still Love You“) und Landezone (wie LZ-1).
## Alles per Code gebaut, mit nüchternen, „echten“ Materialien (Metall, Kohlefaser, Beton, Stahl).

const Parts := preload("res://scripts/parts.gd")

const FIN_Y := 17.35        # Höhe der Gitterflossen-Gelenke auf der ersten Stufe (5 Tanks: Oberkante 18,55)
const LEG_Y := 2.05         # Gelenk der Landebeine, gleich über dem Triebwerk
const LEG_L := 5.6          # Länge eines Landebeins
const LEG_OPEN := 113.0 * PI / 180.0   # so weit klappen die Beine aus (Fuß knapp unter der Düse)
const DECK_H := 2.2         # Deck des Drohnenschiffs über dem Wasser
const DECK_LEN := 34.0      # Länge (in Flugrichtung)
const DECK_W := 19.0        # Breite
const LZ_R := 30.0          # Radius der Landezone

static var _mats := {}
static var _tex := {}

## Nüchterne Materialien (kein Spielzeug-Glanz)
static func mat(name: String) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	match name:
		"titanium":   # Gitterflossen: dunkles, angelaufenes Titan
			m.albedo_color = Color(0.46, 0.46, 0.48); m.metallic = 0.8; m.roughness = 0.38
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"carbon":     # Landebeine: schwarze Kohlefaser
			m.albedo_color = Color(0.055, 0.055, 0.06); m.metallic = 0.1; m.roughness = 0.5
		"steel":
			m.albedo_color = Color(0.62, 0.64, 0.67); m.metallic = 0.9; m.roughness = 0.35
		"falcon":     # Falcon-Weiß, leicht matt
			m.albedo_color = Color(0.93, 0.93, 0.92); m.metallic = 0.0; m.roughness = 0.55
		"interstage": # schwarzer Zwischenring
			m.albedo_color = Color(0.07, 0.07, 0.075); m.metallic = 0.05; m.roughness = 0.6
		"soot":       # rußige Düse
			m.albedo_color = Color(0.12, 0.11, 0.1); m.metallic = 0.6; m.roughness = 0.6
		"hull":       # Schiffsrumpf: dunkles Grau mit etwas Blau
			m.albedo_color = Color(0.09, 0.1, 0.12); m.metallic = 0.3; m.roughness = 0.7
		"hull_red":   # Unterwasser-Anstrich
			m.albedo_color = Color(0.36, 0.08, 0.06); m.metallic = 0.1; m.roughness = 0.8
		"pod":        # Container und Antriebe auf dem Schiff
			m.albedo_color = Color(0.48, 0.5, 0.52); m.metallic = 0.4; m.roughness = 0.6
		"yellow":     # Warnfarbe
			m.albedo_color = Color(0.92, 0.7, 0.12); m.metallic = 0.1; m.roughness = 0.6
		"concrete":
			m.albedo_color = Color(0.62, 0.61, 0.58); m.roughness = 0.95
		"lamp":
			m.albedo_color = Color(1, 0.97, 0.9); m.emission_enabled = true; m.emission = Color(1.0, 0.95, 0.85); m.emission_energy_multiplier = 3.0
		"red_lamp":
			m.albedo_color = Color(1, 0.2, 0.15); m.emission_enabled = true; m.emission = Color(1.0, 0.15, 0.1); m.emission_energy_multiplier = 4.0
	_mats[name] = m
	return m

static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m
	return mi

static func box(size: Vector3, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new(); bm.size = size
	var mi := _mi(bm, m); mi.position = pos
	return mi

static func cyl(r_top: float, r_bot: float, h: float, m: Material, seg := 16) -> MeshInstance3D:
	var cm := CylinderMesh.new(); cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = h; cm.radial_segments = seg; cm.rings = 1
	return _mi(cm, m)

## Quader von p0 nach p1 (in der x/y-Ebene oder beliebig), Querschnitt w × d, in eine SurfaceTool-Fläche
static func _bar(st: SurfaceTool, p0: Vector3, p1: Vector3, w: float, d: float, side := Vector3(0, 0, 1)) -> void:
	var ax := (p1 - p0)
	var len := ax.length()
	if len < 0.001:
		return
	var a := ax / len
	var b := side.cross(a).normalized() * (w * 0.5)
	var c := a.cross(b).normalized() * (d * 0.5)
	var corners := []
	for e in [p0, p1]:
		corners.append_array([e - b - c, e + b - c, e + b + c, e - b + c])
	var mid := (p0 + p1) * 0.5
	var faces := [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
	for fc in faces:
		var v0: Vector3 = corners[fc[0]]
		var v1: Vector3 = corners[fc[1]]
		var v2: Vector3 = corners[fc[2]]
		var v3: Vector3 = corners[fc[3]]
		var n := (v1 - v0).cross(v2 - v0).normalized()
		if n.dot((v0 + v2) * 0.5 - mid) < 0.0:   # Normale zeigt nach außen
			n = -n
		for v in [v0, v1, v2, v0, v2, v3]:
			st.set_normal(n); st.add_vertex(v)

# =====================================================================
#  Gitterflosse: Rahmen mit schrägem Gitter (wie bei Falcon 9), Gelenk bei y = 0
# =====================================================================
static func _grid_fin_mesh() -> ArrayMesh:
	if _tex.has("fin_mesh"):
		return _tex.fin_mesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var W := 1.15     # Breite (entlang z)
	var L := 1.3      # Länge (entlang y)
	var D := 0.16     # Tiefe (entlang x)
	var x := 0.09     # Abstand vom Rumpf
	var t := 0.06
	var side := Vector3(1, 0, 0)
	# Rahmen
	_bar(st, Vector3(x, 0.15, -W / 2), Vector3(x, 0.15, W / 2), t, D, side)
	_bar(st, Vector3(x, L, -W / 2), Vector3(x, L, W / 2), t, D, side)
	_bar(st, Vector3(x, 0.15, -W / 2), Vector3(x, L, -W / 2), t, D, side)
	_bar(st, Vector3(x, 0.15, W / 2), Vector3(x, L, W / 2), t, D, side)
	# Halterung zum Gelenk
	_bar(st, Vector3(x, 0.0, -0.18), Vector3(x, 0.15, -0.18), 0.1, D * 0.8, side)
	_bar(st, Vector3(x, 0.0, 0.18), Vector3(x, 0.15, 0.18), 0.1, D * 0.8, side)
	# schräges Gitter: Linien unter ±45°, an den Rahmen gekappt
	var y0 := 0.15
	var gap := 0.2
	for dir in [1.0, -1.0]:
		var k := -2.0
		while k < 2.0:
			# Gerade z = dir * (y - y0) + k ; Schnitt mit dem Rechteck z∈[-W/2,W/2], y∈[y0,L]
			var pts := []
			for yy in [y0, L]:
				var zz: float = dir * (yy - y0) + k
				if zz >= -W / 2 - 0.001 and zz <= W / 2 + 0.001:
					pts.append(Vector3(x, yy, zz))
			for zz in [-W / 2, W / 2]:
				var yy: float = (zz - k) / dir + y0
				if yy > y0 + 0.001 and yy < L - 0.001:
					pts.append(Vector3(x, yy, zz))
			if pts.size() >= 2:
				_bar(st, pts[0], pts[1], 0.04, D * 0.9, side)
			k += gap
	st.index()
	var mesh := st.commit()
	_tex.fin_mesh = mesh
	return mesh

## Gitterflossen an die erste Stufe (Gelenke oben am Tank, eingeklappt nach oben). Gibt die Gelenke zurück.
static func add_grid_fins(stage: Node3D) -> Array:
	var pivots := []
	var mesh := _grid_fin_mesh()
	for k in 4:
		var a := (k + 0.5) / 4.0 * TAU
		var holder := Node3D.new(); holder.rotation.y = -a
		var base := box(Vector3(0.35, 0.5, 0.5), mat("titanium"), Vector3(Parts.RC + 0.06, FIN_Y + 0.05, 0))
		holder.add_child(base)
		var pivot := Node3D.new(); pivot.position = Vector3(Parts.RC + 0.05, FIN_Y, 0)
		var fin := _mi(mesh, mat("titanium"))
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		pivot.add_child(fin)
		holder.add_child(pivot)
		stage.add_child(holder)
		pivots.append(pivot)
	return pivots

## k = 0 eingeklappt … 1 ausgeklappt (Flosse steht waagrecht ab)
static func set_fins(pivots: Array, k: float) -> void:
	for p in pivots:
		if is_instance_valid(p):
			(p as Node3D).rotation.z = -PI / 2.0 * smoothstep(0.0, 1.0, k)

# =====================================================================
#  Landebeine: Kohlefaser-Beine mit Teleskopstrebe, eingeklappt am Rumpf
# =====================================================================
static func add_legs(stage: Node3D) -> Array:
	var legs := []
	for k in 4:
		var a := float(k) / 4.0 * TAU
		var holder := Node3D.new(); holder.rotation.y = -a
		var pivot := Node3D.new(); pivot.position = Vector3(Parts.RC + 0.16, LEG_Y, 0)
		# Bein: breit am Gelenk, schmal am Fuß
		var leg := cyl(0.13, 0.2, LEG_L, mat("carbon"), 6); leg.position.y = LEG_L / 2.0
		leg.scale = Vector3(1.0, 1.0, 1.6)
		pivot.add_child(leg)
		var band := cyl(0.15, 0.15, 0.25, mat("steel"), 8); band.position.y = LEG_L - 0.4; band.scale = Vector3(1.0, 1.0, 1.6); pivot.add_child(band)
		var foot_holder := Node3D.new(); foot_holder.position.y = LEG_L; pivot.add_child(foot_holder)
		var foot := cyl(0.42, 0.48, 0.14, mat("steel"), 16); foot_holder.add_child(foot)
		var hinge := cyl(0.12, 0.12, 0.5, mat("steel"), 8); hinge.rotation.x = PI / 2.0; pivot.add_child(hinge)
		holder.add_child(pivot)
		# Teleskopstrebe vom Rumpf zum Bein (Lage wird beim Ausklappen nachgeführt)
		var strut := cyl(0.06, 0.06, 1.0, mat("steel"), 6)
		holder.add_child(strut)
		stage.add_child(holder)
		legs.append({"pivot": pivot, "foot": foot_holder, "strut": strut})
	set_legs(legs, 0.0)
	return legs

static func set_legs(legs: Array, k: float) -> void:
	var ang := LEG_OPEN * smoothstep(0.0, 1.0, k)
	for l in legs:
		var pivot: Node3D = l.pivot
		if not is_instance_valid(pivot):
			continue
		pivot.rotation.z = -ang
		(l.foot as Node3D).rotation.z = ang * 0.5 if k < 0.99 else ang   # Fuß liegt am Ende flach
		var strut: MeshInstance3D = l.strut
		var anchor := Vector3(Parts.RC + 0.05, LEG_Y + 2.6, 0)
		var on_leg := pivot.position + Vector3(sin(ang), cos(ang), 0) * (LEG_L * 0.42)
		var d := on_leg - anchor
		strut.visible = d.length() > 0.4
		if strut.visible:
			var y := d.normalized()
			var x := y.cross(Vector3(0, 0, 1)).normalized()
			strut.transform = Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3(1.0, d.length(), 1.0)), anchor + d * 0.5)

# =====================================================================
#  Kaltgasdüsen oben an der Stufe (kurze weiße Stöße beim Drehen)
# =====================================================================
static func add_cold_gas(stage: Node3D, y: float) -> Array:
	var out := []
	for sx in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.amount = 40; p.lifetime = 0.7; p.local_coords = false; p.emitting = false
		var qm := QuadMesh.new(); qm.size = Vector2.ONE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.vertex_color_use_as_albedo = true
		var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0))
		var tx := GradientTexture2D.new(); tx.gradient = g; tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(0.5, 0.5); tx.fill_to = Vector2(1.0, 0.5); tx.width = 32; tx.height = 32
		m.albedo_texture = tx; m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		qm.material = m; p.mesh = qm
		p.direction = Vector3(sx, 0.15, 0); p.spread = 14.0
		p.initial_velocity_min = 9.0; p.initial_velocity_max = 15.0
		p.gravity = Vector3.ZERO; p.damping_min = 6.0; p.damping_max = 9.0
		p.scale_amount_min = 0.5; p.scale_amount_max = 0.9
		var cv := Curve.new(); cv.add_point(Vector2(0, 0.4)); cv.add_point(Vector2(1, 2.6)); cv.max_value = 3.0
		p.scale_amount_curve = cv
		var ramp := Gradient.new(); ramp.set_color(0, Color(1, 1, 1, 0.85)); ramp.set_color(1, Color(0.9, 0.93, 1.0, 0.0))
		p.color_ramp = ramp
		p.position = Vector3(sx * (Parts.RC + 0.1), y, 0)
		var nz := cyl(0.05, 0.09, 0.22, mat("steel"), 8); nz.rotation.z = -sx * PI / 2.0; nz.position = Vector3(sx * (Parts.RC + 0.05), y, 0)
		stage.add_child(nz)
		stage.add_child(p)
		out.append(p)
	return out

## Falcon-Lackierung: weiße Tanks, schwarzer Zwischenring, rußige Düse (nur für diese Mission)
static func paint_falcon(stage_nodes: Array) -> void:
	for sg in stage_nodes:
		if not is_instance_valid(sg):
			continue
		Parts.tint(sg, "Paint", mat("falcon"))
		Parts.tint(sg, "White", mat("falcon"))
		Parts.tint(sg, "Accent", mat("interstage"))
		for d in (sg as Node).find_children("Decoupler", "MeshInstance3D", true, false):
			Parts.tint(d, "Dark", mat("interstage"))

# =====================================================================
#  Texturen: Deck des Drohnenschiffs und Landezone (einmal gemalt, dann zwischengespeichert)
# =====================================================================
static func _deck_texture() -> ImageTexture:
	if _tex.has("deck"):
		return _tex.deck
	var w := 384
	var h := 216
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var n := FastNoiseLite.new(); n.seed = 7; n.frequency = 0.03
	var n2 := FastNoiseLite.new(); n2.seed = 11; n2.frequency = 0.2
	var cx := w * 0.5
	var cy := h * 0.5
	var ppm := w / DECK_LEN        # Pixel pro Meter
	var ring_r := 7.6 * ppm
	for y in h:
		for x in w:
			var g := 0.2 + n.get_noise_2d(x, y) * 0.035 + n2.get_noise_2d(x, y) * 0.015
			var col := Color(g, g, g * 1.03)
			# Brandspuren früherer Landungen um die Mitte
			var dx := (x - cx)
			var dy := (y - cy)
			var r := sqrt(dx * dx + dy * dy)
			col = col.darkened(clampf(0.35 - r / (ring_r * 2.2), 0.0, 0.35) * (0.7 + 0.3 * n2.get_noise_2d(x * 2, y * 2)))
			# weißer Kreis und großes X (wie das SpaceX-Ziel auf dem Schiff)
			var on_ring := absf(r - ring_r) < 0.45 * ppm
			var u := (dx + dy) / sqrt(2.0)
			var v := (dx - dy) / sqrt(2.0)
			var on_x := r < ring_r * 0.82 and (absf(u) < 0.55 * ppm or absf(v) < 0.55 * ppm)
			if on_ring or on_x:
				col = Color(0.86, 0.86, 0.84).darkened(0.1 * (n2.get_noise_2d(x, y) * 0.5 + 0.5))
			# gelb-schwarze Warnstreifen am Rand
			if x < 6 or x >= w - 6 or y < 6 or y >= h - 6:
				col = Color(0.9, 0.68, 0.1) if int((x + y) / 8) % 2 == 0 else Color(0.08, 0.08, 0.08)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex.deck = t
	return t

static func _lz_texture() -> ImageTexture:
	if _tex.has("lz"):
		return _tex.lz
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new(); n.seed = 3; n.frequency = 0.05
	var n2 := FastNoiseLite.new(); n2.seed = 5; n2.frequency = 0.3
	var c := s * 0.5
	var ppm := s / (LZ_R * 2.0)
	for y in s:
		for x in s:
			var dx := x - c
			var dy := y - c
			var r := sqrt(dx * dx + dy * dy)
			var g := 0.66 + n.get_noise_2d(x, y) * 0.05 + n2.get_noise_2d(x, y) * 0.025
			var col := Color(g, g * 0.99, g * 0.96)
			# Fugen im Beton
			if fposmod(float(x), 6.0 * ppm) < 0.8 or fposmod(float(y), 6.0 * ppm) < 0.8:
				col = col.darkened(0.12)
			# Ruß in der Mitte
			col = col.darkened(clampf(0.4 - r / (13.0 * ppm), 0.0, 0.4))
			# großer Kreis und X
			var u := (dx + dy) / sqrt(2.0)
			var v := (dx - dy) / sqrt(2.0)
			if absf(r - 22.0 * ppm) < 0.9 * ppm or (r < 16.0 * ppm and (absf(u) < 1.2 * ppm or absf(v) < 1.2 * ppm)):
				col = Color(0.95, 0.95, 0.93)
			if absf(r - 27.5 * ppm) < 0.5 * ppm:
				col = Color(0.92, 0.7, 0.15)
			col.a = 1.0 if r < LZ_R * ppm - 0.5 else 0.0   # rund ausgeschnitten
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex.lz = t
	return t

# =====================================================================
#  Drohnenschiff: Lastkahn mit Landedeck, vier Antrieben an den Ecken, Schutzwänden und Namen
#  Lokale Achsen: x = Länge (in Flugrichtung), y = oben, z = Breite. Deck bei y = DECK_H.
# =====================================================================
static func build_droneship() -> Node3D:
	var g := Node3D.new(); g.name = "SxShip"
	var body := Node3D.new(); body.name = "Body"; g.add_child(body)   # schaukelt mit den Wellen
	var hull := box(Vector3(DECK_LEN, 3.4, DECK_W), mat("hull"), Vector3(0, DECK_H - 1.7, 0)); body.add_child(hull)
	var keel := box(Vector3(DECK_LEN - 0.4, 1.6, DECK_W - 0.4), mat("hull_red"), Vector3(0, -1.5, 0)); body.add_child(keel)
	# Deck mit Ziel
	var pm := PlaneMesh.new(); pm.size = Vector2(DECK_LEN - 0.3, DECK_W - 0.3)
	var dm := StandardMaterial3D.new(); dm.albedo_texture = _deck_texture(); dm.roughness = 0.88; dm.metallic = 0.15
	var deck := _mi(pm, dm); deck.position.y = DECK_H + 0.02; body.add_child(deck)
	# vier Antriebe (Azimut-Strahlruder) an den Ecken, Container an der Rückseite
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var pod := box(Vector3(2.6, 2.2, 2.6), mat("pod"), Vector3(sx * (DECK_LEN / 2.0 - 1.6), DECK_H + 1.1, sz * (DECK_W / 2.0 - 1.6)))
			body.add_child(pod)
			var top := box(Vector3(2.62, 0.25, 2.62), mat("yellow"), Vector3(sx * (DECK_LEN / 2.0 - 1.6), DECK_H + 2.3, sz * (DECK_W / 2.0 - 1.6)))
			body.add_child(top)
	for sz in [-1, 1]:
		var wall := box(Vector3(9.0, 3.2, 0.9), mat("pod"), Vector3(0, DECK_H + 1.6, sz * (DECK_W / 2.0 - 0.6)))
		body.add_child(wall)
		# Geländer an den Längsseiten
		for sx in [-1, 1]:
			var rail := box(Vector3(9.5, 0.08, 0.08), mat("steel"), Vector3(sx * 10.6, DECK_H + 1.0, sz * (DECK_W / 2.0 - 0.15)))
			body.add_child(rail)
			for k in 5:
				var post := box(Vector3(0.07, 1.0, 0.07), mat("steel"), Vector3(sx * 10.6 + (k - 2) * 2.3, DECK_H + 0.5, sz * (DECK_W / 2.0 - 0.15)))
				body.add_child(post)
		# Name auf beiden Seiten des Rumpfs
		var lbl := Label3D.new(); lbl.text = "OF COURSE I STILL LOVE YOU"; lbl.font_size = 96; lbl.pixel_size = 0.009
		lbl.modulate = Color(0.92, 0.92, 0.9); lbl.outline_size = 0; lbl.shaded = true; lbl.double_sided = false
		lbl.position = Vector3(0, DECK_H - 0.9, sz * (DECK_W / 2.0 + 0.02))
		lbl.rotation.y = 0.0 if sz > 0 else PI
		body.add_child(lbl)
	# Mast mit Antennen und Warnlicht
	var mast := cyl(0.1, 0.14, 6.0, mat("steel"), 8); mast.position = Vector3(-DECK_LEN / 2.0 + 1.6, DECK_H + 5.3, -DECK_W / 2.0 + 1.6); body.add_child(mast)
	var lamp := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.44; lamp.mesh = sm; lamp.material_override = mat("red_lamp")
	lamp.position = mast.position + Vector3(0, 3.1, 0); body.add_child(lamp)
	g.visible = false
	return g

# =====================================================================
#  Landezone: runde Betonfläche mit großem X, Lampen rundherum
#  Lokale Achsen: y = oben, Oberfläche bei y = 0
# =====================================================================
static func build_lz() -> Node3D:
	var g := Node3D.new(); g.name = "SxLZ"
	var slab := cyl(LZ_R, LZ_R + 0.6, 1.4, mat("concrete"), 64); slab.position.y = -0.65; g.add_child(slab)
	var pm := PlaneMesh.new(); pm.size = Vector2(LZ_R * 2.0, LZ_R * 2.0)
	var dm := StandardMaterial3D.new(); dm.albedo_texture = _lz_texture(); dm.roughness = 0.95
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; dm.alpha_scissor_threshold = 0.5
	var top := _mi(pm, dm); top.position.y = 0.06; g.add_child(top)
	# Lampenmasten rundherum
	for k in 8:
		var a := float(k) / 8.0 * TAU + 0.2
		var p := Vector3(cos(a), 0, sin(a)) * (LZ_R + 6.0)
		var pole := cyl(0.12, 0.18, 9.0, mat("steel"), 8); pole.position = p + Vector3(0, 4.5, 0); g.add_child(pole)
		var head := box(Vector3(0.9, 0.35, 0.5), mat("lamp"), p + Vector3(0, 9.0, 0)); g.add_child(head)
	# Zufahrt
	var road := box(Vector3(5.0, 0.12, 40.0), mat("concrete"), Vector3(0, 0.02, LZ_R + 20.0)); g.add_child(road)
	g.visible = false
	return g
