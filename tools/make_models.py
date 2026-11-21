"""Baut die 3D-Modelle der Raketenwerft (Raketenteile, Landschaft) im realistischen Stil und exportiert sie als .glb.

Aufruf (ohne Fenster):
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_models.py
Ausgabe: models/*.glb  (Blender: Z oben  ->  glTF/Godot: Y oben)
Materialnamen sind Absicht: Godot färbt "Paint" in der Stufenfarbe, "Accent" in der Akzentfarbe.
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models')
os.makedirs(OUT, exist_ok=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()


MATS = {}
def mat(name, color, rough=0.5, coat=0.0, metal=0.0, alpha=1.0, emit=None):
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
        b.inputs['Coat Weight'].default_value = coat
    if alpha < 1.0:
        b.inputs['Alpha'].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1.0)
        b.inputs['Emission Strength'].default_value = 1.0
    MATS[name] = m
    return m


def setmat(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def apply_mods(obj):
    for md in list(obj.modifiers):
        with bpy.context.temp_override(object=obj, active_object=obj):
            bpy.ops.object.modifier_apply(modifier=md.name)


def finish(obj, bevel=0.0, bevel_seg=3, sub=0, solid=0.0):
    if solid:
        s = obj.modifiers.new('Solid', 'SOLIDIFY'); s.thickness = solid; s.offset = 0.0
    if bevel:
        b = obj.modifiers.new('Bevel', 'BEVEL'); b.width = bevel; b.segments = bevel_seg; b.limit_method = 'ANGLE'
    if sub:
        d = obj.modifiers.new('Sub', 'SUBSURF'); d.levels = sub; d.render_levels = sub
    apply_mods(obj)
    smooth(obj)
    return obj


def link(obj):
    if obj.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def sphere(r, loc=(0, 0, 0), scale=(1, 1, 1), m=None, seg=48):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=r, location=loc)
    o = bpy.context.active_object; o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if m: setmat(o, m)
    smooth(o); return o


def cyl(r, h, loc=(0, 0, 0), m=None, seg=48, rot=(0, 0, 0), bevel=0.0, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r, depth=h, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r2, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    if m: setmat(o, m)
    if bevel: finish(o, bevel=bevel)
    else: smooth(o)
    return o


def box(size, loc=(0, 0, 0), m=None, bevel=0.0, rot=(0, 0, 0), sub=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object; o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if m: setmat(o, m)
    finish(o, bevel=bevel, sub=sub)
    return o


def torus(R, r, loc=(0, 0, 0), m=None, rot=(0, 0, 0), seg=64):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg, minor_segments=16, location=loc, rotation=rot)
    o = bpy.context.active_object
    if m: setmat(o, m)
    smooth(o); return o


def lathe(profile, m=None, steps=64, name='Lathe'):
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
    smooth(o)
    bpy.context.view_layer.objects.active = o
    return o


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
        for c in o.children_recursive: c.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fname), export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_materials='EXPORT')
    print('EXPORT', fname)


def parent(child, par):
    child.parent = par
    child.matrix_parent_inverse = par.matrix_world.inverted()


# Farben im Vinyl-Look
SKIN = (1.0, 0.72, 0.52); HAIR = (0.33, 0.2, 0.12); WHITE = (0.95, 0.95, 0.97); ORANGE = (1.0, 0.42, 0.08)
DARK = (0.05, 0.05, 0.07); BOOT = (0.18, 0.2, 0.3); PINK = (1.0, 0.45, 0.45); BLUE = (0.2, 0.45, 0.95)

# Paul, der Astronaut: eigenes Skript tools/make_paul.py (realistischer Raumanzug)

# =====================================================================
#  Raketen-Bauteile (gleiche Maße wie im Spiel: Radius 1,25)
# =====================================================================
RC = 1.25
def M_white(): return mat('White', WHITE, 0.32, 0.7)
def M_paint(): return mat('Paint', (0.9, 0.22, 0.27), 0.3, 0.8)
def M_dark(): return mat('Dark', (0.2, 0.22, 0.28), 0.4, 0.5)
def M_metal(): return mat('Metal', (0.72, 0.76, 0.84), 0.3, 0.6)
def M_accent(): return mat('Accent', ORANGE, 0.3, 0.7)
def M_glass(): return mat('Glass', (0.25, 0.72, 1.0), 0.05, 1.0)
def M_shield(): return mat('Shield', (0.42, 0.28, 0.18), 0.6, 0.2)

# Tank-Segment (Höhe 3,2, Unterkante bei 0)
reset()
t = cyl(RC, 3.16, loc=(0, 0, 1.6), m=M_white(), seg=64, bevel=0.08)
r1 = torus(RC + 0.01, 0.07, loc=(0, 0, 0.06), m=M_metal(), seg=64)
r2 = torus(RC + 0.01, 0.07, loc=(0, 0, 3.14), m=M_metal(), seg=64)
band = cyl(RC + 0.02, 0.42, loc=(0, 0, 0.55), m=M_paint(), seg=64, bevel=0.05)
pts = []
for k in range(12):  # Nieten-Knubbel an den Ringen
    a = k / 12 * math.tau
    pts.append(sphere(0.05, loc=(math.cos(a) * (RC + 0.06), math.sin(a) * (RC + 0.06), 3.0), m=M_metal(), seg=12))
export([join([t, r1, r2, band] + pts, 'Tank')], 'tank.glb')

# Kapsel (Höhe 2,9, Unterkante bei 0)
reset()
body = lathe([(0.0, 0.32), (1.2, 0.32), (1.24, 0.42), (1.18, 0.6), (0.62, 2.05), (0.5, 2.25), (0.48, 2.5), (0.0, 2.5)], M_white(), name='CapBody')
finish(body, bevel=0.03, bevel_seg=2)
shield = lathe([(0.0, 0.0), (1.05, 0.03), (1.27, 0.14), (1.28, 0.34), (0.0, 0.34)], M_shield(), name='Shield'); finish(shield, bevel=0.03)
dock = torus(0.46, 0.06, loc=(0, 0, 2.5), m=M_accent())
cap_top = lathe([(0.45, 2.5), (0.42, 2.75), (0.25, 2.88), (0.0, 2.9)], M_accent(), name='CapTop')
parts = [body, shield, dock, cap_top]
for k, a in enumerate((-0.4, 0.4)):  # große runde Bullaugen
    n = Vector((math.sin(a), -math.cos(a), 0.45)).normalized()
    pos = Vector((math.sin(a) * 0.93, -math.cos(a) * 0.93, 1.3))
    rim = torus(0.25, 0.06, loc=pos, m=M_accent())
    rim.rotation_mode = 'QUATERNION'; rim.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(n)
    glass = sphere(0.24, loc=pos, scale=(1, 1, 1), m=M_glass(), seg=32)
    glass.rotation_mode = 'QUATERNION'; glass.rotation_quaternion = rim.rotation_quaternion
    glass.scale = (1, 1, 0.35)
    for o in (rim, glass):
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    parts += [rim, glass]
for k in range(4):  # Steuerdüsen
    a = k / 4 * math.tau + math.pi / 4
    parts.append(box((0.22, 0.22, 0.16), loc=(math.cos(a) * 0.98, math.sin(a) * 0.98, 1.55), m=M_metal(), bevel=0.05, rot=(0, 0, a)))
parts.append(cyl(0.015, 0.9, loc=(0.3, 0, 3.0), m=M_dark(), seg=8))
parts.append(sphere(0.05, loc=(0.3, 0, 3.45), m=mat('Red', (0.95, 0.2, 0.25), 0.35, 0.7), seg=12))
export([join(parts, 'Capsule')], 'capsule.glb')

# Düse (Höhe 1, Austritt Radius 1 – im Spiel skaliert)
reset()
prof = []
for i in range(14):
    tt = i / 13
    r = 0.3 + 0.7 * (1 - (1 - tt) ** 2.2)
    prof.append((r, 1.0 - tt))
prof.reverse()
bell = lathe(prof, M_dark(), name='Bell'); finish(bell, solid=0.05)
lip = torus(1.0, 0.06, loc=(0, 0, 0.0), m=M_accent())
throat = torus(0.31, 0.06, loc=(0, 0, 1.0), m=M_metal())
export([join([bell, lip, throat], 'Bell')], 'bell.glb')

# Flosse (Wurzel an x=0, Unterkante bei 0, Dicke in y)
reset()
me = bpy.data.meshes.new('Fin'); fin = bpy.data.objects.new('Fin', me); link(fin)
bm = bmesh.new()
poly = [(0, 0), (1.6, -0.5), (1.65, 0.3), (0, 2.8)]
top = [bm.verts.new((x, -0.07, z)) for x, z in poly]
bot = [bm.verts.new((x, 0.07, z)) for x, z in poly]
bm.faces.new(top); bm.faces.new(list(reversed(bot)))
for i in range(4):
    j = (i + 1) % 4
    bm.faces.new((top[i], top[j], bot[j], bot[i]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me); bm.free()
setmat(fin, M_paint()); finish(fin, bevel=0.06, bevel_seg=3)
export([fin], 'fin.glb')

# Booster (Unterkante bei 0)
reset()
b_body = cyl(0.62, 7.6, loc=(0, 0, 0.9 + 3.8), m=M_white(), seg=48, bevel=0.05)
b_nose = lathe([(0.62, 8.5), (0.6, 8.9), (0.45, 9.5), (0.2, 10.0), (0.0, 10.15)], M_paint(), name='BNose')
bands = [cyl(0.64, 0.35, loc=(0, 0, z), m=M_paint(), seg=48, bevel=0.04) for z in (2.0, 7.9)]
bprof = [(0.48, 0.0), (0.42, 0.3), (0.3, 0.7), (0.22, 0.9)]
b_bell = lathe(bprof, M_dark(), name='BBell'); finish(b_bell, solid=0.04)
b_lip = torus(0.48, 0.04, loc=(0, 0, 0), m=M_accent())
export([join([b_body, b_nose, b_bell, b_lip] + bands, 'Booster')], 'booster.glb')

# Stufentrenner (Höhe 0,45) mit Bolzen
reset()
ring = cyl(RC * 0.99, 0.45, loc=(0, 0, 0.225), m=M_dark(), seg=64, bevel=0.06)
bolts = []
for k in range(16):
    a = k / 16 * math.tau
    bolts.append(sphere(0.06, loc=(math.cos(a) * RC * 0.99, math.sin(a) * RC * 0.99, 0.225), m=M_accent(), seg=12))
export([join([ring] + bolts, 'Decoupler')], 'decoupler.glb')

# Triebwerks-Halterung (Höhe 0,6, oben Radius RC)
reset()
mount = lathe([(0.32, 0.0), (0.7, 0.3), (RC * 0.96, 0.6), (0.0, 0.6)], M_dark(), name='Mount'); finish(mount, bevel=0.03)
export([mount], 'mount.glb')

# =====================================================================
#  Landschaft: Laubbaum, Kiefer, Busch, Betriebsgebäude (natürliche Farben, unregelmäßige Formen)
# =====================================================================
import random
from mathutils import noise


def blob(r, loc, m, seed, rough=0.35, sub=2):
    """unregelmäßiger Klumpen (Blätterkrone, Busch): Ikosaeder, mit Rauschen verbeult, kantig schattiert"""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc)
    o = bpy.context.active_object
    for v in o.data.vertices:
        p = v.co
        d = noise.noise(Vector((p.x * 1.7 + seed, p.y * 1.7, p.z * 1.7))) * rough * r
        v.co = p + p.normalized() * d
    setmat(o, m)
    for f in o.data.polygons:
        f.use_smooth = False
    return o


random.seed(4)
reset()
bark = mat('Bark', (0.20, 0.15, 0.11), 0.9)
leaf = mat('Leaf', (0.13, 0.20, 0.07), 0.85)
leaf2 = mat('Leaf2', (0.17, 0.24, 0.09), 0.85)
trunk = cyl(0.22, 3.0, loc=(0, 0, 1.5), m=bark, seg=8, r2=0.14)
crown = [blob(1.6, (0, 0, 3.9), leaf, 1.0), blob(1.2, (0.9, 0.4, 4.4), leaf2, 2.0), blob(1.1, (-0.8, -0.5, 4.6), leaf, 3.0),
         blob(1.0, (0.2, -0.9, 3.6), leaf2, 4.0), blob(0.9, (-0.4, 0.8, 5.1), leaf, 5.0)]
export([join([trunk] + crown, 'Tree')], 'tree.glb')

reset()
bark = mat('Bark', (0.22, 0.16, 0.12), 0.9)
needle = mat('Needle', (0.07, 0.13, 0.07), 0.85)
pine = [cyl(0.16, 2.0, loc=(0, 0, 1.0), m=bark, seg=8, r2=0.1)]
for k, (r, z, h) in enumerate(((1.5, 1.8, 2.0), (1.25, 2.9, 1.9), (0.95, 3.9, 1.7), (0.6, 4.8, 1.5), (0.3, 5.6, 1.1))):
    c = cyl(r, h, loc=(0, 0, z), m=needle, seg=9, r2=0.05)
    for v in c.data.vertices:   # Zweige unregelmäßig
        if v.co.z < z - h * 0.3:
            v.co.x *= 1.0 + random.uniform(-0.25, 0.2); v.co.y *= 1.0 + random.uniform(-0.25, 0.2); v.co.z += random.uniform(-0.25, 0.1)
    for f in c.data.polygons:
        f.use_smooth = False
    pine.append(c)
export([join(pine, 'Pine')], 'pine.glb')

reset()
scrub = mat('Scrub', (0.16, 0.19, 0.08), 0.9)
scrub2 = mat('Scrub2', (0.23, 0.23, 0.11), 0.9)
bush = [blob(0.9, (0, 0, 0.5), scrub, 7.0, 0.45, 1), blob(0.7, (0.8, 0.3, 0.4), scrub2, 8.0, 0.45, 1), blob(0.6, (-0.6, -0.4, 0.35), scrub, 9.0, 0.45, 1)]
for o in bush:
    o.scale = (1.0, 1.0, 0.7)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
export([join(bush, 'Bush')], 'bush.glb')

reset()
wall = mat('Wall', (0.62, 0.62, 0.60), 0.85)
roof = mat('Roof', (0.25, 0.26, 0.27), 0.7, metal=0.3)
win = mat('Window', (0.05, 0.06, 0.07), 0.15, metal=0.4)
door = mat('Door', (0.35, 0.37, 0.4), 0.6, metal=0.4)
house = [box((6, 4, 3.2), loc=(0, 0, 1.6), m=wall),
         box((6.2, 4.2, 0.3), loc=(0, 0, 3.3), m=roof),
         box((1.4, 0.1, 2.4), loc=(-1.6, -2.0, 1.2), m=door)]
for x in (0.2, 1.6):
    house.append(box((1.0, 0.1, 0.8), loc=(x, -2.0, 2.0), m=win))
house.append(box((0.8, 0.8, 0.6), loc=(1.8, 0.8, 3.75), m=roof))   # Lüftung auf dem Dach
export([join(house, 'House')], 'house.glb')
print('FERTIG')
