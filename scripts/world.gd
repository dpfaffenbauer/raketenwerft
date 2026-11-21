extends Node3D
## Die Welt: Erde, Bodenstück, Wolken, Atmosphäre, Sternenhimmel, Sonne, Mond, Startplatz, Bergungsschiff.
## Physik-Ebene = x/y-Ebene, Erdmittelpunkt im Ursprung, z zeigt aus der Bahnebene heraus.
##
## Realistischer Look wie auf Satellitenfotos: Die großen Dinge (Kontinente, Klimazonen, Gebirge, Wolkenfelder,
## Lichter der Städte) werden beim Start EINMAL auf der Grafikkarte in zwei Kartentexturen gerechnet („gebacken“).
## Pro Bild liest der Shader nur noch die Karten und rechnet aus der Nähe ein paar feine Details dazu –
## das spart auf dem iPad sehr viel Zeit gegenüber Rauschen pro Bildpunkt.

const P := preload("res://scripts/phys.gd")
const Q := preload("res://scripts/quality.gd")
const Fx := preload("res://scripts/fx.gd")

var planet: MeshInstance3D
var patch: MeshInstance3D
var clouds: MeshInstance3D
var atmosphere: MeshInstance3D
var moon: MeshInstance3D
var pad: Node3D
var pad_arm: Node3D
var ship: Node3D
var sun_light: DirectionalLight3D
var env: Environment
var mats := {}
var _time := 0.0
var _scenery_mm: Array[MultiMeshInstance3D] = []
var _pad_lights: Array[SpotLight3D] = []
var baked := false

const NOISE := """
vec3 mod289_3(vec3 x){ return x - floor(x * (1.0/289.0)) * 289.0; }
vec4 mod289_4(vec4 x){ return x - floor(x * (1.0/289.0)) * 289.0; }
vec4 permute4(vec4 x){ return mod289_4(((x*34.0)+1.0)*x); }
vec4 tis4(vec4 r){ return 1.79284291400159 - 0.85373472095314 * r; }
float snoise(vec3 v){
	vec2 C = vec2(1.0/6.0, 1.0/3.0);
	vec4 D = vec4(0.0, 0.5, 1.0, 2.0);
	vec3 i = floor(v + dot(v, C.yyy));
	vec3 x0 = v - i + dot(i, C.xxx);
	vec3 g = step(x0.yzx, x0.xyz);
	vec3 l = 1.0 - g;
	vec3 i1 = min(g.xyz, l.zxy);
	vec3 i2 = max(g.xyz, l.zxy);
	vec3 x1 = x0 - i1 + C.xxx;
	vec3 x2 = x0 - i2 + C.yyy;
	vec3 x3 = x0 - D.yyy;
	i = mod289_3(i);
	vec4 p = permute4(permute4(permute4(i.z + vec4(0.0, i1.z, i2.z, 1.0)) + i.y + vec4(0.0, i1.y, i2.y, 1.0)) + i.x + vec4(0.0, i1.x, i2.x, 1.0));
	float n_ = 0.142857142857;
	vec3 ns = n_ * D.wyz - D.xzx;
	vec4 j = p - 49.0 * floor(p * ns.z * ns.z);
	vec4 x_ = floor(j * ns.z);
	vec4 y_ = floor(j - 7.0 * x_);
	vec4 x = x_ * ns.x + ns.yyyy;
	vec4 y = y_ * ns.x + ns.yyyy;
	vec4 h = 1.0 - abs(x) - abs(y);
	vec4 b0 = vec4(x.xy, y.xy);
	vec4 b1 = vec4(x.zw, y.zw);
	vec4 s0 = floor(b0) * 2.0 + 1.0;
	vec4 s1 = floor(b1) * 2.0 + 1.0;
	vec4 sh = -step(h, vec4(0.0));
	vec4 a0 = b0.xzyw + s0.xzyw * sh.xxyy;
	vec4 a1 = b1.xzyw + s1.xzyw * sh.zzww;
	vec3 p0 = vec3(a0.xy, h.x);
	vec3 p1 = vec3(a0.zw, h.y);
	vec3 p2 = vec3(a1.xy, h.z);
	vec3 p3 = vec3(a1.zw, h.w);
	vec4 norm = tis4(vec4(dot(p0,p0), dot(p1,p1), dot(p2,p2), dot(p3,p3)));
	p0 *= norm.x; p1 *= norm.y; p2 *= norm.z; p3 *= norm.w;
	vec4 m = max(0.6 - vec4(dot(x0,x0), dot(x1,x1), dot(x2,x2), dot(x3,x3)), 0.0);
	m = m * m;
	return 42.0 * dot(m*m, vec4(dot(p0,x0), dot(p1,x1), dot(p2,x2), dot(p3,x3)));
}
"""

## Kugel-Koordinaten -> Kartenposition (Länge um z, Breite = z). Kanten-sichere Ableitungen gegen die Naht.
const SPH := """
vec2 sph_uv(vec3 p){ return vec2(atan(p.y, p.x) * 0.15915494 + 0.5, 0.5 - asin(clamp(p.z, -1.0, 1.0)) * 0.31830989); }
void sph_grad(vec2 uv, out vec2 dx, out vec2 dy){
	vec2 u2 = vec2(fract(uv.x + 0.5), uv.y);
	dx = dFdx(uv); dy = dFdy(uv);
	vec2 dx2 = dFdx(u2); vec2 dy2 = dFdy(u2);
	if (abs(dx2.x) < abs(dx.x)) dx.x = dx2.x;
	if (abs(dy2.x) < abs(dy.x)) dy.x = dy2.x;
}
"""

## Lichtstreuung in der Luft (vereinfacht): Blau streut stärker als Rot, darum ist der Himmel blau
## und die Sonne am Horizont orange. od = durchquerte Luft in „Säulen“ (1 = einmal senkrecht durch).
const AIR := """
const vec3 BETA_R = vec3(0.16, 0.37, 0.86);
const float BETA_M = 0.09;
vec3 sun_tint(float mu){
	// Sonnenlicht nach dem Weg durch die Luft (tief stehende Sonne -> orange)
	float am = 1.0 / max(mu + 0.13, 0.035);
	return exp(-(BETA_R + BETA_M) * min(am, 40.0) * 0.6);
}
"""

func _bake_shader() -> String:
	return """
shader_type canvas_item;
render_mode blend_disabled;
uniform int pass_id = 0;
""" + NOISE + P.land_glsl() + """
float fbm(vec3 p, int oct){ float s = 0.0, a = 0.5; for (int i = 0; i < oct; i++){ s += a * snoise(p); p = p * 2.03 + 11.7; a *= 0.5; } return s; }
float ridged(vec3 p, int oct){ float s = 0.0, a = 0.5; for (int i = 0; i < oct; i++){ float r = 1.0 - abs(snoise(p)); s += a * r * r; p = p * 2.1 + 5.3; a *= 0.5; } return s; }
void fragment(){
	float lon = (UV.x - 0.5) * 6.2831853;
	float lat = (0.5 - UV.y) * 3.14159265;
	vec3 p = vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat));
	float alat = abs(lat);
	float f = landF(p);
	// Höhe: Landesinneres etwas höher, dazu Gebirgsketten (gratige Rauschfunktion)
	float rid = ridged(p * 5.0 + 3.1, 5);
	float mtn = smoothstep(0.12, 0.85, f) * smoothstep(0.35, 0.75, snoise(p * 2.2 + 9.0) * 0.5 + 0.5 + rid * 0.25) * rid;
	float h = clamp(max(f, 0.0) * 0.22 + mtn * 0.95, 0.0, 1.0);
	if (pass_id == 0) {
		vec3 col;
		if (f < 0.0) {
			// Meer: Schelf türkis, Tiefsee dunkelblau
			float d = -f;
			col = mix(vec3(0.10, 0.30, 0.36), vec3(0.035, 0.11, 0.21), smoothstep(0.0, 0.07, d));
			col = mix(col, vec3(0.012, 0.045, 0.11), smoothstep(0.06, 0.45, d));
			col *= 0.94 + 0.12 * fbm(p * 30.0, 3);
			// Meereis an den Polen
			float ice = smoothstep(1.2, 1.3, alat + fbm(p * 12.0, 3) * 0.06);
			col = mix(col, vec3(0.80, 0.84, 0.88), ice);
		} else {
			float moist = 0.5 + 0.38 * fbm(p * 2.6 + 7.0, 5);
			moist -= 0.42 * exp(-pow((alat - 0.42) / 0.15, 2.0));     // Wüstengürtel um 24°
			moist += 0.32 * exp(-pow(alat / 0.14, 2.0));               // Regenwald am Äquator
			moist += 0.18 * smoothstep(0.25, 0.0, f);                  // Küsten feuchter
			moist -= 0.15 * smoothstep(0.4, 1.0, f);                   // tiefes Inland trockener
			float temp = 1.0 - alat / 1.5708 * 1.1 - h * 0.55 + fbm(p * 6.0, 2) * 0.05;
			vec3 desert = mix(vec3(0.78, 0.64, 0.44), vec3(0.66, 0.44, 0.27), smoothstep(-0.2, 0.4, fbm(p * 9.0 + 2.0, 4)));
			vec3 savanna = vec3(0.50, 0.45, 0.29);
			vec3 grass = vec3(0.32, 0.36, 0.18);
			vec3 forest = mix(vec3(0.16, 0.23, 0.10), vec3(0.09, 0.17, 0.07), smoothstep(0.6, 0.9, temp));
			vec3 tundra = vec3(0.40, 0.38, 0.32);
			vec3 rock = mix(vec3(0.42, 0.38, 0.33), vec3(0.30, 0.28, 0.27), smoothstep(-0.3, 0.3, snoise(p * 40.0)));
			col = mix(desert, savanna, smoothstep(0.12, 0.32, moist));
			col = mix(col, grass, smoothstep(0.32, 0.48, moist));
			col = mix(col, forest, smoothstep(0.48, 0.68, moist));
			col = mix(col, tundra, smoothstep(0.38, 0.2, temp));
			col = mix(col, rock, smoothstep(0.35, 0.7, mtn));
			float snow = smoothstep(0.16, 0.08, temp) + smoothstep(0.62, 0.8, h + fbm(p * 30.0, 3) * 0.1);
			col = mix(col, vec3(0.90, 0.92, 0.95), clamp(snow, 0.0, 1.0));
			col = mix(col, vec3(0.74, 0.68, 0.52), smoothstep(0.025, 0.0, f) * (1.0 - clamp(snow, 0.0, 1.0)));
			// rund um den Startplatz: Buschland und Wiesen (Startplätze liegen in flachem, offenem Gelände)
			float padd = distance(p, vec3(0.0, 1.0, 0.0));
			vec3 scrub = mix(vec3(0.40, 0.40, 0.25), vec3(0.30, 0.34, 0.19), smoothstep(-0.3, 0.3, fbm(p * 150.0, 3)));
			col = mix(col, scrub, smoothstep(0.07, 0.025, padd) * 0.85);
			// Flecken: Felder, Wälder, Flüsse, Böden
			col *= 0.82 + 0.3 * (fbm(p * 70.0, 4) * 0.5 + 0.5);
			col *= 0.9 + 0.12 * smoothstep(-0.2, 0.5, snoise(p * 260.0));
		}
		COLOR = vec4(col, clamp(0.5 + f * 0.35, 0.0, 1.0));
	} else {
		// Wolkenfelder: große Wirbel (Tiefdruckgebiete) drehen das Rauschen spiralförmig,
		// dazu Klimabänder (Äquator wolkig, Passatzone um 25° klarer, Westwindzone mit Fronten)
		vec3 pw = p;
		for (int k = 0; k < 6; k++) {
			float fk = float(k);
			float clat = (fk < 3.0 ? 1.0 : -1.0) * (0.75 + 0.25 * fract(fk * 0.37));
			float clon = fk * 2.1 + 0.6 + fract(fk * 0.71) * 0.9;
			vec3 cc = vec3(cos(clat) * cos(clon), cos(clat) * sin(clon), sin(clat));
			float d = distance(pw, cc);
			float ang = (fk < 3.0 ? 1.0 : -1.0) * (1.4 + 1.3 * fract(fk * 0.61)) * exp(-d * d / (0.02 + 0.03 * fract(fk * 0.83)));
			pw = pw * cos(ang) + cross(cc, pw) * sin(ang) + cc * dot(cc, pw) * (1.0 - cos(ang));
		}
		vec3 q = pw * 2.0;
		vec3 w = vec3(fbm(q + 1.3, 3), fbm(q + 7.2, 3), fbm(q + 3.7, 3));
		float c = fbm(q * 1.3 + w * 1.1, 6) * 1.05;
		c += 0.22 * exp(-pow(lat / 0.1, 2.0)) - 0.24 * exp(-pow((alat - 0.45) / 0.13, 2.0)) + 0.14 * exp(-pow((alat - 0.95) / 0.22, 2.0));
		c += 0.10 * fbm(p * 30.0, 3) * smoothstep(-0.15, 0.15, c);
		float cl = clamp(c * 0.75 + 0.5, 0.0, 1.0);
		// Städte: Gebiete mit Siedlungen, darin feine Lichtpunkte, nicht in Wüste und Eis
		float city = 0.0;
		if (f > 0.02) {
			float region = smoothstep(0.32, 0.75, fbm(p * 9.0 + 5.0, 4) + 0.3 * smoothstep(0.25, 0.0, f));
			float dots = 0.6 * smoothstep(0.55, 0.95, snoise(p * 380.0)) + smoothstep(0.72, 0.98, snoise(p * 1100.0));
			float cold = smoothstep(1.05, 0.9, alat);
			city = clamp(region * dots * cold * smoothstep(0.85, 0.6, h), 0.0, 1.0);
		}
		COLOR = vec4(cl, city, 0.0, h);
	}
}
"""

func _planet_shader() -> String:
	return """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 sun_dir;
uniform float time;
uniform int detail = 2;
uniform float baked = 0.0;
uniform vec2 texel = vec2(0.000244, 0.000488);
uniform sampler2D map0 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D map1 : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
""" + NOISE + SPH + AIR + """
void vertex(){ wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = normalize(wpos);
	vec3 V = cam - wpos; float dist = length(V); V /= dist;
	float calt = length(cam) - %f;
	vec2 uv = sph_uv(p); vec2 gx, gy; sph_grad(uv, gx, gy);
	vec4 m0 = textureGrad(map0, uv, gx, gy);
	vec4 m1 = textureGrad(map1, uv, gx, gy);
	if (baked < 0.5) { m0 = vec4(0.03, 0.1, 0.2, 0.3); m1 = vec4(0.0); }
	float f = (m0.a - 0.5) / 0.35;
	vec3 col = m0.rgb;
	float near = smoothstep(26000.0, 2500.0, dist);
	// Küste aus der Nähe: feiner zerfranst
	if (detail >= 1 && near > 0.0 && abs(f) < 0.06) {
		f += 0.012 * snoise(p * 1400.0) * near;
	}
	float ocean = 1.0 - smoothstep(-0.002, 0.002, f);
	if (ocean > 0.5 && m0.a > 0.495) col = vec3(0.09, 0.27, 0.33);
	if (ocean < 0.5 && m0.a < 0.505) col = vec3(0.60, 0.56, 0.40);
	vec3 n = p;
	vec3 east = normalize(cross(vec3(0.0, 0.0, 1.0), p) + vec3(1e-5, 0.0, 0.0));
	vec3 north = cross(p, east);
	if (ocean < 0.5) {
		// Relief aus der Höhenkarte: Hänge zur Sonne hell, abgewandte dunkel
		if (detail >= 1) {
			float he = texture(map1, uv + vec2(texel.x, 0.0)).a, hw = texture(map1, uv - vec2(texel.x, 0.0)).a;
			float hn = texture(map1, uv - vec2(0.0, texel.y)).a, hs = texture(map1, uv + vec2(0.0, texel.y)).a;
			float k = 0.010 / max(texel.x * 6.283, 1e-5);
			n = normalize(p - (east * (he - hw) / max(cos(asin(p.z)), 0.2) + north * (hn - hs) * 0.5) * k);
		}
		// aus der Nähe: Felder, Büsche, Erde
		if (near > 0.0) {
			float d1 = snoise(p * 3200.0);
			float d2 = detail >= 2 ? snoise(p * 11000.0) : 0.0;
			col *= 1.0 + (d1 * 0.12 + d2 * 0.08) * near;
			if (detail >= 1) {
				float fld = snoise(p * 1800.0 + 3.0);
				vec3 fc = mix(vec3(0.15, 0.13, 0.05), vec3(0.05, 0.08, 0.02), step(0.0, snoise(p * 700.0 - 2.0)));
				col = mix(col, fc, smoothstep(0.3, 0.42, fld) * 0.25 * near * smoothstep(0.03, 0.08, f));
			}
			if (detail >= 2 && dist < 6000.0) {
				float e = 0.00004;
				float hh = snoise(p * 2600.0) + 0.4 * snoise(p * 9000.0);
				float hx = snoise((p + east * e) * 2600.0) + 0.4 * snoise((p + east * e) * 9000.0);
				float hy = snoise((p + north * e) * 2600.0) + 0.4 * snoise((p + north * e) * 9000.0);
				n = normalize(n - (east * (hx - hh) + north * (hy - hh)) * 0.35 * smoothstep(6000.0, 500.0, dist));
			}
		}
	}
	float ndlp = dot(p, sun_dir);
	float day = smoothstep(-0.10, 0.12, ndlp);
	vec3 sunc = sun_tint(max(ndlp, 0.0)) * 3.2 * smoothstep(-0.05, 0.04, ndlp);
	float ndl = max(dot(n, sun_dir), 0.0);
	vec3 amb = vec3(0.10, 0.16, 0.28) * day * 0.6;
	vec3 lit = col * (sunc * ndl * 0.75 + amb);
	// Wolkenschatten (Wolken liegen 2,3 km höher: Schatten etwas versetzt)
	float cs = texture(map1, sph_uv(normalize(p + sun_dir * 0.035))).r;
	lit *= 1.0 - 0.6 * smoothstep(0.55, 0.8, cs) * day;
	if (ocean > 0.5) {
		vec3 wn = p;
		if (near > 0.0 && detail >= 1) {
			vec3 q = wpos * 0.03 + vec3(time * 0.3);
			wn = normalize(p + 0.035 * near * vec3(snoise(q), snoise(q + 11.3), snoise(q + 27.1)));
		}
		vec3 H = normalize(sun_dir + V);
		float spec = pow(max(dot(wn, H), 0.0), mix(60.0, 400.0, near)) * mix(1.4, 4.0, near);
		float fres = 0.02 + 0.98 * pow(1.0 - max(dot(wn, V), 0.0), 5.0);
		lit += sunc * spec * (0.25 + fres) * 0.6 * (1.0 - 0.8 * smoothstep(0.55, 0.8, cs));
		lit += vec3(0.20, 0.36, 0.62) * fres * day * 0.45;
	}
	// Lichter der Städte auf der Nachtseite
	float night = 1.0 - smoothstep(-0.12, 0.02, ndlp);
	float cityl = m1.g;
	if (near > 0.0) cityl *= mix(1.0, smoothstep(0.2, 0.8, snoise(p * 6000.0)) * 2.0, near);
	lit += vec3(1.0, 0.62, 0.28) * cityl * night * 2.4 * (1.0 - 0.85 * smoothstep(0.5, 0.75, m1.r));
	// Luft zwischen Kamera und Boden: macht entfernte Gegenden blasser und bläulich
	float hc = clamp(calt, 0.0, 9500.0);
	float cosv = max(dot(p, V), 0.0);
	float col_up = 1600.0 * (1.0 - exp(-hc / 1600.0));
	float od = min(col_up / max(cosv, 0.025), dist * exp(-hc / 3200.0) * 0.35) / 1600.0;
	if (calt > 9500.0) od = (1.0 / max(cosv, 0.025)) * 0.26;   // aus dem Orbit: klare Sicht nach unten, Dunst nur am Horizont
	od = min(od, 40.0);
	vec3 ext = exp(-(BETA_R + BETA_M) * od * 0.55);
	vec3 scat = (1.0 - exp(-(BETA_R * 1.1 + BETA_M) * od * 0.55)) * (sqrt(sun_tint(max(ndlp, 0.0))) * 0.85 + vec3(0.02, 0.03, 0.05)) * smoothstep(-0.18, 0.1, ndlp);
	lit = lit * ext + scat;
	ALBEDO = lit;
}
""" % P.R

func _cloud_shader() -> String:
	return """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec3 sun_dir;
uniform float time;
uniform int detail = 2;
uniform float baked = 0.0;
uniform sampler2D map1 : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
""" + NOISE + SPH + AIR + """
void vertex(){ wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = normalize(wpos);
	float dist = length(cam - wpos);
	vec2 uv = sph_uv(p); vec2 gx, gy; sph_grad(uv, gx, gy);
	float c = baked > 0.5 ? textureGrad(map1, uv, gx, gy).r : 0.0;
	float near = smoothstep(30000.0, 3000.0, dist);
	if (detail >= 1 && near > 0.0) c += (snoise(p * 160.0) * 0.07 + snoise(p * 520.0) * 0.04) * near;
	if (detail >= 2 && near > 0.0) c += snoise(p * 1600.0) * 0.03 * near;
	float a = smoothstep(0.52, 0.8, c);
	// über dem Startplatz ist Startwetter: aufgelockert
	a *= mix(0.15, 1.0, smoothstep(0.006, 0.045, distance(p, vec3(0.0, 1.0, 0.0))));
	float ndl = dot(p, sun_dir);
	float day = smoothstep(-0.14, 0.1, ndl);
	// dicke Wolken werfen Schatten auf sich selbst: Seite zur Sonne heller
	float cs = textureGrad(map1, sph_uv(normalize(p + sun_dir * 0.006)), gx, gy).r;
	float self_sh = 1.0 - 0.45 * smoothstep(0.55, 0.9, cs) * smoothstep(0.5, 0.85, c);
	vec3 sunc = sun_tint(max(ndl, 0.0)) * 2.0 * smoothstep(-0.06, 0.05, ndl);
	vec3 colc = vec3(0.97, 0.98, 1.0) * (sunc * (0.35 + 0.65 * self_sh) + vec3(0.10, 0.14, 0.22) * day * 0.6);
	colc += vec3(0.004, 0.005, 0.008);
	a *= smoothstep(120.0, 1400.0, dist);
	ALBEDO = colc;
	ALPHA = a * 0.96;
}
"""

func _atm_shader() -> String:
	return """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_add, shadows_disabled;
uniform vec3 sun_dir;
uniform int steps = 6;
varying vec3 wpos;
""" + AIR + """
void vertex(){ wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 sph_hit(vec3 ro, vec3 rd, float r){
	float b = dot(ro, rd); float c = dot(ro, ro) - r * r; float d = b * b - c;
	if (d < 0.0) return vec2(1e9, -1e9);
	d = sqrt(d); return vec2(-b - d, -b + d);
}
void fragment(){
	float R = %f;
	float RA = R + 9500.0;
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	vec3 rd = normalize(wpos - ro);
	vec2 ta = sph_hit(ro, rd, RA);
	vec2 tp = sph_hit(ro, rd, R);
	float t0 = max(ta.x, 0.0);
	float t1 = ta.y;
	if (tp.x > 0.0) t1 = min(t1, tp.x);
	vec3 sum = vec3(0.0); float sumM = 0.0; float od = 0.0;
	float seg = max(t1 - t0, 0.0) / float(steps);
	for (int i = 0; i < steps; i++) {
		vec3 pos = ro + rd * (t0 + seg * (float(i) + 0.5));
		float r = length(pos);
		float d = exp(-(r - R) / 1600.0);
		float ds = d * seg / 1600.0;
		od += ds * 0.5;
		float mu = dot(pos / r, sun_dir);
		// Wurzel: tief stehende Sonne färbt den Himmel nur am Horizont orange, oben bleibt er blau (sonst olivgrün)
		vec3 att = exp(-(BETA_R + BETA_M) * od * 0.6) * sqrt(sun_tint(max(mu, 0.0))) * smoothstep(-0.16, 0.06, mu);
		sum += att * ds;
		sumM += ds * att.g;
		od += ds * 0.5;
	}
	float cth = dot(rd, sun_dir);
	float phR = 0.75 * (1.0 + cth * cth);
	float g = 0.76;
	float phM = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cth, 1.5) * 0.08;
	vec3 c = sum * BETA_R * phR * 2.0 + vec3(sumM * BETA_M * phM * 2.0);
	// Blick nach unten auf die Erde: weniger Streulicht, sonst liegt ein milchiger Schleier über
	// Meer und Land (die Spiel-Atmosphäre ist im Verhältnis viel dicker als die echte).
	// Je flacher der Blick (Richtung Horizont), desto mehr Dunst bleibt – wie in echt.
	if (tp.x > 0.0) {
		float down = clamp(-dot(rd, normalize(ro)), 0.0, 1.0);
		c *= mix(0.55, 0.22, smoothstep(0.15, 0.7, down));
	}
	ALBEDO = c;
	ALPHA = 1.0;
}
""" % P.R

func _moon_shader() -> String:
	return """
shader_type spatial;
render_mode unshaded;
uniform vec3 sun_dir;
varying vec3 lpos;
""" + NOISE + """
void vertex(){ lpos = VERTEX; }
void fragment(){
	vec3 p = normalize(lpos);
	float n = snoise(p * 3.0) * 0.5 + snoise(p * 9.0) * 0.25 + snoise(p * 30.0) * 0.12 + snoise(p * 120.0) * 0.06;
	float maria = smoothstep(0.05, 0.35, snoise(p * 1.4 + 3.0));
	vec3 col = mix(vec3(0.42, 0.41, 0.40), vec3(0.20, 0.20, 0.21), maria) * (0.85 + 0.3 * n);
	float cr = 1.0 - abs(snoise(p * 16.0)); float cr2 = 1.0 - abs(snoise(p * 55.0));
	col *= 0.9 + 0.14 * pow(cr, 8.0) + 0.08 * pow(cr2, 10.0);
	float ndl = dot(p, sun_dir);
	ALBEDO = col * (0.004 + 2.6 * max(ndl, 0.0) * (0.8 + 0.2 * smoothstep(0.0, 0.3, ndl)));
}
"""

const SKY_SHADER := """
shader_type sky;
uniform vec3 sun_dir;
uniform float stars_vis = 1.0;
float hash(vec3 p){ p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void sky(){
	vec3 d = EYEDIR;
	vec3 g = floor(d * 420.0);
	float h = hash(g);
	float star = step(0.9972, h) * pow(hash(g + 3.1), 3.0) * 1.6;
	vec3 col = vec3(star) * stars_vis * mix(vec3(1.0, 0.86, 0.72), vec3(0.78, 0.86, 1.0), hash(g + 7.7));
	// Milchstraße: schwaches Band
	float band = exp(-pow(dot(d, normalize(vec3(0.3, -0.5, 0.8))) / 0.22, 2.0));
	col += vec3(0.010, 0.011, 0.014) * band * stars_vis * (0.6 + 0.4 * hash(floor(d * 60.0)));
	float sd = max(dot(d, sun_dir), 0.0);
	col += vec3(1.0, 0.96, 0.9) * (smoothstep(0.99996, 0.99999, sd) * 60.0 + pow(sd, 900.0) * 3.0 + pow(sd, 60.0) * 0.08 * stars_vis);
	COLOR = col;
}
"""

func _ready() -> void:
	var sun := P.sun_dir()
	# Umgebung: Sternenhimmel, filmisches Tonemapping, dezentes Leuchten
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	var sky_sh := Shader.new(); sky_sh.code = SKY_SHADER
	sky_mat.shader = sky_sh
	sky_mat.set_shader_parameter("sun_dir", sun)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.85)
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lv in range(7):
		env.set_glow_level(lv, lv in [1, 2, 3, 4])
	env.ssao_enabled = false
	env.ssao_radius = 1.6; env.ssao_intensity = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04; env.adjustment_saturation = 1.0
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	mats.sky = sky_mat

	sun_light = DirectionalLight3D.new()
	sun_light.light_energy = 2.4
	sun_light.light_color = Color(1.0, 0.95, 0.88)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 700.0
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.shadow_blur = 1.2
	sun_light.light_angular_distance = 0.5
	add_child(sun_light)
	sun_light.look_at_from_position(Vector3.ZERO, -sun, Vector3.FORWARD if abs(sun.y) > 0.99 else Vector3.UP)

	# Erde
	mats.planet = _shader_mat(_planet_shader())
	var sm := SphereMesh.new(); sm.radius = P.R - 1.5; sm.height = 2.0 * (P.R - 1.5); sm.radial_segments = 320; sm.rings = 160
	planet = MeshInstance3D.new(); planet.mesh = sm; planet.material_override = mats.planet
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(planet)
	# Feines Bodenstück (die große Kugel ist aus der Nähe zu eckig)
	patch = MeshInstance3D.new(); patch.mesh = _patch_mesh(); patch.material_override = mats.planet
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)
	# Wolken
	mats.clouds = _shader_mat(_cloud_shader())
	var cm := SphereMesh.new(); cm.radius = P.R + 2300.0; cm.height = 2.0 * (P.R + 2300.0); cm.radial_segments = 192; cm.rings = 96
	clouds = MeshInstance3D.new(); clouds.mesh = cm; clouds.material_override = mats.clouds
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clouds)
	# Atmosphäre
	mats.atm = _shader_mat(_atm_shader())
	var am := SphereMesh.new(); am.radius = P.R + 9500.0; am.height = 2.0 * (P.R + 9500.0); am.radial_segments = 128; am.rings = 64
	atmosphere = MeshInstance3D.new(); atmosphere.mesh = am; atmosphere.material_override = mats.atm
	atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(atmosphere)
	# Mond
	mats.moon = _shader_mat(_moon_shader())
	var mm := SphereMesh.new(); mm.radius = P.RMOON; mm.height = 2.0 * P.RMOON; mm.radial_segments = 96; mm.rings = 48
	moon = MeshInstance3D.new(); moon.mesh = mm; moon.material_override = mats.moon
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)
	for k in ["planet", "clouds", "atm", "moon"]:
		mats[k].set_shader_parameter("sun_dir", sun)
	_build_pad()
	_build_ship()
	_build_scenery()
	Q.listen(_on_quality)
	Fx.bake(self)
	_bake_maps()

func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new(); sh.code = code
	var m := ShaderMaterial.new(); m.shader = sh
	return m

## Qualitätsstufe anwenden: Schatten, Leuchten, Shader-Details, Landschaft
func _on_quality(_l: int) -> void:
	var detail: int = Q.v("detail")
	mats.planet.set_shader_parameter("detail", detail)
	mats.clouds.set_shader_parameter("detail", detail)
	mats.atm.set_shader_parameter("steps", Q.v("atm"))
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Q.v("splits") == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = Q.v("shadow_dist")
	env.glow_enabled = Q.v("glow")
	env.ssao_enabled = Q.v("ssao") and not Q.is_mobile()
	for mmi in _scenery_mm:
		if is_instance_valid(mmi):
			var full: int = mmi.get_meta("full", mmi.multimesh.instance_count)
			mmi.multimesh.visible_instance_count = int(full * float(Q.v(mmi.get_meta("q", "scenery"))))
	for l in _pad_lights:
		l.visible = Q.v("lights")

## Erd- und Wolkenkarten einmal auf der Grafikkarte rechnen (2 Durchgänge), dann als Textur mit Mipmaps behalten
func _bake_maps() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var big := int(Q.v("detail")) >= 1 and not (Q.is_mobile() and Q.level <= 1)
	var w := 4096 if big else 2048
	var vp := SubViewport.new()
	vp.size = Vector2i(w, w / 2)
	vp.disable_3d = true
	vp.transparent_bg = true   # sonst wird Alpha (= Landhöhe) auf 1 gesetzt
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.size = Vector2(vp.size)
	var bm := ShaderMaterial.new(); var bs := Shader.new(); bs.code = _bake_shader(); bm.shader = bs
	rect.material = bm
	vp.add_child(rect)
	add_child(vp)
	var tex := []
	for pass_id in 2:
		bm.set_shader_parameter("pass_id", pass_id)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if img == null or img.is_empty():
			vp.queue_free(); return
		img.convert(Image.FORMAT_RGBA8)
		if "--dumpmaps" in OS.get_cmdline_user_args():
			img.save_png("user://map%d.png" % pass_id)
		img.generate_mipmaps()
		tex.append(ImageTexture.create_from_image(img))
	vp.queue_free()
	for k in ["planet", "clouds"]:
		mats[k].set_shader_parameter("map0", tex[0])
		mats[k].set_shader_parameter("map1", tex[1])
		mats[k].set_shader_parameter("baked", 1.0)
	mats.planet.set_shader_parameter("texel", Vector2(1.0 / w, 2.0 / w))
	baked = true

func _patch_mesh() -> ArrayMesh:
	var rings := 90
	var segs := 160
	var radius := 9000.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := PackedVector3Array()
	verts.append(Vector3.ZERO)
	for i in range(1, rings + 1):
		var a := pow(float(i) / rings, 2.2) * radius / P.R
		for j in segs:
			var b := float(j) / segs * TAU
			verts.append(Vector3(sin(a) * cos(b) * P.R, cos(a) * P.R - P.R, sin(a) * sin(b) * P.R))
	var idx := PackedInt32Array()
	for j in segs:
		idx.append_array(PackedInt32Array([0, 1 + j, 1 + (j + 1) % segs]))
	for i in range(1, rings):
		for j in segs:
			var a := 1 + (i - 1) * segs + j
			var b := 1 + (i - 1) * segs + (j + 1) % segs
			var c := 1 + i * segs + j
			var d := 1 + i * segs + (j + 1) % segs
			idx.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

static func mat(c: Color, rough := 0.5, metal := 0.15, emission := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = metal
	if emission != Color.BLACK:
		m.emission_enabled = true; m.emission = emission
	return m

static func box(size: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new(); bm.size = size
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.material_override = m
	return mi

static func cyl(top: float, bottom: float, h: float, m: Material, seg := 40) -> MeshInstance3D:
	var cm := CylinderMesh.new(); cm.top_radius = top; cm.bottom_radius = bottom; cm.height = h; cm.radial_segments = seg; cm.rings = 1
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = m
	return mi

## Startplatz: Betonfläche mit Flammengraben, Stahlgitter-Turm, Wasserturm, Tanks, Blitzschutz-Masten (pad.gd)
func _build_pad() -> void:
	var Pad := preload("res://scripts/pad.gd")
	pad = Pad.build()
	pad_arm = pad.get_meta("arm")
	for l in pad.get_meta("lights"):
		_pad_lights.append(l)
	pad.position = Vector3(0, P.R, 0)
	add_child(pad)
	for c in _pad_lights:
		c.look_at(pad.to_global(c.get_meta("local_target")), Vector3.UP)

## Landschaft um den Startplatz: Bäume, Büsche, Gebäude (als MultiMesh: wenige Zeichenaufrufe) und Haufenwolken
func _build_scenery() -> void:
	var Pad := preload("res://scripts/pad.gd")
	var scen := Pad.scenery()
	scen.name = "Scenery"
	add_child(scen)
	for c in scen.get_children():
		if c is MultiMeshInstance3D:
			_scenery_mm.append(c)

func _build_ship() -> void:
	ship = Node3D.new()
	var hull_m := mat(Color(0.12, 0.14, 0.17), 0.6, 0.2)
	var white := mat(Color(0.82, 0.83, 0.84), 0.55, 0.1)
	var hull := box(Vector3(10, 3, 34), hull_m); hull.position.y = 1.0; ship.add_child(hull)
	var deck := box(Vector3(8, 5, 10), white); deck.position = Vector3(0, 5, -6); ship.add_child(deck)
	var bridge := box(Vector3(8.4, 1.0, 3.0), mat(Color(0.1, 0.12, 0.15), 0.2, 0.5)); bridge.position = Vector3(0, 6.8, -2.5); ship.add_child(bridge)
	var crane := box(Vector3(0.8, 10, 0.8), mat(Color(0.85, 0.5, 0.12), 0.6, 0.2)); crane.position = Vector3(0, 7, 6); ship.add_child(crane)
	var stripe := box(Vector3(10.05, 0.4, 34.05), mat(Color(0.6, 0.12, 0.1), 0.6, 0.1)); stripe.position.y = -0.1; ship.add_child(stripe)
	ship.visible = false
	add_child(ship)

func place_ship_near(x: float, y: float) -> void:
	var r := sqrt(x * x + y * y)
	var u := Vector3(x / r, y / r, 0)
	var e := Vector3(-u.y, u.x, 0)
	ship.global_transform = Transform3D(Basis(e, u, Vector3(0, 0, 1)), u * P.R + e * 70.0 + Vector3(0, 0, 25))
	ship.visible = true

## Pro Bild: Uniforms, Himmel, Bodenstück, Licht im Erdschatten
func update_world(dt: float, cam: Camera3D, sim_t: float, focus: Vector3) -> void:
	_time += dt
	var sun := P.sun_dir()
	var cp := cam.global_position
	var calt := cp.length() - P.R
	var up := cp.normalized()
	var sd := up.dot(sun)
	var day := smoothstep(-0.22, 0.25, sd)
	var dens := exp(-max(0.0, calt) / 2300.0)
	mats.planet.set_shader_parameter("time", _time)
	mats.clouds.set_shader_parameter("time", _time)
	mats.sky.set_shader_parameter("stars_vis", clamp(1.0 - day * smoothstep(0.0, 1.0, exp(-max(0.0, calt) / 3500.0)) * 1.3, 0.0, 1.0))
	var ma := P.moon_angle(sim_t)
	moon.position = Vector3(P.RM * cos(ma), P.RM * sin(ma), 0)
	# Erdschatten
	var along := focus.dot(sun)
	var perp := sqrt(max(0.0, focus.length_squared() - along * along))
	var lit := 1.0 if (along > 0.0 or perp > P.R) else smoothstep(P.R - 400.0, P.R + 400.0, perp)
	# Sonnenlicht in Bodennähe etwas wärmer (durch die Luft)
	var mu := maxf(focus.normalized().dot(sun), 0.0)
	var warm := 1.0 - exp(-max(0.0, focus.length() - P.R) / 1600.0)
	sun_light.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 1.0, 1.0), warm * 0.6).lerp(Color(1.0, 0.6, 0.35), (1.0 - warm) * (1.0 - smoothstep(0.05, 0.35, mu)))
	sun_light.light_energy = 2.4 * lit
	# Himmelslicht: in der Luft bläulich und hell, im All fast schwarz
	env.ambient_light_color = Color(0.55, 0.66, 0.88).lerp(Color(0.5, 0.5, 0.55), 1.0 - dens)
	env.ambient_light_energy = 0.12 + 0.45 * day * dens + 0.25 * (1.0 - lit)
	# Rauch und Wolken-Kärtchen bekommen dasselbe Licht
	var sc_amb := Color(0.30, 0.36, 0.46).lerp(Color(0.06, 0.06, 0.07), 1.0 - dens) * (0.35 + 0.65 * day)
	Fx.set_light(sun, 1.15 * lit * (sun_light.light_color.g * 0.5 + 0.5), sc_amb)
	# Bodenstück unter die Kamera legen
	if calt < 18000.0:
		patch.visible = true
		var u := Vector3(cp.x, cp.y, 0).normalized()
		patch.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, u)), u * P.R)
	else:
		patch.visible = false
	pad.visible = Vector2(cp.x, cp.y - P.R).length() < 40000.0
	var sc := get_node_or_null("Scenery")
	if sc:
		sc.visible = Vector2(cp.x, cp.y - P.R).length() < 60000.0
