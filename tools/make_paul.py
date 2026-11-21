"""Baut Paul, den Astronauten, im realistischen Look (weißer EVA-Raumanzug wie EMU / Artemis xEMU)
und exportiert ihn als models/paul.glb.

Aufruf (ohne Fenster):
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_paul.py

Aufbau (das Spiel verlässt sich darauf, siehe scripts/toon.gd):
  Paul (Empty)
    Body   Rumpf, Beine, Stiefel, Rucksack (PLSS), Brustkasten – ein Mesh
    ArmL   linker Arm (−X), Ursprung im Schultergelenk, hängt entlang −Z
    ArmR   rechter Arm (+X), dito – Godot dreht ihn um seine Z-Achse zum Winken
    Head   Kopf, Haare, Helmring, Helmschale; Ursprung am Halsring (nicken)
      Bubble   klare Druckhaube (Godot setzt Glas-Material, ohne Schatten)
      Visor    goldenes Sonnenvisier, halb hochgeschoben
Gebaut wird in echten Metern (Mensch ca. 1,8 m), am Ende wird alles auf 2,3 Einheiten Gesamthöhe skaliert
(Godot skaliert das Modell mit 0,78 wieder auf ca. 1,8 m). Blender: Z oben, Gesicht schaut nach −Y.
Materialnamen bewusst NICHT "Paint", "White", "Dark", "Accent" (die färbt Godot an Raketenteilen um).
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models')
os.makedirs(OUT, exist_ok=True)
TOTAL_H = 2.3   # Gesamthöhe inkl. Helm in Blender-Einheiten


# ---------------------------------------------------------------------
#  Hilfsfunktionen
# ---------------------------------------------------------------------
MATS = {}
def mat(name, color, rough=0.5, metal=0.0, alpha=1.0, emit=None, emit_strength=1.0):
    """Physikalisch plausibles Material (kein Coat – realistischer Look statt Vinyl)"""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (*color, 1.0)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if 'Coat Weight' in b.inputs:
        b.inputs['Coat Weight'].default_value = 0.0
    if alpha < 1.0:
        b.inputs['Alpha'].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1.0)
        b.inputs['Emission Strength'].default_value = emit_strength
    m.diffuse_color = (*color, alpha)
    MATS[name] = m
    return m


def link(obj):
    if obj.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def setmat(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def sharp_by_angle(obj, deg=35.0):
    """Alles glatt schattieren, aber Kanten über `deg` Grad hart lassen (Kästen mit Fase)"""
    bm = bmesh.new(); bm.from_mesh(obj.data)
    lim = math.radians(deg)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > lim:
            e.smooth = False
    bm.to_mesh(obj.data); bm.free()


def apply_mods(obj):
    for md in list(obj.modifiers):
        with bpy.context.temp_override(object=obj, active_object=obj):
            bpy.ops.object.modifier_apply(modifier=md.name)


def new_obj(name, bm, m=None):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); link(o)
    if m: setmat(o, m)
    return o


def solidify(obj, t, offset=-1.0):
    s = obj.modifiers.new('Solid', 'SOLIDIFY'); s.thickness = t; s.offset = offset
    apply_mods(obj)
    return obj


def sphere(r, loc=(0, 0, 0), scale=(1, 1, 1), m=None, seg=24, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(6, seg // 2), radius=r)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(loc) @ Euler_mat(rot) @ Matrix.Diagonal((*scale, 1.0)), verts=bm.verts)
    o = new_obj('Sphere', bm, m); smooth(o); return o


def Euler_mat(rot):
    from mathutils import Euler
    return Euler(rot, 'XYZ').to_matrix().to_4x4()


def torus(R, r, loc=(0, 0, 0), m=None, rot=(0, 0, 0), seg=32, mseg=8, scale=(1, 1, 1)):
    """Ring um die Z-Achse (vor der Drehung)"""
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = math.tau * i / seg
        ring = []
        for j in range(mseg):
            b = math.tau * j / mseg
            rr = R + r * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), r * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        for j in range(mseg):
            a, b = rings[i], rings[(i + 1) % seg]
            bm.faces.new((a[j], b[j], b[(j + 1) % mseg], a[(j + 1) % mseg]))
    bmesh.ops.transform(bm, matrix=Matrix.Translation(loc) @ Euler_mat(rot) @ Matrix.Diagonal((*scale, 1.0)), verts=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = new_obj('Torus', bm, m); smooth(o); return o


def box(size, loc=(0, 0, 0), m=None, bevel=0.0, seg=2, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    o = new_obj('Box', bm, m)
    if bevel:
        b = o.modifiers.new('Bevel', 'BEVEL'); b.width = bevel; b.segments = seg; b.limit_method = 'ANGLE'
        apply_mods(o)
    sharp_by_angle(o, 35.0)
    o.data.transform(Matrix.Translation(loc) @ Euler_mat(rot))
    return o


def cyl(r, h, loc=(0, 0, 0), m=None, seg=16, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=h)
    o = new_obj('Cyl', bm, m)
    sharp_by_angle(o, 50.0)
    o.data.transform(Matrix.Translation(loc) @ Euler_mat(rot))
    return o


def superellipse(a, rx, ry, n):
    c, s = math.cos(a), math.sin(a)
    e = 2.0 / n
    return rx * math.copysign(abs(c) ** e, c), ry * math.copysign(abs(s) ** e, s)


def loft(rings, steps=22, m=None, n=2.0, cap0=True, cap1=True, name='Loft'):
    """Schlauch/Rumpf entlang Z aus Querschnitten.
    rings: [(z, cx, cy, rx, ry)] oder [(z, cx, cy, rx, ry, n)] von unten nach oben"""
    bm = bmesh.new()
    vr = []
    for rg in rings:
        z, cx, cy, rx, ry = rg[:5]
        nn = rg[5] if len(rg) > 5 else n
        ring = []
        for i in range(steps):
            # Start hinten (+Y), damit die Naht nicht vorne liegt
            x, y = superellipse(math.tau * i / steps + math.pi / 2, rx, ry, nn)
            ring.append(bm.verts.new((cx + x, cy + y, z)))
        vr.append(ring)
    for k in range(len(vr) - 1):
        a, b = vr[k], vr[k + 1]
        for i in range(steps):
            bm.faces.new((a[i], a[(i + 1) % steps], b[(i + 1) % steps], b[i]))
    if cap0:
        bm.faces.new(list(reversed(vr[0])))
    if cap1:
        bm.faces.new(vr[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = new_obj(name, bm, m); smooth(o)
    # Deckel flach schattieren (sonst Schmierflecken auf den N-Ecken)
    for p in o.data.polygons:
        if len(p.vertices) > 4:
            p.use_smooth = False
    return o


def interp(rings, z, idx):
    """Wert idx der Querschnittsliste bei Höhe z linear interpolieren"""
    for k in range(len(rings) - 1):
        z0, z1 = rings[k][0], rings[k + 1][0]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0) if z1 > z0 else 0.0
            return rings[k][idx] * (1 - t) + rings[k + 1][idx] * t
    return rings[0][idx] if z < rings[0][0] else rings[-1][idx]


def band(rings, z0, z1, m, lift=0.004, steps=22):
    """Leicht erhabenes Band (Naht, Streifen) auf einem Loft-Körper zwischen z0 und z1"""
    def ring_at(z, d):
        return (z, interp(rings, z, 1), interp(rings, z, 2), interp(rings, z, 3) + d, interp(rings, z, 4) + d)
    e = min(0.003, (z1 - z0) * 0.3)
    rs = [ring_at(z0, -0.001), ring_at(z0 + e, lift), ring_at(z1 - e, lift), ring_at(z1, -0.001)]
    return loft(rs, steps=steps, m=m, cap0=False, cap1=False, name='Band')


def curved_patch(shape_verts, R, ang, zc, m, lift=0.003, axis_obj=None):
    """Flaches Abzeichen (Polygon in u/v-Metern) auf einen Zylinder mit Radius R um die Z-Achse biegen.
    ang = Richtung der Abzeichenmitte (0 = +X), zc = Höhe der Mitte"""
    bm = bmesh.new()
    base = [bm.verts.new((u, v, -0.004)) for u, v in shape_verts]
    bm.faces.new(base)
    # etwas Dicke, damit die Kante sichtbar ist: die extrudierte Fläche liegt außen (z=0)
    ext = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    for v in [g for g in ext['geom'] if isinstance(g, bmesh.types.BMVert)]:
        v.co.z = 0.0
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for v in bm.verts:
        u, vv, d = v.co.x, v.co.y, v.co.z
        rr = R + lift + d
        a = ang + u / R
        v.co = Vector((rr * math.cos(a), rr * math.sin(a), zc + vv))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = new_obj('Patch', bm, m)
    sharp_by_angle(o, 40.0)
    return o


def rect(w, h, x0=0.0, y0=0.0, nu=6):
    """Rechteck als Polygon (oben/unten unterteilt, damit es sich gut biegt)"""
    pts = [(x0 - w / 2 + w * i / nu, y0 - h / 2) for i in range(nu + 1)]
    pts += [(x0 + w / 2 - w * i / nu, y0 + h / 2) for i in range(nu + 1)]
    return pts


def disc(r, n=20):
    return [(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n)) for i in range(n)]


def join(objs, name):
    objs = [o for o in objs if o]
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name
    return o


def surface_front_y(obj, x, z, tol=0.008):
    """Vorderste Y-Koordinate (kleinstes Y) des Meshes nahe (x, z) – zum Aufsetzen von Augen, Nase, Mund"""
    best = None
    for v in obj.data.vertices:
        if abs(v.co.x - x) < tol and abs(v.co.z - z) < tol:
            if best is None or v.co.y < best:
                best = v.co.y
    return best if best is not None else 0.0


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------
#  Materialien (Werte linear, PBR)
# ---------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS.clear()
m_suit = mat('Suit', (0.78, 0.78, 0.76), 0.88)              # Stoff (TMG)
m_hard = mat('SuitHard', (0.80, 0.80, 0.79), 0.6)           # harter Oberkörper (HUT)
m_seam = mat('SuitSeam', (0.52, 0.53, 0.53), 0.85)          # Nähte, Gelenkfalten-Bänder
m_ring = mat('Ring', (0.62, 0.64, 0.66), 0.32, metal=1.0)   # Lagerringe aus Alu
m_wrist = mat('WristRing', (0.10, 0.22, 0.48), 0.35, metal=1.0)  # eloxierter Handgelenkring
m_glove = mat('Glove', (0.60, 0.60, 0.58), 0.85)
m_palm = mat('GlovePalm', (0.16, 0.16, 0.17), 0.8)          # Gummi an Handfläche
m_boot = mat('Boot', (0.76, 0.76, 0.74), 0.85)
m_sole = mat('BootSole', (0.035, 0.035, 0.04), 0.9)
m_dcm = mat('ChestBox', (0.70, 0.71, 0.70), 0.55)           # Anzeige- und Bedienkasten (DCM)
m_screen = mat('Screen', (0.01, 0.02, 0.02), 0.2, emit=(0.15, 0.5, 0.3), emit_strength=0.6)
m_knob = mat('Knob', (0.04, 0.04, 0.045), 0.5)
m_warn = mat('WarnRed', (0.6, 0.04, 0.03), 0.5)
m_plss = mat('PLSS', (0.74, 0.74, 0.72), 0.7)
m_plss2 = mat('PLSSPanel', (0.60, 0.61, 0.60), 0.75)
m_stripe = mat('Stripe', (0.55, 0.03, 0.03), 0.85)          # rote Kommandanten-Streifen
m_pred = mat('PatchRed', (0.62, 0.02, 0.03), 0.8)
m_pwhite = mat('PatchWhite', (0.85, 0.85, 0.83), 0.8)
m_pblue = mat('PatchBlue', (0.02, 0.06, 0.30), 0.8)
m_pgold = mat('PatchGold', (0.85, 0.55, 0.12), 0.6)
m_under = mat('Undergarment', (0.05, 0.06, 0.09), 0.9)      # Kühlunterwäsche am Hals
m_skin = mat('Skin', (0.62, 0.40, 0.29), 0.55)
m_lips = mat('Lips', (0.50, 0.24, 0.20), 0.5)
m_hair = mat('Hair', (0.13, 0.07, 0.032), 0.65)
m_eyew = mat('EyeWhite', (0.80, 0.78, 0.74), 0.25)
m_iris = mat('Iris', (0.16, 0.09, 0.04), 0.25)
m_pupil = mat('Pupil', (0.005, 0.005, 0.005), 0.2)
m_shell = mat('HelmetShell', (0.80, 0.80, 0.79), 0.45)      # weiße Visierschale (EVVA)
m_hlight = mat('HelmetLight', (0.35, 0.36, 0.38), 0.45, metal=0.6)
m_lamp = mat('Lamp', (0.9, 0.9, 0.85), 0.1, emit=(1.0, 0.95, 0.85), emit_strength=2.0)
m_glass = mat('HelmetGlass', (0.8, 0.9, 1.0), 0.03, alpha=0.12)
m_visor = mat('VisorGold', (1.0, 0.72, 0.30), 0.12, metal=1.0)

root = bpy.data.objects.new('Paul', None); link(root)

# =====================================================================
#  Körper (Meter, Füße bei z=0)
# =====================================================================
parts = []
LEG_X = 0.112
for sx in (-1, 1):
    lx = sx * LEG_X
    # Sohle (dunkel) und weißer Stiefel – Fuß zeigt nach vorne (−Y)
    parts.append(loft([(0.0, lx, -0.045, 0.060, 0.140, 3.0), (0.006, lx, -0.045, 0.066, 0.146, 3.0),
                       (0.030, lx, -0.045, 0.066, 0.146, 3.0), (0.036, lx, -0.045, 0.062, 0.140, 3.0)], m=m_sole, steps=22))
    boot = [(0.034, lx, -0.045, 0.060, 0.137, 3.0), (0.07, lx, -0.044, 0.063, 0.136, 2.8),
            (0.10, lx, -0.036, 0.064, 0.122, 2.6), (0.13, lx, -0.014, 0.066, 0.094, 2.3),
            (0.16, lx, 0.0, 0.070, 0.080, 2.0), (0.23, lx, 0.0, 0.077, 0.082, 2.0)]
    parts.append(loft(boot, m=m_boot, steps=22))
    parts.append(band(boot, 0.034, 0.05, m_seam, lift=0.003, steps=22))        # Rahmennaht über der Sohle
    parts.append(box((0.10, 0.03, 0.025), loc=(lx, -0.125, 0.085), m=m_seam, bevel=0.008, rot=(0.55, 0, 0)))  # Schnalle am Spann
    parts.append(torus(0.077, 0.011, loc=(lx, 0, 0.235), m=m_ring, seg=22, mseg=6))   # Stiefelring
    # Bein (Stoff), Knie mit Faltenbalg
    leg = [(0.22, lx, 0.0, 0.072, 0.074), (0.30, lx, 0.0, 0.081, 0.083), (0.40, lx, 0.004, 0.088, 0.090),
           (0.47, lx, 0.0, 0.086, 0.088), (0.495, lx, -0.002, 0.092, 0.095), (0.515, lx, 0.0, 0.086, 0.087),
           (0.535, lx, -0.004, 0.094, 0.098), (0.555, lx, 0.0, 0.087, 0.088), (0.575, lx, -0.002, 0.094, 0.096),
           (0.60, lx, 0.0, 0.092, 0.093), (0.66, lx, 0.0, 0.095, 0.096), (0.72, lx, 0.0, 0.099, 0.100),
           (0.80, lx, 0.0, 0.104, 0.106), (0.88, lx * 0.96, 0.0, 0.108, 0.110)]
    parts.append(loft(leg, m=m_suit, cap0=False, cap1=False))
    parts.append(band(leg, 0.465, 0.475, m_seam, lift=0.003))     # Kniegelenk-Nähte
    parts.append(band(leg, 0.605, 0.615, m_seam, lift=0.003))
    parts.append(band(leg, 0.695, 0.735, m_stripe, lift=0.0025))   # roter Streifen am Oberschenkel
    parts.append(band(leg, 0.82, 0.83, m_seam, lift=0.003))       # Oberschenkellager-Naht

# Hüfte / Unterleib (Stoff)
hip = [(0.80, 0.0, 0.0, 0.06, 0.06), (0.84, 0.0, 0.0, 0.17, 0.115), (0.90, 0.0, 0.0, 0.214, 0.138),
       (0.97, 0.0, 0.0, 0.212, 0.138), (1.05, 0.0, 0.0, 0.206, 0.136)]
parts.append(loft(hip, m=m_suit, n=2.4, cap1=False, steps=28))
parts.append(band(hip, 0.935, 0.945, m_seam, lift=0.003, steps=28))
parts.append(torus(1.0, 0.016, loc=(0, 0, 1.055), m=m_ring, scale=(0.209, 0.141, 1.0), seg=32))   # Hüftlager
# Oberbauch (Stoff) und harter Oberkörper (HUT)
parts.append(loft([(1.05, 0, 0, 0.205, 0.136), (1.08, 0, 0, 0.212, 0.142), (1.12, 0, 0, 0.222, 0.148)], m=m_suit, n=2.6, cap0=False, cap1=False, steps=28))
hut = [(1.11, 0, 0, 0.214, 0.143), (1.16, 0, 0, 0.228, 0.152), (1.26, 0, 0, 0.246, 0.166),
       (1.36, 0, 0, 0.256, 0.172), (1.44, 0, 0, 0.252, 0.168), (1.50, 0, 0, 0.228, 0.158),
       (1.54, 0, 0, 0.19, 0.138), (1.565, 0, 0, 0.145, 0.118)]
parts.append(loft(hut, m=m_hard, n=3.0, cap0=False, steps=32))
parts.append(band(hut, 1.17, 1.178, m_seam, lift=0.002, steps=32))
parts.append(torus(0.138, 0.015, loc=(0, 0, 1.558), m=m_ring, seg=32))      # Halsring am Anzug
# Schulterlager (Ring um die X-Achse, der Arm sitzt darin)
for sx in (-1, 1):
    parts.append(torus(0.074, 0.013, loc=(sx * 0.252, 0.0, 1.43), m=m_ring, rot=(0, math.pi / 2, 0), seg=24, mseg=6))

# Anzeige- und Bedienkasten (DCM) vorne auf der Brust
DY = -0.172
parts.append(box((0.25, 0.075, 0.14), loc=(0, DY - 0.03, 1.275), m=m_dcm, bevel=0.012, rot=(-0.12, 0, 0)))
parts.append(box((0.09, 0.008, 0.04), loc=(-0.045, DY - 0.071, 1.30), m=m_screen, bevel=0.003, rot=(-0.12, 0, 0)))
# Drehknöpfe: (x, z, Radius, Material) – Kasten ist leicht nach oben gekippt
for kx, kz, kr, mm in ((0.035, 1.305, 0.013, m_knob), (0.08, 1.305, 0.013, m_knob), (0.05, 1.245, 0.011, m_warn),
                       (-0.075, 1.245, 0.013, m_knob), (-0.01, 1.245, 0.016, m_knob)):
    ky = DY - 0.07 - (1.275 - kz) * 0.12
    parts.append(cyl(kr, 0.022, loc=(kx, ky, kz), m=mm, rot=(math.pi / 2 - 0.12, 0, 0), seg=14))
# Lebenserhaltungs-Rucksack (PLSS)
PY = 0.168
parts.append(box((0.52, 0.22, 0.66), loc=(0, PY + 0.11, 1.32), m=m_plss, bevel=0.035, seg=3))
parts.append(box((0.50, 0.20, 0.07), loc=(0, PY + 0.115, 0.975), m=m_plss2, bevel=0.02, seg=2))       # Sauerstoff-Reserve unten
parts.append(box((0.42, 0.012, 0.28), loc=(0, PY + 0.222, 1.42), m=m_plss2, bevel=0.006))            # Abdeckplatten hinten
parts.append(box((0.42, 0.012, 0.22), loc=(0, PY + 0.222, 1.14), m=m_plss2, bevel=0.006))
parts.append(box((0.46, 0.17, 0.035), loc=(0, PY + 0.11, 1.66), m=m_plss2, bevel=0.012))              # Deckel
for sx in (-1, 1):   # Tragegriffe/Bügel seitlich
    parts.append(box((0.02, 0.12, 0.30), loc=(sx * 0.265, PY + 0.11, 1.30), m=m_seam, bevel=0.008))

body = join(parts, 'Body'); body.parent = root

# =====================================================================
#  Arme (Ursprung im Schultergelenk, Arm hängt entlang −Z)
# =====================================================================
SHOULDER = (0.285, 0.0, 1.43)
arm_rings = [(-0.555, 0, 0, 0.056, 0.056), (-0.53, 0, 0, 0.058, 0.058), (-0.47, 0, 0, 0.064, 0.064),
             (-0.38, 0, 0, 0.070, 0.070), (-0.35, 0, -0.002, 0.077, 0.078), (-0.335, 0, 0, 0.071, 0.071),
             (-0.32, 0, -0.003, 0.079, 0.080), (-0.305, 0, 0, 0.071, 0.071), (-0.29, 0, -0.002, 0.078, 0.079),
             (-0.27, 0, 0, 0.074, 0.074), (-0.20, 0, 0, 0.076, 0.076), (-0.10, 0, 0, 0.080, 0.080),
             (-0.06, 0, 0, 0.083, 0.083), (0.0, 0, 0, 0.084, 0.084)]


def build_arm(sx, name):
    ap = []
    ap.append(sphere(0.085, m=m_suit, seg=18, scale=(1.0, 1.0, 0.95)))    # Schulterkappe
    ap.append(loft(arm_rings, m=m_suit, cap0=True, cap1=False, steps=20))
    ap.append(band(arm_rings, -0.385, -0.378, m_seam, lift=0.002, steps=20))
    ap.append(band(arm_rings, -0.265, -0.258, m_seam, lift=0.002, steps=20))
    ap.append(torus(0.081, 0.009, loc=(0, 0, -0.105), m=m_ring, seg=20, mseg=6))   # Oberarmlager
    ap.append(torus(0.058, 0.012, loc=(0, 0, -0.565), m=m_wrist, seg=20, mseg=6))  # Handgelenk-Kupplung
    ap.append(torus(0.054, 0.007, loc=(0, 0, -0.548), m=m_ring, seg=20, mseg=5))
    # Handschuh: Stulpe, Hand, Finger, Daumen (Handfläche zeigt nach innen, etwas nach vorne gedreht)
    hand = []
    hand.append(loft([(-0.63, 0, 0, 0.045, 0.050), (-0.60, 0, 0, 0.052, 0.056), (-0.57, 0, 0, 0.056, 0.058)],
                     m=m_glove, steps=18, cap1=False))
    hand.append(sphere(1.0, loc=(0, 0, -0.665), scale=(0.028, 0.047, 0.055), m=m_glove, seg=14))
    hand.append(sphere(1.0, loc=(-0.02, 0.0, -0.67), scale=(0.012, 0.040, 0.045), m=m_palm, seg=10))   # Gummi-Handfläche (innen = −X lokal)
    for k in range(4):
        fy = -0.03 + k * 0.02
        ln = (0.040, 0.046, 0.044, 0.036)[k]
        hand.append(sphere(1.0, loc=(-0.008, fy, -0.71 - ln * 0.4), scale=(0.011, 0.0105, ln * 0.62), m=m_glove, seg=8, rot=(0, 0.25, 0)))
        hand.append(sphere(1.0, loc=(-0.016, fy, -0.715 - ln * 0.62), scale=(0.010, 0.0095, 0.013), m=m_glove, seg=8))   # Fingerkuppen
    hand.append(sphere(1.0, loc=(-0.018, -0.05, -0.665), scale=(0.012, 0.012, 0.032), m=m_glove, seg=8, rot=(0.5, 0.3, 0)))   # Daumen
    hobj = join(hand, 'Hand')
    # Handfläche: lokal −X = zur Körpermitte (für ArmR); für ArmL spiegeln
    hobj.data.transform(Matrix.Rotation(0.55, 4, 'Z') @ Matrix.Diagonal((sx, 1, 1, 1)) if sx > 0 else
                        Matrix.Rotation(-0.55, 4, 'Z') @ Matrix.Diagonal((-1, 1, 1, 1)))
    if sx < 0:   # Spiegeln dreht die Flächen um
        bm = bmesh.new(); bm.from_mesh(hobj.data); bmesh.ops.reverse_faces(bm, faces=bm.faces); bm.to_mesh(hobj.data); bm.free()
    ap.append(hobj)
    # Abzeichen auf dem Oberarm außen: links die Flagge (rot-weiß-rot), rechts das Missionsabzeichen
    out = 0.0 if sx > 0 else math.pi
    fwd = 0.3 * sx   # etwas nach vorne gedreht, damit man es von vorne sieht
    R = 0.0845
    if sx < 0:
        for k, mm in enumerate((m_pred, m_pwhite, m_pred)):
            ap.append(curved_patch(rect(0.075, 0.016, nu=8), R, out - fwd, -0.032 - k * 0.016, mm))
        ap.append(curved_patch(rect(0.080, 0.052, nu=8), R - 0.0018, out - fwd, -0.048, m_seam, lift=0.002))   # Rand
    else:
        ap.append(curved_patch(disc(0.031, 24), R - 0.0015, out - fwd, -0.048, m_pgold, lift=0.002))
        ap.append(curved_patch(disc(0.026, 24), R, out - fwd, -0.048, m_pblue))
        star = []
        for i in range(10):   # fünfzackiger Stern
            rr = 0.014 if i % 2 == 0 else 0.0058
            a = math.pi / 2 + math.tau * i / 10
            star.append((rr * math.cos(a) * -sx, rr * math.sin(a)))
        ap.append(curved_patch(star, R + 0.001, out - fwd, -0.046, m_pwhite))
        ap.append(curved_patch(rect(0.03, 0.004, 0.0, -0.016, nu=4), R + 0.001, out - fwd, -0.048, m_pgold))
    arm = join(ap, name)
    arm.location = (sx * SHOULDER[0], SHOULDER[1], SHOULDER[2])
    # Ruhehaltung wie im Spiel (Godot rotation.z = ±0.25 → Blender um Y mit −sx*0.25): Arme leicht abgespreizt
    arm.rotation_euler = (0, -sx * 0.25, 0)
    arm.parent = root
    return arm


arm_l = build_arm(-1, 'ArmL')
arm_r = build_arm(1, 'ArmR')

# =====================================================================
#  Kopf (Ursprung am Halsring), Gesicht, Haare, Helm
# =====================================================================
NECK_Z = 1.57
HC = Vector((0.0, 0.0, 0.133))   # Kopfmitte (Augenhöhe) relativ zum Halsring


def head_point(d, off=0.0):
    """Einheitsrichtung d → Punkt auf einer realistisch geformten Kopfoberfläche (relativ zur Kopfmitte)"""
    x, y, z = d
    rx = 0.077
    ry = 0.092 if y < 0 else 0.101
    rz = 0.118 if z > 0 else 0.112
    px, py, pz = x * (rx + off), y * (ry + off), z * (rz + off)
    # Kiefer zum Kinn hin schmaler, Wangen etwas flacher
    if z < 0:
        px *= 1.0 - 0.14 * smoothstep(0.0, 1.0, -z)
    # Hinterkopf unten zum Nacken einziehen
    if y > 0:
        py *= 1.0 - 0.42 * smoothstep(-0.15, -0.85, z)
    front = max(0.0, -y) ** 2
    # Kinn und Mund nach vorne, Gesicht vorne etwas breiter/flacher
    py -= 0.03 * math.exp(-((z + 0.74) / 0.22) ** 2) * front
    py -= 0.012 * math.exp(-((z + 0.45) / 0.2) ** 2) * front
    # Schläfen leicht eingezogen
    if z > 0.05:
        px *= 1.0 - 0.06 * math.exp(-((z - 0.35) / 0.25) ** 2) * max(0.0, -y)
    return Vector((px, py, pz))


def deformed_sphere(name, m, off=0.0, useg=40, vseg=28, keep=None):
    """off: fester Abstand oder Funktion(d) → Abstand (für die Haarschale)"""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=1.0)
    dirs = {}
    for v in bm.verts:
        d = v.co.normalized(); dirs[v] = d.copy()
        v.co = head_point(d, off(d) if callable(off) else off)
    if keep:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(dirs[v])], context='VERTS')
    o = new_obj(name, bm, m); smooth(o)
    return o


hp = []
face = deformed_sphere('Face', m_skin)
# Augenhöhlen und Brauenbogen einarbeiten
EYE_X, EYE_Z = 0.031, 0.004
for v in face.data.vertices:
    c = v.co
    if c.y < -0.03:
        for ex in (-EYE_X, EYE_X):
            g = math.exp(-((c.x - ex) ** 2 + ((c.z - EYE_Z) * 1.3) ** 2) / (0.015 ** 2))
            c.y += 0.007 * g
        c.y -= 0.0035 * math.exp(-((c.z - 0.024) / 0.008) ** 2) * math.exp(-(c.x / 0.05) ** 2)   # Brauenbogen
        c.y -= 0.004 * math.exp(-((c.z + 0.025) / 0.02) ** 2) * math.exp(-((abs(c.x) - 0.04) / 0.015) ** 2)   # Wangenknochen
face.data.update()
hp.append(face)
fy = lambda x, z: surface_front_y(face, x, z)

# Augen: Augapfel, Iris, Pupille, Oberlid
for sx in (-1, 1):
    ex = sx * EYE_X
    ey = fy(ex, EYE_Z) + 0.0092
    ec = Vector((ex, ey, EYE_Z))
    hp.append(sphere(0.012, loc=ec, m=m_eyew, seg=12))
    hp.append(sphere(1.0, loc=ec + Vector((0, -0.0109, 0)), scale=(0.0063, 0.0022, 0.0063), m=m_iris, seg=14))
    hp.append(sphere(1.0, loc=ec + Vector((0, -0.0124, 0)), scale=(0.0028, 0.0012, 0.0028), m=m_pupil, seg=10))
    lid = sphere(0.0132, loc=(0, 0, 0), m=m_skin, seg=14)
    bm = bmesh.new(); bm.from_mesh(lid.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 0.0043 or v.co.y > 0.004], context='VERTS')
    bm.to_mesh(lid.data); bm.free()
    lid.data.transform(Matrix.Translation(ec)); hp.append(lid)
    lo = sphere(0.0127, loc=(0, 0, 0), m=m_skin, seg=14)   # Unterlid
    bm = bmesh.new(); bm.from_mesh(lo.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > -0.0088 or v.co.y > 0.004], context='VERTS')
    bm.to_mesh(lo.data); bm.free()
    lo.data.transform(Matrix.Translation(ec)); hp.append(lo)
    # Augenbrauen
    hp.append(sphere(1.0, loc=(sx * 0.033, fy(sx * 0.033, 0.025) + 0.001, 0.026), scale=(0.019, 0.004, 0.0032),
                     m=m_hair, seg=12, rot=(0, sx * -0.06, 0)))
    # Ohren
    hp.append(sphere(1.0, loc=(sx * 0.074, 0.008, -0.008), scale=(0.008, 0.017, 0.028), m=m_skin, seg=14, rot=(0, 0, sx * -0.25)))

# Nase: Querschnitte entlang Z, Mitte wandert zur Spitze nach vorne
nose = []
for z, dy, rx, ry in ((0.010, 0.005, 0.0055, 0.006), (-0.002, -0.001, 0.006, 0.007), (-0.016, -0.005, 0.007, 0.008),
                      (-0.028, -0.009, 0.0085, 0.009), (-0.036, -0.010, 0.011, 0.009), (-0.042, -0.006, 0.011, 0.008),
                      (-0.046, 0.0, 0.008, 0.007)):
    nose.append((z, 0.0, fy(0.0, z) + dy + ry * 0.6, rx, ry))
nose_o = loft(nose, m=m_skin, steps=16, n=2.0)
for p in nose_o.data.polygons:
    p.use_smooth = True
hp.append(nose_o)
for sx in (-1, 1):   # Nasenflügel
    hp.append(sphere(1.0, loc=(sx * 0.0095, fy(0.0, -0.038) - 0.004, -0.039), scale=(0.0055, 0.007, 0.0055), m=m_skin, seg=10))
# Mund
hp.append(sphere(1.0, loc=(0, fy(0.0, -0.064) + 0.0015, -0.064), scale=(0.021, 0.0055, 0.0042), m=m_lips, seg=16))
hp.append(sphere(1.0, loc=(0, fy(0.0, -0.073) + 0.0035, -0.0725), scale=(0.018, 0.0055, 0.0045), m=m_lips, seg=16))


# Kurze braune Haare: Schale über dem Schädel mit Haaransatz
def hairline(d):
    """Höhe des Haaransatzes (in Richtungs-Z) je nach Winkel um den Kopf"""
    phi = abs(math.atan2(d.x, -d.y))   # 0 = vorne, π = hinten
    pts = ((0.0, 0.43), (0.45, 0.41), (0.9, 0.30), (1.3, 0.20), (1.75, 0.12), (2.2, -0.30), (math.pi, -0.50))
    for (a0, h0), (a1, h1) in zip(pts, pts[1:]):
        if a0 <= phi <= a1:
            return h0 + (h1 - h0) * (phi - a0) / (a1 - a0)
    return pts[-1][1]


def hair_off(d):
    s = smoothstep(-0.04, 0.06, d.z - hairline(d))
    return -0.004 + 0.011 * s + 0.010 * max(0.0, d.z) ** 1.5 * s   # oben voller


hair = deformed_sphere('Hair', m_hair, off=hair_off, keep=lambda d: d.z > hairline(d) - 0.2)
hp.append(hair)
# Hals
hp.append(loft([(-0.17, 0, 0.012, 0.050, 0.052), (-0.08, 0, 0.012, 0.050, 0.054), (-0.04, 0, 0.0, 0.05, 0.06)], m=m_skin, steps=20))

# alles bisher Gebaute liegt relativ zur Kopfmitte → auf den Halsring-Ursprung schieben
for o in hp:
    o.data.transform(Matrix.Translation(HC))
# Kühlunterwäsche-Kragen und Helmring
hp.append(loft([(-0.02, 0, 0, 0.13, 0.13), (0.004, 0, 0, 0.13, 0.13), (0.004, 0, 0.012, 0.052, 0.054)], m=m_under, steps=24, cap0=False, cap1=False))
hp.append(torus(0.142, 0.013, loc=(0, 0, 0.012), m=m_ring, seg=36))
hp.append(torus(0.147, 0.008, loc=(0, 0, 0.0), m=m_wrist, seg=36, mseg=6))

# Helmschale (EVVA): weißer Hartschalen-Überzug hinten/oben, vorne offen
BC = Vector((0.0, -0.012, 0.119))    # Mitte der Druckhaube (relativ zum Halsring)
R_BUB, R_SHELL, R_VIS = 0.18, 0.196, 0.188


def cap_sphere(r, keep, m, name, seg=40):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=r)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co.normalized(), v.co + BC)], context='VERTS')
    bmesh.ops.translate(bm, vec=BC, verts=bm.verts)
    o = new_obj(name, bm, m); smooth(o); return o


shell = cap_sphere(R_SHELL, lambda d, p: p.z > 0.03 and not (d.y < -0.02 and d.z < 0.70), m_shell, 'Shell')
solidify(shell, 0.007, offset=-1.0); smooth(shell)
hp.append(shell)
# Helmlampen links und rechts an der Schale
for sx in (-1, 1):
    lp = BC + Vector((sx * 0.192, -0.035, 0.035))
    hp.append(box((0.035, 0.10, 0.045), loc=lp, m=m_hlight, bevel=0.01, rot=(0, 0, sx * -0.25)))
    hp.append(cyl(0.013, 0.006, loc=lp + Vector((sx * -0.012, -0.05, 0.004)), m=m_lamp, rot=(math.pi / 2, 0, sx * -0.25), seg=14))

head = join(hp, 'Head')
head.location = (0, 0, NECK_Z)
head.parent = root

# Klare Druckhaube (eigenes Objekt, Godot macht daraus Glas)
bubble = cap_sphere(R_BUB, lambda d, p: p.z > 0.02, m_glass, 'Bubble')
bubble.parent = head   # Kopf-Koordinaten, nickt mit
# Goldenes Sonnenvisier, halb hochgeschoben: bedeckt vorne nur den oberen Teil, Gesicht bleibt frei
visor = cap_sphere(R_VIS, lambda d, p: d.y < -0.12 and 0.28 < d.z < 0.8, m_visor, 'Visor')
solidify(visor, 0.004, offset=-1.0); smooth(visor)
visor.parent = head

# =====================================================================
#  Auf Spielgröße skalieren, prüfen, exportieren
# =====================================================================
bpy.context.view_layer.update()
top = max((o.matrix_world @ Vector(c)).z for o in (body, head, bubble, visor) for c in o.bound_box)
S = TOTAL_H / top
for o in (body, arm_l, arm_r, head, bubble, visor):
    o.data.transform(Matrix.Scale(S, 4))
    o.location = o.location * S
bpy.context.view_layer.update()

tris = 0
for o in (body, arm_l, arm_r, head, bubble, visor):
    t = sum(len(p.vertices) - 2 for p in o.data.polygons)
    tris += t
    print('MESH %-7s Dreiecke %6d  Materialien %s' % (o.name, t, ', '.join(m.name for m in o.data.materials)))
print('PAUL Dreiecke gesamt', tris, ' Skalierung', round(S, 4), ' Höhe', TOTAL_H)

for o in bpy.context.selected_objects: o.select_set(False)
root.select_set(True)
for c in root.children_recursive: c.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'paul.glb'), export_format='GLB', use_selection=True,
                          export_apply=True, export_yup=True, export_materials='EXPORT')
print('EXPORT paul.glb')
