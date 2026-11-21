extends RefCounted
## Startplatz und Landschaft im realistischen Look:
## Betonfläche mit Flammengraben und Rußspuren, Starttisch, Stahlgitter-Turm mit Zugangsarm, Wasserturm,
## Treibstofftanks, Blitzschutz-Masten, Flutlicht, Straßen; drumherum Bäume, Büsche, Gebäude und Haufenwolken.
## Gleiche Teile werden als MultiMesh gesammelt: hunderte Gitterstäbe = ein einziger Zeichenaufruf (wichtig fürs iPad).
## Lokale Koordinaten: y nach oben, Rakete steht im Ursprung, Unterkante der Düsen bei y=0.

const W := preload("res://scripts/world.gd")
const Gfx := preload("res://scripts/gfx.gd")
const Fx := preload("res://scripts/fx.gd")
const P := preload("res://scripts/phys.gd")

## Sammelt gleiche Teile (Mesh + Material) und baut daraus MultiMeshes
class Batch:
	var groups := {}
	static var _box: BoxMesh
	static var _cyl: CylinderMesh
	static var _cyl8: CylinderMesh
	static var _sph: SphereMesh

	func add(mesh: Mesh, mat: Material, xf: Transform3D) -> void:
		var key := "%d_%d" % [mesh.get_instance_id(), mat.get_instance_id()]
		if not groups.has(key):
			groups[key] = {"mesh": mesh, "mat": mat, "xf": []}
		groups[key].xf.append(xf)

	## Quader mit Mitte pos, Größe size, gedreht um basis
	func box(pos: Vector3, size: Vector3, mat: Material, basis := Basis()) -> void:
		if _box == null:
			_box = BoxMesh.new()
		add(_box, mat, Transform3D(basis * Basis.from_scale(size), pos))

	## Zylinder (Achse y) mit Mitte pos
	func cyl(pos: Vector3, r: float, h: float, mat: Material, basis := Basis(), coarse := false) -> void:
		if _cyl == null:
			_cyl = CylinderMesh.new(); _cyl.top_radius = 0.5; _cyl.bottom_radius = 0.5; _cyl.height = 1.0; _cyl.radial_segments = 24; _cyl.rings = 1
			_cyl8 = CylinderMesh.new(); _cyl8.top_radius = 0.5; _cyl8.bottom_radius = 0.5; _cyl8.height = 1.0; _cyl8.radial_segments = 8; _cyl8.rings = 1
		add(_cyl8 if coarse else _cyl, mat, Transform3D(basis * Basis.from_scale(Vector3(r * 2.0, h, r * 2.0)), pos))

	func sphere(pos: Vector3, r: float, mat: Material) -> void:
		if _sph == null:
			_sph = SphereMesh.new(); _sph.radius = 0.5; _sph.height = 1.0; _sph.radial_segments = 32; _sph.rings = 16
		add(_sph, mat, Transform3D(Basis.from_scale(Vector3.ONE * r * 2.0), pos))

	## Stab von a nach b (quadratischer Querschnitt t)
	func bar(a: Vector3, b: Vector3, t: float, mat: Material) -> void:
		var d := b - a
		var l := d.length()
		var y := d / l
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		box((a + b) * 0.5, Vector3(t, l, t), mat, Basis(x, y, z))

	## Rohr von a nach b
	func pipe(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
		var d := b - a
		var l := d.length()
		var y := d / l
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		cyl((a + b) * 0.5, r, l, mat, Basis(x, y, x.cross(y)), true)

	func build(parent: Node3D, shadow := true) -> Array:
		var out := []
		for k in groups:
			var g: Dictionary = groups[k]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = g.mesh
			mm.instance_count = g.xf.size()
			for i in g.xf.size():
				mm.set_instance_transform(i, g.xf[i])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = g.mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			out.append(mi)
		groups = {}
		return out

static var _m := {}
static func mats() -> Dictionary:
	if not _m.is_empty():
		return _m
	var ct := Gfx.concrete_textures()
	var conc := StandardMaterial3D.new()
	conc.albedo_texture = ct[0]; conc.normal_enabled = true; conc.normal_texture = ct[1]; conc.normal_scale = 0.6
	conc.albedo_color = Color(0.82, 0.81, 0.79); conc.roughness = 0.92
	conc.uv1_triplanar = true; conc.uv1_scale = Vector3(0.04, 0.04, 0.04)
	_m.concrete = conc
	var conc2: StandardMaterial3D = conc.duplicate(); conc2.albedo_color = Color(0.62, 0.61, 0.59); _m.concrete_dark = conc2
	_m.steel = W.mat(Color(0.36, 0.37, 0.38), 0.55, 0.75)
	_m.steel_dark = W.mat(Color(0.18, 0.19, 0.2), 0.6, 0.7)
	_m.grating = W.mat(Color(0.25, 0.26, 0.27), 0.7, 0.6)
	_m.paint_white = W.mat(Color(0.80, 0.81, 0.80), 0.6, 0.05)
	_m.paint_grey = W.mat(Color(0.55, 0.56, 0.56), 0.6, 0.1)
	_m.orange = W.mat(Color(0.75, 0.32, 0.08), 0.6, 0.1)
	_m.trench = W.mat(Color(0.05, 0.05, 0.05), 0.95, 0.0)
	_m.asphalt = W.mat(Color(0.13, 0.13, 0.135), 0.9, 0.0)
	_m.gravel = W.mat(Color(0.45, 0.43, 0.40), 0.95, 0.0)
	_m.glass = W.mat(Color(0.08, 0.1, 0.12), 0.1, 0.6)
	_m.lamp = W.mat(Color(0.9, 0.9, 0.85), 0.4, 0.0, Color(5.0, 4.6, 3.8))
	_m.red_lamp = W.mat(Color(0.8, 0.1, 0.1), 0.4, 0.0, Color(4.0, 0.25, 0.2))
	_m.building = W.mat(Color(0.70, 0.70, 0.68), 0.85, 0.0)
	_m.building2 = W.mat(Color(0.55, 0.56, 0.57), 0.8, 0.2)
	_m.roof = W.mat(Color(0.32, 0.33, 0.34), 0.8, 0.3)
	return _m

## Ruß-Textur für die Abklebung (Decal): dunkel, wolkig, zum Rand hin weich
static func _soot_texture() -> Texture2D:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new(); n.seed = 7; n.frequency = 0.04; n.fractal_octaves = 4
	for y in s:
		for x in s:
			var d := Vector2(x - s / 2.0, y - s / 2.0).length() / (s / 2.0)
			var a := clampf((1.0 - d) * 1.4 + n.get_noise_2d(x, y) * 0.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.05, 0.045, 0.04, a * 0.85))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func build() -> Node3D:
	var m := mats()
	var pad := Node3D.new()
	var b := Batch.new()
	var lights: Array[SpotLight3D] = []
	# --- Betonfläche (achteckig) und Flammengraben nach +x ---
	var apron := W.cyl(120.0, 122.0, 2.0, m.concrete, 8); apron.position.y = -0.97; apron.rotation.y = PI / 8.0
	pad.add_child(apron)
	var base := W.box(Vector3(52, 16, 52), m.concrete_dark); base.position.y = -8.0 + 0.01; pad.add_child(base)
	# Graben: dunkler Schlitz unter der Rakete, mit Betonkanten, nach Osten offen
	b.box(Vector3(22.0, 0.04, 0.0), Vector3(52.0, 0.06, 9.0), m.trench)
	for sz in [-1.0, 1.0]:
		b.box(Vector3(22.0, 0.35, sz * 5.1), Vector3(52.0, 0.7, 1.2), m.concrete_dark)
	# Starttisch: Stahlrahmen über dem Graben, vier Haltepratzen
	for sz in [-1.0, 1.0]:
		b.box(Vector3(0, -0.25, sz * 3.6), Vector3(9.0, 0.9, 1.0), m.steel_dark)
		b.box(Vector3(sz * 3.6, -0.25, 0), Vector3(1.0, 0.9, 6.2), m.steel_dark)
	for k in 4:
		var a := (k + 0.5) / 4.0 * TAU
		var pp := Vector3(cos(a), 0, sin(a)) * 2.55
		b.box(pp + Vector3(0, 0.55, 0), Vector3(0.45, 1.5, 0.45), m.steel, Basis(Vector3.UP, -a))
		b.box(pp * 0.9 + Vector3(0, 1.3, 0), Vector3(0.9, 0.25, 0.3), m.steel, Basis(Vector3.UP, -a))
	# zwei Versorgungsmasten am Fuß der Rakete
	for sz in [-1.0, 1.0]:
		var mp := Vector3(-3.5, 0, sz * 3.5)
		b.box(mp + Vector3(0, 2.5, 0), Vector3(0.9, 5.0, 0.9), m.paint_grey)
		b.box(mp + Vector3(1.2, 4.6, -sz * 0.5), Vector3(2.4, 0.35, 0.35), m.steel_dark)
	# Ruß am Graben und unter der Rakete
	var soot := _soot_texture()
	for d in [[Vector3(0, 0, 0), Vector3(26, 6, 26)], [Vector3(46, 0, 0), Vector3(40, 6, 30)]]:
		var dc := Decal.new(); dc.texture_albedo = soot; dc.size = d[1]; dc.position = d[0]
		dc.upper_fade = 0.3; dc.lower_fade = 0.3; dc.cull_mask = 1
		pad.add_child(dc)
	# --- Startturm: Stahlgitter 8×8 m, 62 m hoch, bei x=-15 ---
	var tx := -15.0
	var hw := 4.0
	var th := 62.0
	var bay := 3.1
	var corners := [Vector2(-hw, -hw), Vector2(hw, -hw), Vector2(hw, hw), Vector2(-hw, hw)]
	for c in corners:
		b.box(Vector3(tx + c.x, th / 2.0, c.y), Vector3(0.6, th, 0.6), m.steel)
	var nb := int(th / bay)
	for i in nb:
		var y0 := i * bay
		var y1 := y0 + bay
		for k in 4:
			var c0: Vector2 = corners[k]
			var c1: Vector2 = corners[(k + 1) % 4]
			var a0 := Vector3(tx + c0.x, y0, c0.y)
			var a1 := Vector3(tx + c1.x, y0, c1.y)
			var b0 := Vector3(tx + c0.x, y1, c0.y)
			var b1 := Vector3(tx + c1.x, y1, c1.y)
			b.bar(b0, b1, 0.32, m.steel)
			b.bar(a0, b1, 0.18, m.steel)
			b.bar(a1, b0, 0.18, m.steel)
		if i % 2 == 1:   # Arbeitsbühne (Gitterrost) jedes zweite Feld
			b.box(Vector3(tx, y1 + 0.1, 0), Vector3(hw * 2.0 + 1.4, 0.15, hw * 2.0 + 1.4), m.grating)
			b.box(Vector3(tx, y1 + 0.65, hw + 0.7), Vector3(hw * 2.0 + 1.4, 0.06, 0.06), m.steel)
			b.box(Vector3(tx, y1 + 0.65, -hw - 0.7), Vector3(hw * 2.0 + 1.4, 0.06, 0.06), m.steel)
	# Aufzugschacht und Treppenhaus
	b.box(Vector3(tx - 1.6, th / 2.0, 1.6), Vector3(2.2, th, 2.2), m.paint_grey)
	# Dach mit Blitzableiter und Kran
	b.box(Vector3(tx, th + 0.3, 0), Vector3(hw * 2.0 + 1.0, 0.6, hw * 2.0 + 1.0), m.steel_dark)
	b.bar(Vector3(tx, th, 0), Vector3(tx, th + 22.0, 0), 0.35, m.steel)
	b.box(Vector3(tx + 5.0, th + 3.0, -2.0), Vector3(16.0, 0.8, 0.8), m.orange)
	b.box(Vector3(tx - 1.5, th + 1.5, -2.0), Vector3(1.2, 3.0, 1.2), m.orange)
	# feste Versorgungsarme
	for yy in [9.3, 18.6]:
		b.box(Vector3(tx + hw + 3.2, yy, 0), Vector3(6.4, 0.7, 1.4), m.steel_dark)
		b.pipe(Vector3(tx + hw, yy - 0.6, 0.5), Vector3(-1.4, yy - 0.6, 0.5), 0.18, m.paint_white)
	# Rotes Warnlicht ganz oben
	b.sphere(Vector3(tx, th + 22.3, 0), 0.5, m.red_lamp)
	# Zugangsarm (dreht beim Start weg; flight.gd: pad_arm.rotation.y)
	var arm := Node3D.new(); arm.position = Vector3(tx + hw + 0.5, 30.0, 0); pad.add_child(arm)
	var tunnel := W.box(Vector3(7.5, 2.4, 1.8), m.steel_dark); tunnel.position.x = 3.75; arm.add_child(tunnel)
	var room := W.box(Vector3(2.0, 2.8, 2.4), m.paint_white); room.position.x = 8.0; arm.add_child(room)
	for side in [-1.0, 1.0]:
		var rail := W.box(Vector3(7.5, 0.12, 0.12), m.steel); rail.position = Vector3(3.75, 1.4, side * 0.95); arm.add_child(rail)
	# --- Blitzschutz-Masten mit Seilen ---
	var masts := [Vector3(34, 0, 32), Vector3(-38, 0, 30), Vector3(32, 0, -34), Vector3(-34, 0, -32)]
	for mp in masts:
		b.cyl(mp + Vector3(0, 40, 0), 0.5, 80.0, m.paint_white, Basis(), true)
		b.cyl(mp + Vector3(0, 81, 0), 0.25, 2.0, m.steel, Basis(), true)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 4:
		var p0: Vector3 = masts[i] + Vector3(0, 80, 0)
		var p1: Vector3 = masts[(i + 1) % 4] + Vector3(0, 80, 0)
		for s in 12:
			var t0 := float(s) / 12.0
			var t1 := float(s + 1) / 12.0
			im.surface_add_vertex(p0.lerp(p1, t0) - Vector3(0, sin(t0 * PI) * 6.0, 0))
			im.surface_add_vertex(p0.lerp(p1, t1) - Vector3(0, sin(t1 * PI) * 6.0, 0))
	im.surface_end()
	var wires := MeshInstance3D.new(); wires.mesh = im; wires.material_override = W.mat(Color(0.2, 0.2, 0.2), 0.6, 0.5)
	wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(wires)
	# --- Wasserturm (Kugel auf Säule) für die Schall-Dämpfung ---
	var wt := Vector3(-70, 0, -50)
	b.cyl(wt + Vector3(0, 24, 0), 1.8, 48.0, m.paint_white)
	b.sphere(wt + Vector3(0, 52, 0), 9.0, m.paint_white)
	b.pipe(wt + Vector3(0, 0.6, 0), Vector3(-6, 0.6, -6), 0.7, m.paint_grey)
	# --- Treibstoff: kugelförmiger Sauerstofftank, liegende Kerosintanks, Rohrleitungen ---
	var lox := Vector3(78, 0, -36)
	b.cyl(lox + Vector3(0, 3, 0), 6.0, 6.0, m.paint_grey)
	b.sphere(lox + Vector3(0, 10, 0), 9.0, m.paint_white)
	for k in 2:
		var rp := Vector3(74 + k * 8, 3.2, 40)
		b.cyl(rp, 2.6, 22.0, m.paint_white, Basis(Vector3.RIGHT, PI / 2.0))
		for zz in [-7.0, 7.0]:
			b.box(rp + Vector3(0, -2.0, zz), Vector3(3.0, 2.4, 0.8), m.concrete_dark)
	for pz in [-1.2, 1.2]:
		b.pipe(Vector3(70, 0.7, -36 + pz), Vector3(-10, 0.7, -20 + pz), 0.35, m.paint_grey)
		b.pipe(Vector3(-10, 0.7, -20 + pz), Vector3(-10, 0.7, 0 + pz), 0.35, m.paint_grey)
	b.pipe(Vector3(74, 0.7, 30), Vector3(-12, 0.7, 12), 0.35, m.paint_white)
	# --- Flutlicht-Masten (Licht nur in höheren Qualitätsstufen) ---
	for xz in [[58, 44], [-55, 48], [48, -60]]:
		var lp := Vector3(xz[0], 0, xz[1])
		b.box(lp + Vector3(0, 15, 0), Vector3(0.8, 30, 0.8), m.steel)
		b.box(lp + Vector3(0, 30.5, 0), Vector3(6.0, 2.4, 0.6), m.steel_dark)
		for k in 4:
			b.box(lp + Vector3(-2.2 + k * 1.45, 30.5, -0.35), Vector3(1.1, 1.8, 0.2), m.lamp, Basis(Vector3.UP, atan2(-xz[0], -xz[1])))
		var sp := SpotLight3D.new(); sp.light_energy = 3.0; sp.spot_range = 180.0; sp.spot_angle = 14.0; sp.light_color = Color(1.0, 0.95, 0.85)
		sp.shadow_enabled = false
		pad.add_child(sp); sp.position = lp + Vector3(0, 30.0, 0)
		sp.set_meta("local_target", Vector3(0, 14, 0))
		lights.append(sp)
	# --- Straßen und Kiesweg (Crawlerway) ---
	b.box(Vector3(0, 0.06, -260), Vector3(30, 0.12, 280), m.gravel)
	b.box(Vector3(-11, 0.08, -260), Vector3(4, 0.12, 280), m.asphalt)
	b.box(Vector3(11, 0.08, -260), Vector3(4, 0.12, 280), m.asphalt)
	b.box(Vector3(180, 0.06, 20), Vector3(240, 0.1, 8), m.asphalt)
	# Kontrollbunker und kleine Gebäude
	b.box(Vector3(80, 2.5, 80), Vector3(18, 5, 12), m.concrete_dark)
	b.box(Vector3(-80, 3.0, 70), Vector3(14, 6, 10), m.building)
	b.box(Vector3(-80, 6.2, 70), Vector3(14.4, 0.4, 10.4), m.roof)
	b.box(Vector3(95, 4.0, -80), Vector3(10, 8, 16), m.building2)
	b.build(pad)
	pad.set_meta("arm", arm)
	pad.set_meta("lights", lights)
	return pad

## Landschaft um den Startplatz
static func scenery() -> Node3D:
	var scen := Node3D.new()
	var rng := RandomNumberGenerator.new(); rng.seed = 42
	var place := func(e: float, n: float, h: float) -> Transform3D:
		var dir := (Vector3(0, P.R, 0) + Vector3(1, 0, 0) * e + Vector3(0, 0, 1) * n).normalized()
		var up := dir
		var fw := Vector3(0, 0, 1).slide(up).normalized()
		return Transform3D(Basis(fw.cross(up), up, fw).orthonormalized(), dir * (P.R + h))
	# Bäume und Büsche: pro Modell ein MultiMesh
	var kinds := {"pine": [], "tree": [], "bush": [], "house": []}
	var tries := 0
	var count := 0
	while count < 700 and tries < 8000:
		tries += 1
		var dist := rng.randf_range(160.0, 2600.0)
		var ang := rng.randf() * TAU
		var e := cos(ang) * dist
		var n := sin(ang) * dist
		var tr: Transform3D = place.call(e, n, -0.3)
		var d := tr.origin.normalized()
		if P.land_field(d.x, d.y, d.z) < 0.03:
			continue
		if absf(e) < 150.0 and absf(n) < 150.0:
			continue
		if absf(e) < 22.0 and n < 0.0:   # Kiesweg frei lassen
			continue
		# in Gruppen wachsen lassen: Wäldchen
		var r := rng.randf()
		var kind := "bush" if r < 0.45 else ("pine" if r < 0.75 else ("tree" if r < 0.97 else "house"))
		var s := rng.randf_range(2.0, 3.4) if kind != "bush" else rng.randf_range(1.4, 2.6)
		if kind == "house":
			s = rng.randf_range(2.5, 3.2)
		kinds[kind].append(tr * Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.2), s)), Vector3.ZERO))
		count += 1
	for k in kinds:
		var src: Node3D = load("res://models/%s.glb" % k).instantiate() if ResourceLoader.exists("res://models/%s.glb" % k) else null
		if src == null:
			continue
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = (mi as MeshInstance3D).mesh
			var xs: Array = kinds[k]
			mm.instance_count = xs.size()
			var local: Transform3D = (mi as MeshInstance3D).transform
			for i in xs.size():
				mm.set_instance_transform(i, xs[i] * local)
			var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
			mmi.set_meta("full", xs.size()); mmi.set_meta("q", "scenery")
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k != "bush" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scen.add_child(mmi)
		src.free()
	# Haufenwolken in der unteren Luft, auch entlang der Flugbahn nach Osten (beleuchtete Kärtchen)
	var cl := MultiMesh.new()
	cl.transform_format = MultiMesh.TRANSFORM_3D
	cl.use_custom_data = true
	var qm := QuadMesh.new(); qm.size = Vector2.ONE
	cl.mesh = qm
	var xfs := []
	var cds := []
	for k in 26:
		var e := rng.randf_range(-3500.0, 6000.0)
		var n := rng.randf_range(-3500.0, 3500.0)
		if absf(e) < 350.0 and absf(n) < 350.0:
			continue
		var base_h := rng.randf_range(700.0, 1600.0)
		var big := rng.randf_range(200.0, 420.0)
		var tr: Transform3D = place.call(-e, n, base_h)
		# eine Wolke aus mehreren Kärtchen: breiter Sockel, oben Quellköpfe
		var parts := rng.randi_range(4, 7)
		for j in parts:
			var off := Vector3(rng.randf_range(-0.7, 0.7) * big, (0.1 + 0.4 * float(j) / parts) * big * rng.randf_range(0.6, 1.1), rng.randf_range(-0.7, 0.7) * big)
			var sz := big * rng.randf_range(0.75, 1.15) * (1.0 - 0.35 * float(j) / parts)
			xfs.append(Transform3D(tr.basis.scaled(Vector3.ONE * sz), tr * off))
			cds.append(Color(rng.randf() * TAU, 0.5, rng.randf(), 0.0))
	cl.instance_count = xfs.size()
	for i in xfs.size():
		cl.set_instance_transform(i, xfs[i])
		cl.set_instance_custom_data(i, cds[i])
	var cm := Fx.smoke_material()
	cm.set_shader_parameter("density", 1.0)
	var cmi := MultiMeshInstance3D.new(); cmi.multimesh = cl
	var cmat: ShaderMaterial = cm
	cmi.material_override = _cloud_card_material(cmat)
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cmi.set_meta("full", xfs.size()); cmi.set_meta("q", "clouds")
	scen.add_child(cmi)
	return scen

## Haufenwolken: gleicher Rauch-Shader, aber weiß und mit fester Deckkraft (MultiMesh hat keine Partikel-Farbe)
static func _cloud_card_material(m: ShaderMaterial) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = Fx.SMOKE.replace("vec3 base = COLOR.rgb;", "vec3 base = vec3(1.9);").replace("clamp(t.a * COLOR.a * density, 0.0, 1.0)", "clamp(t.a * 0.7 * density, 0.0, 1.0)")
	m.shader = sh
	return m
