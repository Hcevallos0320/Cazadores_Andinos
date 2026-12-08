"""
build_demon_penitent.py — Demonio Élite "El Penitente del Abismo" + Espadón Colosal.
Blender 5.3.0 -> Roblox Studio (A-Pose erguida lista para Rig R15 / Motor6D).

Escala imponente Roblox (1 stud = 0.28 m):
  - Altura cuerpo (pies Z=0 a coronilla): 10.0 studs (~2.80 m)
  - Altura total con halo de hierro: ~11.5 studs (~3.22 m)
  - Espadón independiente: ~8.5 studs (~2.38 m), origen exacto en centro de empuñadura (0,0,0)

Exportables:
  - assets/exports/01_Demon_Penitent.glb (19 sub-objetos anatómicos nombrados, < 9,000 tris c/u)
  - assets/exports/01_Demon_Greatsword.glb (espadón independiente)

Previews EEVEE (4 vistas):
  - assets/previews/01_demon_front.png
  - assets/previews/01_demon_3q.png
  - assets/previews/01_demon_back.png
  - assets/previews/01_demon_sword.png
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Callable, Sequence

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import roblox_utils as ru


# =============================================================================
# UTILIDADES DE ESCULPIDO ORGÁNICO Y ARMADURA EN BMESH
# =============================================================================

def loft_rings(
    bm: bmesh.types.BMesh,
    rings_pts: Sequence[Sequence[Vector]],
    cap_start: bool = True,
    cap_end: bool = True,
    mat_idx: int = 0,
) -> list[bmesh.types.BMFace]:
    """Une una secuencia de anillos cerrados en un volumen suave y limpio."""
    vert_rings = [[bm.verts.new(p) for p in ring] for ring in rings_pts]
    n_seg = len(vert_rings[0])
    faces: list[bmesh.types.BMFace] = []
    for r_i in range(len(vert_rings) - 1):
        r0, r1 = vert_rings[r_i], vert_rings[r_i + 1]
        for i in range(n_seg):
            j = (i + 1) % n_seg
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            f.material_index = mat_idx
            faces.append(f)
    if cap_start:
        f = bm.faces.new(list(reversed(vert_rings[0])))
        f.material_index = mat_idx
        faces.append(f)
    if cap_end:
        f = bm.faces.new(vert_rings[-1])
        f.material_index = mat_idx
        faces.append(f)
    return faces


def make_organic_limb_along_axis(
    bm: bmesh.types.BMesh,
    p_start: Vector,
    p_end: Vector,
    profile_t_rx_ry: Sequence[tuple[float, float, float]],
    segments: int = 16,
    bulge_fn: Callable[[float, float], float] | None = None,
    mat_idx: int = 0,
) -> None:
    """Crea una extremidad o segmento anatómico orgánico entre p_start y p_end."""
    axis = p_end - p_start
    length = axis.length
    if length < 1e-5:
        return
    z_dir = axis.normalized()
    ref = Vector((0.0, -1.0, 0.0)) if abs(z_dir.y) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    rings: list[list[Vector]] = []
    for t, rx, ry in profile_t_rx_ry:
        center = p_start + z_dir * (length * t)
        ring: list[Vector] = []
        for i in range(segments):
            th = 2.0 * math.pi * i / segments
            mod = bulge_fn(t, th) if bulge_fn else 1.0
            lx = rx * mod * math.cos(th)
            ly = ry * mod * math.sin(th)
            ring.append(center + x_dir * lx + y_dir * ly)
        rings.append(ring)

    loft_rings(bm, rings, cap_start=True, cap_end=True, mat_idx=mat_idx)


def add_sculpted_box(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float] | Vector,
    size: tuple[float, float, float],
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel: float = 0.008,
    mat_idx: int = 0,
) -> list[bmesh.types.BMVert]:
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    bmesh.ops.scale(bm, vec=size, verts=verts)
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bres = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        verts = list({v for v in verts if v.is_valid} | {v for v in bres["verts"] if v.is_valid})
    if rot_deg != (0.0, 0.0, 0.0):
        bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=center, verts=verts)
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx
    return verts


def add_spike(
    bm: bmesh.types.BMesh,
    base: Vector,
    tip: Vector,
    r_base: float,
    r_tip: float = 0.004,
    segments: int = 6,
    mat_idx: int = 0,
) -> None:
    vec = tip - base
    h = vec.length
    if h < 1e-4:
        return
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments, radius1=r_base, radius2=r_tip, depth=h)
    verts = res["verts"]
    bmesh.ops.translate(bm, vec=(0.0, 0.0, h * 0.5), verts=verts)
    rot_q = Vector((0.0, 0.0, 1.0)).rotation_difference(vec.normalized())
    bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=rot_q.to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=base, verts=verts)
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx


def add_sphere(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float] | Vector,
    radius: float,
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    subdiv: int = 2,
    mat_idx: int = 0,
) -> None:
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    verts = res["verts"]
    if scale != (1.0, 1.0, 1.0):
        bmesh.ops.scale(bm, vec=scale, verts=verts)
    bmesh.ops.translate(bm, vec=center, verts=verts)
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx


def finalize_submesh(
    name: str,
    bm: bmesh.types.BMesh,
    materials: Sequence[bpy.types.Material],
    smooth: bool = True,
    solidify_thickness: float = 0.0,
    subsurf_levels: int = 0,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    ru.link_object(obj)
    for m in materials:
        obj.data.materials.append(m)

    if solidify_thickness > 0.0:
        ru.add_solidify_modifier(obj, thickness=solidify_thickness, offset=0.0)
    if subsurf_levels > 0:
        ru.add_subsurf_modifier(obj, levels=subsurf_levels)
    if solidify_thickness > 0.0 or subsurf_levels > 0:
        ru.apply_all_modifiers(obj)
        ru.recalculate_normals_outside(obj)

    ru.set_smooth_shading(obj, smooth)
    return obj


# =============================================================================
# 1. CABEZA EN VACÍO, VELO LARGO Y HALO DE HIERRO ROTO
# =============================================================================

def build_head_veil_halo(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # 1A. Demon_Head: rostro negro absoluto alargado + 2 pequeños ojos carmesí penetrantes
    bm_head = bmesh.new()
    # Cabeza/cuello oscuro alargado (Z = 2.22 a 2.74 m)
    head_prof = [
        (0.00, 0.070, 0.075),
        (0.28, 0.068, 0.078),
        (0.55, 0.088, 0.105),
        (0.78, 0.098, 0.118),
        (0.94, 0.082, 0.096),
        (1.00, 0.030, 0.035),
    ]
    make_organic_limb_along_axis(bm_head, Vector((0.0, 0.01, 2.20)), Vector((0.0, -0.01, 2.75)), head_prof, segments=16, mat_idx=0)

    # Dos ojos pequeños emisivos rojo carmesí en el vacío frontal de la capucha
    for sx in (-1.0, 1.0):
        add_sphere(bm_head, (sx * 0.036, -0.105, 2.63), radius=0.013, scale=(1.0, 0.65, 1.25), subdiv=2, mat_idx=1)

    objs.append(finalize_submesh("Demon_Head", bm_head, [mats["void"], mats["emissive_red"]], smooth=True))

    # 1B. Demon_VeilHood: capucha/velo largo con pliegues verticales afilados cayendo por pecho y espalda
    bm_veil = bmesh.new()
    # Capucha superior envolviendo la cabeza (abierta en el rostro frontal -Y)
    veil_rings: list[list[Vector]] = []
    # Niveles de Z desde la coronilla (2.80 m = 10.0 studs) hasta jirones en pecho/espalda (1.65 m)
    z_levels = [2.80, 2.74, 2.62, 2.46, 2.28, 2.12, 1.94, 1.78, 1.62]
    n_arc = 22  # Arco abierto en el frente (-Y) desde +108° hasta +432° (deja abertura estrecha vertical en frente)
    for zi, z in enumerate(z_levels):
        t = zi / (len(z_levels) - 1)
        ring: list[Vector] = []
        # Abertura frontal estrecha arriba, se separa en dos cortinas laterales sobre los hombros abajo
        if zi == 0:
            # Cúpula superior cerrada del velo
            for i in range(n_arc):
                ang = math.radians(-62.0 + 304.0 * (i / (n_arc - 1)))
                ring.append(Vector((0.04 * math.cos(ang), 0.04 * math.sin(ang) + 0.01, z)))
        else:
            open_half_deg = 22.0 + 38.0 * (t ** 1.35)
            start_deg = -90.0 + open_half_deg
            end_deg = 270.0 - open_half_deg
            base_rx = 0.118 + 0.24 * (t ** 1.2)
            base_ry = 0.135 + 0.10 * (t ** 1.1)
            for i in range(n_arc):
                u = i / (n_arc - 1)
                ang = math.radians(start_deg + (end_deg - start_deg) * u)
                # Pliegues verticales drapeados afilados
                fold = 1.0 + 0.095 * t * math.sin(9.0 * ang) + 0.05 * t * math.cos(5.0 * ang)
                rx = base_rx * fold
                ry = base_ry * fold
                # Caída irregular en puntas afiladas en el borde inferior
                z_drop = 0.0
                if zi == len(z_levels) - 1:
                    z_drop = -0.18 * abs(math.sin(6.5 * ang)) - (0.14 if math.sin(ang) > 0.2 else 0.0)
                elif zi == len(z_levels) - 2:
                    z_drop = -0.06 * abs(math.sin(6.5 * ang))
                px = rx * math.cos(ang)
                py = ry * math.sin(ang) + 0.025 + 0.04 * t
                ring.append(Vector((px, py, z + z_drop)))
        veil_rings.append(ring)

    # Construir malla abierta (sin cerrar la abertura frontal)
    v_rings = [[bm_veil.verts.new(p) for p in r] for r in veil_rings]
    for zi in range(len(v_rings) - 1):
        r0, r1 = v_rings[zi], v_rings[zi + 1]
        for i in range(n_arc - 1):
            bm_veil.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i])).material_index = 0
    # Cerrar coronilla
    bm_veil.faces.new(v_rings[0]).material_index = 0

    objs.append(finalize_submesh("Demon_VeilHood", bm_veil, [mats["cloth_veil"]], smooth=True, solidify_thickness=0.012, subsurf_levels=1))

    # 1C. Demon_IronHalo: aro de hierro forjado roto/irregular detrás de la cabeza + púas largas asimétricas
    bm_halo = bmesh.new()
    h_center = Vector((0.0, 0.08, 2.81))
    r_halo = 0.235
    h_segs = 28
    # Aro forjado irregular (sección cuadrada rotada 45°)
    halo_rings: list[list[Vector]] = []
    for i in range(h_segs):
        ang = 2.0 * math.pi * i / h_segs
        # Ligera irregularidad de hierro forjado a mano
        r_var = r_halo * (1.0 + 0.035 * math.sin(3.0 * ang) + 0.02 * math.cos(5.0 * ang))
        c_pt = h_center + Vector((r_var * math.cos(ang), 0.0, r_var * math.sin(ang)))
        rad_dir = Vector((math.cos(ang), 0.0, math.sin(ang)))
        y_dir = Vector((0.0, 1.0, 0.0))
        th = 0.020 * (1.0 + 0.25 * math.sin(4.0 * ang))
        halo_rings.append([
            c_pt + rad_dir * th,
            c_pt + y_dir * (th * 0.7),
            c_pt - rad_dir * th,
            c_pt - y_dir * (th * 0.7),
        ])
    v_h = [[bm_halo.verts.new(p) for p in r] for r in halo_rings]
    for i in range(h_segs):
        j = (i + 1) % h_segs
        for k in range(4):
            kn = (k + 1) % 4
            bm_halo.faces.new((v_h[i][k], v_h[j][k], v_h[j][kn], v_h[i][kn])).material_index = 0

    # Púas largas y asimétricas irradiando del halo (fiel a la silueta icónica de la referencia!)
    halo_spikes = [
        (178.0, 0.40, 0.026),  # Larga horizontal izquierda
        (142.0, 0.20, 0.018),
        (96.0, 0.22, 0.028),   # Doble espiga rota arriba
        (84.0, 0.26, 0.028),
        (42.0, 0.28, 0.020),   # Diagonal derecha
        (6.0, 0.36, 0.024),    # Larga horizontal derecha
        (-28.0, 0.14, 0.015),
        (-152.0, 0.15, 0.015),
    ]
    for ang_deg, s_len, s_rad in halo_spikes:
        ar = math.radians(ang_deg)
        d = Vector((math.cos(ar), 0.0, math.sin(ar)))
        add_spike(bm_halo, h_center + d * (r_halo - 0.01), h_center + d * (r_halo + s_len), s_rad, 0.004, 6, mat_idx=0)
    # Pequeña púa interior apuntando hacia la cabeza desde arriba (exacto a la referencia)
    add_spike(bm_halo, h_center + Vector((0.0, 0.0, r_halo)), h_center + Vector((0.0, 0.0, r_halo - 0.09)), 0.016, 0.003, 5, mat_idx=0)

    objs.append(finalize_submesh("Demon_IronHalo", bm_halo, [mats["iron_dark"]], smooth=False))
    return objs


# =============================================================================
# 2. TORSO DEMACRADO Y MEDALLÓN RELIQUIA
# =============================================================================

def build_torso_and_medallion(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # 2A. Demon_UpperTorso: pecho esculpido con clavículas, costillas sutiles y esternón hundido
    bm_ut = bmesh.new()
    ut_prof = [
        (0.00, 0.165, 0.115),  # Base cintura alta
        (0.18, 0.195, 0.130),  # Costillas bajas
        (0.45, 0.235, 0.152),  # Caja torácica media
        (0.74, 0.275, 0.155),  # Pecho/pectorales
        (0.90, 0.290, 0.132),  # Hombros/clavículas
        (1.00, 0.105, 0.095),  # Base cuello
    ]

    def torso_bulge(t: float, th: float) -> float:
        # th = -pi/2 es frente (-Y), +pi/2 es espalda (+Y)
        sternum = -0.07 * math.exp(-((th + math.pi * 0.5) ** 2) / 0.18) if 0.3 < t < 0.85 else 0.0
        spine = -0.05 * math.exp(-((th - math.pi * 0.5) ** 2) / 0.14) if 0.15 < t < 0.90 else 0.0
        ribs = 0.025 * math.sin(t * 24.0) * (1.0 - abs(math.sin(th))) if 0.15 < t < 0.55 else 0.0
        return 1.0 + sternum + spine + ribs

    make_organic_limb_along_axis(bm_ut, Vector((0.0, 0.0, 1.62)), Vector((0.0, 0.0, 2.26)), ut_prof, segments=22, bulge_fn=torso_bulge, mat_idx=0)
    # Clavículas esculpidas en relieve
    for sx in (-1.0, 1.0):
        add_spike(bm_ut, Vector((sx * 0.04, -0.115, 2.15)), Vector((sx * 0.24, -0.06, 2.20)), 0.024, 0.018, 8, mat_idx=0)

    objs.append(finalize_submesh("Demon_UpperTorso", bm_ut, [mats["skin_pale"]], smooth=True, subsurf_levels=1))

    # 2B. Demon_LowerTorso: abdomen estrecho y pelvis
    bm_lt = bmesh.new()
    lt_prof = [
        (0.00, 0.205, 0.135),  # Pelvis/cadera
        (0.45, 0.195, 0.130),
        (0.82, 0.162, 0.112),  # Cintura demacrada
        (1.00, 0.172, 0.118),
    ]
    make_organic_limb_along_axis(bm_lt, Vector((0.0, 0.0, 1.32)), Vector((0.0, 0.0, 1.66)), lt_prof, segments=18, mat_idx=0)
    objs.append(finalize_submesh("Demon_LowerTorso", bm_lt, [mats["skin_pale"]], smooth=True, subsurf_levels=1))

    # 2C. Demon_Medallion: cadena en V + medallón circular de hierro + núcleo rojo brillante + correa vertical
    bm_med = bmesh.new()
    med_c = Vector((0.0, -0.158, 1.94))
    # Aro exterior de hierro del medallón
    r_m = 0.072
    for i in range(14):
        a0 = 2.0 * math.pi * i / 14
        a1 = 2.0 * math.pi * (i + 1) / 14
        am = 0.5 * (a0 + a1)
        seg = 2.0 * r_m * math.sin(math.pi / 14) + 0.012
        add_sculpted_box(bm_med, (med_c.x + r_m * math.cos(am), med_c.y, med_c.z + r_m * math.sin(am)), (seg, 0.026, 0.022), (0.0, -math.degrees(am) + 90.0, 0.0), bevel=0.003, mat_idx=0)
    # Disco oscuro interior + núcleo emisivo rojo carmesí
    add_sphere(bm_med, med_c + Vector((0.0, 0.004, 0.0)), radius=0.056, scale=(1.0, 0.35, 1.0), subdiv=2, mat_idx=0)
    add_sphere(bm_med, med_c + Vector((0.0, -0.012, 0.0)), radius=0.036, scale=(0.85, 0.45, 1.15), subdiv=2, mat_idx=1)

    # Cadena en V desde el cuello al medallón
    for sx in (-1.0, 1.0):
        p0 = Vector((sx * 0.095, -0.095, 2.21))
        p1 = med_c + Vector((sx * 0.035, 0.005, 0.065))
        for ci in range(7):
            tc = (ci + 0.5) / 7.0
            cp = p0.lerp(p1, tc)
            add_sculpted_box(bm_med, cp, (0.018, 0.014, 0.032), (10.0, sx * 18.0, 0.0), bevel=0.002, mat_idx=0)

    # Correa vertical descendiendo del medallón hasta el cinturón (característico de la referencia)
    add_sculpted_box(bm_med, (0.0, -0.145, 1.72), (0.032, 0.016, 0.32), (4.0, 0.0, 0.0), bevel=0.003, mat_idx=0)

    objs.append(finalize_submesh("Demon_Medallion", bm_med, [mats["iron_dark"], mats["emissive_red"]], smooth=False))
    return objs


# =============================================================================
# 3. BRAZOS ASIMÉTRICOS (IZQUIERDO ACORAZADO CON PÚAS / DERECHO ESBELTO)
# =============================================================================

def build_asymmetric_arms(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # Articulaciones en A-Pose (~28° de apertura)
    l_sh = Vector((0.32, 0.00, 2.15))
    l_el = Vector((0.50, 0.03, 1.70))
    l_wr = Vector((0.64, -0.02, 1.24))

    r_sh = Vector((-0.31, 0.00, 2.15))
    r_el = Vector((-0.49, 0.03, 1.70))
    r_wr = Vector((-0.63, -0.02, 1.26))

    # --- BRAZO IZQUIERDO (+X): HOMBRERA GÓTICA CURVA ESCULPIDA CON 2 PÚAS + ANTEBRAZO BLINDADO ---
    bm_lua = bmesh.new()
    # Brazo superior biomecánico/blindado
    make_organic_limb_along_axis(
        bm_lua,
        l_sh,
        l_el,
        [(0.0, 0.080, 0.084), (0.35, 0.070, 0.074), (0.72, 0.058, 0.062), (1.0, 0.060, 0.064)],
        segments=16,
        mat_idx=0,
    )
    # Caparazón curvo orgánico de la gran hombrera gótica (domo esculpido en capas, CERO cajas!)
    pauldron_c = l_sh + Vector((0.04, 0.0, 0.02))
    p_rings: list[list[Vector]] = []
    for ri, (zt, rx, ry, x_off) in enumerate([
        (-0.18, 0.22, 0.22, 0.11),
        (-0.10, 0.24, 0.24, 0.08),
        (0.00,  0.22, 0.23, 0.04),
        (0.10,  0.16, 0.18, 0.00),
        (0.16,  0.07, 0.09, -0.04),
    ]):
        ring = []
        for si in range(14):
            # Arco curvo que envuelve desde el frente (-115°) por el exterior (0°) hasta la espalda (+115°)
            ang = math.radians(-115.0 + 230.0 * (si / 13.0))
            ridge = 1.0 + 0.08 * math.cos(3.0 * ang)
            ring.append(pauldron_c + Vector((x_off + rx * ridge * math.cos(ang), ry * ridge * math.sin(ang), zt)))
        p_rings.append(ring)
    vp = [[bm_lua.verts.new(p) for p in r] for r in p_rings]
    for ri in range(len(vp) - 1):
        for si in range(13):
            bm_lua.faces.new((vp[ri][si], vp[ri][si + 1], vp[ri + 1][si + 1], vp[ri + 1][si])).material_index = 0
    # Rejilla/visera tipo mandíbula de cráneo gótico en el borde exterior-bajo de la hombrera
    for rib_i in range(3):
        rz = -0.15 - rib_i * 0.032
        add_sculpted_box(bm_lua, pauldron_c + Vector((0.18, -0.02, rz)), (0.14, 0.17 - rib_i * 0.02, 0.022), (0.0, 26.0, -8.0), bevel=0.005, mat_idx=0)
    # 2 PÚAS AFILADAS HACIA ARRIBA surgiendo orgánicamente del domo de la hombrera
    add_spike(bm_lua, pauldron_c + Vector((0.04, 0.01, 0.11)), pauldron_c + Vector((0.10, 0.01, 0.45)), 0.044, 0.004, 8, mat_idx=0)
    add_spike(bm_lua, pauldron_c + Vector((0.15, -0.02, 0.05)), pauldron_c + Vector((0.26, -0.02, 0.33)), 0.034, 0.004, 8, mat_idx=0)
    # Diminutos puntos emisivos rojos incrustados en el frente de la hombrera
    add_sphere(bm_lua, pauldron_c + Vector((0.08, -0.185, 0.02)), 0.013, subdiv=2, mat_idx=1)
    add_sphere(bm_lua, pauldron_c + Vector((0.15, -0.165, -0.04)), 0.010, subdiv=2, mat_idx=1)
    # Jirones de tela oscura colgando bajo la hombrera
    for ti, off_y in enumerate((-0.09, 0.0, 0.09)):
        add_spike(bm_lua, pauldron_c + Vector((0.14, off_y, -0.18)), pauldron_c + Vector((0.16, off_y, -0.40 - ti * 0.03)), 0.035, 0.004, 4, mat_idx=2)

    objs.append(finalize_submesh("Demon_LeftUpperArm", bm_lua, [mats["iron_dark"], mats["emissive_red"], mats["cloth_skirt"]], smooth=True, solidify_thickness=0.014, subsurf_levels=1))

    # Demon_LeftLowerArm: antebrazo blindado gótico con codera puntiaguda y remaches
    bm_lla = bmesh.new()
    make_organic_limb_along_axis(
        bm_lla,
        l_el,
        l_wr,
        [(0.0, 0.074, 0.078), (0.28, 0.082, 0.088), (0.68, 0.068, 0.072), (1.0, 0.056, 0.058)],
        segments=12,
        mat_idx=0,
    )
    # Codera puntiaguda agresiva sobresaliendo hacia atrás/afuera
    add_spike(bm_lla, l_el + Vector((0.03, 0.04, 0.02)), l_el + Vector((0.14, 0.14, 0.16)), 0.048, 0.006, 6, mat_idx=0)
    # Brazalete/puño de hierro con borde marcado
    add_sculpted_box(bm_lla, l_wr + Vector((-0.01, 0.0, 0.03)), (0.12, 0.12, 0.045), (0.0, -22.0, 0.0), bevel=0.006, mat_idx=0)
    objs.append(finalize_submesh("Demon_LeftLowerArm", bm_lla, [mats["iron_dark"]], smooth=False))

    # Demon_LeftHand: mano alargada en garra metálica con 5 dedos largos
    bm_lh = bmesh.new()
    palm_c = l_wr + Vector((0.03, -0.01, -0.08))
    add_sculpted_box(bm_lh, palm_c, (0.095, 0.055, 0.14), (6.0, -18.0, 0.0), bevel=0.010, mat_idx=0)
    # 4 dedos largos en garra + pulgar
    finger_offsets = [(-0.036, 0.21), (-0.012, 0.25), (0.014, 0.24), (0.036, 0.19)]
    for oy, f_len in finger_offsets:
        f_base = palm_c + Vector((0.02, oy, -0.065))
        f_mid = f_base + Vector((0.025, oy * 0.25, -f_len * 0.52))
        f_tip = f_mid + Vector((-0.015, oy * 0.15, -f_len * 0.50))
        add_spike(bm_lh, f_base, f_mid, 0.014, 0.011, 6, mat_idx=0)
        add_spike(bm_lh, f_mid, f_tip, 0.011, 0.003, 6, mat_idx=0)
    # Pulgar en garra hacia adentro
    th_base = palm_c + Vector((-0.035, -0.028, -0.01))
    th_tip = th_base + Vector((-0.06, -0.03, -0.11))
    add_spike(bm_lh, th_base, th_tip, 0.015, 0.004, 6, mat_idx=0)
    objs.append(finalize_submesh("Demon_LeftHand", bm_lh, [mats["iron_dark"]], smooth=False))

    # --- BRAZO DERECHO (-X): ESBELTO ORGÁNICO EN PIEL PÁLIDA + MANGA/TELA RASGADA ---
    bm_rua = bmesh.new()
    make_organic_limb_along_axis(
        bm_rua,
        r_sh + Vector((0.04, 0.0, 0.02)),
        r_el,
        [(0.0, 0.082, 0.084), (0.18, 0.072, 0.076), (0.50, 0.060, 0.064), (0.85, 0.052, 0.056), (1.0, 0.050, 0.054)],
        segments=16,
        mat_idx=0,
    )
    # Jirones finos de tela oscura cayendo del velo sobre el hombro derecho (sin bloques flotantes!)
    for ti, (ox, oy, drop) in enumerate([(-0.04, -0.04, 0.26), (-0.07, 0.02, 0.34), (-0.03, 0.07, 0.28)]):
        add_spike(bm_rua, r_sh + Vector((ox, oy, 0.04)), r_sh + Vector((ox - 0.05, oy, 0.04 - drop)), 0.045, 0.006, 4, mat_idx=1)
    objs.append(finalize_submesh("Demon_RightUpperArm", bm_rua, [mats["skin_pale"], mats["cloth_veil"]], smooth=True, subsurf_levels=1))

    # Demon_RightLowerArm: antebrazo protegido con brazalete oscuro desgastado
    bm_rla = bmesh.new()
    make_organic_limb_along_axis(
        bm_rla,
        r_el,
        r_wr,
        [(0.0, 0.054, 0.056), (0.30, 0.060, 0.062), (0.72, 0.052, 0.054), (1.0, 0.044, 0.046)],
        segments=14,
        mat_idx=0,
    )
    # Placa ligera de brazalete
    add_sculpted_box(bm_rla, r_el.lerp(r_wr, 0.55) + Vector((-0.02, 0.0, 0.0)), (0.095, 0.098, 0.24), (0.0, 20.0, 0.0), bevel=0.012, mat_idx=0)
    objs.append(finalize_submesh("Demon_RightLowerArm", bm_rla, [mats["iron_dark"]], smooth=False))

    # Demon_RightHand: guantelete férreo articulado (listo para empuñar el espadón)
    bm_rh = bmesh.new()
    rp_c = r_wr + Vector((-0.025, -0.01, -0.07))
    add_sculpted_box(bm_rh, rp_c, (0.082, 0.052, 0.12), (6.0, 18.0, 0.0), bevel=0.009, mat_idx=0)
    for oy, f_len in [(-0.028, 0.14), (-0.009, 0.16), (0.010, 0.155), (0.028, 0.125)]:
        fb = rp_c + Vector((-0.018, oy, -0.055))
        ft = fb + Vector((0.025, oy * 0.1, -f_len))
        add_spike(bm_rh, fb, ft, 0.012, 0.005, 6, mat_idx=0)
    add_spike(bm_rh, rp_c + Vector((0.032, -0.022, -0.01)), rp_c + Vector((0.065, -0.035, -0.085)), 0.013, 0.005, 6, mat_idx=0)
    objs.append(finalize_submesh("Demon_RightHand", bm_rh, [mats["iron_dark"]], smooth=False))

    return objs


# =============================================================================
# 4. CINTURA Y TÚNICA RASGADA CON HENDIDURA FRONTAL-IZQUIERDA
# =============================================================================

def build_belt_and_skirt(mats: dict[str, bpy.types.Material]) -> bpy.types.Object:
    bm = bmesh.new()
    # 0=cloth_skirt, 1=leather_dark, 2=iron_dark

    # Cinturón grueso cruzado en diagonal sobre la cadera (fiel a la ilustración!)
    for i in range(12):
        a0 = 2.0 * math.pi * i / 12
        a1 = 2.0 * math.pi * (i + 1) / 12
        am = 0.5 * (a0 + a1)
        rx, ry = 0.228, 0.162
        # Inclinación diagonal del cinturón (sube hacia +X / izquierda)
        z_belt = 1.44 + 0.075 * math.cos(am)
        seg = 2.0 * 0.21 * math.sin(math.pi / 12) + 0.024
        add_sculpted_box(bm, (rx * math.cos(am), ry * math.sin(am), z_belt), (seg, 0.038, 0.082), (0.0, 0.0, math.degrees(am) + 90.0), bevel=0.0, mat_idx=1)

    # Hebilla/cierre de hierro y bolsa/paño lateral derecho (-X)
    add_sculpted_box(bm, (-0.04, -0.175, 1.45), (0.09, 0.032, 0.095), (0.0, 14.0, 0.0), bevel=0.0, mat_idx=2)
    add_sculpted_box(bm, (-0.25, -0.02, 1.24), (0.11, 0.18, 0.30), (0.0, -8.0, 0.0), bevel=0.0, mat_idx=1)

    # TÚNICA / FALDA LARGA RASGADA (Z = 1.46 m hasta tobillos Z = 0.22 m)
    # Abierta en una HENDIDURA FRONTAL-IZQUIERDA (ángulo ~-58° a -20° -> deja ver muslo/rodillera izquierda!)
    z_rows = [1.46, 1.30, 1.10, 0.88, 0.66, 0.44, 0.24]
    n_arc = 22
    # Arco de tela empieza en -22° (lado exterior izquierdo) y da la vuelta completa hasta -58° (centro-frente)
    start_deg = -18.0
    end_deg = 298.0  # Deja abertura dramática entre -62° y -18° justo frente a la pierna izquierda blindada!

    skirt_rings: list[list[Vector]] = []
    for zi, z in enumerate(z_rows):
        t = zi / (len(z_rows) - 1)
        ring: list[Vector] = []
        # Acampanado elegante hacia los tobillos
        base_rx = 0.225 + 0.21 * (t ** 1.05)
        base_ry = 0.165 + 0.18 * (t ** 1.05)
        for i in range(n_arc):
            u = i / (n_arc - 1)
            ang = math.radians(start_deg + (end_deg - start_deg) * u)
            # Pliegues drapeados profundos
            fold = 1.0 + 0.085 * t * math.sin(8.0 * ang) + 0.045 * t * math.cos(5.0 * ang)
            # Borde inferior desgarrado en tiras irregulares (más largo atrás)
            z_tatter = 0.0
            if zi == len(z_rows) - 1:
                z_tatter = -0.14 * abs(math.sin(7.0 * ang)) + (0.06 if math.sin(ang) < -0.3 else -0.04)
            elif zi == len(z_rows) - 2:
                z_tatter = -0.05 * abs(math.sin(7.0 * ang))
            ring.append(Vector((base_rx * fold * math.cos(ang), base_ry * fold * math.sin(ang) + 0.015, z + z_tatter)))
        skirt_rings.append(ring)

    v_sk = [[bm.verts.new(p) for p in r] for r in skirt_rings]
    for zi in range(len(v_sk) - 1):
        r0, r1 = v_sk[zi], v_sk[zi + 1]
        for i in range(n_arc - 1):
            bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i])).material_index = 0

    return finalize_submesh("Demon_BeltAndSkirt", bm, [mats["cloth_skirt"], mats["leather_dark"], mats["iron_dark"]], smooth=True, solidify_thickness=0.012, subsurf_levels=1)


# =============================================================================
# 5. PIERNAS Y PIES COMPLETADOS (ASIMETRÍA COHERENTE, PLANTAS EXACTAS EN Z = 0)
# =============================================================================

def build_legs_and_feet(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # Posiciones anatómicas en A-Pose erguida (pies nivelados en Z = 0.00)
    l_hip = Vector((0.16, 0.00, 1.38))
    l_knee = Vector((0.19, -0.02, 0.78))
    l_ank = Vector((0.20, 0.01, 0.15))

    r_hip = Vector((-0.16, 0.00, 1.38))
    r_knee = Vector((-0.19, -0.02, 0.78))
    r_ank = Vector((-0.20, 0.01, 0.15))

    # --- PIERNA IZQUIERDA (+X): BLINDADA GÓTICA (CONTINÚA ASIMETRÍA PESADA) ---
    # 5A. Demon_LeftUpperLeg: muslo con placa de quijote (cuisse) angular de hierro
    bm_lul = bmesh.new()
    make_organic_limb_along_axis(
        bm_lul,
        l_hip,
        l_knee,
        [(0.0, 0.102, 0.108), (0.35, 0.095, 0.102), (0.75, 0.080, 0.086), (1.0, 0.072, 0.076)],
        segments=14,
        mat_idx=0,
    )
    # Placa metálica angular frontal del muslo visible por la hendidura de la túnica
    add_sculpted_box(bm_lul, l_hip.lerp(l_knee, 0.52) + Vector((0.01, -0.075, 0.0)), (0.145, 0.055, 0.34), (4.0, 0.0, -8.0), bevel=0.014, mat_idx=1)
    objs.append(finalize_submesh("Demon_LeftUpperLeg", bm_lul, [mats["cloth_skirt"], mats["iron_dark"]], smooth=False))

    # 5B. Demon_LeftLowerLeg: rodillera gótica con púa frontal + greba segmentada afilada
    bm_lll = bmesh.new()
    make_organic_limb_along_axis(
        bm_lll,
        l_knee,
        l_ank,
        [(0.0, 0.076, 0.080), (0.28, 0.082, 0.092), (0.68, 0.062, 0.068), (1.0, 0.054, 0.058)],
        segments=14,
        mat_idx=0,
    )
    # Rodillera gótica oscura con púa frontal prominente
    add_sculpted_box(bm_lll, l_knee + Vector((0.0, -0.078, 0.01)), (0.14, 0.075, 0.15), (0.0, 0.0, -6.0), bevel=0.018, mat_idx=0)
    add_spike(bm_lll, l_knee + Vector((0.0, -0.105, 0.01)), l_knee + Vector((0.01, -0.215, 0.05)), 0.036, 0.005, 6, mat_idx=0)
    # Cresta afilada vertical de la greba segmentada
    add_sculpted_box(bm_lll, l_knee.lerp(l_ank, 0.52) + Vector((0.0, -0.072, 0.0)), (0.045, 0.055, 0.42), (4.0, 0.0, 0.0), bevel=0.008, mat_idx=0)
    objs.append(finalize_submesh("Demon_LeftLowerLeg", bm_lll, [mats["iron_dark"]], smooth=False))

    # 5C. Demon_LeftFoot: escarpe blindado con puntera ligeramente ganchuda, planta plana en Z = 0.00
    bm_lf = bmesh.new()
    # Bloque de tobillo y empeine
    add_sculpted_box(bm_lf, (l_ank.x, l_ank.y - 0.04, 0.075), (0.125, 0.24, 0.14), (0.0, 0.0, 0.0), bevel=0.016, mat_idx=0)
    # Suela plana firme exactamente en Z = 0.00..0.03
    add_sculpted_box(bm_lf, (l_ank.x, l_ank.y - 0.06, 0.015), (0.135, 0.30, 0.030), (0.0, 0.0, 0.0), bevel=0.005, mat_idx=0)
    # Puntera blindada afilada en garra
    add_spike(bm_lf, Vector((l_ank.x, l_ank.y - 0.14, 0.05)), Vector((l_ank.x, l_ank.y - 0.29, 0.07)), 0.055, 0.008, 6, mat_idx=0)
    objs.append(finalize_submesh("Demon_LeftFoot", bm_lf, [mats["iron_dark"]], smooth=False))

    # --- PIERNA DERECHA (-X): ÁGIL CON VENDAS, CORREAS CRUZADAS Y BOTA DE CUERO ---
    # 5D. Demon_RightUpperLeg: pantalón/vendas oscuras ajustadas
    bm_rul = bmesh.new()
    make_organic_limb_along_axis(
        bm_rul,
        r_hip,
        r_knee,
        [(0.0, 0.098, 0.104), (0.35, 0.090, 0.096), (0.75, 0.076, 0.080), (1.0, 0.068, 0.072)],
        segments=14,
        mat_idx=0,
    )
    objs.append(finalize_submesh("Demon_RightUpperLeg", bm_rul, [mats["cloth_skirt"]], smooth=True))

    # 5E. Demon_RightLowerLeg: vendas oscuras + correas de cuero cruzadas + placa ligera en espinilla
    bm_rll = bmesh.new()
    make_organic_limb_along_axis(
        bm_rll,
        r_knee,
        r_ank,
        [(0.0, 0.070, 0.074), (0.28, 0.076, 0.086), (0.68, 0.058, 0.064), (1.0, 0.050, 0.054)],
        segments=14,
        mat_idx=0,
    )
    # 4 correas cruzadas de cuero alrededor de la pantorrilla
    for si in range(4):
        ts = 0.22 + si * 0.18
        sp = r_knee.lerp(r_ank, ts)
        add_sculpted_box(bm_rll, sp, (0.142, 0.152, 0.028), (12.0 if si % 2 == 0 else -12.0, 0.0, 0.0), bevel=0.005, mat_idx=1)
    # Placa ligera de hierro en la espinilla
    add_sculpted_box(bm_rll, r_knee.lerp(r_ank, 0.48) + Vector((0.0, -0.066, 0.0)), (0.092, 0.032, 0.34), (4.0, 0.0, 0.0), bevel=0.008, mat_idx=2)
    objs.append(finalize_submesh("Demon_RightLowerLeg", bm_rll, [mats["cloth_skirt"], mats["leather_dark"], mats["iron_dark"]], smooth=False))

    # 5F. Demon_RightFoot: bota alta de cuero oscuro con puntera reforzada de hierro, planta plana en Z = 0.00
    bm_rf = bmesh.new()
    add_sculpted_box(bm_rf, (r_ank.x, r_ank.y - 0.04, 0.075), (0.118, 0.24, 0.14), (0.0, 0.0, 0.0), bevel=0.018, mat_idx=0)
    add_sculpted_box(bm_rf, (r_ank.x, r_ank.y - 0.06, 0.015), (0.128, 0.28, 0.030), (0.0, 0.0, 0.0), bevel=0.005, mat_idx=0)
    # Puntera reforzada en hierro desgastado
    add_sculpted_box(bm_rf, (r_ank.x, r_ank.y - 0.175, 0.052), (0.112, 0.095, 0.088), (14.0, 0.0, 0.0), bevel=0.016, mat_idx=1)
    objs.append(finalize_submesh("Demon_RightFoot", bm_rf, [mats["leather_dark"], mats["iron_dark"]], smooth=False))

    return objs


# =============================================================================
# 6. ESPADÓN COLOSAL INDEPENDIENTE (01_Demon_Greatsword.glb, ~8.5 studs = 2.38 m)
# =============================================================================

def build_demon_greatsword(mats: dict[str, bpy.types.Material]) -> bpy.types.Object:
    bm = bmesh.new()
    # 0=iron_dark, 1=steel_edge, 2=leather_dark, 3=emissive_ember

    # 1. Empuñadura larga a dos manos centrada exactamente en Z = 0.0 (de -0.24 a +0.24 m)
    make_organic_limb_along_axis(
        bm,
        Vector((0.0, 0.0, -0.24)),
        Vector((0.0, 0.0, 0.24)),
        [(0.0, 0.028, 0.024), (0.5, 0.025, 0.021), (1.0, 0.030, 0.025)],
        segments=12,
        mat_idx=2,
    )
    # Bandas de cuero en relieve a lo largo de la empuñadura
    for i in range(9):
        zg = -0.20 + i * 0.05
        add_sculpted_box(bm, (0.0, 0.0, zg), (0.062, 0.052, 0.026), (0.0, 10.0 if i % 2 == 0 else -10.0, 0.0), bevel=0.004, mat_idx=2)

    # 2. Pomo pesado irregular de hierro forjado (Z = -0.35 a -0.24 m)
    add_sculpted_box(bm, (0.0, 0.0, -0.285), (0.088, 0.072, 0.092), (0.0, 8.0, 0.0), bevel=0.014, mat_idx=0)
    add_spike(bm, Vector((0.0, 0.0, -0.32)), Vector((0.0, 0.0, -0.37)), 0.032, 0.008, 6, mat_idx=0)

    # 3. Guarda cruzada demoníaca esculpida (rostro gótico anguloso en V + alas curvadas + ojos brasa)
    # Escudete central en V afilada apuntando hacia la hoja (CERO caja cuadrada!)
    add_spike(bm, Vector((0.0, 0.0, 0.25)), Vector((0.0, 0.0, 0.54)), 0.125, 0.015, 6, mat_idx=0)
    # Cejas / pómulos angulosos demoníacos flanqueando los ojos brasa
    for sx in (-1.0, 1.0):
        add_sculpted_box(bm, (sx * 0.062, 0.0, 0.355), (0.095, 0.095, 0.048), (0.0, sx * -22.0, 0.0), bevel=0.008, mat_idx=0)
        # Brazos anchos y agresivos de la guarda cruzada con arista biselada
        add_sculpted_box(bm, (sx * 0.195, 0.0, 0.285), (0.25, 0.062, 0.062), (0.0, sx * -14.0, 0.0), bevel=0.010, mat_idx=0)
        add_spike(bm, Vector((sx * 0.29, 0.0, 0.30)), Vector((sx * 0.39, 0.0, 0.36)), 0.036, 0.005, 5, mat_idx=0)
        # Colmillos/espolones proyectados hacia la hoja
        add_spike(bm, Vector((sx * 0.125, 0.0, 0.34)), Vector((sx * 0.175, 0.0, 0.54)), 0.026, 0.004, 5, mat_idx=0)

    # Dos ojos/brasas rasgados emisivos naranja-rojo sobresaliendo de las caras frontales de la guarda en V
    for sy in (-1.0, 1.0):
        for sx in (-1.0, 1.0):
            add_sculpted_box(bm, (sx * 0.046, sy * 0.076, 0.335), (0.038, 0.020, 0.016), (0.0, sx * -20.0, 0.0), bevel=0.003, mat_idx=3)

    # 4. Hoja colosal ancha con filos biselados y muescas de batalla (Z = +0.42 a +2.03 m -> total ~2.40 m = 8.57 studs!)
    steps = 22
    z0, z1 = 0.40, 2.03
    # Muescas de batalla en índices específicos del filo izquierdo y derecho
    notches_r = {7: 0.024, 14: 0.018}
    notches_l = {10: 0.026, 16: 0.016}
    rings: list[list[bmesh.types.BMVert]] = []

    for s in range(steps + 1):
        t = s / steps
        z = z0 + (z1 - z0) * t
        if s == steps:
            rings.append([bm.verts.new((0.0, 0.0, z))])
            continue
        if t < 0.84:
            hw = 0.105 * (1.0 - 0.14 * t)
            ht = 0.024 * (1.0 - 0.28 * t)
        else:
            kt = (t - 0.84) / 0.16
            hw = 0.105 * (1.0 - 0.14 * 0.84) * (1.0 - kt ** 1.25)
            ht = 0.024 * (1.0 - 0.28 * 0.84) * (1.0 - kt * 0.82)

        hw_r = hw - notches_r.get(s, 0.0)
        hw_l = hw - notches_l.get(s, 0.0)
        mid_r = hw * 0.58
        mid_l = hw * 0.58

        # Sección hexagonal de espadón con biseles cortantes marcados
        pts = [
            (-hw_l, 0.0, z),         # 0: filo izq
            (-mid_l, ht, z),         # 1: arista bisel izq front
            (mid_r, ht, z),          # 2: arista bisel der front
            (hw_r, 0.0, z),          # 3: filo der
            (mid_r, -ht, z),         # 4: arista bisel der back
            (-mid_l, -ht, z),        # 5: arista bisel izq back
        ]
        rings.append([bm.verts.new(p) for p in pts])

    for s in range(steps - 1):
        r0, r1 = rings[s], rings[s + 1]
        for i in range(6):
            j = (i + 1) % 6
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            # Biseles cortantes en acero más claro (índices 0, 2, 3, 5) y cuerpo central en hierro oscuro (1, 4)
            f.material_index = 0 if i in (1, 4) else 1

    # Cerrar punta
    last_r = rings[-2]
    tip_v = rings[-1][0]
    for i in range(6):
        j = (i + 1) % 6
        f = bm.faces.new((last_r[i], last_r[j], tip_v))
        f.material_index = 0 if i in (1, 4) else 1
    bm.faces.new(list(reversed(rings[0]))).material_index = 0

    sword_obj = finalize_submesh(
        "Demon_Greatsword",
        bm,
        [mats["iron_dark"], mats["steel_edge"], mats["leather_dark"], mats["emissive_ember"]],
        smooth=False,
    )
    bpy.ops.object.select_all(action="DESELECT")
    sword_obj.select_set(True)
    bpy.context.view_layer.objects.active = sword_obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    ru.recalculate_normals_outside(sword_obj)
    return sword_obj


# =============================================================================
# 7. RENDERIZADO DE 4 VISTAS DE ESTUDIO EN EEVEE (FRONT, 3/4, BACK, SWORD)
# =============================================================================

def render_demon_and_sword_previews(
    demon_objs: Sequence[bpy.types.Object],
    sword_obj: bpy.types.Object,
) -> dict[str, Path]:
    ru.ensure_output_dirs()
    scene = bpy.context.scene
    avail_engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail_engines else avail_engines[0]
    scene.render.resolution_x = 960
    scene.render.resolution_y = 1280
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = 0.45

    world = bpy.data.worlds.new("DemonStudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.075, 0.078, 0.095, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    temp_objs: list[bpy.types.Object] = []

    # Disco de suelo de estudio
    bm_f = bmesh.new()
    bmesh.ops.create_circle(bm_f, cap_ends=True, radius=5.5, segments=48)
    mat_f = ru.create_pbr_material("DemonPreviewFloor", (0.095, 0.098, 0.11, 1.0), roughness=0.78)
    f_obj = ru.create_mesh_object("DemonPreviewFloor", bm_f, mat_f)
    f_obj.location = (0.0, 0.0, -0.002)
    temp_objs.append(f_obj)

    def aim(obj: bpy.types.Object, target: Vector) -> None:
        obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()

    def add_light(name: str, loc: Vector, tgt: Vector, energy: float, color: tuple[float, float, float], size: float) -> bpy.types.Object:
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.color = color
        ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        aim(lo, tgt)
        temp_objs.append(lo)
        return lo

    center = Vector((0.0, 0.0, 1.55))
    # Key frontal-izquierda + Fill fría + Rim fuerte trasera para recortar la silueta oscura
    add_light("KeyLight", Vector((2.6, -3.4, 2.8)), center, 420.0, (1.0, 0.92, 0.86), 2.2)
    add_light("FillLight", Vector((-3.0, -2.2, 2.0)), center, 210.0, (0.72, 0.82, 1.0), 2.8)
    add_light("RimLight", Vector((-0.5, 3.4, 3.2)), center, 580.0, (1.0, 0.76, 0.68), 2.4)
    add_light("LowRim", Vector((2.2, 2.6, 0.9)), Vector((0.0, 0.0, 0.8)), 220.0, (0.85, 0.90, 1.0), 1.8)

    cam_d = bpy.data.cameras.new("DemonCam")
    cam_d.lens = 45.0
    cam_o = bpy.data.objects.new("DemonCam", cam_d)
    ru.link_object(cam_o)
    scene.camera = cam_o
    temp_objs.append(cam_o)

    paths = {
        "front": ru.PREVIEWS_DIR / "01_demon_front.png",
        "3q": ru.PREVIEWS_DIR / "01_demon_3q.png",
        "back": ru.PREVIEWS_DIR / "01_demon_back.png",
        "sword": ru.PREVIEWS_DIR / "01_demon_sword.png",
    }

    # Ocultar espadón para los 3 renders del cuerpo en A-Pose
    sword_obj.hide_render = True

    # 1. Frontal completo (desde botas Z=0 hasta halo Z=3.22)
    cam_o.location = Vector((0.0, -4.8, 1.62))
    aim(cam_o, Vector((0.0, 0.0, 1.60)))
    scene.render.filepath = str(paths["front"])
    bpy.ops.render.render(write_still=True)

    # 2. 3/4 destacando la hombrera izquierda (+X) y piernas completadas
    cam_o.location = Vector((3.2, -3.8, 1.68))
    aim(cam_o, Vector((0.05, 0.0, 1.56)))
    scene.render.filepath = str(paths["3q"])
    bpy.ops.render.render(write_still=True)

    # 3. Espalda completa (velo, túnica y botas)
    cam_o.location = Vector((0.0, 4.8, 1.62))
    aim(cam_o, Vector((0.0, 0.0, 1.60)))
    scene.render.filepath = str(paths["back"])
    bpy.ops.render.render(write_still=True)

    # 4. Render independiente del Espadón Colosal
    for o in demon_objs:
        o.hide_render = True
    sword_obj.hide_render = False
    f_obj.location = (0.0, 0.0, -0.42)
    cam_o.location = Vector((0.9, -3.3, 0.82))
    aim(cam_o, Vector((0.0, 0.0, 0.82)))
    scene.render.filepath = str(paths["sword"])
    bpy.ops.render.render(write_still=True)

    for o in demon_objs:
        o.hide_render = False
    for o in temp_objs:
        bpy.data.objects.remove(o, do_unlink=True)

    return paths


# =============================================================================
# ENSAMBLAJE PRINCIPAL Y EXPORTACIÓN DUAL (.GLB)
# =============================================================================

def build_demon_penitent() -> None:
    ru.clear_scene()

    mats = {
        "void": ru.create_pbr_material("VacioOscuroRostro", "#070709", metallic=0.0, roughness=0.98, grain=0.01),
        "skin_pale": ru.create_pbr_material("PielCenizaDemacrada", "#7E7B7A", metallic=0.0, roughness=0.78, grain=0.055),
        "cloth_veil": ru.create_pbr_material("TelaVeloCarbon", "#232327", metallic=0.0, roughness=0.92, grain=0.04),
        "cloth_skirt": ru.create_pbr_material("TunicaCarbonRasgada", "#1C1C20", metallic=0.0, roughness=0.94, grain=0.045),
        "leather_dark": ru.create_pbr_material("CueroOscuroDesgastado", "#3A2820", metallic=0.05, roughness=0.76, grain=0.05),
        "iron_dark": ru.create_pbr_material("HierroForjadoOscuro", "#36383E", metallic=0.85, roughness=0.38, coat_weight=0.14, grain=0.045),
        "steel_edge": ru.create_pbr_material("FiloHierroDesgastado", "#7A7E87", metallic=0.90, roughness=0.28, grain=0.03),
        "emissive_red": ru.create_pbr_material(
            "CarmesiAbisalEmisivo",
            "#E62020",
            metallic=0.0,
            roughness=0.15,
            emission_color="#E62020",
            emission_strength=8.0,
            grain=0.02,
        ),
        "emissive_ember": ru.create_pbr_material(
            "BrasaEspadonEmisiva",
            "#E63A18",
            metallic=0.0,
            roughness=0.15,
            emission_color="#E62020",
            emission_strength=7.5,
            grain=0.02,
        ),
    }

    demon_objs: list[bpy.types.Object] = []
    demon_objs.extend(build_head_veil_halo(mats))
    demon_objs.extend(build_torso_and_medallion(mats))
    demon_objs.extend(build_asymmetric_arms(mats))
    demon_objs.append(build_belt_and_skirt(mats))
    demon_objs.extend(build_legs_and_feet(mats))

    # Aplicar transformaciones, recalcular normales y asegurar base exacta Z = 0.0
    bpy.ops.object.select_all(action="DESELECT")
    for o in demon_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = demon_objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    min_v, max_v = ru.compute_world_bounds(demon_objs)
    if abs(min_v.z) > 1e-4:
        for o in demon_objs:
            o.location.z -= min_v.z
        bpy.context.view_layer.update()
        min_v, max_v = ru.compute_world_bounds(demon_objs)

    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")

    per_mesh_tris = {}
    total_demon_tris = 0
    all_under_9000 = True
    for o in demon_objs:
        ru.recalculate_normals_outside(o)
        tc = ru.count_triangles([o])
        per_mesh_tris[o.name] = tc
        total_demon_tris += tc
        if tc >= 9000:
            all_under_9000 = False

    # Construir espadón independiente (origen en empuñadura 0,0,0)
    sword_obj = build_demon_greatsword(mats)
    sword_qa = ru.validate_roblox_mesh([sword_obj], max_tris=9000)

    # Exportar ambos .glb por separado
    demon_glb = ru.export_glb(demon_objs, "01_Demon_Penitent.glb")
    sword_glb = ru.export_glb([sword_obj], "01_Demon_Greatsword.glb")

    # Renderizar 4 vistas de estudio
    previews = render_demon_and_sword_previews(demon_objs, sword_obj)

    size_m = max_v - min_v
    size_studs = size_m * ru.M_TO_STUD

    # Altura de cuerpo sin halo (hasta coronilla de Demon_VeilHood)
    hood_obj = next(o for o in demon_objs if o.name == "Demon_VeilHood")
    _, hood_max = ru.compute_world_bounds([hood_obj])

    report = {
        "demon_glb": str(demon_glb),
        "demon_glb_kb": round(demon_glb.stat().st_size / 1024.0, 1),
        "per_mesh_triangles": per_mesh_tris,
        "total_demon_triangles": total_demon_tris,
        "all_submeshes_under_9000": all_under_9000,
        "crown_height_m": round(hood_max.z, 3),
        "crown_height_studs": round(hood_max.z * ru.M_TO_STUD, 2),
        "total_height_with_halo_m": round(size_m.z, 3),
        "total_height_with_halo_studs": round(size_studs.z, 2),
        "min_z_m": round(min_v.z, 4),
        "sword_glb": str(sword_glb),
        "sword_glb_kb": round(sword_glb.stat().st_size / 1024.0, 1),
        "sword_qa": sword_qa,
        "previews": {k: str(v) for k, v in previews.items()},
    }
    print("=== DEMON_PENITENT_REPORT ===")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    build_demon_penitent()
