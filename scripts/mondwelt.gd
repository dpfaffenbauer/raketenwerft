extends RefCounted
## Bauteile und Bilder für die Mondlandung – im realistischen Apollo-Look:
##   Mondfähre „Adler“ (Abstiegs- und Aufstiegsstufe mit Goldfolie), Mutterschiff „Columbia“ (Service-Modul + Kapsel),
##   die Mondlande-Rakete oben drauf, Mondboden rund um den Landeplatz (Krater, Staubkörner, Landeplatz-Ring),
##   Staub unter dem Triebwerk, Fahne, Fußspuren und Fotos.
## Modelle: tools/make_lander.py (Blender). Texturen werden hier per Code erzeugt und zwischengespeichert.

const P := preload("res://scripts/phys.gd")
const Parts := preload("res://scripts/parts.gd")
const Q := preload("res://scripts/quality.gd")   # Grafik-Stufen: auf dem iPad weniger Staub und einfacherer Boden

const LM_S := 0.8                 # Mondfähre im Spiel: echte Maße mal 0,8
const DESC_H := 3.26 * LM_S       # Abstiegsstufe: Fußteller bis Oberkante
const ASC_H := 2.92 * LM_S        # Aufstiegsstufe: Boden bis Andock-Tunnel
const SM_H := 5.5                 # Service-Modul mit Düse
const PATCH_R := 7000.0           # Radius des feinen Mondbodens um den Landeplatz
# Wo Paul aussteigt (in Koordinaten der Fähre, vorne = -Z): Luke, Plattform, Leiter oben und unten
const HATCH := Vector3(0.0, DESC_H + 0.25, -1.15)
const PORCH := Vector3(0.0, DESC_H + 0.05, -2.0)
const LADDER_TOP := Vector3(0.0, 2.35, -1.95)
const LADDER_BOT := Vector3(0.0, 0.55, -3.2)
const FOOT := Vector3(0.0, 0.0, -3.75)

static var _cache := {}

# =====================================================================
#  Materialien
# =====================================================================
## Knitter der Folie als Normal-Map (zellenförmige Falten)
static func crinkle() -> Texture2D:
	if _cache.has("crinkle"):
		return _cache.crinkle
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR; n.seed = 5; n.frequency = 0.05
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.fractal_type = FastNoiseLite.FRACTAL_FBM; n.fractal_octaves = 3; n.fractal_gain = 0.55
	var img := n.get_seamless_image(256, 256)
	var tex := _height_to_normal(img, 256, 3.5)
	_cache.crinkle = tex
	return tex

## Graustufenbild (L8) -> Normal-Map, nahtlos (Ränder wickeln um)
static func _height_to_normal(img: Image, s: int, k: float) -> ImageTexture:
	img.convert(Image.FORMAT_L8)
	var hb := img.get_data()
	var out := PackedByteArray(); out.resize(s * s * 3)
	for y in s:
		for x in s:
			var l := hb[y * s + (x - 1 + s) % s] / 255.0
			var r := hb[y * s + (x + 1) % s] / 255.0
			var u := hb[((y - 1 + s) % s) * s + x] / 255.0
			var d := hb[((y + 1) % s) * s + x] / 255.0
			var nv := Vector3((l - r) * k, (u - d) * k, 1.0).normalized()
			var i := (y * s + x) * 3
			out[i] = int((nv.x * 0.5 + 0.5) * 255.0); out[i + 1] = int((nv.y * 0.5 + 0.5) * 255.0); out[i + 2] = int((nv.z * 0.5 + 0.5) * 255.0)
	var ni := Image.create_from_data(s, s, false, Image.FORMAT_RGB8, out)
	ni.generate_mipmaps()
	return ImageTexture.create_from_image(ni)

## Folie: gold, schwarz oder silbern – leicht metallisch, mit Knittern, die in der Sonne glitzern
static func foil(kind: String) -> StandardMaterial3D:
	var key := "foil_" + kind
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	match kind:
		"gold":
			m.albedo_color = Color(0.95, 0.68, 0.26); m.metallic = 0.7; m.roughness = 0.36
		"black":
			m.albedo_color = Color(0.05, 0.05, 0.055); m.metallic = 0.35; m.roughness = 0.3
		_:
			m.albedo_color = Color(0.86, 0.86, 0.88); m.metallic = 0.8; m.roughness = 0.28
	m.normal_enabled = true; m.normal_texture = crinkle(); m.normal_scale = 1.6
	m.uv1_triplanar = true; m.uv1_scale = Vector3(0.55, 0.55, 0.55)   # Knitter etwa handbreit
	_cache[key] = m
	return m

## Düse: dunkles Metall, das beim Feuern rot glüht (eigene Kopie pro Düse)
static func bell_mat() -> StandardMaterial3D:
	var b := StandardMaterial3D.new()
	b.albedo_color = Color(0.2, 0.19, 0.18); b.metallic = 0.75; b.roughness = 0.42
	b.cull_mode = BaseMaterial3D.CULL_DISABLED
	b.emission_enabled = true; b.emission = Color(0.45, 0.13, 0.03); b.emission_energy_multiplier = 0.0   # nur ein schwaches Glühen
	return b

## Folien-Materialien aus Blender durch die echten ersetzen
static func dress(node: Node) -> void:
	Parts.tint(node, "Foil", foil("gold"))
	Parts.tint(node, "FoilBlack", foil("black"))
	Parts.tint(node, "FoilSilver", foil("silver"))

# =====================================================================
#  Mondfähre, Mutterschiff, Rakete oben drauf
# =====================================================================
## Stufe für eine Rakete (Vessel): Modell, Flamme an der Düse, Höhe. Flamme in einem gestauchten Halter,
## weil das Mondfähren-Triebwerk im Vakuum nur eine kurze, fast durchsichtige Flamme hat.
static func _stage(model_name: String, scale: float, nozzle_y: float, h: float, flame_k: float, power: float) -> Node3D:
	var g := Node3D.new(); g.name = model_name
	var m := Parts.model(model_name); m.scale = Vector3.ONE * scale; g.add_child(m)
	dress(m)
	var bm := bell_mat()
	Parts.tint(m, "Bell", bm)
	var holder := Node3D.new(); holder.position.y = nozzle_y; holder.scale = Vector3(1.0, flame_k, 1.0); g.add_child(holder)
	var fl := Parts.make_flame(0.5); holder.add_child(fl)
	fl.get_meta("mat").set_shader_parameter("power", power)
	g.set_meta("flame", fl); g.set_meta("bell_mat", bm); g.set_meta("h", h); g.set_meta("model", m)
	return g

static func lm_descent() -> Node3D:
	return _stage("lm_descent", LM_S, 1.05 * LM_S, DESC_H, 0.2, 0.32)

static func lm_ascent() -> Node3D:
	return _stage("lm_ascent", LM_S, -0.55 * LM_S, ASC_H, 0.22, 0.4)

static func sm_stage() -> Node3D:
	return _stage("csm_sm", 1.0, 0.0, SM_H, 0.45, 0.8)

## Was oben auf der Rakete sitzt (Parts.build_top): "apollo" = Adapter mit Mondfähre, Service-Modul, Kapsel;
## "lm" = nichts (die Mondfähre besteht nur aus ihren zwei Stufen)
static func payload(key: String) -> Node3D:
	var g := Node3D.new()
	if key == "apollo":
		var panel := StandardMaterial3D.new(); panel.albedo_color = Color(0.86, 0.87, 0.88); panel.metallic = 0.55; panel.roughness = 0.35
		var sla := MeshInstance3D.new(); var cm := CylinderMesh.new()
		cm.top_radius = 1.25; cm.bottom_radius = 1.25; cm.height = 3.5; cm.radial_segments = 48
		sla.mesh = cm; sla.material_override = panel; sla.position.y = 1.75; g.add_child(sla)
		for k in 4:   # Nähte der vier Adapter-Bleche
			var seam := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.05, 3.5, 0.05)
			seam.mesh = bm; seam.material_override = foil("black"); seam.position = Vector3(cos(k * PI / 2.0 + PI / 4.0) * 1.26, 1.75, sin(k * PI / 2.0 + PI / 4.0) * 1.26)
			g.add_child(seam)
		var sm := Parts.model("csm_sm"); sm.position.y = 3.5 - 1.9; dress(sm); g.add_child(sm)
		var cap := Parts.build_capsule(); cap.position.y = 7.1; g.add_child(cap)
		g.set_meta("chute", cap.get_meta("chute"))
		return g
	var dummy := Node3D.new(); dummy.visible = false; g.add_child(dummy)
	g.set_meta("chute", dummy)
	return g

## Mutterschiff „Columbia“ als eigenes Modell (Düsenaustritt bei 0, Nase oben bei 8,4)
static func csm() -> Node3D:
	var g := Node3D.new(); g.name = "Columbia"
	var sm := Parts.model("csm_sm"); dress(sm); g.add_child(sm)
	var cap := Parts.build_capsule(); cap.position.y = SM_H; g.add_child(cap)
	return g

# =====================================================================
#  Mondboden
# =====================================================================
## Krater-Karte (nahtlos): [Normal-Map, Helligkeit]. Viele kleine, wenige große Krater mit Rand und Auswurf.
static func crater_maps() -> Array:
	if _cache.has("craters"):
		return _cache.craters
	var s := 256
	var hgt := PackedFloat32Array(); hgt.resize(s * s)
	var alb := PackedFloat32Array(); alb.resize(s * s); alb.fill(0.5)
	var rng := RandomNumberGenerator.new(); rng.seed = 1969
	for k in 110:
		var r := 2.5 + pow(rng.randf(), 3.2) * 34.0
		var cx := rng.randf() * s
		var cy := rng.randf() * s
		var depth := r * 0.3
		var fresh := rng.randf() < 0.35
		var ext := int(ceil(r * 1.7))
		for yy in range(int(cy) - ext, int(cy) + ext + 1):
			for xx in range(int(cx) - ext, int(cx) + ext + 1):
				var d := Vector2(xx - cx, yy - cy).length() / r
				if d > 1.7:
					continue
				var rim := exp(-pow((d - 1.0) / 0.2, 2.0))
				var hh := 0.0
				if d < 1.0:
					hh = (d * d - 1.0) * depth + 0.22 * depth * rim
				else:
					hh = 0.22 * depth * exp(-pow((d - 1.0) / 0.3, 2.0))
				var i := ((yy % s + s) % s) * s + ((xx % s + s) % s)
				hgt[i] += hh
				alb[i] += 0.2 * rim + (0.18 * exp(-d * 1.3) if fresh else 0.0) - (0.06 if d < 0.7 else 0.0)
	var out := PackedByteArray(); out.resize(s * s * 3)
	var ab := PackedByteArray(); ab.resize(s * s)
	var kk := 0.35
	for y in s:
		for x in s:
			var l := hgt[y * s + (x - 1 + s) % s]
			var rr := hgt[y * s + (x + 1) % s]
			var u := hgt[((y - 1 + s) % s) * s + x]
			var dd := hgt[((y + 1) % s) * s + x]
			var nv := Vector3((l - rr) * kk, (u - dd) * kk, 1.0).normalized()
			var i := (y * s + x) * 3
			out[i] = int((nv.x * 0.5 + 0.5) * 255.0); out[i + 1] = int((nv.y * 0.5 + 0.5) * 255.0); out[i + 2] = int((nv.z * 0.5 + 0.5) * 255.0)
			ab[y * s + x] = int(clampf(alb[y * s + x], 0.0, 1.0) * 255.0)
	var ni := Image.create_from_data(s, s, false, Image.FORMAT_RGB8, out); ni.generate_mipmaps()
	var ai := Image.create_from_data(s, s, false, Image.FORMAT_L8, ab); ai.generate_mipmaps()
	_cache.craters = [ImageTexture.create_from_image(ni), ImageTexture.create_from_image(ai)]
	return _cache.craters

## Feine Körnung: Steinchen und Staub aus der Nähe
static func grain_map() -> Texture2D:
	if _cache.has("grain"):
		return _cache.grain
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR; n.seed = 11; n.frequency = 0.06
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n.fractal_type = FastNoiseLite.FRACTAL_FBM; n.fractal_octaves = 2
	var img := n.get_seamless_image(256, 256)
	img.adjust_bcs(1.0, 1.0, 1.0)
	var tex := _height_to_normal(img, 256, 2.0)
	_cache.grain = tex
	return tex

const NOISE := preload("res://scripts/world.gd").NOISE

static func _surface_shader() -> Shader:
	if _cache.has("surf_sh"):
		return _cache.surf_sh
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D craters : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D crater_alb : filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap, repeat_enable;
uniform mat3 site_basis;
uniform vec3 sun_dir;
uniform vec2 flat_at = vec2(0.0);
uniform float flat_r = 22.0;
uniform float patch_r = 7000.0;
uniform float bright = 0.62;
uniform int detail = 2;   // Grafik-Stufe: 0 = weniger Rauschen gerechnet (iPad), die Krater-Texturen bleiben
varying vec2 lxz;
varying vec3 mdir;
varying float rr;
""" + NOISE + """
void vertex(){
	lxz = VERTEX.xz;
	mdir = site_basis * normalize(VERTEX + vec3(0.0, %f, 0.0));
	rr = length(VERTEX.xz);
}
void fragment(){
	float dist = length(VERTEX);
	vec3 p = normalize(mdir);
	// dieselbe Färbung wie die Mondkugel von weitem
	// (etwas sparsamer als die Kugel: die feinsten Rausch-Stufen übernehmen hier die Krater-Texturen – schont das iPad)
	float n = snoise(p * 3.0) * 0.5 + snoise(p * 9.0) * 0.25;
	float maria = smoothstep(0.05, 0.35, snoise(p * 1.4 + 3.0));
	float cr = 0.0;
	if (detail > 0) {
		n += snoise(p * 30.0) * 0.12;
		cr = 1.0 - abs(snoise(p * 16.0));
	}
	vec3 col = mix(vec3(0.66, 0.65, 0.63), vec3(0.36, 0.36, 0.37), maria) * (0.85 + 0.3 * n);
	col *= 0.9 + 0.14 * pow(cr, 8.0);
	vec3 far_col = col * (0.015 + 1.15 * max(dot(p, sun_dir), 0.0));
	// Krater in vier Größen, aus der Nähe immer feiner; am Landeplatz eben
	float fl = smoothstep(flat_r, flat_r * 2.5, length(lxz - flat_at));
	vec2 uv1 = lxz / 1500.0; vec2 uv2 = lxz / 270.0 + vec2(0.37, 0.11); vec2 uv3 = lxz / 48.0 + vec2(0.71, 0.53); vec2 uv4 = lxz / 3.2;
	vec3 n1 = texture(craters, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(craters, uv2).xyz * 2.0 - 1.0;
	vec3 n3 = texture(craters, uv3).xyz * 2.0 - 1.0;
	vec3 n4 = texture(grain, uv4).xyz * 2.0 - 1.0;
	float f2 = smoothstep(3500.0, 400.0, dist);
	float f3 = smoothstep(600.0, 60.0, dist) * fl;
	float f4 = smoothstep(45.0, 6.0, dist);
	vec2 nxy = n1.xy * fl + n2.xy * f2 * (0.4 + 0.6 * fl) + n3.xy * f3 + n4.xy * f4 * 0.7;
	NORMAL_MAP = normalize(vec3(nxy, 1.0)) * 0.5 + 0.5;
	float a2 = texture(crater_alb, uv2).r; float a3 = texture(crater_alb, uv3).r;
	vec3 base = col * (0.92 + 0.5 * (texture(crater_alb, uv1).r - 0.5) + 0.45 * (a2 - 0.5) * f2 + 0.4 * (a3 - 0.5) * f3);
	float edge = smoothstep(patch_r * 0.55, patch_r * 0.92, rr);
	ALBEDO = base * bright * (1.0 - edge);
	EMISSION = far_col * edge;
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
	AO = 0.1;
	AO_LIGHT_AFFECT = 0.0;
}
""" % P.RMOON
	_cache.surf_sh = sh
	return sh

## Feiner Mondboden: eine runde, der Mondkugel folgende Scheibe (Mitte bei 0, oben = +Y), innen feine Ringe
static func surface() -> MeshInstance3D:
	if not _cache.has("surf_mesh"):
		var rings := 64
		var segs := 96
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var R := P.RMOON
		var pts := [Vector3.ZERO]
		for i in range(1, rings + 1):
			var a := pow(float(i) / rings, 2.1) * PATCH_R / R
			for j in segs:
				var b := float(j) / segs * TAU
				pts.append(Vector3(sin(a) * cos(b) * R, cos(a) * R - R, sin(a) * sin(b) * R))
		for p in pts:
			var nn: Vector3 = (p + Vector3(0, R, 0)).normalized()
			st.set_normal(nn); st.set_uv(Vector2(p.x, p.z) / 50.0); st.add_vertex(p)
		for j in segs:   # gleiche Drehrichtung wie das Bodenstück der Erde (world.gd)
			st.add_index(0); st.add_index(1 + j); st.add_index(1 + (j + 1) % segs)
		for i in range(1, rings):
			for j in segs:
				var a0 := 1 + (i - 1) * segs + j
				var b0 := 1 + (i - 1) * segs + (j + 1) % segs
				var c0 := 1 + i * segs + j
				var d0 := 1 + i * segs + (j + 1) % segs
				st.add_index(a0); st.add_index(c0); st.add_index(b0)
				st.add_index(b0); st.add_index(c0); st.add_index(d0)
		st.generate_tangents()
		_cache.surf_mesh = st.commit()
	var mi := MeshInstance3D.new(); mi.mesh = _cache.surf_mesh
	var m := ShaderMaterial.new(); m.shader = _surface_shader()
	var cm := crater_maps()
	m.set_shader_parameter("craters", cm[0]); m.set_shader_parameter("crater_alb", cm[1]); m.set_shader_parameter("grain", grain_map())
	m.set_shader_parameter("sun_dir", P.sun_dir()); m.set_shader_parameter("patch_r", PATCH_R)
	m.set_shader_parameter("detail", int(Q.v("detail")))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 50.0
	return mi

## Landeplatz-Ring: leuchtet und pulsiert, damit Paul sieht, wohin die Fähre fliegt
static func marker() -> MeshInstance3D:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment(){
	vec2 c = UV * 2.0 - 1.0; float r = length(c);
	float ring = smoothstep(0.045, 0.0, abs(r - 0.82)) + 0.55 * smoothstep(0.03, 0.0, abs(r - 0.5));
	float tick = step(abs(c.x), 0.025) + step(abs(c.y), 0.025);
	tick *= step(0.55, r) * step(r, 0.78);
	float a = (ring + tick) * (0.65 + 0.35 * sin(TIME * 4.0));
	ALBEDO = vec3(0.35, 1.0, 0.55) * a;
}
"""
	var m := ShaderMaterial.new(); m.shader = sh
	var pm := PlaneMesh.new(); pm.size = Vector2(1, 1)
	var mi := MeshInstance3D.new(); mi.mesh = pm; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Staub, den das Triebwerk vom Boden bläst. Ohne Luft fliegt er schnell und flach davon.
static func dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(60, int(600 * Q.v("particles"))); p.lifetime = 1.0; p.emitting = false
	p.local_coords = true   # der Boden fliegt mit dem Mond um die Erde: Staub muss mit
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP; p.emission_ring_radius = 3.5; p.emission_ring_inner_radius = 0.8; p.emission_ring_height = 0.6
	p.direction = Vector3(1, 0.18, 0); p.spread = 180.0; p.flatness = 0.9   # flach, aber etwas nach oben: sonst taucht der Staub gleich in den Boden
	p.initial_velocity_min = 10.0; p.initial_velocity_max = 24.0
	p.radial_accel_min = 30.0; p.radial_accel_max = 70.0
	p.gravity = Vector3(0, -0.8, 0)
	p.scale_amount_min = 0.12; p.scale_amount_max = 0.35   # feiner Staub, keine Wolken (im Vakuum bläht sich nichts auf)
	var cv := Curve.new(); cv.add_point(Vector2(0, 0.6)); cv.add_point(Vector2(1, 1.6)); cv.max_value = 2.0
	p.scale_amount_curve = cv
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.3, 1.27, 1.22, 0.0)); ramp.set_color(1, Color(1.1, 1.07, 1.03, 0.0))   # hell: Staub in der Sonne
	ramp.add_point(0.1, Color(1.4, 1.36, 1.3, 0.5)); ramp.add_point(0.6, Color(1.2, 1.17, 1.12, 0.22))
	p.color_ramp = ramp
	var qm := QuadMesh.new(); qm.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.material = m
	p.mesh = qm
	p.visibility_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
	return p

static func _soft() -> Texture2D:
	if _cache.has("soft"):
		return _cache.soft
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.5, Color(1, 1, 1, 0.5))
	var tx := GradientTexture2D.new()
	tx.gradient = g; tx.fill = GradientTexture2D.FILL_RADIAL; tx.fill_from = Vector2(0.5, 0.5); tx.fill_to = Vector2(1.0, 0.5)
	tx.width = 64; tx.height = 64
	_cache.soft = tx
	return tx

## Einmaliger Staubstoß (Aufsetzen, Bumm, Start vom Mond); up = Richtung vom Mond weg.
## parent sollte mit dem Mond mitfliegen (der Landeplatz), sonst bleibt der Staub im All zurück.
static func dust_burst(parent: Node, pos: Vector3, up: Vector3, k := 1.0) -> void:
	var p := dust()
	p.one_shot = true; p.explosiveness = 0.85; p.amount = maxi(40, int(500 * k * Q.v("particles"))); p.lifetime = 1.6
	p.initial_velocity_min = 6.0 * k; p.initial_velocity_max = 20.0 * k
	parent.add_child(p)
	p.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up.normalized())), pos)
	p.emitting = true
	parent.get_tree().create_timer(3.0).timeout.connect(p.queue_free)

# =====================================================================
#  Fahne, Fußspuren
# =====================================================================
## Fahne wie bei Apollo 11 (Sterne und Streifen), mit Querstange – auf dem Mond gibt es keinen Wind
static func flag() -> Node3D:
	var g := Node3D.new()
	var m := Parts.model("lm_flag"); m.scale = Vector3.ONE * 0.85; g.add_child(m)
	if not _cache.has("flag_tex"):
		var w := 190
		var h := 100
		var img := Image.create(w, h, false, Image.FORMAT_RGB8)
		var red := Color(0.7, 0.1, 0.15)
		var white := Color(0.95, 0.94, 0.92)
		var blue := Color(0.16, 0.2, 0.42)
		for y in h:
			var stripe := int(float(y) / h * 13.0)
			for x in w:
				img.set_pixel(x, y, red if stripe % 2 == 0 else white)
		var cw := int(w * 0.4)
		var ch := int(h * 7.0 / 13.0)
		img.fill_rect(Rect2i(0, 0, cw, ch), blue)
		for row in 9:
			var n := 6 if row % 2 == 0 else 5
			for col in n:
				var sx := int((col + (0.5 if row % 2 == 0 else 1.0)) * cw / 6.0)
				var sy := int((row + 0.5) * ch / 9.0)
				img.fill_rect(Rect2i(sx - 1, sy - 1, 2, 2), white)
		img.generate_mipmaps()
		_cache.flag_tex = ImageTexture.create_from_image(img)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = _cache.flag_tex; fm.roughness = 0.85; fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Tuch: hängt an der Querstange, leicht gewellt (es weht ja kein Wind, es bleibt so)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 16
	var ny := 8
	for i in nx + 1:
		for j in ny + 1:
			var u := float(i) / nx
			var vv := float(j) / ny
			st.set_uv(Vector2(u, vv))
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(0.03 + u * 1.2, 2.3 - vv * 0.8, 0.045 * sin(u * PI * 3.0) * (0.4 + 0.6 * vv)) * 0.85)
	for i in nx:
		for j in ny:
			var a0 := i * (ny + 1) + j
			var b0 := (i + 1) * (ny + 1) + j
			st.add_index(a0); st.add_index(b0); st.add_index(a0 + 1)
			st.add_index(b0); st.add_index(b0 + 1); st.add_index(a0 + 1)
	st.generate_normals()
	var cloth := MeshInstance3D.new(); cloth.mesh = st.commit(); cloth.material_override = fm
	g.add_child(cloth)
	return g

## Fußabdruck: dunkle Sohle mit Querrillen (Profil der Apollo-Stiefel)
static func footprint() -> MeshInstance3D:
	if not _cache.has("foot_mat"):
		var w := 32
		var h := 72
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var u := (float(x) + 0.5) / w * 2.0 - 1.0
				var v := (float(y) + 0.5) / h * 2.0 - 1.0
				var e := u * u / 0.8 + v * v * 1.02   # ovale Sohle
				var a := clampf((1.0 - e) * 6.0, 0.0, 1.0)
				var rill := 0.5 + 0.5 * sin(v * 26.0)
				var c := 0.03 + 0.07 * rill   # festgetretener Staub: dunkler, mit Rillen vom Stiefelprofil
				img.set_pixel(x, y, Color(c, c * 0.98, c * 0.95, a * (0.92 + 0.08 * rill)))
		img.generate_mipmaps()
		var fm := StandardMaterial3D.new()
		fm.albedo_texture = ImageTexture.create_from_image(img)
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fm.roughness = 1.0
		fm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_cache.foot_mat = fm
	var pm := PlaneMesh.new(); pm.size = Vector2(0.24, 0.5)
	var mi := MeshInstance3D.new(); mi.mesh = pm; mi.material_override = _cache.foot_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# =====================================================================
#  Fotos
# =====================================================================
## Foto: Blitz, Klick, und das Bild fliegt als Sofortbild in die Ecke. Gespeichert in user://mondfotos/.
## Gibt die Nummer des Fotos zurück.
static func photo(main, n: int) -> void:
	main.audio.sfx("click")
	var ui: CanvasLayer = main.ui
	var flash := ColorRect.new(); flash.color = Color(1, 1, 1, 0.85); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(flash)
	var tw := flash.create_tween(); tw.tween_property(flash, "color:a", 0.0, 0.45); tw.tween_callback(flash.queue_free)
	if DisplayServer.get_name() == "headless":
		return
	var img: Image = main.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	var vs: Vector2 = main.get_viewport().get_visible_rect().size
	var w := int(vs.x * 0.28)
	img.resize(w, int(w * float(img.get_height()) / img.get_width()), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute("user://mondfotos")
	img.save_png("user://mondfotos/foto_%s_%d.png" % [Time.get_datetime_string_from_system().replace(":", "-"), n])
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.98, 0.97, 0.94)
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 10; sb.content_margin_bottom = 34
	sb.shadow_color = Color(0, 0, 0, 0.35); sb.shadow_size = 8
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new(); tr.texture = ImageTexture.create_from_image(img); tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(tr)
	ui.add_child(card)
	card.size = Vector2(img.get_width() + 20, img.get_height() + 44)
	card.pivot_offset = card.size / 2.0
	card.position = (vs - card.size) / 2.0
	card.rotation = deg_to_rad(-4.0 + randf() * 8.0)
	var target := Vector2(vs.x - card.size.x * 0.6 - 30.0 - (n % 3) * 18.0, 110.0 + (n % 3) * 14.0)
	var t2 := card.create_tween()
	t2.tween_interval(0.35)
	t2.tween_property(card, "position", target - card.size * 0.2, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t2.parallel().tween_property(card, "scale", Vector2(0.6, 0.6), 0.6)
	t2.tween_interval(2.5)
	t2.tween_property(card, "modulate:a", 0.0, 0.6)
	t2.tween_callback(card.queue_free)

# =====================================================================
#  Kamera
# =====================================================================
## Eigene Kamera weich nachführen: Position und Blickpunkt relativ zum Ziel V (das fliegt mit 240 m/s mit dem Mond!).
## Nach einer Pause (z. B. weil das Kind gewischt hat) geht es weich vom aktuellen Bild aus weiter.
static func smooth_cam(f, S: Dictionary, V: Vector3, pos: Vector3, look: Vector3, up: Vector3, dt: float, rate: float) -> void:
	var cam: Camera3D = f.cam
	var fr := Engine.get_process_frames()
	if S.get("cam_frame", -10) < fr - 2:
		S.c_off = cam.global_position - V
		S.l_off = cam.global_position - cam.global_transform.basis.z * (pos - look).length() - V
		if (S.c_off as Vector3).length() > (pos - V).length() * 6.0 + 200.0:   # Kamera ist ganz woanders: gleich hin
			S.c_off = pos - V; S.l_off = look - V
	S.cam_frame = fr
	var k := 1.0 - exp(-dt * rate)
	S.c_off = (S.c_off as Vector3).lerp(pos - V, k)
	S.l_off = (S.l_off as Vector3).lerp(look - V, k)
	var p: Vector3 = V + S.c_off
	var l: Vector3 = V + S.l_off
	if (l - p).cross(up).length_squared() < 1e-6:
		up = up.cross(Vector3(0, 0, 1)) if absf(up.z) < 0.9 else Vector3(1, 0, 0)
	cam.look_at_from_position(p, l, up)
	cam.near = clampf((pos - look).length() * 0.01, 0.25, 2.0)   # nicht zu klein: sonst rechnet Godot das Sichtfeld falsch und zeigt nichts
