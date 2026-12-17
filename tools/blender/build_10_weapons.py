# build_10_weapons.py — Blender 5.3.0 Headless
# Esculpe las 10 armas oficiales de Cazadores Andinos fieles a las 10 referencias,
# separando cada material en objetos limpios (Blade, Guard, Grip, Pommel, Gems, Chains, Runes, Wings, Feathers, Trim)
# y exportando cada arma a assets/exports/weapons/<WeaponId>.fbx + render QA.

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT_DIR = os.path.join(ROOT_DIR, "assets", "exports", "weapons")
PREVIEW_DIR = os.path.join(ROOT_DIR, "assets", "previews")
os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, metallic=0.8, roughness=0.32, emission=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission
    return m


def create_mesh_obj(name, bm, mat):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    # Suavizado limpio con aristas marcadas
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


def add_diamond_blade(bm, z_start, z_end, w_base, t_base, w_tip=0.004, t_tip=0.002, segs=18, wavy_amp=0.0, wavy_freq=5.0, jagged=False, flare_ricasso=False, notches=False):
    rings = []
    for i in range(segs + 1):
        u = i / segs
        z = z_start + (z_end - z_start) * u
        # Perfil de estrechamiento suave hacia la punta (último 18% forma punta afilada)
        if u < 0.82:
            taper = 1.0 - (u / 0.82) * 0.28
        else:
            taper = 0.72 * (1.0 - ((u - 0.82) / 0.18))
        w = max(w_tip, w_base * taper)
        th = max(t_tip, t_base * max(0.35, taper))

        if flare_ricasso and 0.06 <= u <= 0.17:
            w *= 1.38
        if jagged and 0.08 < u < 0.88:
            w *= (1.28 if (i % 2 == 0) else 0.78)
        if notches and i in (4, 8, 12):
            w *= 0.76

        x_off = math.sin(u * math.pi * wavy_freq) * wavy_amp * (1.0 - u * 0.65) if wavy_amp > 0 else 0.0
        # Sección romboidal de 4 vértices afilados (hoja con filo real + arista central)
        v_r = bm.verts.new((x_off + w, 0.0, z))
        v_f = bm.verts.new((x_off, th, z))
        v_l = bm.verts.new((x_off - w, 0.0, z))
        v_b = bm.verts.new((x_off, -th, z))
        rings.append((v_r, v_f, v_l, v_b))

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
    # Tapar base y punta
    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    tip = bm.verts.new((0.0, 0.0, z_end + 0.045))
    rl = rings[-1]
    for k in range(4):
        bm.faces.new((rl[k], rl[(k + 1) % 4], tip))


def add_tapered_cylinder(bm, p0, p1, r0, r1, sides=10, mat_scale=(1.0, 1.0)):
    vec = p1 - p0
    length = vec.length
    if length < 1e-5:
        return
    z_axis = vec.normalized()
    up = Vector((1, 0, 0)) if abs(z_axis.z) > 0.92 else Vector((0, 0, 1))
    x_axis = up.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()

    ring0, ring1 = [], []
    for i in range(sides):
        ang = (i / sides) * math.tau
        ca, sa = math.cos(ang) * mat_scale[0], math.sin(ang) * mat_scale[1]
        ring0.append(bm.verts.new(p0 + (x_axis * ca + y_axis * sa) * r0))
        ring1.append(bm.verts.new(p1 + (x_axis * ca + y_axis * sa) * r1))
    for i in range(sides):
        ni = (i + 1) % sides
        bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
    bm.faces.new(list(reversed(ring0)))
    bm.faces.new(ring1)


def add_curved_tube(bm, points, radii, sides=8):
    rings = []
    n = len(points)
    for i, pt in enumerate(points):
        if i == 0:
            tang = (points[1] - points[0]).normalized()
        elif i == n - 1:
            tang = (points[-1] - points[-2]).normalized()
        else:
            tang = (points[i + 1] - points[i - 1]).normalized()
        up = Vector((0, 1, 0)) if abs(tang.y) < 0.9 else Vector((1, 0, 0))
        rx = up.cross(tang).normalized()
        ry = tang.cross(rx).normalized()
        r = radii[i]
        ring = []
        for s in range(sides):
            a = (s / sides) * math.tau
            ring.append(bm.verts.new(pt + (rx * math.cos(a) + ry * math.sin(a)) * r))
        rings.append(ring)
    for i in range(n - 1):
        for s in range(sides):
            ns = (s + 1) % sides
            bm.faces.new((rings[i][s], rings[i][ns], rings[i + 1][ns], rings[i + 1][s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def add_icosphere(bm, center, radius, subdiv=2, scale=(1, 1, 1)):
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    for v in ret["verts"]:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + center


def add_feather_wing(bm, side=1, z_base=0.14, span=0.28, feathers=6, sweep_z=0.11):
    for f in range(feathers):
        u = f / max(1, feathers - 1)
        len_f = span * (1.0 - u * 0.42)
        ang_z = sweep_z * (1.0 - u * 1.45)
        w = 0.022 - u * 0.004
        p0 = Vector((side * 0.03, 0.0, z_base - u * 0.032))
        p1 = Vector((side * (0.03 + len_f * 0.55), 0.006 * (1 - u), z_base + ang_z * 0.55 - u * 0.025))
        p2 = Vector((side * (0.03 + len_f), -0.004, z_base + ang_z - u * 0.02))
        add_curved_tube(bm, [p0, p1, p2], [w * 0.85, w, 0.003], sides=6)


def add_chain_wrap(bm, z_start, z_end, radius, turns=3.5, links=24):
    for i in range(links):
        u = i / max(1, links - 1)
        ang = u * turns * math.tau
        z = z_start + (z_end - z_start) * u
        cx, cy = math.cos(ang) * radius, math.sin(ang) * radius
        # Eslabón ovalado inclinado
        p0 = Vector((cx, cy, z - 0.011))
        p1 = Vector((cx * 1.08, cy * 1.08, z + 0.011))
        add_tapered_cylinder(bm, p0, p1, 0.0085, 0.0085, sides=6)


def add_hanging_chain(bm, start_pos, count=7, step=0.034):
    for i in range(count):
        p0 = start_pos + Vector((0, 0, -i * step))
        p1 = start_pos + Vector((0, 0, -(i + 0.85) * step))
        r = 0.011 if i % 2 == 0 else 0.008
        add_tapered_cylinder(bm, p0, p1, r, r, sides=6)


def add_ribbed_grip(bm, z0, z1, r_mid=0.020, ribs=7):
    pts = []
    rads = []
    steps = ribs * 2 + 1
    for i in range(steps):
        u = i / (steps - 1)
        z = z0 + (z1 - z0) * u
        r = r_mid * (1.12 if i % 2 == 0 else 0.90) * (1.0 - abs(u - 0.5) * 0.16)
        pts.append(Vector((0, 0, z)))
        rads.append(r)
    add_curved_tube(bm, pts, rads, sides=10)


# ============================================================================
# CONSTRUCTORES DE LAS 10 ARMAS FIELES A LAS 10 IMÁGENES DE REFERENCIA
# ============================================================================

def build_01_estoque_colonial():
    # Img 1: Ropera española con cazoleta curva, gavilanes largos, guardamano curvo y mango negro
    m_steel = make_mat("SteelBright", (0.82, 0.85, 0.90), 0.92, 0.18)
    m_grip = make_mat("LeatherBlack", (0.10, 0.10, 0.12), 0.1, 0.72)
    m_pommel = make_mat("SteelDark", (0.42, 0.44, 0.48), 0.88, 0.30)

    # Hoja muy fina y larga de estoque
    bm = bmesh.new()
    add_diamond_blade(bm, 0.12, 1.24, 0.018, 0.010, w_tip=0.003, t_tip=0.002, segs=16)
    create_mesh_obj("Blade", bm, m_steel)

    # Cazoleta española (copa hemisférica hueca) + gavilanes largos + arco guardamano
    bm = bmesh.new()
    # Copa curva (12 segmentos en latitud/longitud)
    rings = []
    for lat in range(6):
        phi = (lat / 5) * (math.pi * 0.48)
        r = 0.088 * math.sin(phi) + 0.012
        z = 0.145 - 0.072 * math.cos(phi)
        ring = []
        for lon in range(16):
            th = (lon / 16) * math.tau
            ring.append(bm.verts.new((math.cos(th) * r, math.sin(th) * r, z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(16):
            nj = (j + 1) % 16
            bm.faces.new((rings[i][j], rings[i][nj], rings[i + 1][nj], rings[i + 1][j]))
    # Gavilanes rectos largos
    add_tapered_cylinder(bm, Vector((-0.17, 0, 0.09)), Vector((0.17, 0, 0.09)), 0.006, 0.006, sides=8)
    add_icosphere(bm, Vector((-0.175, 0, 0.09)), 0.011, 1)
    add_icosphere(bm, Vector((0.175, 0, 0.09)), 0.011, 1)
    # Arco guardamano curvo hasta el pomo
    bow_pts = [
        Vector((0.0, 0.075, 0.09)),
        Vector((0.0, 0.095, 0.02)),
        Vector((0.0, 0.082, -0.06)),
        Vector((0.0, 0.022, -0.115)),
    ]
    add_curved_tube(bm, bow_pts, [0.006, 0.006, 0.0055, 0.005], sides=6)
    create_mesh_obj("Guard", bm, m_steel)

    bm = bmesh.new()
    add_ribbed_grip(bm, -0.11, 0.08, 0.017, ribs=8)
    create_mesh_obj("Grip", bm, m_grip)

    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, -0.135)), 0.026, 2)
    create_mesh_obj("Pommel", bm, m_pommel)


def build_02_filo_espinas_carmesi():
    # Img 2: Hoja Damasco, guarda curva con espinas negras, flores doradas, rubíes y pomo de sabueso
    m_damascus = make_mat("DamascusSteel", (0.48, 0.50, 0.54), 0.9, 0.26)
    m_thorns = make_mat("BlackThorns", (0.12, 0.11, 0.13), 0.8, 0.42)
    m_gold = make_mat("GoldFlowers", (0.85, 0.68, 0.25), 0.9, 0.25)
    m_ruby = make_mat("RubyGem", (0.72, 0.04, 0.14), 0.2, 0.12, emission=0.4)

    bm = bmesh.new()
    add_diamond_blade(bm, 0.11, 1.18, 0.042, 0.013, segs=18)
    create_mesh_obj("Blade", bm, m_damascus)

    # Guarda curva con zarcillos espinosos
    bm = bmesh.new()
    for s in (-1, 1):
        pts = [
            Vector((0, 0, 0.10)),
            Vector((s * 0.065, 0.0, 0.112)),
            Vector((s * 0.13, 0.0, 0.095)),
            Vector((s * 0.165, 0.0, 0.068)),
        ]
        add_curved_tube(bm, pts, [0.022, 0.019, 0.015, 0.013], sides=8)
        # Espinas afiladas
        for k in range(3):
            p = pts[k + 1]
            add_tapered_cylinder(bm, p, p + Vector((s * 0.018, 0.012, 0.026)), 0.005, 0.001, sides=5)
    create_mesh_obj("Guard", bm, m_thorns)

    # Flores doradas en la guarda
    bm = bmesh.new()
    for fx, fz in ((-0.055, 0.112), (0.055, 0.112), (0.0, 0.105)):
        for p in range(5):
            a = (p / 5) * math.tau
            add_icosphere(bm, Vector((fx + math.cos(a) * 0.015, 0.018, fz + math.sin(a) * 0.015)), 0.0085, 1)
            add_icosphere(bm, Vector((fx + math.cos(a) * 0.015, -0.018, fz + math.sin(a) * 0.015)), 0.0085, 1)
    create_mesh_obj("Trim", bm, m_gold)

    # Rubíes centrales y en puntas de guarda
    bm = bmesh.new()
    for gx, gz, gr in ((0.0, 0.105, 0.019), (-0.155, 0.072, 0.012), (0.155, 0.072, 0.012), (0.0, -0.09, 0.012)):
        add_icosphere(bm, Vector((gx, 0.0, gz)), gr, 2, scale=(1.0, 1.35, 1.0))
    create_mesh_obj("Gems", bm, m_ruby)

    # Empuñadura trenzada con espinas negras
    bm = bmesh.new()
    add_ribbed_grip(bm, -0.12, 0.09, 0.021, ribs=7)
    add_chain_wrap(bm, -0.11, 0.08, 0.024, turns=3.0, links=16)
    create_mesh_obj("Grip", bm, m_thorns)

    # Pomo esculpido (cabeza de sabueso/lobo con yelmo)
    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, -0.15)), 0.028, 2, scale=(0.9, 1.2, 1.15))
    add_tapered_cylinder(bm, Vector((0, 0.018, -0.155)), Vector((0, 0.052, -0.152)), 0.016, 0.010, sides=7)
    create_mesh_obj("Pommel", bm, m_thorns)


def build_03_espada_condor_carmesi():
    # Img 3: Guarda de cóndor dorado con alas extendidas, tréboles de rubíes, mango vino tinto y pomo rubí coronado
    m_silver = make_mat("SilverEngraved", (0.78, 0.80, 0.86), 0.92, 0.20)
    m_gold = make_mat("CondorGold", (0.86, 0.68, 0.26), 0.92, 0.24)
    m_ruby = make_mat("CrimsonRuby", (0.76, 0.05, 0.12), 0.15, 0.10, emission=0.45)
    m_wine = make_mat("WineLeather", (0.36, 0.06, 0.10), 0.10, 0.68)

    bm = bmesh.new()
    add_diamond_blade(bm, 0.12, 1.28, 0.036, 0.012, segs=18, flare_ricasso=True)
    create_mesh_obj("Blade", bm, m_silver)

    # Alas doradas de cóndor + cuerpo central del cóndor abrazando el ricasso
    bm = bmesh.new()
    add_feather_wing(bm, side=1, z_base=0.115, span=0.22, feathers=5, sweep_z=0.02)
    add_feather_wing(bm, side=-1, z_base=0.115, span=0.22, feathers=5, sweep_z=0.02)
    add_tapered_cylinder(bm, Vector((0, 0, 0.075)), Vector((0, 0, 0.22)), 0.028, 0.012, sides=8, mat_scale=(1.2, 0.75))
    create_mesh_obj("Wings", bm, m_gold)

    # Tréboles de 4 rubíes en cada punta de ala + gran rubí en pomo
    bm = bmesh.new()
    for s in (-1, 1):
        cx = s * 0.245
        for dx, dz in ((0, 0.020), (0, -0.020), (s * 0.020, 0), (-s * 0.016, 0)):
            add_icosphere(bm, Vector((cx + dx, 0, 0.115 + dz)), 0.011, 1)
    add_icosphere(bm, Vector((0, 0, -0.175)), 0.030, 2, scale=(1.0, 0.82, 1.12))
    create_mesh_obj("Gems", bm, m_ruby)

    bm = bmesh.new()
    add_ribbed_grip(bm, -0.135, 0.085, 0.019, ribs=6)
    create_mesh_obj("Grip", bm, m_wine)

    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.145)), Vector((0, 0, -0.130)), 0.025, 0.022, sides=10)
    add_tapered_cylinder(bm, Vector((0, 0, -0.025)), Vector((0, 0, -0.012)), 0.024, 0.024, sides=10)
    create_mesh_obj("Pommel", bm, m_gold)


def build_04_acero_catacumbas():
    # Img 4: Espada gótica oscura con ricasso ensanchado, guarda arqueada ornamental, gema roja central y pomo puntiagudo
    m_dark = make_mat("CatacombSteel", (0.34, 0.35, 0.38), 0.90, 0.32)
    m_guard = make_mat("OrnateIron", (0.22, 0.22, 0.25), 0.88, 0.36)
    m_grip = make_mat("DarkLeather", (0.14, 0.13, 0.15), 0.2, 0.72)
    m_gem = make_mat("BloodGem", (0.80, 0.05, 0.10), 0.15, 0.10, emission=0.6)

    bm = bmesh.new()
    add_diamond_blade(bm, 0.10, 1.32, 0.044, 0.014, segs=18, flare_ricasso=True)
    create_mesh_obj("Blade", bm, m_dark)

    bm = bmesh.new()
    for s in (-1, 1):
        pts = [
            Vector((0, 0, 0.095)),
            Vector((s * 0.08, 0, 0.085)),
            Vector((s * 0.16, 0, 0.108)),
            Vector((s * 0.20, 0, 0.145)),
        ]
        add_curved_tube(bm, pts, [0.025, 0.020, 0.016, 0.014], sides=8)
    # Ornamento gótico vertical subiendo sobre el ricasso
    add_tapered_cylinder(bm, Vector((0, 0, 0.07)), Vector((0, 0, 0.26)), 0.032, 0.008, sides=6, mat_scale=(1.0, 0.65))
    create_mesh_obj("Guard", bm, m_guard)

    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, 0.115)), 0.016, 2, scale=(0.8, 1.4, 1.35))
    create_mesh_obj("Gems", bm, m_gem)

    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.14)), Vector((0, 0, 0.085)), 0.018, 0.021, sides=10)
    add_icosphere(bm, Vector((0, 0, -0.04)), 0.025, 1, scale=(1.0, 1.0, 0.45))
    create_mesh_obj("Grip", bm, m_grip)

    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.14)), Vector((0, 0, -0.22)), 0.026, 0.002, sides=8)
    create_mesh_obj("Pommel", bm, m_guard)


def build_05_macana_sol_caido():
    # Img 5: Maza estrellada andina de bronce/oro con punta superior de lanza, centro piramidal, plumas y asta envuelta
    m_bronze = make_mat("AndeanBronze", (0.64, 0.46, 0.22), 0.88, 0.34)
    m_gold = make_mat("SunGold", (0.84, 0.66, 0.26), 0.92, 0.26)
    m_wood = make_mat("DarkWood", (0.28, 0.16, 0.09), 0.05, 0.78)
    m_feather = make_mat("CondorFeathers", (0.22, 0.16, 0.14), 0.05, 0.85)

    # Cabeza estrellada de 6 puntas + punta de lanza superior
    bm = bmesh.new()
    cx, cz = 0.0, 0.98
    add_tapered_cylinder(bm, Vector((0, -0.045, cz)), Vector((0, 0.045, cz)), 0.145, 0.145, sides=12)
    # 6 puntas estrelladas radiales (punta superior es más larga tipo hoja de lanza)
    for k in range(6):
        ang = math.radians(90 + k * 60)
        tip_len = 0.36 if k == 0 else 0.25
        base_r = 0.052 if k == 0 else 0.044
        p0 = Vector((math.cos(ang) * 0.12, 0, cz + math.sin(ang) * 0.12))
        p1 = Vector((math.cos(ang) * tip_len, 0, cz + math.sin(ang) * tip_len))
        add_tapered_cylinder(bm, p0, p1, base_r, 0.004, sides=4)
    create_mesh_obj("Blade", bm, m_bronze)

    # Disco solar dorado y pirámide central
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, -0.062, cz)), Vector((0, 0.062, cz)), 0.095, 0.095, sides=10)
    add_tapered_cylinder(bm, Vector((0, 0.055, cz)), Vector((0, 0.105, cz)), 0.048, 0.004, sides=4)
    add_tapered_cylinder(bm, Vector((0, -0.055, cz)), Vector((0, -0.105, cz)), 0.048, 0.004, sides=4)
    # Anillos dorados a lo largo del asta
    for rz in (0.72, 0.48, 0.18, -0.18):
        add_tapered_cylinder(bm, Vector((0, 0, rz - 0.022)), Vector((0, 0, rz + 0.022)), 0.032, 0.032, sides=10)
    create_mesh_obj("Guard", bm, m_gold)

    # Collar de plumas oscuras debajo de la estrella
    bm = bmesh.new()
    for i in range(10):
        a = (i / 10) * math.tau
        p0 = Vector((math.cos(a) * 0.032, math.sin(a) * 0.032, 0.78))
        p1 = Vector((math.cos(a) * 0.095, math.sin(a) * 0.095, 0.56))
        add_tapered_cylinder(bm, p0, p1, 0.018, 0.003, sides=5)
    create_mesh_obj("Feathers", bm, m_feather)

    # Asta larga de madera envuelta
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.24)), Vector((0, 0, 0.85)), 0.025, 0.029, sides=10)
    create_mesh_obj("Grip", bm, m_wood)

    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.32)), Vector((0, 0, -0.24)), 0.044, 0.028, sides=10)
    create_mesh_obj("Pommel", bm, m_bronze)


def build_06_filo_pacto_cantuna():
    # Img 6: Hoja dentada de roca volcánica con runas rojo-naranja Neon, guarda con cuernos y gema, cadenas y pomo de cráneo
    m_volc = make_mat("VolcanicRock", (0.14, 0.13, 0.15), 0.35, 0.72)
    m_rune = make_mat("LavaRunes", (1.0, 0.28, 0.04), 0.0, 0.15, emission=2.5)
    m_iron = make_mat("DarkIron", (0.22, 0.21, 0.23), 0.85, 0.45)
    m_grip = make_mat("BurntLeather", (0.20, 0.13, 0.10), 0.1, 0.78)

    # Hoja volcánica dentada
    bm = bmesh.new()
    add_diamond_blade(bm, 0.12, 1.28, 0.068, 0.022, segs=16, jagged=True)
    create_mesh_obj("Blade", bm, m_volc)

    # Runas incandescentes a lo largo del centro de la hoja
    bm = bmesh.new()
    for i in range(7):
        rz = 0.26 + i * 0.13
        add_tapered_cylinder(bm, Vector((-0.016, 0.0, rz - 0.022)), Vector((0.016, 0.0, rz + 0.022)), 0.008, 0.008, sides=4, mat_scale=(1.0, 3.2))
        add_tapered_cylinder(bm, Vector((0.016, 0.0, rz - 0.016)), Vector((-0.016, 0.0, rz + 0.016)), 0.007, 0.007, sides=4, mat_scale=(1.0, 3.2))
    create_mesh_obj("Runes", bm, m_rune)

    # Guarda demoníaca con cuernos
    bm = bmesh.new()
    for s in (-1, 1):
        pts = [Vector((0, 0, 0.11)), Vector((s * 0.09, 0, 0.10)), Vector((s * 0.19, 0, 0.14)), Vector((s * 0.23, 0, 0.20))]
        add_curved_tube(bm, pts, [0.028, 0.024, 0.018, 0.005], sides=7)
        # Cuerno inferior / garra
        pts2 = [Vector((s * 0.06, 0, 0.09)), Vector((s * 0.14, 0, 0.02)), Vector((s * 0.18, 0, -0.02))]
        add_curved_tube(bm, pts2, [0.016, 0.011, 0.004], sides=6)
    create_mesh_obj("Guard", bm, m_iron)

    # Gemas de lava (guarda central + corona del cráneo)
    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, 0.115)), 0.024, 2, scale=(0.9, 1.45, 1.25))
    add_icosphere(bm, Vector((0, 0, -0.225)), 0.022, 2)
    create_mesh_obj("Gems", bm, m_rune)

    # Empuñadura + cadenas
    bm = bmesh.new()
    add_ribbed_grip(bm, -0.14, 0.09, 0.022, ribs=6)
    create_mesh_obj("Grip", bm, m_grip)

    bm = bmesh.new()
    add_chain_wrap(bm, -0.12, 0.08, 0.027, turns=3.0, links=18)
    create_mesh_obj("Chains", bm, m_iron)

    # Pomo de cráneo con cuernos sosteniendo la gema ardiente
    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, -0.175)), 0.032, 2, scale=(0.95, 1.1, 1.15))
    for s in (-1, 1):
        add_curved_tube(bm, [Vector((s * 0.022, 0, -0.18)), Vector((s * 0.055, 0, -0.21)), Vector((s * 0.035, 0, -0.245))], [0.011, 0.008, 0.003], sides=6)
    create_mesh_obj("Pommel", bm, m_iron)


def build_07_espada_flamigera_san_miguel():
    # Img 7: Hoja ondulada flamígera, guarda de alas doradas de ángel, mango carmesí con anillos dorados y pomo sol/cruz
    m_silver = make_mat("HolySilver", (0.88, 0.88, 0.92), 0.95, 0.16)
    m_gold = make_mat("ArchangelGold", (0.94, 0.74, 0.24), 0.94, 0.20)
    m_flame = make_mat("GoldenFire", (1.0, 0.62, 0.12), 0.0, 0.15, emission=2.2)
    m_crimson = make_mat("RoyalCrimson", (0.52, 0.07, 0.10), 0.12, 0.58)
    m_ruby = make_mat("HolyRuby", (0.85, 0.06, 0.12), 0.2, 0.12, emission=0.5)

    # Hoja ondulada flamígera (flamberge)
    bm = bmesh.new()
    add_diamond_blade(bm, 0.12, 1.32, 0.048, 0.014, segs=26, wavy_amp=0.024, wavy_freq=6.5, flare_ricasso=True)
    create_mesh_obj("Blade", bm, m_silver)

    # Filo/cresta de fuego dorado recorriendo los bordes
    bm = bmesh.new()
    for s in (-1, 1):
        pts = []
        rads = []
        for i in range(18):
            u = i / 17
            z = 0.20 + u * 1.08
            wx = math.sin(u * math.pi * 6.5) * 0.024 * (1 - u * 0.65) + s * (0.048 * (1 - u * 0.72) + 0.008)
            pts.append(Vector((wx, 0.0, z)))
            rads.append(0.009 * (1 - u * 0.5))
        add_curved_tube(bm, pts, rads, sides=5)
    create_mesh_obj("Runes", bm, m_flame)

    # Guarda de alas de ángel doradas + medallón central
    bm = bmesh.new()
    add_feather_wing(bm, side=1, z_base=0.13, span=0.28, feathers=7, sweep_z=0.10)
    add_feather_wing(bm, side=-1, z_base=0.13, span=0.28, feathers=7, sweep_z=0.10)
    add_icosphere(bm, Vector((0, 0, 0.12)), 0.036, 2, scale=(1.0, 0.75, 1.1))
    create_mesh_obj("Wings", bm, m_gold)

    # Rubíes en guarda
    bm = bmesh.new()
    for gx, gz in ((0.0, 0.155), (-0.045, 0.115), (0.045, 0.115)):
        add_icosphere(bm, Vector((gx, 0.0, gz)), 0.012, 1, scale=(1, 1.6, 1))
    create_mesh_obj("Gems", bm, m_ruby)

    # Mango carmesí estriado
    bm = bmesh.new()
    add_ribbed_grip(bm, -0.145, 0.095, 0.021, ribs=8)
    create_mesh_obj("Grip", bm, m_crimson)

    # Pomo solar radiante con cruz
    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, -0.17)), 0.028, 2)
    add_tapered_cylinder(bm, Vector((0, 0, -0.195)), Vector((0, 0, -0.265)), 0.007, 0.007, sides=6)
    add_tapered_cylinder(bm, Vector((-0.032, 0, -0.232)), Vector((0.032, 0, -0.232)), 0.007, 0.007, sides=6)
    for k in range(8):
        a = (k / 8) * math.tau
        p0 = Vector((math.cos(a) * 0.018, 0, -0.232 + math.sin(a) * 0.018))
        p1 = Vector((math.cos(a) * 0.048, 0, -0.232 + math.sin(a) * 0.048))
        add_tapered_cylinder(bm, p0, p1, 0.004, 0.001, sides=4)
    create_mesh_obj("Pommel", bm, m_gold)


def build_08_lanza_virgen_apocaliptica():
    # Img 8: Lanza larga plateada con constelación, figura alada sobre media luna, serpiente enrollada, asta caoba y cintas
    m_silver = make_mat("CelestialSilver", (0.86, 0.90, 0.96), 0.95, 0.16)
    m_gold = make_mat("CelestialGold", (0.92, 0.76, 0.32), 0.94, 0.22)
    m_star = make_mat("StarlightNeon", (0.55, 0.85, 1.0), 0.0, 0.12, emission=2.4)
    m_wood = make_mat("MahoganyPole", (0.28, 0.13, 0.09), 0.08, 0.68)
    m_serpent = make_mat("DarkSerpent", (0.22, 0.26, 0.30), 0.78, 0.35)
    m_ribbon = make_mat("SacredRibbon", (0.86, 0.88, 0.94), 0.05, 0.65)

    # Punta ancha de lanza plateada
    bm = bmesh.new()
    add_diamond_blade(bm, 0.98, 1.72, 0.072, 0.016, segs=18, flare_ricasso=True)
    create_mesh_obj("Blade", bm, m_silver)

    # Estrellas luminosas / constelación sobre la hoja
    bm = bmesh.new()
    for sx, sz in ((0.0, 1.12), (-0.018, 1.24), (0.020, 1.34), (-0.012, 1.44), (0.010, 1.54)):
        add_icosphere(bm, Vector((sx, 0, sz)), 0.011, 1, scale=(1, 1.9, 1))
    create_mesh_obj("Runes", bm, m_star)

    # Alas doradas + media luna plateada + figura alada central
    bm = bmesh.new()
    add_feather_wing(bm, side=1, z_base=0.92, span=0.30, feathers=7, sweep_z=0.14)
    add_feather_wing(bm, side=-1, z_base=0.92, span=0.30, feathers=7, sweep_z=0.14)
    create_mesh_obj("Wings", bm, m_gold)

    bm = bmesh.new()
    # Media luna curva
    moon_pts = [Vector((math.cos(math.radians(a)) * 0.11, 0, 0.88 + math.sin(math.radians(a)) * 0.085)) for a in range(195, 346, 15)]
    add_curved_tube(bm, moon_pts, [0.005, 0.010, 0.016, 0.021, 0.024, 0.025, 0.024, 0.021, 0.016, 0.010, 0.005], sides=7)
    # Figura estilizada de la Virgen sobre la media luna
    add_tapered_cylinder(bm, Vector((0, 0, 0.80)), Vector((0, 0, 0.96)), 0.032, 0.018, sides=8)
    add_icosphere(bm, Vector((0, 0, 0.985)), 0.020, 2)
    create_mesh_obj("Guard", bm, m_silver)

    # Serpiente enrollada bajo la media luna
    bm = bmesh.new()
    add_chain_wrap(bm, 0.58, 0.78, 0.030, turns=2.5, links=18)
    create_mesh_obj("Chains", bm, m_serpent)

    # Cintas sagradas colgando
    bm = bmesh.new()
    for s in (-1, 1):
        r_pts = [Vector((s * 0.024, 0, 0.56)), Vector((s * 0.055, 0.01, 0.36)), Vector((s * 0.085, -0.01, 0.16))]
        add_curved_tube(bm, r_pts, [0.012, 0.015, 0.005], sides=4)
    create_mesh_obj("Feathers", bm, m_ribbon)

    # Asta larga de lanza (caoba)
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.52)), Vector((0, 0, 0.82)), 0.020, 0.022, sides=10)
    create_mesh_obj("Grip", bm, m_wood)

    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.52)), Vector((0, 0, -0.64)), 0.028, 0.006, sides=8)
    create_mesh_obj("Pommel", bm, m_silver)


def build_09_espadon_inquisidor_andino():
    # Img 9: Espadón colosal de hierro gastado con muescas, guarda con púas, cadenas pesadas colgando y pomo en cruz
    m_iron = make_mat("WornIron", (0.36, 0.36, 0.38), 0.86, 0.48)
    m_rust = make_mat("RustChain", (0.30, 0.22, 0.18), 0.82, 0.58)
    m_leather = make_mat("WrapLeather", (0.24, 0.16, 0.12), 0.08, 0.82)

    # Hoja gigantesca pesada con muescas de batalla
    bm = bmesh.new()
    add_diamond_blade(bm, 0.16, 1.56, 0.095, 0.022, w_tip=0.008, t_tip=0.005, segs=18, notches=True)
    create_mesh_obj("Blade", bm, m_iron)

    # Guarda ancha de hierro con púas
    bm = bmesh.new()
    for s in (-1, 1):
        add_tapered_cylinder(bm, Vector((0, 0, 0.145)), Vector((s * 0.28, 0, 0.145)), 0.028, 0.022, sides=6)
        add_tapered_cylinder(bm, Vector((s * 0.28, 0, 0.145)), Vector((s * 0.33, 0, 0.145)), 0.028, 0.004, sides=4)
        # Púas a lo largo de la guarda
        for px in (0.12, 0.21):
            add_tapered_cylinder(bm, Vector((s * px, 0, 0.15)), Vector((s * px, 0, 0.205)), 0.011, 0.002, sides=4)
            add_tapered_cylinder(bm, Vector((s * px, 0, 0.14)), Vector((s * px, 0, 0.085)), 0.011, 0.002, sides=4)
    create_mesh_obj("Guard", bm, m_iron)

    # Cadenas pesadas envueltas en la guarda + cadena colgante larga
    bm = bmesh.new()
    add_chain_wrap(bm, -0.10, 0.18, 0.046, turns=3.2, links=22)
    add_hanging_chain(bm, Vector((0.15, 0.0, 0.13)), count=9, step=0.036)
    create_mesh_obj("Chains", bm, m_rust)

    # Empuñadura larga a dos manos vendada en cuero
    bm = bmesh.new()
    add_ribbed_grip(bm, -0.22, 0.13, 0.026, ribs=9)
    create_mesh_obj("Grip", bm, m_leather)

    # Pomo en forma de cruz de hierro
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.22)), Vector((0, 0, -0.34)), 0.024, 0.024, sides=4)
    add_tapered_cylinder(bm, Vector((-0.068, 0, -0.29)), Vector((0.068, 0, -0.29)), 0.020, 0.020, sides=4)
    create_mesh_obj("Pommel", bm, m_iron)


def build_10_tumi_sacrificio():
    # Img 10: Hacha ceremonial andina de oro con hoja curva de medialuna + contrahoja, deidad Tumi con turquesas y plumas
    m_gold = make_mat("CeremonialGold", (0.88, 0.68, 0.22), 0.94, 0.24)
    m_edge = make_mat("SolarBlade", (0.94, 0.78, 0.34), 0.96, 0.18)
    m_turq = make_mat("AndeanTurquoise", (0.14, 0.76, 0.74), 0.18, 0.18, emission=0.4)
    m_wood = make_mat("CarvedWood", (0.28, 0.16, 0.10), 0.06, 0.76)
    m_feather = make_mat("RitualFeathers", (0.58, 0.30, 0.16), 0.05, 0.80)

    # Hoja curva gigante de medialuna (izquierda) + hoja trapezoidal (derecha)
    bm = bmesh.new()
    cz = 0.88
    # Construir arco de hoja de hacha con filo biselado (10 segmentos curvos)
    inner_r = []
    outer_r = []
    for i in range(11):
        u = i / 10
        ang = math.radians(115 + u * 130)  # abanico grande hacia -X
        p_in = Vector((math.cos(ang) * 0.08 - 0.03, 0, cz + math.sin(ang) * 0.11))
        p_out = Vector((math.cos(ang) * 0.34 - 0.03, 0, cz + math.sin(ang) * 0.36))
        v_in_f = bm.verts.new(p_in + Vector((0, 0.020, 0)))
        v_in_b = bm.verts.new(p_in + Vector((0, -0.020, 0)))
        v_ed = bm.verts.new(p_out)
        inner_r.append((v_in_f, v_in_b))
        outer_r.append(v_ed)
    for i in range(10):
        bm.faces.new((inner_r[i][0], inner_r[i + 1][0], outer_r[i + 1], outer_r[i]))
        bm.faces.new((inner_r[i + 1][1], inner_r[i][1], outer_r[i], outer_r[i + 1]))
        bm.faces.new((inner_r[i][1], inner_r[i + 1][1], inner_r[i + 1][0], inner_r[i][0]))
    # Contrahoja trapezoidal derecha
    add_tapered_cylinder(bm, Vector((0.04, 0, cz)), Vector((0.24, 0, cz)), 0.068, 0.095, sides=4, mat_scale=(0.28, 1.0))
    create_mesh_obj("Blade", bm, m_edge)

    # Deidad Tumi dorada con tocado semicircular de media luna en la cabeza del hacha
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, 0.72)), Vector((0, 0, 0.96)), 0.056, 0.048, sides=8, mat_scale=(1.1, 0.65))
    add_icosphere(bm, Vector((0, 0, 1.01)), 0.046, 2, scale=(1.1, 0.72, 0.95))
    # Tocado semicircular Tumi
    crown_pts = [Vector((math.cos(math.radians(a)) * 0.115, 0, 1.04 + math.sin(math.radians(a)) * 0.105)) for a in range(0, 181, 20)]
    add_curved_tube(bm, crown_pts, [0.022] * len(crown_pts), sides=6)
    create_mesh_obj("Guard", bm, m_gold)

    # Incrustaciones de turquesa en el tocado y pecho del Tumi
    bm = bmesh.new()
    add_icosphere(bm, Vector((0, 0, 1.09)), 0.024, 1, scale=(1.2, 1.4, 0.9))
    for a in (30, 60, 120, 150):
        add_icosphere(bm, Vector((math.cos(math.radians(a)) * 0.115, 0, 1.04 + math.sin(math.radians(a)) * 0.105)), 0.013, 1, scale=(1, 1.8, 1))
    for tx in (-0.024, 0.0, 0.024):
        add_icosphere(bm, Vector((tx, 0, 0.76)), 0.011, 1, scale=(1, 2.2, 1))
    create_mesh_obj("Gems", bm, m_turq)

    # Plumas rituales colgando bajo la cabeza
    bm = bmesh.new()
    for i, ox in enumerate((0.06, 0.09, 0.12)):
        add_tapered_cylinder(bm, Vector((ox, 0, 0.74)), Vector((ox + 0.04, 0.01 * (i - 1), 0.50 - i * 0.03)), 0.016, 0.002, sides=5)
    create_mesh_obj("Feathers", bm, m_feather)

    # Mango de madera tallada envuelta en cuero
    bm = bmesh.new()
    add_ribbed_grip(bm, -0.18, 0.72, 0.027, ribs=10)
    create_mesh_obj("Grip", bm, m_wood)

    # Pomo dorado acampanado
    bm = bmesh.new()
    add_tapered_cylinder(bm, Vector((0, 0, -0.26)), Vector((0, 0, -0.18)), 0.046, 0.028, sides=10)
    create_mesh_obj("Pommel", bm, m_gold)


WEAPONS = [
    ("EstoqueColonial", build_01_estoque_colonial),
    ("FiloEspinasCarmesi", build_02_filo_espinas_carmesi),
    ("EspadaCondorCarmesi", build_03_espada_condor_carmesi),
    ("AceroCatacumbas", build_04_acero_catacumbas),
    ("MacanaSolCaido", build_05_macana_sol_caido),
    ("FiloPactoCantuna", build_06_filo_pacto_cantuna),
    ("EspadaFlamigeraSanMiguel", build_07_espada_flamigera_san_miguel),
    ("LanzaVirgenApocaliptica", build_08_lanza_virgen_apocaliptica),
    ("EspadonInquisidorAndino", build_09_espadon_inquisidor_andino),
    ("TumiSacrificio", build_10_tumi_sacrificio),
]


def export_all_and_render_sheet():
    stats = []
    # 1. Exportar cada arma individualmente como FBX multi-objeto limpio
    for weapon_id, builder in WEAPONS:
        clear_scene()
        builder()
        objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        tris = sum(len(o.data.polygons) * 2 for o in objs)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        fbx_path = os.path.join(EXPORT_DIR, f"{weapon_id}.fbx")
        bpy.ops.export_scene.fbx(
            filepath=fbx_path,
            use_selection=True,
            apply_scale_options="FBX_SCALE_ALL",
            axis_forward="-Z",
            axis_up="Y",
            mesh_smooth_type="OFF",
        )
        stats.append((weapon_id, len(objs), tris, os.path.getsize(fbx_path)))

    # 2. Renderizar hoja de control de calidad con las 10 armas alineadas lado a lado
    clear_scene()
    for idx, (weapon_id, builder) in enumerate(WEAPONS):
        before = set(bpy.context.scene.objects)
        builder()
        created = [o for o in bpy.context.scene.objects if o not in before]
        col_x = (idx % 5 - 2.0) * 1.15
        row_z = (0.95 if idx < 5 else -0.95)
        for o in created:
            o.location = (col_x, 0.0, row_z - 0.45)

    # Cámara ortográfica frontal + luz de estudio
    cam_data = bpy.data.cameras.new("QACam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 6.2
    cam_obj = bpy.data.objects.new("QACam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.0, -6.0, 0.20)
    cam_obj.rotation_euler = (math.radians(90), 0.0, 0.0)
    bpy.context.scene.camera = cam_obj

    for lpos, energy in (((3, -5, 4), 450), ((-4, -5, 2), 260), ((0, -4, -3), 180)):
        ld = bpy.data.lights.new("L", "POINT")
        ld.energy = energy
        lo = bpy.data.objects.new("L", ld)
        lo.location = lpos
        bpy.context.collection.objects.link(lo)

    world = bpy.data.worlds.new("QAWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.08, 0.08, 0.11, 1.0)
        bg.inputs[1].default_value = 0.8
    bpy.context.scene.world = world

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.filepath = os.path.join(PREVIEW_DIR, "qa_10_weapons_sheet.png")
    bpy.ops.render.render(write_still=True)

    print("=== EXPORTADAS LAS 10 ARMAS ===")
    for wid, parts, tris, sz in stats:
        print(f"  [OK] {wid:26s} | Parts={parts:2d} | ~Tris={tris:4d} | FBX={sz // 1024:3d} KB")


if __name__ == "__main__":
    export_all_and_render_sheet()
