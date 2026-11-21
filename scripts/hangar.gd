extends RefCounted
## Die Werft als echte Montagehalle (wie das Vehicle Assembly Building): Betonboden mit Sicherheitsmarkierungen,
## hohe Wände aus Trapezblech mit Stahlstützen, Fachwerk unter dem Dach, Hallenstrahler, Brückenkran,
## Arbeitsbühnen links und rechts und eine Drehscheibe („Plate“), auf der die Rakete steht.
## Gleiche Teile als MultiMesh (pad.gd Batch) – wenige Zeichenaufrufe.

const W := preload("res://scripts/world.gd")
const Pad := preload("res://scripts/pad.gd")
const Gfx := preload("res://scripts/gfx.gd")

static func _floor_texture() -> Array:
	# polierter Hallenboden: Betonplatten mit Fugen, leichte Reifenspuren und Flecken
	var s := 512
	var alb := Image.create(s, s, false, Image.FORMAT_RGB8)
	var n := FastNoiseLite.new(); n.seed = 3; n.frequency = 0.008; n.fractal_octaves = 5
	var n2 := FastNoiseLite.new(); n2.seed = 4; n2.frequency = 0.09; n2.fractal_octaves = 2
	for y in s:
		for x in s:
			var joint := (x % 256 < 2) or (y % 256 < 2)
			var c := 0.50 + n.get_noise_2d(x, y) * 0.07 + n2.get_noise_2d(x, y) * 0.025
			if joint:
				c *= 0.55
			alb.set_pixel(x, y, Color(c, c * 0.99, c * 0.97))
	alb.generate_mipmaps()
	return [ImageTexture.create_from_image(alb)]

static func _wall_material() -> StandardMaterial3D:
	# Trapezblech: senkrechte Rippen (Normalen-Textur aus gfx.gd), hellgrau
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.56, 0.58, 0.6); m.roughness = 0.55; m.metallic = 0.55
	m.normal_enabled = true; m.normal_texture = Gfx.metal_textures()[0]; m.normal_scale = 1.2
	m.uv1_triplanar = true; m.uv1_scale = Vector3(0.06, 0.06, 0.06)
	return m

static func build() -> Node3D:
	var h := Node3D.new()
	var m := Pad.mats()
	var b := Pad.Batch.new()
	var ft := _floor_texture()
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_texture = ft[0]; floor_m.roughness = 0.35; floor_m.metallic = 0.0; floor_m.metallic_specular = 0.6
	floor_m.uv1_triplanar = true; floor_m.uv1_scale = Vector3(0.05, 0.05, 0.05)
	var wall := _wall_material()
	var yellow := W.mat(Color(0.85, 0.62, 0.05), 0.6, 0.0)
	var black := W.mat(Color(0.05, 0.05, 0.05), 0.7, 0.0)
	var blue := W.mat(Color(0.10, 0.20, 0.38), 0.6, 0.2)
	var steel: Material = m.steel
	var steel_dark: Material = m.steel_dark
	var deck := W.mat(Color(0.62, 0.63, 0.64), 0.7, 0.3)   # Arbeitsbühnen hellgrau gestrichen
	var light_m := W.mat(Color(0.95, 0.95, 0.9), 0.4, 0.0, Color(6.0, 5.8, 5.2))
	var W2 := 46.0     # halbe Hallenbreite
	var D0 := -42.0    # Rückwand
	var D1 := 90.0     # vorne (hinter der Kamera)
	var H := 82.0      # Hallenhöhe
	# Boden
	var fl := W.box(Vector3(W2 * 2.0, 0.4, D1 - D0), floor_m); fl.position = Vector3(0, -0.2, (D0 + D1) / 2.0); h.add_child(fl)
	# Sicherheitsmarkierungen: gelbe Linien um den Arbeitsbereich, schwarz-gelbe Schraffur an der Drehscheibe
	for x in [-16.0, 16.0]:
		b.box(Vector3(x, 0.02, 0), Vector3(0.35, 0.04, 44.0), yellow)
	for z in [-22.0, 22.0]:
		b.box(Vector3(0, 0.02, z), Vector3(32.35, 0.04, 0.35), yellow)
	for k in 28:
		var a := float(k) / 28.0 * TAU
		var c := yellow if k % 2 == 0 else black
		b.box(Vector3(cos(a), 0, sin(a)) * 10.2 + Vector3(0, 0.02, 0), Vector3(2.2, 0.04, 0.6), c, Basis(Vector3.UP, -a + PI / 2.0))
	# Wände: Trapezblech, unten ein dunkler Sockel
	b.box(Vector3(-W2, H / 2.0, (D0 + D1) / 2.0), Vector3(0.5, H, D1 - D0), wall)
	b.box(Vector3(W2, H / 2.0, (D0 + D1) / 2.0), Vector3(0.5, H, D1 - D0), wall)
	b.box(Vector3(0, H / 2.0, D0), Vector3(W2 * 2.0, H, 0.5), wall)
	b.box(Vector3(0, H / 2.0, D1), Vector3(W2 * 2.0, H, 0.5), wall)
	for x in [-W2 + 0.4, W2 - 0.4]:
		b.box(Vector3(x, 1.5, (D0 + D1) / 2.0), Vector3(0.4, 3.0, D1 - D0), m.concrete_dark)
	b.box(Vector3(0, 1.5, D0 + 0.4), Vector3(W2 * 2.0, 3.0, 0.4), m.concrete_dark)
	# Stahlstützen in den Wänden, waagrechte Riegel
	for z in range(int(D0), int(D1) + 1, 12):
		for x in [-W2 + 0.7, W2 - 0.7]:
			b.box(Vector3(x, H / 2.0, z), Vector3(1.0, H, 1.4), steel)
	for x in range(int(-W2), int(W2) + 1, 12):
		b.box(Vector3(x, H / 2.0, D0 + 0.7), Vector3(1.4, H, 1.0), steel)
	for y in [20.0, 40.0, 60.0]:
		b.box(Vector3(-W2 + 0.9, y, (D0 + D1) / 2.0), Vector3(0.8, 1.0, D1 - D0), steel)
		b.box(Vector3(W2 - 0.9, y, (D0 + D1) / 2.0), Vector3(0.8, 1.0, D1 - D0), steel)
		b.box(Vector3(0, y, D0 + 0.9), Vector3(W2 * 2.0, 1.0, 0.8), steel)
	# Dach: Fachwerkträger quer durch die Halle, dazwischen Strahlerreihen
	b.box(Vector3(0, H, (D0 + D1) / 2.0), Vector3(W2 * 2.0, 0.5, D1 - D0), m.roof)
	for z in range(int(D0) + 6, int(D1), 12):
		b.box(Vector3(0, H - 0.8, z), Vector3(W2 * 2.0, 0.6, 0.6), steel_dark)
		b.box(Vector3(0, H - 6.0, z), Vector3(W2 * 2.0, 0.6, 0.6), steel_dark)
		for i in 15:
			var x0 := -W2 + i * (W2 * 2.0 / 15.0)
			var x1 := x0 + W2 * 2.0 / 15.0
			b.bar(Vector3(x0, H - 6.0, z), Vector3(x1, H - 0.8, z), 0.3, steel_dark)
		for x in [-30.0, -15.0, 0.0, 15.0, 30.0]:
			b.box(Vector3(x, H - 7.0, z), Vector3(2.2, 0.5, 1.2), light_m)
	# Brückenkran mit Haken
	b.box(Vector3(0, 64.0, -6.0), Vector3(W2 * 2.0 - 2.0, 2.4, 2.0), yellow)
	b.box(Vector3(-W2 + 1.5, 64.0, 10.0), Vector3(1.6, 1.6, 100.0), steel_dark)
	b.box(Vector3(W2 - 1.5, 64.0, 10.0), Vector3(1.6, 1.6, 100.0), steel_dark)
	b.box(Vector3(-8.0, 62.2, -6.0), Vector3(3.4, 1.6, 2.6), steel_dark)
	b.box(Vector3(-8.0, 52.0, -6.0), Vector3(0.12, 19.0, 0.12), steel)
	b.box(Vector3(-8.0, 42.2, -6.0), Vector3(1.2, 1.4, 0.6), yellow)
	# Arbeitsbühnen links und rechts: Gerüsttürme mit Ebenen und Geländern (gelb)
	for sx in [-1.0, 1.0]:
		var cx: float = sx * 14.0
		for c in [Vector2(-3, -9), Vector2(3, -9), Vector2(-3, -1), Vector2(3, -1)]:
			b.box(Vector3(cx + c.x, 30.0, c.y), Vector3(0.5, 60.0, 0.5), steel)
		for lv in 9:
			var y := 4.0 + lv * 6.5
			b.box(Vector3(cx, y, -5.0), Vector3(7.0, 0.35, 9.0), deck)
			b.box(Vector3(cx - sx * 4.2, y, -5.0), Vector3(1.6, 0.35, 5.0), deck)
			for zz in [-9.5, -0.5]:
				b.box(Vector3(cx, y + 1.1, zz), Vector3(7.0, 0.08, 0.08), yellow)
			b.bar(Vector3(cx - 3.0, y, -9.0), Vector3(cx + 3.0, y + 6.5, -9.0), 0.2, steel)
	# Flaggen-Banner und Schriftzug an der Rückwand
	var banner := W.box(Vector3(26.0, 11.0, 0.2), blue); banner.position = Vector3(0, 48.0, D0 + 1.2); h.add_child(banner)
	var title := Label3D.new()
	title.text = "PAULS RAKETENWERFT"; title.font_size = 160; title.pixel_size = 0.03; title.modulate = Color(0.9, 0.9, 0.88)
	title.shaded = true; title.outline_size = 0
	title.position = Vector3(0, 48.0, D0 + 1.35)
	h.add_child(title)
	# Gabelstapler-Kisten, Gasflaschen, Werkzeugwagen am Rand
	for c in [[-26.0, 14.0, 3.0], [-29.0, 9.0, 2.2], [24.0, 16.0, 2.6], [28.0, 11.0, 2.0]]:
		b.box(Vector3(c[0], c[2] / 2.0, c[1]), Vector3(c[2] * 1.4, c[2], c[2]), W.mat(Color(0.32, 0.36, 0.28), 0.8, 0.0))
	for k in 6:
		b.cyl(Vector3(-22.0 + k * 0.7, 0.75, -18.0), 0.25, 1.5, m.paint_grey)
	b.build(h)
	# Drehscheibe (dreht sich mit der Rakete)
	var plate := W.cyl(8.0, 8.4, 0.9, steel_dark, 64); plate.position.y = 0.45; plate.name = "Plate"; h.add_child(plate)
	var plate_top := W.cyl(7.6, 7.6, 0.12, W.mat(Color(0.30, 0.31, 0.32), 0.5, 0.7), 64); plate_top.position = Vector3(0, 0.5, 0); plate.add_child(plate_top)
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var bolt := W.box(Vector3(0.6, 0.15, 0.6), yellow); bolt.position = Vector3(cos(a) * 6.8, 0.55, sin(a) * 6.8); plate.add_child(bolt)
	# Licht: kühles Hallenlicht von oben (mit Schatten), warmes Fülllicht, Streiflicht von der Seite
	var key := DirectionalLight3D.new(); key.light_energy = 2.1; key.light_color = Color(0.98, 0.98, 1.0); key.shadow_enabled = true
	key.directional_shadow_max_distance = 150.0; key.shadow_blur = 2.0
	h.add_child(key); key.set_meta("dir", Vector3(-0.25, -0.9, -0.35))
	var rim := DirectionalLight3D.new(); rim.light_energy = 0.55; rim.light_color = Color(0.75, 0.85, 1.0)
	h.add_child(rim); rim.set_meta("dir", Vector3(0.7, -0.25, 0.65))
	var fill := OmniLight3D.new(); fill.omni_range = 200; fill.light_energy = 1.6; fill.light_color = Color(1.0, 0.9, 0.78); fill.position = Vector3(10, 22, 40); h.add_child(fill)
	return h
