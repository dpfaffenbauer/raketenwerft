extends RefCounted
## Figuren und Grundmaterialien im realistischen Look (früher Vinyl-Spielzeug; Funktionsnamen bleiben gleich,
## damit andere Skripte weiter funktionieren).

static var _mats := {}

## Lackierte Oberfläche in einer Farbe (seidenmatter Industrielack statt Spielzeug-Plastik).
## coat wird nur noch als „etwas glatter“ gedeutet – keine Klarlackschicht, kein Randlicht.
static func plastic(c: Color, rough := 0.38, coat := 0.6) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [c.to_html(), rough, coat]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	# satte Spielzeugfarben etwas zurücknehmen
	var hsv := c
	m.albedo_color = Color.from_hsv(hsv.h, hsv.s * 0.82, hsv.v * 0.92, c.a)
	m.roughness = clampf(rough + 0.22 - coat * 0.1, 0.25, 0.95); m.metallic = 0.0
	m.metallic_specular = 0.45
	_mats[key] = m
	return m

## Metall (Stahl, Aluminium): rauh oder blank
static func metal(c: Color, rough := 0.45) -> StandardMaterial3D:
	var key := "m_%s_%s" % [c.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = 0.85
	_mats[key] = m
	return m

static func sphere(r: float, m: Material, seg := 32) -> MeshInstance3D:
	var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2.0; sm.radial_segments = seg; sm.rings = seg / 2
	var mi := MeshInstance3D.new(); mi.mesh = sm; mi.material_override = m
	return mi

static func capsule(r: float, h: float, m: Material) -> MeshInstance3D:
	var cm := CapsuleMesh.new(); cm.radius = r; cm.height = maxf(h, r * 2.0); cm.radial_segments = 24; cm.rings = 8
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = m
	return mi

static func torus(inner: float, outer: float, m: Material) -> MeshInstance3D:
	var tm := TorusMesh.new(); tm.inner_radius = inner; tm.outer_radius = outer; tm.rings = 32; tm.ring_segments = 12
	var mi := MeshInstance3D.new(); mi.mesh = tm; mi.material_override = m
	return mi

## Astronaut Paul im Raumanzug (Blender-Modell tools/make_paul.py, ca. 1,8 hoch, Füße bei y=0)
static func astronaut() -> Node3D:
	var g := Node3D.new()
	var p: Node3D = (load("res://models/paul.glb") as PackedScene).instantiate()
	p.scale = Vector3.ONE * 0.78
	g.add_child(p)
	var bubble := p.find_child("Bubble", true, false) as MeshInstance3D
	if bubble:   # Glashelm: kein Schatten aufs Gesicht, spiegelt wie Polycarbonat
		bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gm := StandardMaterial3D.new()
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_color = Color(0.85, 0.9, 0.95, 0.08)
		gm.roughness = 0.04; gm.metallic_specular = 1.0
		gm.rim_enabled = true; gm.rim = 0.35; gm.rim_tint = 0.0
		bubble.material_override = gm
	var visor := p.find_child("Visor", true, false) as MeshInstance3D
	if visor:    # goldbedampftes Sonnenvisier: spiegelt, wirft keinen Schatten aufs Gesicht
		visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vm := StandardMaterial3D.new()
		vm.albedo_color = Color(0.86, 0.64, 0.30); vm.metallic = 1.0; vm.roughness = 0.12
		vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; vm.albedo_color.a = 0.92
		visor.material_override = vm
	g.set_meta("head", p.find_child("Head", true, false))
	g.set_meta("arm_r", p.find_child("ArmR", true, false))
	g.set_meta("arm_l", p.find_child("ArmL", true, false))
	return g

## Sanfte Animation (winken / wippen)
static func animate(g: Node3D, t: float, wave := true) -> void:
	var head: Node3D = g.get_meta("head")
	if head:
		head.rotation.z = sin(t * 1.3) * 0.06
		head.rotation.x = sin(t * 0.9) * 0.04
	var ar: Node3D = g.get_meta("arm_r")
	if ar:
		ar.rotation.z = (2.6 + sin(t * 7.0) * 0.35) if wave else (0.25 + sin(t * 1.5) * 0.05)
	var al: Node3D = g.get_meta("arm_l")
	if al:
		al.rotation.z = -0.25 - sin(t * 1.5) * 0.05

## Hintergrund: große Kuppel mit dunklem Hallen-Verlauf (wird nur noch als Notbehelf benutzt)
static func studio_backdrop() -> MeshInstance3D:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_front;
varying vec3 lp;
void vertex(){ lp = VERTEX; }
void fragment(){
	float t = clamp(normalize(lp).y * 0.9 + 0.35, 0.0, 1.0);
	vec3 top = vec3(0.10, 0.11, 0.12);
	vec3 bot = vec3(0.05, 0.05, 0.06);
	ALBEDO = mix(bot, top, t);
}
"""
	var m := ShaderMaterial.new(); m.shader = sh
	var s := sphere(400.0, m, 48)
	return s
