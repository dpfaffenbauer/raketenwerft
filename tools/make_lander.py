"""Baut die Modelle für die Mondlandung im realistischen Apollo-Look und exportiert sie als .glb:
  lm_descent.glb  Abstiegsstufe der Mondfähre „Adler“ (Goldfolie, vier Landebeine, Leiter, Düse) – Unterkante Fußteller bei 0
  lm_ascent.glb   Aufstiegsstufe (Kabine mit Dreiecksfenstern, Luke, Steuerdüsen, Antennen) – Unterkante bei 0
  csm_sm.glb      Service-Modul des Mutterschiffs (Aluminium, Heizkörper, große Düse) – Düsenaustritt bei 0
  lm_flag.glb     Fahnenstange mit Querstange (auf dem Mond weht kein Wind)
Maße in Metern wie beim echten Apollo (im Spiel verkleinert). Vorne (Luke, Leiter) = Blender +Y = Godot -Z.

Aufruf (ohne Fenster):
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_lander.py
Materialnamen sind Absicht: Godot ersetzt „Foil“, „FoilBlack“, „FoilSilver“ durch Folie mit Knitter-Normalen und „Bell“ durch eine glühfähige Düse.
"""
import bpy, bmesh, math, os
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models')
os.makedirs(OUT, exist_ok=True)
MATS = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()


def mat(name, color, rough=0.5, metal=0.0):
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
    MATS[name] = m
    return m


def setmat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)


def link(o):
    if o.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(o)
    return o


def apply_mods(o):
    for md in list(o.modifiers):
        with bpy.context.temp_override(object=o, active_object=o):
            bpy.ops.object.modifier_apply(modifier=md.name)


def shade(o, smooth=False, angle=0.6):
    for p in o.data.polygons:
        p.use_smooth = smooth
    if smooth:
        # harte Kanten bleiben hart (Folienkästen), runde Teile werden weich
        try:
            with bpy.context.temp_override(object=o, active_object=o, selected_editable_objects=[o]):
                bpy.ops.object.shade_auto_smooth(angle=angle)
        except Exception:
            pass
    return o


def bevel(o, w, seg=2):
    b = o.modifiers.new('Bevel', 'BEVEL'); b.width = w; b.segments = seg; b.limit_method = 'ANGLE'
    apply_mods(o)
    return o


def box(size, loc=(0, 0, 0), m=None, bev=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object; o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if m: setmat(o, m)
    if bev: bevel(o, bev)
    return shade(o, bev > 0, 0.5)


def cyl(r, h, loc=(0, 0, 0), m=None, seg=32, rot=(0, 0, 0), r2=None, smooth=True, bev=0.0):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r, depth=h, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r2, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    if m: setmat(o, m)
    if bev: bevel(o, bev)
    return shade(o, smooth, 0.9)


def sphere(r, loc=(0, 0, 0), m=None, seg=24, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=r, location=loc)
    o = bpy.context.active_object; o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if m: setmat(o, m)
    return shade(o, True, 1.2)


def strut(p1, p2, r, m, seg=12):
    """Rohr von p1 nach p2"""
    p1 = Vector(p1); p2 = Vector(p2)
    d = p2 - p1
    bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r, depth=d.length, location=(p1 + p2) / 2)
    o = bpy.context.active_object
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    setmat(o, m)
    return shade(o, True, 1.2)


def lathe(profile, m=None, steps=48, name='Lathe'):
    """Drehkörper aus [(radius, höhe)] von unten nach oben"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); link(o)
    bm = bmesh.new()
    vs = [bm.verts.new((r, 0, z)) for r, z in profile]
    es = [bm.edges.new((vs[i], vs[i + 1])) for i in range(len(vs) - 1)]
    bmesh.ops.spin(bm, geom=vs + es, cent=(0, 0, 0), axis=(0, 0, 1), angle=math.tau, steps=steps, use_merge=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    if m: setmat(o, m)
    bpy.context.view_layer.objects.active = o
    return shade(o, True, 1.0)


def prism(poly, z0, z1, m, name='Prism'):
    """Senkrechtes Prisma aus einem Umriss [(x, y)] zwischen z0 und z1"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); link(o)
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, z0)) for x, y in poly]
    hi = [bm.verts.new((x, y, z1)) for x, y in poly]
    n = len(poly)
    bm.faces.new(list(reversed(lo))); bm.faces.new(hi)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    setmat(o, m)
    return shade(o, False)


def hull(points, m, name='Hull'):
    """Konvexe Hülle aus Punkten (für die kantige Kabine)"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); link(o)
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    setmat(o, m)
    return shade(o, False)


def join(objs, name):
    objs = [o for o in objs if o]
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name
    return o


def export(objs, fname):
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fname), export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_materials='EXPORT')
    print('EXPORT', fname)


# Materialien (Godot verfeinert die Folien)
def M_foil(): return mat('Foil', (0.86, 0.62, 0.22), 0.28, 1.0)          # Gold-/Bernsteinfolie
def M_foilb(): return mat('FoilBlack', (0.05, 0.05, 0.055), 0.35, 0.4)   # schwarze Folie
def M_foils(): return mat('FoilSilver', (0.82, 0.83, 0.85), 0.22, 1.0)   # silberne Folie
def M_panel(): return mat('Panel', (0.62, 0.62, 0.6), 0.55, 0.55)        # eloxiertes Aluminium
def M_panel2(): return mat('PanelDark', (0.32, 0.32, 0.31), 0.5, 0.5)
def M_metal(): return mat('Metal', (0.74, 0.74, 0.72), 0.3, 0.9)
def M_window(): return mat('Window', (0.02, 0.025, 0.035), 0.05, 0.2)
def M_bell(): return mat('Bell', (0.16, 0.15, 0.14), 0.45, 0.8)
def M_white(): return mat('Radiator', (0.9, 0.9, 0.88), 0.6, 0.0)

# =====================================================================
#  Abstiegsstufe (Unterkante Fußteller bei z=0)
# =====================================================================
reset()
parts = []
W = 2.1            # halbe Breite des Kastens
C = 0.75           # abgeschrägte Ecken (Achteck)
Z0, Z1 = 1.55, 3.2
octa = [(W, -W + C), (W, W - C), (W - C, W), (-W + C, W), (-W, W - C), (-W, -W + C), (-W + C, -W), (W - C, -W)]
body = prism(octa, Z0, Z1, M_foil(), 'Body'); parts.append(body)
# Folienfelder: schwarze und silberne Flächen an den Ecken und unten, wie beim echten Adler
for k in range(4):
    a = k * math.pi / 2 + math.pi / 4
    cx, cy = math.cos(a) * (W - C * 0.5) * 1.0, math.sin(a) * (W - C * 0.5)
    pnl = box((C * 1.38, 0.04, Z1 - Z0 - 0.3), loc=(cx * 1.012, cy * 1.012, (Z0 + Z1) / 2 - 0.05), m=M_foilb(), rot=(0, 0, a + math.pi / 2))
    parts.append(pnl)
bottom = prism([(x * 0.98, y * 0.98) for x, y in octa], Z0 - 0.12, Z0, M_foils(), 'Bottom'); parts.append(bottom)
top = prism([(x * 0.99, y * 0.99) for x, y in octa], Z1, Z1 + 0.06, M_foils(), 'Top'); parts.append(top)
# Düse der Abstiegsstufe
bell = lathe([(0.75, 1.05), (0.72, 1.2), (0.6, 1.45), (0.42, 1.62), (0.3, 1.75)], M_bell(), name='DBell')
parts.append(bell)
# Landebeine: vorne (+Y, mit Leiter), hinten, links, rechts
for k in range(4):
    a = k * math.pi / 2 + math.pi / 2          # k=0: +Y (vorne)
    d = Vector((math.cos(a), math.sin(a), 0)); s = Vector((-d.y, d.x, 0))
    top_p = d * (W - 0.05) + Vector((0, 0, Z1 - 0.2))
    foot = d * 4.15 + Vector((0, 0, 0.32))
    parts.append(strut(top_p, foot, 0.11, M_foil()))
    parts.append(strut(top_p + d * 0.02, foot + Vector((0, 0, 0.05)), 0.075, M_foilb()))  # dunkle Wicklung (etwas dünner, scheint durch)
    knee = d * 3.55 + Vector((0, 0, 0.95))
    for sg in (-1, 1):
        base = d * (W - 0.1) + s * sg * 1.2 + Vector((0, 0, Z0 + 0.05))
        parts.append(strut(base, knee, 0.055, M_metal()))
    parts.append(strut(d * (W - 0.1) + Vector((0, 0, Z0 + 0.05)), knee, 0.05, M_metal()))
    pad = lathe([(0.0, 0.0), (0.38, 0.02), (0.5, 0.12), (0.52, 0.22), (0.12, 0.3), (0.0, 0.32)], M_foils(), steps=24, name='Pad')
    pad.location = (foot.x, foot.y, 0.0); parts.append(pad)
# Leiter am vorderen Bein + Plattform (Porch)
d = Vector((0, 1, 0))
lt = d * (W + 0.05) + Vector((0, 0, Z1 - 0.15)); lb = d * 3.85 + Vector((0, 0, 0.75))
for sg in (-1, 1):
    parts.append(strut(lt + Vector((sg * 0.32, 0, 0)), lb + Vector((sg * 0.32, 0, 0)), 0.028, M_metal()))
for i in range(9):
    p = lt.lerp(lb, (i + 0.5) / 9)
    parts.append(strut(p + Vector((-0.32, 0, 0)), p + Vector((0.32, 0, 0)), 0.02, M_metal()))
porch = box((0.95, 0.75, 0.05), loc=(0, W + 0.35, Z1 + 0.02), m=M_metal()); parts.append(porch)
for sg in (-1, 1):
    parts.append(strut((sg * 0.45, W + 0.05, Z1 + 0.02), (sg * 0.45, W + 0.7, Z1 + 0.9), 0.022, M_metal()))
# Geräte-Kasten (MESA) und Plakette am Bein
mesa = box((1.0, 0.08, 0.7), loc=(-1.15, W - 0.35, Z0 + 0.6), m=M_foils(), rot=(0, 0, 0)); parts.append(mesa)
plaque = box((0.36, 0.02, 0.24), loc=(0.0, W + 0.11, Z1 - 0.55), m=M_metal()); parts.append(plaque)
desc = join(parts, 'Descent')
export([desc], 'lm_descent.glb')

# =====================================================================
#  Aufstiegsstufe (Unterkante bei z=0, Kabine vorne = +Y)
# =====================================================================
reset()
parts = []
# Kabine: vorne kantiges „Gesicht“ (konvexe Hülle), hinten Geräteraum
face = hull([(-1.15, 1.25, 0.25), (1.15, 1.25, 0.25), (-1.3, 0.9, 0.0), (1.3, 0.9, 0.0),
             (-1.3, 1.05, 1.7), (1.3, 1.05, 1.7), (-0.95, 1.15, 2.05), (0.95, 1.15, 2.05),
             (-1.3, -0.4, 0.0), (1.3, -0.4, 0.0), (-1.3, -0.4, 2.15), (1.3, -0.4, 2.15),
             (-0.9, -0.4, 2.45), (0.9, -0.4, 2.45), (-0.9, 0.6, 2.45), (0.9, 0.6, 2.45)], M_panel(), 'Cabin')
parts.append(face)
aft = hull([(-1.0, -0.4, 0.35), (1.0, -0.4, 0.35), (-1.0, -0.4, 2.1), (1.0, -0.4, 2.1),
            (-0.85, -1.75, 0.55), (0.85, -1.75, 0.55), (-0.85, -1.75, 1.95), (0.85, -1.75, 1.95)], M_panel2(), 'Aft')
parts.append(aft)
# schwarze Folie an den Wangen (um die Steuerdüsen herum)
for sg in (-1, 1):
    parts.append(box((0.04, 1.2, 1.3), loc=(sg * 1.31, 0.25, 1.05), m=M_foilb()))
    parts.append(box((0.04, 1.0, 0.9), loc=(sg * 1.01, -1.05, 1.25), m=M_foilb(), rot=(0, 0, sg * 0.12)))
# Dreiecksfenster vorne, darunter die viereckige Luke
for sg in (-1, 1):
    me = bpy.data.meshes.new('Win'); o = bpy.data.objects.new('Win', me); link(o)
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in ((sg * 0.18, 1.27, 1.25), (sg * 0.78, 1.21, 1.25), (sg * 0.22, 1.2, 1.82))]
    bm.faces.new(vs if sg < 0 else list(reversed(vs)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free(); setmat(o, M_window())
    # Fenster nach außen schieben, damit es über der Kabine liegt
    o.location.y += 0.03
    parts.append(o)
parts.append(box((0.82, 0.05, 0.82), loc=(0, 1.27, 0.62), m=M_panel2()))   # Luke
parts.append(box((0.6, 0.06, 0.08), loc=(0, 1.3, 0.62), m=M_metal()))      # Griff
parts.append(box((0.12, 0.06, 0.3), loc=(0, 1.31, 1.95), m=M_window()))    # Andock-Fenster oben
# Andock-Tunnel oben
parts.append(cyl(0.42, 0.45, loc=(0, 0.1, 2.65), m=M_panel(), seg=32))
parts.append(cyl(0.46, 0.08, loc=(0, 0.1, 2.88), m=M_metal(), seg=32))
# Steuerdüsen-Pakete (RCS) an den vier Ecken
for sx in (-1, 1):
    for sy in (-1, 1):
        p = Vector((sx * 1.55, sy * 0.95 - 0.35, 1.55))
        parts.append(strut((sx * 1.25, p.y, 1.55), p, 0.07, M_metal()))
        parts.append(box((0.26, 0.26, 0.26), loc=p, m=M_panel2()))
        for dv in ((0, 0, 1), (0, 0, -1), (sx, 0, 0), (0, sy, 0)):
            dd = Vector(dv)
            c = cyl(0.06, 0.24, loc=p + dd * 0.22, m=M_bell(), seg=12, r2=0.025)
            c.rotation_mode = 'QUATERNION'; c.rotation_quaternion = Vector((0, 0, -1)).rotation_difference(dd)
            bpy.ops.object.select_all(action='DESELECT'); c.select_set(True); bpy.context.view_layer.objects.active = c
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
            parts.append(c)
# Antennen: Rendezvous-Radar vorne oben, S-Band-Schüssel rechts, zwei UKW-Stäbe
parts.append(strut((0, 0.95, 2.3), (0, 1.05, 2.75), 0.05, M_metal()))
dish = lathe([(0.0, 0.0), (0.2, 0.03), (0.38, 0.12), (0.4, 0.14)], M_white(), steps=24, name='Radar')
dish.rotation_euler = (math.radians(-60), 0, 0); dish.location = (0, 1.1, 2.8); parts.append(dish)
parts.append(strut((0.9, -0.2, 2.2), (1.25, -0.25, 2.75), 0.04, M_metal()))
sb = lathe([(0.0, 0.0), (0.2, 0.03), (0.35, 0.1), (0.37, 0.12)], M_white(), steps=24, name='SBand')
sb.rotation_euler = (math.radians(30), math.radians(40), 0); sb.location = (1.3, -0.25, 2.85); parts.append(sb)
for sx in (-1, 1):
    parts.append(strut((sx * 0.6, -1.2, 1.95), (sx * 0.95, -1.5, 2.9), 0.015, M_metal()))
# Aufstiegsdüse (klein, unten)
abell = lathe([(0.48, -0.55), (0.44, -0.4), (0.32, -0.2), (0.25, 0.0)], M_bell(), name='ABell')
parts.append(abell)
asc = join(parts, 'Ascent')
export([asc], 'lm_ascent.glb')

# =====================================================================
#  Service-Modul des Mutterschiffs (Radius 1,25 wie die Kapsel im Spiel, Düsenaustritt bei 0)
# =====================================================================
reset()
parts = []
R = 1.25; BH = 1.9; H = 3.6
parts.append(cyl(R, H, loc=(0, 0, BH + H / 2), m=M_foils(), seg=64))
parts.append(cyl(R * 0.98, 0.12, loc=(0, 0, BH + 0.06), m=M_panel2(), seg=64))
parts.append(cyl(R + 0.02, 0.1, loc=(0, 0, BH + H - 0.05), m=M_panel(), seg=64))
# weiße Heizkörper-Streifen
for k in range(6):
    a = k / 6 * math.tau + 0.3
    parts.append(box((0.05, 0.55, H * 0.55), loc=(math.cos(a) * (R + 0.01), math.sin(a) * (R + 0.01), BH + H * 0.45), m=M_white(), rot=(0, 0, a)))
# Steuerdüsen-Pakete
for k in range(4):
    a = k / 4 * math.tau + math.pi / 4
    p = Vector((math.cos(a) * (R + 0.18), math.sin(a) * (R + 0.18), BH + H - 0.8))
    parts.append(box((0.32, 0.4, 0.4), loc=p, m=M_panel(), rot=(0, 0, a)))
    for dz in (-1, 1):
        parts.append(cyl(0.06, 0.22, loc=p + Vector((0, 0, dz * 0.3)), m=M_bell(), seg=12, r2=0.03, rot=(0 if dz > 0 else math.pi, 0, 0)))
# Hochleistungsantenne (vier Schüsseln an einem Ausleger)
base = Vector((R + 0.1, 0, BH + 0.4))
tip = Vector((R + 1.3, 0, BH - 0.3))
parts.append(strut(base, tip, 0.05, M_metal()))
for sx in (-1, 1):
    for sz in (-1, 1):
        d = lathe([(0.0, 0.0), (0.18, 0.03), (0.28, 0.09)], M_white(), steps=20, name='HGA')
        d.rotation_euler = (0, math.radians(90), 0); d.location = tip + Vector((0.05, sx * 0.3, sz * 0.3)); parts.append(d)
# Haupttriebwerk (SPS)
prof = []
for i in range(12):
    tt = i / 11
    r = 0.42 + 0.53 * (1 - (1 - tt) ** 2.0)
    prof.append((r, BH * (1 - tt)))
prof.reverse()
sps = lathe(prof, M_bell(), name='SPS'); parts.append(sps)
parts.append(cyl(0.5, 0.3, loc=(0, 0, BH + 0.05), m=M_panel2(), seg=32))
sm = join(parts, 'ServiceModule')
export([sm], 'csm_sm.glb')

# =====================================================================
#  Fahnenstange mit Querstange (unten bei 0, Höhe 2,4; das Tuch hängt an der Querstange)
# =====================================================================
reset()
parts = []
parts.append(cyl(0.022, 2.4, loc=(0, 0, 1.2), m=M_metal(), seg=12))
parts.append(cyl(0.016, 1.25, loc=(0.62, 0, 2.32), m=M_metal(), seg=10, rot=(0, math.pi / 2, 0)))
# das Tuch selbst baut Godot (mondwelt.gd), mit sauberen Bild-Koordinaten für die Fahne
flag = join(parts, 'Flag')
export([flag], 'lm_flag.glb')
