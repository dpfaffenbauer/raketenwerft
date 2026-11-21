extends RefCounted
## Raketenteile, Baupläne, Werte (Reichweite, Abheben) und 3D-Modelle.

const P := preload("res://scripts/phys.gd")
const W := preload("res://scripts/world.gd")

const CAPSULE_MASS := 1.2
const CAPSULE_H := 2.9
const TANK_DRY := 0.25
const TANK_FUEL := 2.0
const TANK_H := 3.2
const DEC_MASS := 0.1
const DEC_H := 0.45
const FINS_MASS := 0.1
const RC := 1.25
const ENGINES := {
	"small": {"mass": 0.3, "thrust": 70.0, "isp_sl": 70.0, "isp_vac": 80.0, "h": 1.5, "bell": 0.7, "name": "Klein"},
	"big": {"mass": 1.0, "thrust": 230.0, "isp_sl": 75.0, "isp_vac": 85.0, "h": 2.1, "bell": 1.05, "name": "Groß"},
	"vac": {"mass": 0.3, "thrust": 55.0, "isp_sl": 45.0, "isp_vac": 105.0, "h": 2.4, "bell": 1.15, "name": "Weltraum"},
}
const BOOSTER := {"dry": 0.35, "fuel": 2.2, "thrust": 110.0, "isp_sl": 62.0, "isp_vac": 68.0, "r": 0.62, "h": 7.6}
const PRESETS := {
	"hop": {"color": 0, "stages": [{"tanks": 1, "engine": "small", "boosters": 0, "fins": true}]},
	"orbit": {"color": 1, "stages": [{"tanks": 3, "engine": "big", "boosters": 0, "fins": true}, {"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}]},
	"moon": {"color": 2, "stages": [{"tanks": 4, "engine": "big", "boosters": 2, "fins": true}, {"tanks": 2, "engine": "vac", "boosters": 0, "fins": false}]},
	"iss": {"color": 3, "stages": [{"tanks": 3, "engine": "big", "boosters": 2, "fins": true}, {"tanks": 2, "engine": "vac", "boosters": 0, "fins": false}]},
	# Mondlande-Rakete: drei Stufen wie die Saturn V, die schwere Mondfähre und das Mutterschiff oben drauf
	"apollo": {"color": 5, "stages": [{"tanks": 4, "engine": "big", "boosters": 4, "fins": true}, {"tanks": 2, "engine": "vac", "boosters": 0, "fins": false}, {"tanks": 1, "engine": "vac", "boosters": 0, "fins": false}]},
}
const NEED := {"space": 420.0, "orbit": 1150.0, "moon": 1560.0, "station": 1250.0, "landing": 1720.0}
## Fracht statt Kapsel (Mission „Wir bauen die ISS“): Masse in t, Höhe auf der Rakete, Name
const PAYLOADS := {
	"zarya": {"mass": 2.4, "h": 7.5, "name": "Sarja"},
	"unity": {"mass": 1.6, "h": 4.0, "name": "Unity"},
	"zvezda": {"mass": 2.4, "h": 8.0, "name": "Swesda"},
	"p6": {"mass": 2.0, "h": 6.0, "name": "Solarflügel"},
	"soyuz": {"mass": CAPSULE_MASS, "h": 4.4, "name": "Sojus-Kapsel"},
	# Mondlandung (Modelle in mondwelt.gd): Mondfähre + Mutterschiff beim Start, später die Mondfähre allein
	"apollo": {"mass": 1.8, "h": 10.0, "name": "Apollo", "icon": "🧑‍🚀", "src": "res://scripts/mondwelt.gd"},
	"lm": {"mass": 0.08, "h": 0.01, "name": "Adler", "icon": "🧑‍🚀", "src": "res://scripts/mondwelt.gd"},
}

## Masse und Höhe dessen, was oben auf der Rakete sitzt (Kapsel oder Fracht)
static func top_mass(d: Dictionary) -> float:
	var k: String = d.get("payload", "")
	return PAYLOADS[k].mass if PAYLOADS.has(k) else CAPSULE_MASS

static func top_h(d: Dictionary) -> float:
	var k: String = d.get("payload", "")
	return PAYLOADS[k].h if PAYLOADS.has(k) else CAPSULE_H

## Kapsel oder Fracht-Modul (Bauplan in station.gd; zur Laufzeit geladen, damit sich die Skripte nicht gegenseitig vorladen)
static func build_top(d: Dictionary) -> Node3D:
	var k: String = d.get("payload", "")
	if PAYLOADS.has(k):
		return load(PAYLOADS[k].get("src", "res://scripts/station.gd")).payload(k)
	return build_capsule()
const STAGE_COLORS := [Color(0.9, 0.22, 0.27), Color(0.18, 0.44, 0.88), Color(0.18, 0.75, 0.44), Color(1.0, 0.72, 0.01), Color(0.54, 0.36, 0.96), Color(0.1, 0.1, 0.12)]
const COLOR_NAMES := ["Rot", "Blau", "Grün", "Gelb", "Lila", "Schwarz"]

static func stage_data(d: Dictionary) -> Array:
	var out := []
	for s in d.stages:
		var e: Dictionary = ENGINES[s.engine]
		var nb: int = s.get("boosters", 0)
		out.append({
			"tanks": s.tanks, "e": e, "engine": s.engine,
			"dry": s.tanks * TANK_DRY + e.mass + DEC_MASS + (FINS_MASS if s.get("fins", false) else 0.0),
			"fuel": s.tanks * TANK_FUEL, "fuel0": s.tanks * TANK_FUEL,
			"boosters": nb, "b_dry": nb * BOOSTER.dry, "b_fuel": nb * BOOSTER.fuel, "b_fuel0": nb * BOOSTER.fuel,
			"fins": s.get("fins", false), "h": e.h + s.tanks * TANK_H + DEC_H})
	return out

static func design_stats(d: Dictionary) -> Dictionary:
	var st := stage_data(d)
	var total := 0.0
	var top := top_mass(d)
	for i in st.size():
		var above := top
		for j in range(i + 1, st.size()):
			above += st[j].dry + st[j].fuel
		var s: Dictionary = st[i]
		var m: float = above + s.dry + s.fuel + s.b_dry + s.b_fuel
		var fuel: float = s.fuel
		if s.boosters > 0:
			var md_b: float = s.boosters * BOOSTER.thrust / (BOOSTER.isp_vac * P.G0)
			var md_c: float = s.e.thrust / (s.e.isp_vac * P.G0)
			var t_b: float = s.b_fuel / md_b
			var use_c: float = min(fuel, md_c * t_b)
			var veff: float = (s.boosters * BOOSTER.thrust + s.e.thrust) / (md_b + md_c) * 0.97
			var m1: float = m - s.b_fuel - use_c
			total += veff * log(m / m1)
			fuel -= use_c
			m = m1 - s.b_dry
		total += s.e.isp_vac * P.G0 * log(m / (m - fuel)) * (0.96 if i == 0 else 1.0)
	var mass := top
	var height := top_h(d)
	for s in st:
		mass += s.dry + s.fuel + s.b_dry + s.b_fuel
		height += s.h
	var s0: Dictionary = st[0]
	var th: float = s0.e.thrust * s0.e.isp_sl / s0.e.isp_vac + s0.boosters * BOOSTER.thrust * BOOSTER.isp_sl / BOOSTER.isp_vac
	return {"dv": total, "twr": th / (mass * P.G0), "mass": mass, "height": height}

# ---------- Shader für Flamme und Plasma ----------
## Abgasstrahl (additiv, leuchtet über das Glühen): heller Kern mit Machschen Knoten (Schockdiamanten)
## in Bodennähe, außen ein flackernder orangefarbener Mantel. Im Vakuum wird der Strahl breit, durchsichtig und bläulich.
const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 1.0;
uniform float vac = 0.0;
uniform vec3 hot = vec3(1.0, 0.78, 0.45);
uniform vec3 mid = vec3(1.0, 0.45, 0.1);
uniform vec3 tail = vec3(0.85, 0.22, 0.05);
uniform float diamonds = 1.0;
uniform float core = 0.0;
uniform float gain = 1.0;
varying float t;
varying vec3 lp;
float h3(vec3 p){ p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn(vec3 x){ vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z); }
void vertex(){ t = clamp(0.5 - VERTEX.y, 0.0, 1.0); lp = VERTEX; }
void fragment(){
	float edge = abs(dot(NORMAL, VIEW));
	vec3 q = vec3(lp.x * 4.0, lp.y * 9.0 + TIME * 16.0, lp.z * 4.0);
	float n = vn(q) * 0.55 + vn(q * 2.3 + 7.0) * 0.3 + vn(q * 5.1 + 3.0) * 0.15;
	vec3 c = mix(hot, mid, smoothstep(0.0, 0.35, t));
	c = mix(c, tail, smoothstep(0.35, 1.0, t));
	c = mix(c, vec3(0.45, 0.55, 1.0), vac * 0.6 * smoothstep(0.02, 0.5, t));
	float I;
	if (core > 0.5) {
		// Kern: kurz, fast weiß, mit Schockdiamanten
		float sd = pow(max(0.0, sin(t * 34.0 - 1.4)), 6.0) * (1.0 - smoothstep(0.1, 0.75, t)) * (1.0 - vac) * diamonds;
		I = pow(1.0 - t, 2.2) * pow(edge, 2.0) * (1.3 + sd * 3.0);
		c = mix(c, vec3(1.0, 0.9, 0.7), 0.45);
	} else {
		float flick = 0.55 + 0.75 * n;
		I = pow(1.0 - t, 1.1 + vac) * pow(edge, 1.4) * flick * (1.0 - vac * 0.55) * 1.4;
		I *= smoothstep(0.0, 0.05, t + 0.02);
	}
	ALBEDO = c * I * power * gain * 1.15;
}
"""
## Wiedereintritt: glühende Luft vor dem Hitzeschild (rosa-orange) und ein langer heller Schweif
const PLASMA_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 0.0;
varying float t;
varying vec3 lp;
float h3(vec3 p){ p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn(vec3 x){ vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z); }
void vertex(){ t = clamp(0.5 - VERTEX.y, 0.0, 1.0); lp = VERTEX; }
void fragment(){
	float edge = abs(dot(NORMAL, VIEW));
	vec3 q = vec3(lp.x * 5.0, lp.y * 10.0 + TIME * 22.0, lp.z * 5.0);
	float n = vn(q) * 0.6 + vn(q * 2.7 + 5.0) * 0.4;
	vec3 front = vec3(1.0, 0.82, 0.62);
	vec3 pink = vec3(1.0, 0.36, 0.42);
	vec3 orange = vec3(1.0, 0.42, 0.1);
	vec3 c = mix(front, mix(orange, pink, 0.45), smoothstep(0.0, 0.25, t));
	c = mix(c, vec3(0.6, 0.18, 0.3), smoothstep(0.4, 1.0, t));
	float I = pow(1.0 - t, 1.6) * pow(edge, 1.3) * (0.6 + 0.8 * n) * (1.0 + 2.5 * (1.0 - smoothstep(0.0, 0.12, t)));
	ALBEDO = c * I * power * 3.4;
}
"""
static var _flame_shader: Shader
static var _plasma_shader: Shader
static func flame_material(power := 1.0) -> ShaderMaterial:
	if _flame_shader == null:
		_flame_shader = Shader.new(); _flame_shader.code = FLAME_SHADER
	var mm := ShaderMaterial.new(); mm.shader = _flame_shader
	mm.set_shader_parameter("power", power)
	return mm

## Flamme: Kegel mit Spitze nach unten, Ursprung an der Düse. Länge über scale.y.
## Zwei Teile: äußerer Mantel (Meta "mat") und heller Kern (Meta "core"); flame_vac() stellt beide ein.
static func make_flame(r: float) -> Node3D:
	var root := Node3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 1.0; cm.bottom_radius = 0.04; cm.height = 1.0; cm.radial_segments = 24; cm.rings = 8; cm.cap_top = false; cm.cap_bottom = false
	var fmat := flame_material()
	var cmat := flame_material()
	cmat.set_shader_parameter("core", 1.0)
	var outer := MeshInstance3D.new(); outer.mesh = cm; outer.material_override = fmat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer.position.y = -0.5; outer.scale = Vector3(1.15, 1.0, 1.15)
	root.add_child(outer)
	var inner := MeshInstance3D.new(); inner.mesh = cm; inner.material_override = cmat
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.scale = Vector3(0.62, 0.55, 0.62); inner.position.y = -0.275
	root.add_child(inner)
	root.set_meta("r", r)
	root.set_meta("mat", fmat)
	root.set_meta("core", cmat)
	root.visible = false
	return root

## Luftdruck auf beide Flammenteile anwenden (0 = Meereshöhe, 1 = Vakuum)
static func flame_vac(fl: Node3D, vac: float) -> void:
	(fl.get_meta("mat") as ShaderMaterial).set_shader_parameter("vac", vac)
	if fl.has_meta("core"):
		(fl.get_meta("core") as ShaderMaterial).set_shader_parameter("vac", vac)

static func make_plasma() -> MeshInstance3D:
	if _plasma_shader == null:
		_plasma_shader = Shader.new(); _plasma_shader.code = PLASMA_SHADER
	var cm := CylinderMesh.new(); cm.top_radius = 1.0; cm.bottom_radius = 0.08; cm.height = 1.0; cm.radial_segments = 28; cm.rings = 8; cm.cap_top = false; cm.cap_bottom = false
	var pm := ShaderMaterial.new(); pm.shader = _plasma_shader
	pm.set_shader_parameter("power", 0.0)
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi

# ---------- 3D-Teile ----------
const Gfx := preload("res://scripts/gfx.gd")
static var _mats := {}
## Realistische Materialien: weiß lackiertes Metall, Kohlefaser, Stahl, Hitzeschild …
static func m(name: String) -> Material:
	if _mats.is_empty():
		var T := preload("res://scripts/toon.gd")
		var tt := Gfx.tank_textures()
		var white := StandardMaterial3D.new()
		white.albedo_texture = tt[0]; white.normal_enabled = true; white.normal_texture = tt[1]; white.normal_scale = 0.5
		white.roughness_texture = tt[2]; white.roughness = 1.0; white.metallic = 0.0; white.metallic_specular = 0.45
		white.albedo_color = Color(0.92, 0.92, 0.91)
		_mats.tank = white
		_mats.white = W.mat(Color(0.86, 0.86, 0.85), 0.55, 0.0)
		_mats.dark = W.mat(Color(0.10, 0.10, 0.11), 0.6, 0.3)
		_mats.carbon = W.mat(Color(0.07, 0.07, 0.075), 0.45, 0.2)
		_mats.metal = W.mat(Color(0.62, 0.63, 0.64), 0.4, 0.85)
		_mats.copper = W.mat(Color(0.72, 0.45, 0.28), 0.35, 0.9)
		_mats.gold = W.mat(Color(0.75, 0.58, 0.28), 0.35, 0.9)
		_mats.shield = W.mat(Color(0.13, 0.10, 0.08), 0.85, 0.0)
		_mats.shield.emission_enabled = true; _mats.shield.emission = Color(1.0, 0.38, 0.08); _mats.shield.emission_energy_multiplier = 0.0
		_mats.glass = W.mat(Color(0.04, 0.05, 0.06), 0.08, 0.5)
		_mats.chute = W.mat(Color(0.86, 0.36, 0.10), 0.75, 0.0)
		_mats.chute2 = W.mat(Color(0.88, 0.87, 0.84), 0.75, 0.0)
		_mats.black = W.mat(Color(0.06, 0.06, 0.065), 0.5, 0.1)
		for k in ["chute", "chute2"]:
			_mats[k].cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in STAGE_COLORS.size():
			_mats["c%d" % i] = T.plastic(STAGE_COLORS[i], 0.45, 0.2)
	return _mats[name]

static var _bell_mesh: Mesh
static var _bell_tex: Array = []
## Düsenglocke (Ursprung an der Austrittskante, Höhe 1, Radius 1) mit UVs: v=0 Hals, v=1 Austritt
static func _bell() -> MeshInstance3D:
	if _bell_mesh == null:
		var prof := Gfx.bell_profile(0.3, 1.0, 1.0)
		_bell_mesh = Gfx.lathe(prof, null, 40).mesh
		# Anlauffarben: am Hals blau-violett und golden, zum Rand dunkles Grau-Braun
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.12, 0.3, 0.55, 1.0])
		g.colors = PackedColorArray([Color(0.30, 0.26, 0.34), Color(0.45, 0.34, 0.22), Color(0.30, 0.28, 0.27), Color(0.2, 0.19, 0.19), Color(0.13, 0.12, 0.12)])
		var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1); gt.width = 4; gt.height = 64
		var ge := Gradient.new()
		ge.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		ge.colors = PackedColorArray([Color(1.0, 0.55, 0.25), Color(0.9, 0.3, 0.07), Color(0.55, 0.12, 0.02)])
		var et := GradientTexture2D.new(); et.gradient = ge; et.fill_from = Vector2(0, 0); et.fill_to = Vector2(0, 1); et.width = 4; et.height = 64
		_bell_tex = [gt, et]
	var mi := MeshInstance3D.new(); mi.mesh = _bell_mesh
	return mi

static func _bell_mat() -> StandardMaterial3D:
	# eigene Kopie pro Düse, damit sie beim Feuern glühen kann (flight.gd regelt emission_energy_multiplier)
	_bell()
	var b := StandardMaterial3D.new()
	b.albedo_texture = _bell_tex[0]; b.metallic = 0.8; b.roughness = 0.42
	b.cull_mode = BaseMaterial3D.CULL_DISABLED
	b.emission_enabled = true; b.emission = Color(1, 1, 1); b.emission_texture = _bell_tex[1]; b.emission_energy_multiplier = 0.0
	return b

static var _font: FontVariation
static func _label(text: String, size: float, col: Color) -> Label3D:
	if _font == null:
		_font = FontVariation.new(); _font.base_font = load("res://fonts/Baloo2.ttf")
		_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	var l := Label3D.new()
	l.text = text; l.font = _font; l.font_size = 96; l.pixel_size = size / 96.0; l.modulate = col
	l.outline_size = 0; l.double_sided = false; l.shaded = true
	return l

## Blender-Modell laden (models/*.glb)
static var _scenes := {}
static func model(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load("res://models/%s.glb" % name)
	return (_scenes[name] as PackedScene).instantiate()

## Material mit bestimmtem Namen in allen Teilen ersetzen
static func tint(node: Node, mat_name: String, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mm := mi.mesh.surface_get_material(i)
			if mm and mm.resource_name == mat_name:
				mi.set_surface_override_material(i, mat)
	for c in node.get_children():
		tint(c, mat_name, mat)

static func build_capsule() -> Node3D:
	var g := Node3D.new()
	var cap := model("capsule")
	_realistic(cap)
	g.add_child(cap)
	var chute := make_chute()
	g.add_child(chute)
	g.set_meta("chute", chute)
	return g

## Blender-Materialien (früher Spielzeug-Glanz) durch realistische ersetzen
static func _realistic(n: Node) -> void:
	tint(n, "White", m("white"))
	tint(n, "Accent", m("metal"))
	tint(n, "Shield", m("shield"))
	tint(n, "Glass", m("glass"))
	tint(n, "Metal", m("metal"))
	tint(n, "Dark", m("carbon"))

static var _chute_tex: Texture2D
## Fallschirm (eingeklappt), Leinen beginnen bei y=2,8 – orange-weiße Bahnen wie bei echten Kapseln
static func make_chute() -> Node3D:
	var chute := Node3D.new(); chute.name = "Chute"
	if _chute_tex == null:
		var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
		for x in 64:
			for y in 32:
				var gore := (x / 4) % 2 == 0
				var band := y > 20 and y < 24
				var c := Color(0.85, 0.34, 0.09) if gore else Color(0.9, 0.89, 0.86)
				if band:
					c = Color(0.9, 0.89, 0.86) if gore else Color(0.85, 0.34, 0.09)
				img.set_pixel(x, y, c)
		_chute_tex = ImageTexture.create_from_image(img)
	var cm: StandardMaterial3D = m("chute").duplicate()
	cm.albedo_color = Color.WHITE; cm.albedo_texture = _chute_tex
	cm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var canopy := MeshInstance3D.new(); var sm := SphereMesh.new()
	sm.radius = 9.0; sm.height = 7.0; sm.is_hemisphere = true; sm.radial_segments = 32; sm.rings = 10
	canopy.mesh = sm; canopy.material_override = cm; canopy.position.y = 26.0; chute.add_child(canopy)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for k in 16:
		var a := float(k) / 16.0 * TAU
		im.surface_add_vertex(Vector3(0, 2.8, 0)); im.surface_add_vertex(Vector3(cos(a) * 8.6, 26.0, sin(a) * 8.6))
	im.surface_end()
	var lines := MeshInstance3D.new(); lines.mesh = im; lines.material_override = W.mat(Color(0.75, 0.74, 0.7), 1.0, 0.0)
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chute.add_child(lines)
	chute.visible = false; chute.scale = Vector3.ONE * 0.01
	return chute

static var _tank_mesh: Mesh
static var _ring_mesh: Mesh
## Tank-Abschnitt (Höhe TANK_H, Unterkante bei 0): Bleche mit Schweißnähten und Nieten (Textur), Stoßringe aus Metall
static func _tank() -> Node3D:
	if _tank_mesh == null:
		_tank_mesh = Gfx.lathe([Vector2(RC, 0.0), Vector2(RC, TANK_H)], null, 48).mesh
		var tm := TorusMesh.new(); tm.inner_radius = RC - 0.02; tm.outer_radius = RC + 0.045; tm.rings = 48; tm.ring_segments = 6
		_ring_mesh = tm
	var g := Node3D.new()
	var body := MeshInstance3D.new(); body.mesh = _tank_mesh; body.material_override = m("tank"); g.add_child(body)
	for y in [0.04, TANK_H - 0.04]:
		var r := MeshInstance3D.new(); r.mesh = _ring_mesh; r.material_override = m("metal"); r.position.y = y; g.add_child(r)
	return g

static var _band_mesh: Mesh
## schmaler Farbring (Stufenfarbe) – damit man die Stufen auseinanderhält
static func _band(mat: Material, y: float, h := 0.32) -> MeshInstance3D:
	if _band_mesh == null:
		var cm := CylinderMesh.new(); cm.top_radius = RC + 0.012; cm.bottom_radius = RC + 0.012; cm.height = 1.0; cm.radial_segments = 48; cm.rings = 1
		cm.cap_top = false; cm.cap_bottom = false
		_band_mesh = cm
	var mi := MeshInstance3D.new(); mi.mesh = _band_mesh; mi.material_override = mat
	mi.scale.y = h; mi.position.y = y
	return mi

static func build_stage(s: Dictionary, color_idx: int, idx: int) -> Node3D:
	var g := Node3D.new()
	var e: Dictionary = ENGINES[s.engine]
	var stripe := m("c%d" % ((color_idx + idx) % STAGE_COLORS.size()))
	var top: float = e.h + s.tanks * TANK_H
	# Triebwerksteil: dunkle Schubstruktur, darunter die Düse mit Anlauffarben
	var mount := model("mount"); mount.position.y = e.h - 0.6; g.add_child(mount)
	tint(mount, "Dark", m("carbon"))
	var bell_mat := _bell_mat()
	var bell := _bell(); bell.material_override = bell_mat
	bell.scale = Vector3(e.bell, e.h - 0.5, e.bell); g.add_child(bell)
	var throat := W.cyl(e.bell * 0.36, e.bell * 0.3, 0.55, m("dark"), 16); throat.position.y = e.h - 0.5 + 0.2; g.add_child(throat)
	var flame := make_flame(e.bell); flame.name = "Flame"; g.add_child(flame)
	g.set_meta("flame", flame)
	g.set_meta("bell_mat", bell_mat)
	for i in s.tanks:
		var t := _tank(); t.position.y = e.h + i * TANK_H; g.add_child(t)
	# Stufenfarbe als schmaler Ring oben, Name in schwarzer Schablonenschrift
	g.add_child(_band(stripe, top - 0.45))
	var name_l := _label("PAUL" if idx == 0 else "PAUL %d" % (idx + 1), 0.62, Color(0.06, 0.06, 0.07))
	name_l.rotation = Vector3(0, 0, PI / 2.0)
	name_l.position = Vector3(0, e.h + s.tanks * TANK_H * 0.55, RC + 0.02)
	g.add_child(name_l)
	var dec := model("decoupler"); dec.position.y = top; g.add_child(dec)
	tint(dec, "Dark", m("carbon")); tint(dec, "Accent", m("metal"))
	if s.get("fins", false):
		for k in 4:
			var a := (k + 0.5) / 4.0 * TAU
			var holder := Node3D.new(); holder.rotation.y = -a
			var fin := model("fin"); fin.position = Vector3(RC * 0.92, e.h + 0.1, 0)
			tint(fin, "Paint", m("white"))
			holder.add_child(fin); g.add_child(holder)
	var nb: int = s.get("boosters", 0)
	if nb > 0:
		var boosters := Node3D.new(); boosters.name = "Boosters"
		var flames := []
		for k in nb:
			var a := float(k) / nb * TAU
			var bg := Node3D.new()
			var bm := model("booster"); bg.add_child(bm)
			tint(bm, "White", m("white"))
			tint(bm, "Paint", stripe)
			tint(bm, "Accent", m("dark"))
			tint(bm, "Dark", _bell_mat())
			for yy in [2.2, 8.0]:
				var strut := W.box(Vector3(0.12, 0.12, 0.45), m("metal")); strut.rotation.y = -a
				strut.position = Vector3(-cos(a), 0, -sin(a)) * (BOOSTER.r + 0.05) + Vector3(0, yy, 0); bg.add_child(strut)
			var fl := make_flame(BOOSTER.r * 0.78); bg.add_child(fl); flames.append(fl)
			bg.position = Vector3(cos(a) * (RC + BOOSTER.r + 0.05), e.h * 0.3, sin(a) * (RC + BOOSTER.r + 0.05))
			boosters.add_child(bg)
		boosters.set_meta("flames", flames)
		g.add_child(boosters)
		g.set_meta("boosters", boosters)
	g.set_meta("h", e.h + s.tanks * TANK_H + DEC_H)
	return g

## Ganze Rakete für die Werft, Unterkante bei y=0
static func build_rocket(d: Dictionary) -> Node3D:
	var g := Node3D.new()
	var y := 0.0
	var stages := []
	for i in d.stages.size():
		var sg := build_stage(d.stages[i], d.get("color", 0), i)
		sg.position.y = y; y += sg.get_meta("h"); g.add_child(sg); stages.append(sg)
	var cap := build_top(d); cap.position.y = y; g.add_child(cap)
	y += top_h(d)
	g.set_meta("stages", stages)
	g.set_meta("h", y)
	return g
