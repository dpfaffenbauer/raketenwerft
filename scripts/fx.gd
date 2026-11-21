extends RefCounted
## Effekte im realistischen Look: beleuchteter Rauch (Abgaswolken, Startwolke, Explosionsrauch, Haufenwolken),
## Feuerbälle, Funken, Druckwelle, Trümmer und Lichtblitz.
##
## Rauch = Kärtchen, die immer zur Kamera schauen. Die Textur hat statt Farbe eine „Wölbung“ (Normalen) –
## so kann der Shader jede Rauchflocke wie eine echte Quellwolke von der Sonne beleuchten:
## Sonnenseite hell, Schattenseite grau-bläulich, Ränder vom Gegenlicht leuchtend.
## Die Textur wird beim Start einmal auf der Grafikkarte gerechnet (4 verschiedene Flocken in einem 2×2-Atlas).

const Q := preload("res://scripts/quality.gd")

static var _tex: ImageTexture
static var _shader: Shader
static var _ring_shader: Shader
static var _mats: Array[ShaderMaterial] = []
static var sun_dir := Vector3(0.5, 0.74, -0.45).normalized()
static var sun_energy := 1.0
static var ambient := Color(0.42, 0.48, 0.58)

const NOISE := preload("res://scripts/world.gd").NOISE

const BAKE := """
shader_type canvas_item;
render_mode blend_disabled;
%s
float fbm(vec3 p){ float s = 0.0, a = 0.5; for (int i = 0; i < 3; i++){ s += a * snoise(p); p = p * 2.07 + 7.1; a *= 0.5; } return s; }
float hgt(vec2 uv, float seed){
	float h = -1.0;
	for (int i = 0; i < 9; i++) {
		float fi = float(i);
		vec2 c = (vec2(fract(sin(seed * 12.9 + fi * 78.2) * 43758.5), fract(sin(seed * 39.3 + fi * 11.1) * 24634.6)) * 2.0 - 1.0) * vec2(0.42, 0.36);
		float r = 0.22 + 0.2 * fract(sin(seed * 7.7 + fi * 3.3) * 9631.1);
		if (i == 0) { c = vec2(0.0, 0.05); r = 0.5; }
		c.y -= 0.08 * (1.0 - r);
		float d = length(uv - c);
		h = max(h, sqrt(max(r * r - d * d, 0.0)) - 0.02);
	}
	vec3 q = vec3(uv * 2.6, seed * 3.7);
	float n = fbm(q) * 0.16 + snoise(q * 4.0 + 2.0) * 0.02;
	return h + n * smoothstep(-0.2, 0.2, h) - 0.03;
}
void fragment(){
	vec2 cell = floor(UV * 2.0);
	vec2 uv = fract(UV * 2.0) * 2.0 - 1.0;
	uv.y = -uv.y;
	float seed = cell.x + cell.y * 2.0 + 1.0;
	float e = 0.012;
	float h = hgt(uv, seed);
	float hx = hgt(uv + vec2(e, 0.0), seed);
	float hy = hgt(uv + vec2(0.0, e), seed);
	vec3 n = normalize(vec3(-(hx - h) / e, -(hy - h) / e, 1.3));
	if (h < 0.0) n = vec3(0.0, 0.0, 1.0);
	float a = smoothstep(-0.04, 0.42, h) * smoothstep(1.0, 0.9, max(abs(uv.x), abs(uv.y)));
	COLOR = vec4(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, clamp(h * 1.6, 0.0, 1.0), a);
}
"""

## Rauch-/Feuer-Shader. COLOR.rgb = Rauchfarbe, COLOR.a = Deckkraft (aus dem Farbverlauf der Partikel).
## fire > 0: junge Flocken glühen (Feuerball), danach werden sie zu dunklem Rauch.
## glow: orange Unterlicht von der Flamme (Startwolke wird von unten angestrahlt).
const SMOKE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.5, 0.74, -0.45);
uniform float sun_energy = 1.0;
uniform vec3 ambient = vec3(0.42, 0.48, 0.58);
uniform float fire = 0.0;
uniform vec3 fire_col = vec3(1.0, 0.32, 0.04);
uniform vec3 glow = vec3(0.0);
uniform float glow_age = 0.25;
uniform float density = 1.0;
varying float age;
varying float cellf;
void vertex(){
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float an = INSTANCE_CUSTOM.x;
	mw = mw * mat4(vec4(cos(an), -sin(an), 0.0, 0.0), vec4(sin(an), cos(an), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mw * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	age = INSTANCE_CUSTOM.y;
	cellf = floor(fract(INSTANCE_CUSTOM.z * 7.31 + float(INSTANCE_ID) * 0.37) * 4.0);
	UV = UV * 0.5 + vec2(mod(cellf, 2.0), floor(cellf / 2.0)) * 0.5;
}
void fragment(){
	vec4 t = texture(atlas, UV);
	vec2 nxy = t.rg * 2.0 - 1.0;
	float thick = t.b;
	float an = 0.0;
	vec3 nq = vec3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.0)));
	vec3 L = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	float ndl = dot(nq, L);
	// weiche Beleuchtung: Sonnenseite hell, abgewandte Seite nicht ganz schwarz (Licht dringt durch)
	float diff = clamp(ndl * 0.6 + 0.45, 0.0, 1.0);
	float back = pow(clamp(-L.z, 0.0, 1.0), 4.0) * (1.0 - t.a * 0.7);   // Gegenlicht an dünnen Rändern
	vec3 base = COLOR.rgb;
	vec3 c = base * (ambient * (0.5 + 0.5 * nq.y) + vec3(1.0, 0.96, 0.9) * sun_energy * (diff * 1.0 + back * 0.8));
	c *= 1.0 - 0.15 * thick * (1.0 - diff);
	// Feuer: junge Flocken glühen, innen heißer
	if (fire > 0.0) {
		float hot = (1.0 - smoothstep(0.08, 0.4, age)) * fire;
		vec3 fc = mix(fire_col, vec3(1.0, 0.72, 0.3), smoothstep(0.35, 0.9, thick) * (1.0 - smoothstep(0.0, 0.2, age)));
		// Rand der Flocke kühler und rußig, Mitte heiß
		fc = mix(vec3(0.25, 0.08, 0.02), fc, smoothstep(0.05, 0.5, thick));
		c = mix(c, fc * (1.6 + 3.0 * thick) * (1.0 - smoothstep(0.1, 0.45, age)), hot);
	}
	c += glow * (1.0 - smoothstep(0.0, glow_age, age)) * (0.5 + thick);
	ALBEDO = c;
	// (keine weichen Kanten über die Tiefen-Textur: die stört auf Metal die 2D-Oberfläche)
	ALPHA = clamp(t.a * COLOR.a * density, 0.0, 1.0);
}
"""

## Druckwelle: heller Ring, der sich ausdehnt und verblasst (k = 0..1 über eine Uniform)
const RING := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float k = 0.0;
uniform vec3 col = vec3(1.0, 0.8, 0.55);
void fragment(){
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float ring = smoothstep(0.7, 0.93, r) * smoothstep(1.0, 0.95, r);
	float fill = smoothstep(1.0, 0.0, r) * 0.25;
	ALBEDO = col * (ring * 1.1 + fill * 0.6) * (1.0 - k) * (1.0 - k);
}
"""

## Rauch-Atlas (wird beim Start auf der Grafikkarte gerechnet, bis dahin ein weicher Platzhalter)
static func smoke_atlas() -> ImageTexture:
	if _tex == null:
		var s := 64
		var img := Image.create(s, s, true, Image.FORMAT_RGBA8)
		for y in s:
			for x in s:
				var u := fposmod(x * 2.0 / s, 1.0) * 2.0 - 1.0
				var v := fposmod(y * 2.0 / s, 1.0) * 2.0 - 1.0
				var d := Vector2(u, v).length()
				var a := clampf((1.0 - d) * 2.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(u * 0.5 + 0.5, -v * 0.5 + 0.5, a, a * a))
		img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
	return _tex

## Atlas mit der Grafikkarte rechnen (einmal beim Start, braucht ein Elternteil im Baum)
static func bake(parent: Node) -> void:
	smoke_atlas()
	if DisplayServer.get_name() == "headless":
		return
	var size := 512 if Q.level <= 1 else 1024
	var vp := SubViewport.new()
	vp.size = Vector2i(size, size); vp.disable_3d = true; vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new(); rect.size = Vector2(size, size)
	var m := ShaderMaterial.new(); var sh := Shader.new(); sh.code = BAKE % NOISE; m.shader = sh
	rect.material = m
	vp.add_child(rect)
	parent.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGBA8)
	if "--dumpmaps" in OS.get_cmdline_user_args():
		img.save_png("user://smoke.png")
	img.generate_mipmaps()
	_tex.set_image(img)

## Material für Rauch-Partikel. tint: Grundfarbe der Flocken (über COLOR mal Farbverlauf).
static func smoke_material(fire := 0.0, glow := Color.BLACK, glow_age := 0.25) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new(); _shader.code = SMOKE
	var m := ShaderMaterial.new(); m.shader = _shader
	m.set_shader_parameter("atlas", smoke_atlas())
	m.set_shader_parameter("fire", fire)
	m.set_shader_parameter("glow", Vector3(glow.r, glow.g, glow.b))
	m.set_shader_parameter("glow_age", glow_age)
	_apply_light(m)
	_mats.append(m)
	return m

static func _apply_light(m: ShaderMaterial) -> void:
	m.set_shader_parameter("sun_dir", sun_dir)
	m.set_shader_parameter("sun_energy", sun_energy)
	m.set_shader_parameter("ambient", Vector3(ambient.r, ambient.g, ambient.b))

## Licht für alle Rauch-Materialien (von world.update_world, nur bei Änderung)
static func set_light(dir: Vector3, energy: float, amb: Color) -> void:
	if dir.is_equal_approx(sun_dir) and absf(energy - sun_energy) < 0.01 and amb.is_equal_approx(ambient):
		return
	sun_dir = dir; sun_energy = energy; ambient = amb
	var keep: Array[ShaderMaterial] = []
	for m in _mats:
		if m.get_reference_count() > 1:
			_apply_light(m); keep.append(m)
	_mats = keep

## Rauchwolke als GPU-Partikel (Kärtchen-Quad mit dem Rauch-Material)
static func smoke_particles(amount: int, life: float, mat: ShaderMaterial) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount; p.lifetime = life; p.local_coords = false; p.emitting = false
	p.interpolate = true; p.fract_delta = true
	p.visibility_aabb = AABB(Vector3(-1e6, -1e6, -1e6), Vector3(2e6, 2e6, 2e6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_order = GPUParticles3D.DRAW_ORDER_REVERSE_LIFETIME
	var qm := QuadMesh.new(); qm.size = Vector2.ONE; qm.material = mat
	p.draw_pass_1 = qm
	return p

## Farbverlauf (Deckkraft über die Lebenszeit) als Textur für ParticleProcessMaterial
static func ramp(points: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(points.map(func(p): return p[0]))
	g.colors = PackedColorArray(points.map(func(p): return p[1]))
	var gt := GradientTexture1D.new(); gt.gradient = g
	return gt

static func curve(points: Array, max_v := 1.0) -> CurveTexture:
	var c := Curve.new(); c.max_value = max_v
	for p in points:
		c.add_point(Vector2(p[0], p[1]))
	var ct := CurveTexture.new(); ct.curve = c
	return ct

# =====================================================================
#  Explosion
# =====================================================================
static var _spark_mat: StandardMaterial3D
static var _glow_tex: Texture2D

## weicher, runder Lichtfleck (für Blitz und Leuchten)
static func _glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.15, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new(); t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); t.width = 128; t.height = 128
		_glow_tex = t
	return _glow_tex
static var _chunk_mesh: Mesh

## Große Explosion an pos (Weltkoordinaten). up = Richtung „oben“ (vom Erdmittelpunkt weg), k = Größe (1 = Rakete).
## Feuerball, Lichtblitz, Druckwelle, Rauchsäule, glühende Trümmer, Funken. Räumt sich selbst auf.
static func explosion(parent: Node3D, pos: Vector3, up: Vector3, k := 1.0, ground := true) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up.normalized())), pos)
	var pq: float = Q.v("particles")
	# 1) Lichtblitz
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.4); flash.omni_range = 120.0 * k; flash.light_energy = 0.0
	flash.omni_attenuation = 1.2; flash.shadow_enabled = false
	flash.position = Vector3(0, 6.0 * k, 0)
	root.add_child(flash)
	var tw := root.create_tween()
	tw.tween_property(flash, "light_energy", 28.0, 0.05)
	tw.tween_property(flash, "light_energy", 6.0, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(flash, "light_energy", 0.0, 2.5)
	# Blitz: grelles, weiches Leuchten, das schnell wächst und verblasst (Kärtchen zur Kamera)
	var fb := MeshInstance3D.new(); var qf := QuadMesh.new(); qf.size = Vector2(2, 2); fb.mesh = qf
	var fbm := StandardMaterial3D.new(); fbm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fbm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; fbm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fbm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; fbm.billboard_keep_scale = true
	fbm.no_depth_test = true; fbm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fbm.albedo_texture = _glow_texture(); fbm.albedo_color = Color(3.0, 2.2, 1.3, 1.0)
	fb.material_override = fbm; fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fb.position = Vector3(0, 4.0 * k, 0); fb.scale = Vector3.ONE * 4.0 * k
	root.add_child(fb)
	var tw2 := root.create_tween().set_parallel()
	tw2.tween_property(fb, "scale", Vector3.ONE * 30.0 * k, 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw2.tween_property(fbm, "albedo_color", Color(1.0, 0.4, 0.1, 0.0), 0.5)
	# 2) Druckwelle am Boden
	if ground:
		var ring := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(2, 2); ring.mesh = pm
		if _ring_shader == null:
			_ring_shader = Shader.new(); _ring_shader.code = RING
		var rm := ShaderMaterial.new(); rm.shader = _ring_shader
		ring.material_override = rm; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0, 0.6, 0); ring.scale = Vector3.ONE * 3.0 * k
		root.add_child(ring)
		var tw3 := root.create_tween().set_parallel()
		tw3.tween_property(ring, "scale", Vector3(55.0, 1.0, 55.0) * k, 1.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw3.tween_method(func(v: float): rm.set_shader_parameter("k", v), 0.0, 1.0, 1.1)
	# 3) Feuerball: viele glühende Flocken, die schnell aufquellen und zu schwarzem Rauch werden
	var fire := smoke_particles(maxi(14, int(90 * pq)), 2.6, smoke_material(1.0))
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; fpm.emission_sphere_radius = 3.0 * k
	fpm.direction = Vector3(0, 1, 0); fpm.spread = 75.0
	fpm.initial_velocity_min = 10.0 * k; fpm.initial_velocity_max = 30.0 * k
	fpm.gravity = Vector3(0, 3.0, 0); fpm.damping_min = 6.0; fpm.damping_max = 10.0
	fpm.angle_min = 0.0; fpm.angle_max = 360.0; fpm.angular_velocity_min = -25.0; fpm.angular_velocity_max = 25.0
	fpm.scale_min = 13.0 * k; fpm.scale_max = 22.0 * k
	fpm.scale_curve = curve([[0.0, 0.55], [0.12, 0.95], [1.0, 1.7]], 2.0)
	fpm.color_ramp = ramp([[0.0, Color(0.16, 0.15, 0.14, 1.0)], [0.5, Color(0.2, 0.19, 0.18, 0.9)], [1.0, Color(0.3, 0.29, 0.28, 0.0)]])
	fire.process_material = fpm
	fire.one_shot = true; fire.explosiveness = 0.92; fire.lifetime = 2.6
	root.add_child(fire)
	fire.position = Vector3(0, 2.0 * k, 0)
	fire.emitting = true
	# 4) Rauchsäule: steigt lange auf und wird breit
	var col := smoke_particles(maxi(10, int(60 * pq)), 9.0, smoke_material(0.35, Color(1.0, 0.45, 0.12) * 2.0, 0.12))
	var cpm := ParticleProcessMaterial.new()
	cpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; cpm.emission_sphere_radius = 4.0 * k
	cpm.direction = Vector3(0, 1, 0); cpm.spread = 18.0
	cpm.initial_velocity_min = 10.0 * k; cpm.initial_velocity_max = 22.0 * k
	cpm.gravity = Vector3(0, 1.5, 0); cpm.damping_min = 0.8; cpm.damping_max = 1.6
	cpm.angle_min = 0.0; cpm.angle_max = 360.0; cpm.angular_velocity_min = -10.0; cpm.angular_velocity_max = 10.0
	cpm.scale_min = 10.0 * k; cpm.scale_max = 16.0 * k
	cpm.scale_curve = curve([[0.0, 0.4], [0.3, 1.0], [1.0, 2.2]], 2.5)
	cpm.color_ramp = ramp([[0.0, Color(0.14, 0.13, 0.12, 0.0)], [0.06, Color(0.15, 0.14, 0.13, 0.95)], [0.6, Color(0.26, 0.25, 0.24, 0.6)], [1.0, Color(0.38, 0.37, 0.36, 0.0)]])
	cpm.turbulence_enabled = true; cpm.turbulence_noise_strength = 2.0; cpm.turbulence_noise_scale = 8.0
	cpm.turbulence_influence_min = 0.02; cpm.turbulence_influence_max = 0.08
	col.process_material = cpm
	col.one_shot = true; col.explosiveness = 0.55
	root.add_child(col)
	col.position = Vector3(0, 3.0 * k, 0)
	col.emitting = true
	# 5) Bodenwolke: Staub, der flach zur Seite rollt
	if ground:
		var dust := smoke_particles(maxi(8, int(40 * pq)), 5.0, smoke_material(0.0))
		var dpm := ParticleProcessMaterial.new()
		dpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		dpm.emission_ring_axis = Vector3(0, 1, 0); dpm.emission_ring_radius = 4.0 * k; dpm.emission_ring_inner_radius = 1.0; dpm.emission_ring_height = 1.0
		dpm.direction = Vector3(1, 0.15, 0); dpm.spread = 180.0; dpm.flatness = 0.9
		dpm.initial_velocity_min = 25.0 * k; dpm.initial_velocity_max = 45.0 * k
		dpm.damping_min = 9.0; dpm.damping_max = 14.0; dpm.gravity = Vector3(0, 0.6, 0)
		dpm.angle_min = 0.0; dpm.angle_max = 360.0
		dpm.scale_min = 7.0 * k; dpm.scale_max = 12.0 * k
		dpm.scale_curve = curve([[0.0, 0.5], [1.0, 1.8]], 2.0)
		dpm.color_ramp = ramp([[0.0, Color(0.55, 0.5, 0.44, 0.0)], [0.08, Color(0.55, 0.5, 0.44, 0.8)], [1.0, Color(0.6, 0.56, 0.5, 0.0)]])
		dust.process_material = dpm
		dust.one_shot = true; dust.explosiveness = 0.95
		root.add_child(dust)
		dust.emitting = true
	# 6) Trümmer: glühende Brocken auf Wurfparabeln, mit Rauchspur
	var chunks := CPUParticles3D.new()
	if _chunk_mesh == null:
		var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.2, 0.7)
		var cm := StandardMaterial3D.new(); cm.albedo_color = Color(0.12, 0.12, 0.13); cm.roughness = 0.8; cm.metallic = 0.4
		cm.emission_enabled = true; cm.emission = Color(1.0, 0.32, 0.06); cm.emission_energy_multiplier = 0.7
		bm.material = cm; _chunk_mesh = bm
	chunks.mesh = _chunk_mesh
	chunks.amount = maxi(10, int(40 * pq)); chunks.one_shot = true; chunks.explosiveness = 1.0; chunks.lifetime = 4.0
	chunks.local_coords = false
	chunks.direction = Vector3(0, 1, 0); chunks.spread = 70.0
	chunks.initial_velocity_min = 18.0 * sqrt(k); chunks.initial_velocity_max = 48.0 * sqrt(k)
	chunks.gravity = Vector3(0, -24.0, 0)
	chunks.angular_velocity_min = -720.0; chunks.angular_velocity_max = 720.0
	chunks.angle_min = 0.0; chunks.angle_max = 360.0
	chunks.scale_amount_min = 0.3 * k; chunks.scale_amount_max = 1.1 * k
	chunks.particle_flag_rotate_y = true
	chunks.visibility_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	root.add_child(chunks)
	chunks.position = Vector3(0, 2.0 * k, 0)
	chunks.emitting = true
	# 7) Funken: helle, schnelle Striche
	var sparks := CPUParticles3D.new()
	var qm := QuadMesh.new(); qm.size = Vector2(0.07, 1.1)
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; _spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y; _spark_mat.billboard_keep_scale = true
		_spark_mat.vertex_color_use_as_albedo = true
		_spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.material = _spark_mat
	sparks.mesh = qm
	sparks.amount = maxi(20, int(90 * pq)); sparks.one_shot = true; sparks.explosiveness = 0.95; sparks.lifetime = 1.6
	sparks.local_coords = false
	sparks.direction = Vector3(0, 1, 0); sparks.spread = 85.0
	sparks.initial_velocity_min = 25.0 * sqrt(k); sparks.initial_velocity_max = 80.0 * sqrt(k)
	sparks.gravity = Vector3(0, -20.0, 0); sparks.damping_min = 1.0; sparks.damping_max = 3.0
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = 0.6 * k; sparks.scale_amount_max = 1.6 * k
	var sg := Gradient.new(); sg.set_color(0, Color(2.4, 1.2, 0.4)); sg.set_color(1, Color(0.9, 0.2, 0.03, 0.0))
	sparks.color_ramp = sg
	sparks.visibility_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	root.add_child(sparks)
	sparks.position = Vector3(0, 2.0 * k, 0)
	sparks.emitting = true
	root.get_tree().create_timer(12.0, false).timeout.connect(root.queue_free)
	return root
