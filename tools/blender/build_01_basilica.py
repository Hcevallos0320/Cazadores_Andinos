"""
build_01_basilica.py — Hito #1: La Basílica del Voto Nacional (Quito, Ecuador).
Fantasía oscura neogótica andina, arquitectura multi-objeto optimizada para Roblox Studio.

Escala heroica Roblox (1 stud = 0.28 m):
  - Ancho total: ~90-96 studs (~25-27 m)
  - Profundidad total: ~145 studs (~40.6 m)
  - Altura torres gemelas: ~140 studs (~39.2 m)
  - Portal central: ~22 studs de alto sobre el atrio

Objetos independientes exportados dentro de assets/exports/01_Basilica.glb (< 9,500 tris c/u):
  1. Basilica_PlinthAndStairs
  2. Basilica_MainFacade
  3. Basilica_Tower_Left
  4. Basilica_Tower_Right
  5. Basilica_NaveAndButtresses
  6. Basilica_CentralTower
  7. Basilica_WindowsEmissive
  8. Basilica_GargoylesAndDetails

Renders de control de calidad en assets/previews/:
  - 01_basilica_front.png
  - 01_basilica_3q.png
  - 01_basilica_detail.png
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Sequence

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import roblox_utils as ru


# =============================================================================
# PRIMITIVAS ARQUITECTÓNICAS NEOGÓTICAS EN BMESH (CERO CAJAS CRUDAS)
# =============================================================================

def add_box(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    bevel_width: float = 0.0,
) -> list[bmesh.types.BMVert]:
    """Agrega un prisma orientado con opción de bisel real en bmesh."""
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    bmesh.ops.scale(bm, vec=size, verts=verts)

    if bevel_width > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        b_res = bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel_width,
            segments=1,
            affect="EDGES",
            clamp_overlap=True,
        )
        verts = list({v for v in verts if v.is_valid} | {v for v in b_res["verts"] if v.is_valid})

    if rot_deg != (0.0, 0.0, 0.0):
        rot_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix()
        bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=rot_m, verts=verts)

    bmesh.ops.translate(bm, vec=center, verts=verts)

    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx
    return verts


def add_prism(
    bm: bmesh.types.BMesh,
    base_center: tuple[float, float, float],
    r_bottom: float,
    r_top: float,
    height: float,
    segments: int = 8,
    angle_offset: float = 0.0,
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
) -> list[bmesh.types.BMVert]:
    """Agrega un prisma/pirámide/columna poligonal con base exacta en base_center."""
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=r_bottom,
        radius2=max(r_top, 0.002),
        depth=height,
    )
    verts = res["verts"]
    # create_cone centra en Z=0; desplazar +height/2 para apoyar en base_center
    bmesh.ops.translate(bm, vec=(0.0, 0.0, height * 0.5), verts=verts)
    if angle_offset != 0.0:
        bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=Matrix.Rotation(angle_offset, 3, "Z"), verts=verts)
    if rot_deg != (0.0, 0.0, 0.0):
        rot_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix()
        bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=rot_m, verts=verts)
    bmesh.ops.translate(bm, vec=base_center, verts=verts)

    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx
    return verts


def add_pointed_arch_frame(
    bm: bmesh.types.BMesh,
    center_base: tuple[float, float, float],
    span_w: float,
    jamb_h: float,
    arch_h: float,
    thickness: float,
    depth: float,
    facing: str = "-Y",
    segments_per_side: int = 6,
    mat_idx: int = 1,
) -> None:
    """
    Construye un arco ojival neogótico real (dos arcos apuntados que se cruzan en clave aguda)
    con jambas verticales y volumen 3D profundo.
    facing: '-Y', '+Y', '-X', '+X'
    """
    half_w = span_w * 0.5
    # Perfil local en plano (u=horizontal, v=profundidad, z=vertical)
    # Curva ojival: x(t) de -half_w a 0, z(t) de jamb_h a jamb_h + arch_h
    pts_inner: list[tuple[float, float]] = []
    pts_outer: list[tuple[float, float]] = []

    # Jamba izquierda
    pts_inner.append((-half_w, 0.0))
    pts_outer.append((-half_w - thickness, 0.0))

    # Lado izquierdo del arco ojival verdadero (arco circular desplazado con clave apuntada gótica)
    for i in range(segments_per_side + 1):
        t = i / segments_per_side
        # Arco circular de radio = span_w centrado en (+half_w, 0): pasa por (-half_w, 0) y corta u=0 en ángulo 60°
        ang = math.pi - t * (math.pi / 3.0)
        u_norm = (1.0 + 2.0 * math.cos(ang))  # de -1.0 a 0.0
        z_norm = math.sin(ang) / math.sin(math.pi / 3.0)  # de 0.0 a 1.0 con vértice agudo
        u_in = half_w * u_norm
        z_in = jamb_h + arch_h * z_norm
        u_out = (half_w + thickness) * u_norm
        z_out = jamb_h + (arch_h + thickness * 1.25) * z_norm
        pts_inner.append((u_in, z_in))
        pts_outer.append((u_out, z_out))

    # Lado derecho del arco ojival (de clave aguda hacia jamba derecha)
    for i in range(1, segments_per_side + 1):
        t = 1.0 - (i / segments_per_side)
        ang = math.pi - t * (math.pi / 3.0)
        u_norm = -(1.0 + 2.0 * math.cos(ang))  # de 0.0 a +1.0
        z_norm = math.sin(ang) / math.sin(math.pi / 3.0)
        u_in = half_w * u_norm
        z_in = jamb_h + arch_h * z_norm
        u_out = (half_w + thickness) * u_norm
        z_out = jamb_h + (arch_h + thickness * 1.25) * z_norm
        pts_inner.append((u_in, z_in))
        pts_outer.append((u_out, z_out))

    # Jamba derecha base
    pts_inner.append((half_w, 0.0))
    pts_outer.append((half_w + thickness, 0.0))

    cx, cy, cz = center_base
    hd = depth * 0.5

    def to_world(u: float, v: float, z: float) -> Vector:
        if facing == "-Y":
            return Vector((cx + u, cy + v, cz + z))
        elif facing == "+Y":
            return Vector((cx - u, cy - v, cz + z))
        elif facing == "-X":
            return Vector((cx + v, cy - u, cz + z))
        else:  # +X
            return Vector((cx - v, cy + u, cz + z))

    ring_front_in = [bm.verts.new(to_world(u, -hd, z)) for u, z in pts_inner]
    ring_front_out = [bm.verts.new(to_world(u, -hd, z)) for u, z in pts_outer]
    ring_back_in = [bm.verts.new(to_world(u, hd, z)) for u, z in pts_inner]
    ring_back_out = [bm.verts.new(to_world(u, hd, z)) for u, z in pts_outer]

    n = len(pts_inner)
    for i in range(n - 1):
        # Cara frontal
        bm.faces.new((ring_front_out[i], ring_front_out[i + 1], ring_front_in[i + 1], ring_front_in[i])).material_index = mat_idx
        # Cara trasera
        bm.faces.new((ring_back_in[i], ring_back_in[i + 1], ring_back_out[i + 1], ring_back_out[i])).material_index = mat_idx
        # Intradós (interior del arco)
        bm.faces.new((ring_front_in[i], ring_front_in[i + 1], ring_back_in[i + 1], ring_back_in[i])).material_index = mat_idx
        # Extradós (exterior del arco)
        bm.faces.new((ring_back_out[i], ring_back_out[i + 1], ring_front_out[i + 1], ring_front_out[i])).material_index = mat_idx

    # Tapas inferiores de las jambas
    bm.faces.new((ring_front_out[0], ring_front_in[0], ring_back_in[0], ring_back_out[0])).material_index = mat_idx
    bm.faces.new((ring_front_in[-1], ring_front_out[-1], ring_back_out[-1], ring_back_in[-1])).material_index = mat_idx


def add_pointed_window_pane(
    bm: bmesh.types.BMesh,
    center_base: tuple[float, float, float],
    span_w: float,
    jamb_h: float,
    arch_h: float,
    depth: float = 0.14,
    facing: str = "-Y",
    segments_per_side: int = 5,
    mat_idx: int = 0,
) -> None:
    """Crea un panel de vitral con silueta exacta de arco ojival para Basilica_WindowsEmissive."""
    half_w = span_w * 0.5
    pts: list[tuple[float, float]] = [(-half_w, 0.0)]
    for i in range(segments_per_side + 1):
        t = i / segments_per_side
        ang = math.pi - t * (math.pi / 3.0)
        u_norm = 1.0 + 2.0 * math.cos(ang)
        z_norm = math.sin(ang) / math.sin(math.pi / 3.0)
        pts.append((half_w * u_norm, jamb_h + arch_h * z_norm))
    for i in range(1, segments_per_side + 1):
        t = 1.0 - (i / segments_per_side)
        ang = math.pi - t * (math.pi / 3.0)
        u_norm = -(1.0 + 2.0 * math.cos(ang))
        z_norm = math.sin(ang) / math.sin(math.pi / 3.0)
        pts.append((half_w * u_norm, jamb_h + arch_h * z_norm))
    pts.append((half_w, 0.0))

    cx, cy, cz = center_base
    hd = depth * 0.5

    def to_world(u: float, v: float, z: float) -> Vector:
        if facing == "-Y":
            return Vector((cx + u, cy + v, cz + z))
        elif facing == "+Y":
            return Vector((cx - u, cy - v, cz + z))
        elif facing == "-X":
            return Vector((cx + v, cy - u, cz + z))
        else:
            return Vector((cx - v, cy + u, cz + z))

    v_front = [bm.verts.new(to_world(u, -hd, z)) for u, z in pts]
    v_back = [bm.verts.new(to_world(u, hd, z)) for u, z in pts]

    bm.faces.new(v_front).material_index = mat_idx
    bm.faces.new(list(reversed(v_back))).material_index = mat_idx
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((v_front[i], v_back[i], v_back[j], v_front[j])).material_index = mat_idx


def add_gable_triangle(
    bm: bmesh.types.BMesh,
    center_base: tuple[float, float, float],
    width: float,
    height: float,
    depth: float,
    facing: str = "-Y",
    mat_idx: int = 0,
    trim_mat_idx: int = 1,
    add_coping: bool = True,
    add_crockets: bool = True,
    crocket_count: int = 4,
) -> None:
    """Construye un gablete triangular gótico (wimperg/frontón) con moldura superior y crestería (crockets)."""
    hw = width * 0.5
    hd = depth * 0.5
    cx, cy, cz = center_base

    def to_world(u: float, v: float, z: float) -> Vector:
        if facing == "-Y":
            return Vector((cx + u, cy + v, cz + z))
        elif facing == "+Y":
            return Vector((cx - u, cy - v, cz + z))
        elif facing == "-X":
            return Vector((cx + v, cy - u, cz + z))
        else:
            return Vector((cx - v, cy + u, cz + z))

    tri_2d = [(-hw, 0.0), (hw, 0.0), (0.0, height)]
    vf = [bm.verts.new(to_world(u, -hd, z)) for u, z in tri_2d]
    vb = [bm.verts.new(to_world(u, hd, z)) for u, z in tri_2d]
    bm.faces.new(vf).material_index = mat_idx
    bm.faces.new(list(reversed(vb))).material_index = mat_idx
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((vf[i], vb[i], vb[j], vf[j])).material_index = mat_idx

    if add_coping:
        slope_len = math.hypot(hw, height) + 0.18
        slope_ang = math.degrees(math.atan2(height, hw))
        coping_t = 0.24
        coping_d = depth + 0.26
        for s in (-1.0, 1.0):
            u_mid = s * hw * 0.5
            z_mid = height * 0.5 + 0.08
            pos = to_world(u_mid, 0.0, z_mid)
            if facing in ("-Y", "+Y"):
                # Signo correcto en Blender para formar ^ abrazando el triángulo
                ang_y = s * slope_ang if facing == "-Y" else -s * slope_ang
                add_box(bm, (pos.x, pos.y, pos.z), (slope_len, coping_d, coping_t), (0.0, ang_y, 0.0), trim_mat_idx)
            else:
                ang_x = s * slope_ang if facing == "-X" else -s * slope_ang
                add_box(bm, (pos.x, pos.y, pos.z), (coping_d, slope_len, coping_t), (ang_x, 0.0, 0.0), trim_mat_idx)

            # Crestería gótica (crockets) escalando ambas vertientes inclinadas del gablete
            if add_crockets and crocket_count > 0:
                c_size = max(0.14, min(0.28, width * 0.045))
                for ci in range(crocket_count):
                    tc = (ci + 0.55) / (crocket_count + 0.2)
                    u_c = s * hw * (1.0 - tc)
                    z_c = height * tc + coping_t * 0.85
                    p_c = to_world(u_c, 0.0, z_c)
                    add_prism(
                        bm,
                        (p_c.x, p_c.y, p_c.z),
                        r_bottom=c_size * 0.65,
                        r_top=0.03,
                        height=c_size * 1.9,
                        segments=4,
                        angle_offset=math.pi / 4.0,
                        mat_idx=trim_mat_idx,
                    )

        # Florón / remate vertical en el vértice superior del gablete
        if add_crockets:
            p_top = to_world(0.0, 0.0, height + 0.12)
            f_sz = max(0.16, min(0.32, width * 0.05))
            add_prism(bm, (p_top.x, p_top.y, p_top.z), f_sz * 0.72, 0.04, f_sz * 2.4, segments=4, angle_offset=math.pi / 4.0, mat_idx=trim_mat_idx)


def add_lancet_tracery(
    bm: bmesh.types.BMesh,
    center_base: tuple[float, float, float],
    span_w: float,
    jamb_h: float,
    arch_h: float,
    facing: str = "-Y",
    mat_idx: int = 1,
    include_transoms: bool = True,
) -> None:
    """Agrega parteluz central, travesaños horizontales y óculo/trébol superior dentro de un ventanal ojival."""
    cx, cy, cz = center_base
    t_bar = max(0.08, span_w * 0.075)
    bar_d = 0.20

    def to_world(u: float, v: float, z: float) -> Vector:
        if facing == "-Y":
            return Vector((cx + u, cy + v, cz + z))
        elif facing == "+Y":
            return Vector((cx - u, cy - v, cz + z))
        elif facing == "-X":
            return Vector((cx + v, cy - u, cz + z))
        else:
            return Vector((cx - v, cy + u, cz + z))

    # Parteluz vertical central (sube hasta la base del óculo superior)
    mullion_h = jamb_h + arch_h * 0.42
    p_m = to_world(0.0, 0.0, mullion_h * 0.5)
    if facing in ("-Y", "+Y"):
        add_box(bm, (p_m.x, p_m.y, p_m.z), (t_bar, bar_d, mullion_h), mat_idx=mat_idx)
    else:
        add_box(bm, (p_m.x, p_m.y, p_m.z), (bar_d, t_bar, mullion_h), mat_idx=mat_idx)

    # 2 travesaños horizontales
    if include_transoms:
        for frac in (0.36, 0.72):
            p_t = to_world(0.0, 0.0, jamb_h * frac)
            if facing in ("-Y", "+Y"):
                add_box(bm, (p_t.x, p_t.y, p_t.z), (span_w * 0.96, bar_d * 0.85, t_bar * 0.85), mat_idx=mat_idx)
            else:
                add_box(bm, (p_t.x, p_t.y, p_t.z), (bar_d * 0.85, span_w * 0.96, t_bar * 0.85), mat_idx=mat_idx)

    # Pequeño óculo/trébol gótico en el tímpano de la ojiva (rombo/anillo octogonal calado)
    r_oc = min(span_w * 0.24, arch_h * 0.26)
    z_oc = jamb_h + arch_h * 0.52
    for i in range(6):
        a = 2.0 * math.pi * i / 6.0
        u = r_oc * math.cos(a)
        z = z_oc + r_oc * math.sin(a)
        p_o = to_world(u, 0.0, z)
        seg_l = 2.0 * r_oc * math.sin(math.pi / 6.0) + t_bar * 0.4
        if facing in ("-Y", "+Y"):
            add_box(bm, (p_o.x, p_o.y, p_o.z), (seg_l, bar_d * 0.9, t_bar * 0.85), (0.0, -math.degrees(a) + 90.0, 0.0), mat_idx)
        else:
            ang_x = math.degrees(a) + 90.0
            add_box(bm, (p_o.x, p_o.y, p_o.z), (bar_d * 0.9, seg_l, t_bar * 0.85), (ang_x if facing == "+X" else -ang_x, 0.0, 0.0), mat_idx)


def add_rose_window_tracery(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    radius: float,
    depth: float = 0.55,
    spokes: int = 12,
    facing: str = "-Y",
    mat_idx: int = 1,
) -> None:
    """Construye un rosetón gótico calado real con anillos concéntricos y radios de piedra."""
    cx, cy, cz = center

    def place_cyl(p_local: tuple[float, float, float], r1: float, r2: float, h: float, segs: int, rot_local: tuple[float, float, float]) -> None:
        if facing == "-Y":
            pos = (cx + p_local[0], cy + p_local[1], cz + p_local[2])
            rot = rot_local
        elif facing == "+Y":
            pos = (cx - p_local[0], cy - p_local[1], cz + p_local[2])
            rot = (rot_local[0], -rot_local[1], rot_local[2] + 180.0)
        elif facing == "-X":
            pos = (cx + p_local[1], cy - p_local[0], cz + p_local[2])
            rot = (rot_local[0], rot_local[1], rot_local[2] - 90.0)
        else:
            pos = (cx - p_local[1], cy + p_local[0], cz + p_local[2])
            rot = (rot_local[0], rot_local[1], rot_local[2] + 90.0)
        add_prism(bm, pos, r1, r2, h, segments=segs, rot_deg=rot, mat_idx=mat_idx)

    # Anillo exterior e interior hechos con segmentos poligonales de piedra
    for r_ring, thick in [(radius, 0.24), (radius * 0.58, 0.14), (radius * 0.22, 0.14)]:
        ring_segs = 16
        for i in range(ring_segs):
            a0 = 2.0 * math.pi * i / ring_segs
            a1 = 2.0 * math.pi * (i + 1) / ring_segs
            am = 0.5 * (a0 + a1)
            seg_len = 2.0 * r_ring * math.sin(math.pi / ring_segs) + thick * 0.35
            u = r_ring * math.cos(am)
            z = r_ring * math.sin(am)
            if facing in ("-Y", "+Y"):
                ang_y = -math.degrees(am) + 90.0
                pos = (cx + (u if facing == "-Y" else -u), cy, cz + z)
                add_box(bm, pos, (seg_len, depth, thick), (0.0, ang_y, 0.0), mat_idx)
            else:
                ang_x = math.degrees(am) + 90.0
                pos = (cx, cy + (u if facing == "+X" else -u), cz + z)
                add_box(bm, pos, (depth, seg_len, thick), (ang_x if facing == "+X" else -ang_x, 0.0, 0.0), mat_idx)

    # 12 radios calados desde el centro al borde
    for i in range(spokes):
        a = 2.0 * math.pi * i / spokes
        u = radius * 0.5 * math.cos(a)
        z = radius * 0.5 * math.sin(a)
        if facing in ("-Y", "+Y"):
            pos = (cx + (u if facing == "-Y" else -u), cy, cz + z)
            add_box(bm, pos, (radius * 0.94, depth * 0.72, 0.11), (0.0, -math.degrees(a), 0.0), mat_idx)
        else:
            pos = (cx, cy + (u if facing == "+X" else -u), cz + z)
            ang_x = math.degrees(a) if facing == "+X" else -math.degrees(a)
            add_box(bm, pos, (depth * 0.72, radius * 0.94, 0.11), (ang_x, 0.0, 0.0), mat_idx)

    # Medallón central
    place_cyl((0.0, -depth * 0.45, 0.0), radius * 0.18, radius * 0.18, depth * 0.9, 10, (90.0, 0.0, 0.0))


def add_pinnacle(
    bm: bmesh.types.BMesh,
    base_center: tuple[float, float, float],
    width: float,
    shaft_h: float,
    spire_h: float,
    mat_stone: int = 1,
    mat_cap: int = 1,
) -> None:
    """Agrega un pináculo neogótico escalonado con base, fuste y aguja afilada."""
    cx, cy, cz = base_center
    add_box(bm, (cx, cy, cz + shaft_h * 0.5), (width, width, shaft_h), mat_idx=mat_stone)
    add_box(bm, (cx, cy, cz + shaft_h + 0.12), (width * 1.18, width * 1.18, 0.24), mat_idx=mat_cap)
    add_prism(
        bm,
        (cx, cy, cz + shaft_h + 0.24),
        r_bottom=width * 0.62,
        r_top=0.04,
        height=spire_h,
        segments=4,
        angle_offset=math.pi / 4.0,
        mat_idx=mat_cap,
    )


def add_gothic_cross(
    bm: bmesh.types.BMesh,
    base_center: tuple[float, float, float],
    height: float = 1.6,
    mat_idx: int = 0,
) -> None:
    cx, cy, cz = base_center
    t = height * 0.09
    add_box(bm, (cx, cy, cz + height * 0.5), (t, t, height), mat_idx=mat_idx)
    add_box(bm, (cx, cy, cz + height * 0.68), (height * 0.62, t * 0.95, t), mat_idx=mat_idx)
    # Remates trebolados en extremos de cruz
    for dx, dz in [(0.0, height), (-height * 0.31, height * 0.68), (height * 0.31, height * 0.68)]:
        add_box(bm, (cx + dx, cy, cz + dz), (t * 1.55, t * 1.55, t * 1.55), (0.0, 45.0, 0.0), mat_idx=mat_idx)


def add_stylized_gargoyle(
    bm: bmesh.types.BMesh,
    mount_pos: tuple[float, float, float],
    facing_angle_deg: float,
    scale: float = 1.0,
    mat_idx: int = 0,
) -> None:
    """Esculpe una gárgola andina estilizada (cóndor/puma alado) proyectándose desde la cornisa."""
    mx, my, mz = mount_pos
    rad = math.radians(facing_angle_deg)
    fwd = Vector((math.sin(rad), -math.cos(rad), 0.0))
    right = Vector((math.cos(rad), math.sin(rad), 0.0))

    # Ménsula de soporte
    p_base = Vector((mx, my, mz)) + fwd * (0.35 * scale)
    add_box(bm, (p_base.x, p_base.y, p_base.z - 0.15 * scale), (0.38 * scale, 0.85 * scale, 0.32 * scale), (0.0, 0.0, facing_angle_deg), mat_idx)

    # Cuerpo agazapado
    p_body = Vector((mx, my, mz)) + fwd * (0.78 * scale) + Vector((0.0, 0.0, 0.14 * scale))
    add_box(bm, (p_body.x, p_body.y, p_body.z), (0.42 * scale, 0.92 * scale, 0.44 * scale), (12.0, 0.0, facing_angle_deg), mat_idx)

    # Cabeza / pico proyectado hacia afuera
    p_head = Vector((mx, my, mz)) + fwd * (1.32 * scale) + Vector((0.0, 0.0, 0.34 * scale))
    add_box(bm, (p_head.x, p_head.y, p_head.z), (0.30 * scale, 0.46 * scale, 0.30 * scale), (-8.0, 0.0, facing_angle_deg), mat_idx)

    # Dos alas angulosas alzadas (silueta de cóndor andino)
    for side in (-1.0, 1.0):
        p_wing = Vector((mx, my, mz)) + fwd * (0.68 * scale) + right * (side * 0.44 * scale) + Vector((0.0, 0.0, 0.56 * scale))
        add_box(
            bm,
            (p_wing.x, p_wing.y, p_wing.z),
            (0.14 * scale, 0.68 * scale, 0.78 * scale),
            (-22.0, side * 32.0, facing_angle_deg),
            mat_idx,
        )


# =============================================================================
# CONSTRUCTORES DE LOS 8 OBJETOS INDEPENDIENTES DE LA BASÍLICA
# =============================================================================

ATRIUM_Z = 1.68  # 6.0 studs de elevación del atrio sobre Z = 0


def build_plinth_and_stairs(mats: list[bpy.types.Material]) -> bpy.types.Object:
    bm = bmesh.new()
    # 0=PiedraOscuraBase, 1=PiedraSillarClara, 2=PavimentoAtrio

    # Gran terraza del atrio (Y = -14.8 a +23.2 -> 38 m, X = -13.4 a +13.4 -> 26.8 m)
    add_box(bm, (0.0, 4.2, ATRIUM_Z * 0.5), (26.8, 38.0, ATRIUM_Z), mat_idx=0, bevel_width=0.06)
    # Pavimento superior del atrio con leve marco perimetral
    add_box(bm, (0.0, 4.2, ATRIUM_Z + 0.04), (26.2, 37.4, 0.08), mat_idx=2)

    # Escalinata monumental frontal (8 peldaños desde Y = -14.8 hasta Y = -18.0)
    num_steps = 8
    step_h = ATRIUM_Z / num_steps
    step_d = 0.40
    for s in range(num_steps):
        w = 22.0 + s * 0.65
        y_pos = -14.8 - (s + 0.5) * step_d
        z_top = ATRIUM_Z - s * step_h
        add_box(bm, (0.0, y_pos, z_top * 0.5), (w, step_d + 0.04, z_top), mat_idx=1 if s % 2 == 0 else 0)

    # Escalinatas laterales cortas en los accesos del transepto (X = ±13.4, Y = +13.75)
    for side in (-1.0, 1.0):
        for s in range(6):
            sh = ATRIUM_Z / 6.0
            z_top = ATRIUM_Z - s * sh
            x_pos = side * (13.4 + (s + 0.5) * 0.38)
            add_box(bm, (x_pos, 13.75, z_top * 0.5), (0.42, 6.4 + s * 0.35, z_top), mat_idx=0)

    # Balaustradas de piedra flanqueando la escalinata frontal y pedestales de esquina
    for side in (-1.0, 1.0):
        # Murete escalonado lateral de escalera
        add_box(bm, (side * 12.6, -16.4, 1.12), (0.95, 3.6, 2.24), mat_idx=0, bevel_width=0.04)
        # Pedestal frontal con urna esculpida (inspirado en Imagen 1)
        px = side * 12.6
        py = -18.1
        add_box(bm, (px, py, 1.25), (1.35, 1.35, 2.50), mat_idx=1, bevel_width=0.05)
        add_prism(bm, (px, py, 2.50), 0.46, 0.28, 0.65, segments=8, mat_idx=1)
        add_prism(bm, (px, py, 3.15), 0.34, 0.08, 0.42, segments=8, mat_idx=1)

        # Barandal perimetral del atrio a ambos lados
        add_box(bm, (side * 13.1, -9.0, ATRIUM_Z + 0.55), (0.45, 11.4, 1.10), mat_idx=0)
        add_box(bm, (side * 13.1, -9.0, ATRIUM_Z + 1.16), (0.62, 11.6, 0.16), mat_idx=1)

    return _finalize_part_object("Basilica_PlinthAndStairs", bm, mats)


def build_main_facade(
    mats: list[bpy.types.Material],
    bm_windows: bmesh.types.BMesh,
) -> bpy.types.Object:
    bm = bmesh.new()
    # 0=PiedraPrincipal, 1=PiedraMolduraClara, 2=MaderaPuertaOscura, 3=PiedraOscuraBase

    y_fac = -12.4  # Plano frontal principal

    # Cuerpo central macizo entre las dos torres (X = -4.5 a +4.5, Y = -12.4 a -6.8)
    add_box(bm, (0.0, -9.6, ATRIUM_Z + 9.4), (9.2, 5.6, 18.8), mat_idx=0)

    # -------------------------------------------------------------------------
    # PORTAL CENTRAL MONUMENTAL (X = 0, Alto ~6.4 m = ~23 studs sobre atrio)
    # -------------------------------------------------------------------------
    # 4 arquivoltas ojivales profundamente escalonadas hacia afuera
    for idx in range(4):
        span = 4.2 + idx * 0.56
        jamb = 3.0 + idx * 0.16
        arch = 2.6 + idx * 0.30
        depth = 0.52
        y_off = y_fac - 0.18 - idx * 0.36
        add_pointed_arch_frame(bm, (0.0, y_off, ATRIUM_Z), span, jamb, arch, 0.34, depth, "-Y", 6, mat_idx=1 if idx % 2 == 0 else 0)

    # Puertas dobles de madera oscura con parteluz gótico y tímpano esculpido en el fondo del portal
    add_box(bm, (0.0, y_fac + 0.05, ATRIUM_Z + 2.4), (4.1, 0.45, 4.8), mat_idx=2)
    add_box(bm, (0.0, y_fac - 0.18, ATRIUM_Z + 2.4), (0.34, 0.42, 4.8), mat_idx=1)  # Parteluz
    add_box(bm, (0.0, y_fac - 0.12, ATRIUM_Z + 4.95), (4.3, 0.48, 0.34), mat_idx=1)  # Dintel tímpano
    # Relieve gótico esculpido en el tímpano sobre el portal central (tríptico de arquillos ciegos)
    for tx_off, th_t in [(-1.05, 1.05), (0.0, 1.55), (1.05, 1.05)]:
        add_pointed_arch_frame(bm, (tx_off, y_fac - 0.20, ATRIUM_Z + 5.12), 0.72, th_t * 0.55, th_t * 0.45, 0.12, 0.24, "-Y", 4, mat_idx=1)

    # Gran Gablete Triangular Agudo (Wimperg) con crestería sobre el portal central
    add_gable_triangle(bm, (0.0, y_fac - 1.38, ATRIUM_Z + 5.6), width=6.6, height=5.8, depth=0.58, facing="-Y", mat_idx=0, trim_mat_idx=1, crocket_count=6)

    # Galería de arquería ciega neogótica bajo el gran rosetón (6 arquillos con columnillas)
    for ai in range(6):
        ax = -3.25 + ai * 1.30
        add_pointed_arch_frame(bm, (ax, y_fac - 0.82, ATRIUM_Z + 9.25), 0.92, 0.85, 0.55, 0.12, 0.26, "-Y", 4, mat_idx=1)

    # Contrafuertes/pilastras con nichos entre portal central y torres (X = ±4.25)
    for side in (-1.0, 1.0):
        bx = side * 4.25
        add_box(bm, (bx, y_fac - 0.55, ATRIUM_Z + 9.6), (1.35, 1.55, 19.2), mat_idx=0, bevel_width=0.04)
        # Dosel/nicho gótico en cuerpo bajo y medio
        add_pointed_arch_frame(bm, (bx, y_fac - 1.32, ATRIUM_Z + 1.8), 0.72, 2.2, 0.85, 0.18, 0.35, "-Y", 4, mat_idx=1)
        add_gable_triangle(bm, (bx, y_fac - 1.42, ATRIUM_Z + 4.9), width=1.15, height=1.35, depth=0.35, facing="-Y", mat_idx=1, trim_mat_idx=1)

    # -------------------------------------------------------------------------
    # GALERÍA Y GRAN ROSETÓN CALADO CENTRAL (Z = 12.2 a 20.4 m)
    # -------------------------------------------------------------------------
    # Cornisa divisoria moldurada sobre el portal
    add_box(bm, (0.0, y_fac - 0.55, ATRIUM_Z + 10.6), (9.8, 1.50, 0.55), mat_idx=1)

    # Arco ojival profundo enmarcando el rosetón central
    add_pointed_arch_frame(bm, (0.0, y_fac - 0.65, ATRIUM_Z + 11.0), 6.8, 3.6, 4.4, 0.58, 1.25, "-Y", 7, mat_idx=1)

    # Rosetón gótico calado de 12 radios (diámetro ~5.6 m = 20 studs)
    rose_z = ATRIUM_Z + 14.8
    add_rose_window_tracery(bm, (0.0, y_fac - 0.42, rose_z), radius=2.75, depth=0.55, spokes=12, facing="-Y", mat_idx=1)

    # Vitral emisivo circular detrás del rosetón central (Azul cobalto + anillo carmesí + centro ámbar)
    add_prism(bm_windows, (0.0, y_fac + 0.04, rose_z), 2.70, 2.70, 0.14, segments=16, rot_deg=(90.0, 0.0, 0.0), mat_idx=2)
    add_prism(bm_windows, (0.0, y_fac - 0.02, rose_z), 1.65, 1.65, 0.14, segments=16, rot_deg=(90.0, 0.0, 0.0), mat_idx=3)
    add_prism(bm_windows, (0.0, y_fac - 0.07, rose_z), 0.72, 0.72, 0.14, segments=12, rot_deg=(90.0, 0.0, 0.0), mat_idx=0)

    # -------------------------------------------------------------------------
    # FRONTÓN TRIANGULAR CENTRAL SUPERIOR (entre las dos torres) CON CRESTERÍA
    # -------------------------------------------------------------------------
    add_gable_triangle(bm, (0.0, y_fac - 0.35, ATRIUM_Z + 18.8), width=9.6, height=6.8, depth=1.15, facing="-Y", mat_idx=0, trim_mat_idx=1, crocket_count=7)
    # Pequeño arco/óculo decorativo dentro del frontón superior
    add_pointed_arch_frame(bm, (0.0, y_fac - 0.92, ATRIUM_Z + 19.6), 1.6, 1.5, 1.4, 0.22, 0.32, "-Y", 5, mat_idx=1)
    add_lancet_tracery(bm, (0.0, y_fac - 0.90, ATRIUM_Z + 19.62), 1.52, 1.45, 1.35, "-Y", mat_idx=1, include_transoms=False)

    # -------------------------------------------------------------------------
    # PORTALES LATERALES (bajo las torres en X = ±7.6) + nichos exteriores
    # -------------------------------------------------------------------------
    for side in (-1.0, 1.0):
        px = side * 7.6
        for idx in range(3):
            span = 3.0 + idx * 0.48
            jamb = 2.6 + idx * 0.14
            arch = 2.1 + idx * 0.25
            y_off = y_fac - 0.25 - idx * 0.34
            add_pointed_arch_frame(bm, (px, y_off, ATRIUM_Z), span, jamb, arch, 0.28, 0.46, "-Y", 5, mat_idx=1 if idx % 2 == 0 else 0)
        add_box(bm, (px, y_fac - 0.36, ATRIUM_Z + 2.0), (2.9, 0.40, 4.0), mat_idx=2)
        add_box(bm, (px, y_fac - 0.54, ATRIUM_Z + 2.0), (0.24, 0.24, 4.0), mat_idx=1)
        add_gable_triangle(bm, (px, y_fac - 1.15, ATRIUM_Z + 4.8), width=4.8, height=4.0, depth=0.48, facing="-Y", mat_idx=0, trim_mat_idx=1)

    return _finalize_part_object("Basilica_MainFacade", bm, mats)


def build_front_tower(
    name: str,
    side: float,
    mats: list[bpy.types.Material],
    bm_windows: bmesh.types.BMesh,
) -> bpy.types.Object:
    """
    Construye una de las dos torres gemelas neogóticas (X = ±7.6 m, Y = -9.6 m, altura ~38 m + cruz).
    4 cuerpos escalonados, 4 contrafuertes esquineros con pináculos aguja, bíforas, reloj y aguja octogonal.
    """
    bm = bmesh.new()
    # 0=PiedraPrincipal, 1=PiedraMolduraClara, 2=PizarraTecho, 3=PiedraOscuraBase

    tx = side * 7.6
    ty = -9.6
    out_face = "-X" if side < 0 else "+X"

    # --- CUERPO 1 (Base maciza Z = ATRIUM_Z a +10.2 m) ---
    add_box(bm, (tx, ty, ATRIUM_Z + 5.1), (6.4, 6.2, 10.2), mat_idx=0)
    # Zócalo oscuro reforzado
    add_box(bm, (tx, ty, ATRIUM_Z + 1.0), (6.8, 6.6, 2.0), mat_idx=3)
    # Arco lateral en la base externa de la torre (visible en Imagen 1)
    add_pointed_arch_frame(bm, (tx + side * 3.25, ty, ATRIUM_Z), 3.1, 2.8, 2.4, 0.34, 0.55, out_face, 5, mat_idx=1)
    add_gable_triangle(bm, (tx + side * 3.45, ty, ATRIUM_Z + 5.2), width=4.2, height=3.2, depth=0.45, facing=out_face, mat_idx=0, trim_mat_idx=1)
    # Cornisa cuerpo 1
    add_box(bm, (tx, ty, ATRIUM_Z + 10.35), (7.1, 6.9, 0.55), mat_idx=1)

    # --- CUERPO 2 (Galería de Bíforas Góticas Z = +10.6 a +18.8 m) ---
    z2 = ATRIUM_Z + 10.6
    add_box(bm, (tx, ty, z2 + 4.1), (5.8, 5.6, 8.2), mat_idx=0)
    # Bíforas (ventanales ojivales gemelos con tracería calada) en cara frontal (-Y) y cara exterior
    for face_dir in ("-Y", out_face):
        for pair_off in (-1.15, 1.15):
            if face_dir == "-Y":
                wpos = (tx + pair_off, ty - 2.95, z2 + 1.1)
                gpos = (tx + pair_off, ty - 2.80, z2 + 1.15)
                tpos = (tx + pair_off, ty - 2.94, z2 + 1.12)
            else:
                wpos = (tx + side * 3.05, ty + pair_off, z2 + 1.1)
                gpos = (tx + side * 2.90, ty + pair_off, z2 + 1.15)
                tpos = (tx + side * 3.04, ty + pair_off, z2 + 1.12)
            add_pointed_arch_frame(bm, wpos, 1.35, 3.3, 1.65, 0.24, 0.52, face_dir, 5, mat_idx=1)
            add_lancet_tracery(bm, tpos, 1.30, 3.25, 1.60, face_dir, mat_idx=1, include_transoms=True)
            add_pointed_window_pane(bm_windows, gpos, 1.25, 3.2, 1.55, 0.14, face_dir, 4, mat_idx=0)
        # Gran arco englobador + gablete sobre las bíforas
        if face_dir == "-Y":
            add_pointed_arch_frame(bm, (tx, ty - 3.15, z2 + 0.6), 4.1, 4.2, 2.5, 0.28, 0.42, "-Y", 5, mat_idx=1)
        else:
            add_pointed_arch_frame(bm, (tx + side * 3.25, ty, z2 + 0.6), 4.1, 4.2, 2.5, 0.28, 0.42, out_face, 5, mat_idx=1)

    # Balcón/Cornisa sobresaliente del Cuerpo 2 (muy característico en Imagen 1)
    add_box(bm, (tx, ty, z2 + 8.35), (6.7, 6.5, 0.62), mat_idx=1)

    # --- CUERPO 3 (Campanario y Relojes Luminosos Z = +19.2 a +27.4 m) ---
    z3 = ATRIUM_Z + 19.2
    add_box(bm, (tx, ty, z3 + 4.1), (5.2, 5.0, 8.2), mat_idx=0)

    for face_dir in ("-Y", out_face, "+Y"):
        if face_dir == "-Y":
            c_pos = (tx, ty - 2.65, z3 + 5.1)
            l_base = (tx, ty - 2.68, z3 + 0.8)
            g_base = (tx, ty - 2.75, z3 + 6.9)
        elif face_dir == "+Y":
            c_pos = (tx, ty + 2.65, z3 + 5.1)
            l_base = (tx, ty + 2.68, z3 + 0.8)
            g_base = (tx, ty + 2.75, z3 + 6.9)
        else:
            c_pos = (tx + side * 2.75, ty, z3 + 5.1)
            l_base = (tx + side * 2.78, ty, z3 + 0.8)
            g_base = (tx + side * 2.85, ty, z3 + 6.9)

        # Ventanales lanceolados gemelos debajo del reloj (exacto a Imagen 2)
        for pair_off in (-0.85, 0.85):
            if face_dir in ("-Y", "+Y"):
                lp = (tx + pair_off, l_base[1], l_base[2])
                gp = (tx + pair_off, l_base[1] + (0.16 if face_dir == "-Y" else -0.16), l_base[2] + 0.05)
            else:
                lp = (l_base[0], ty + pair_off, l_base[2])
                gp = (l_base[0] - side * 0.16, ty + pair_off, l_base[2] + 0.05)
            add_pointed_arch_frame(bm, lp, 1.05, 1.9, 1.15, 0.18, 0.42, face_dir, 4, mat_idx=1)
            add_pointed_window_pane(bm_windows, gp, 0.96, 1.8, 1.05, 0.14, face_dir, 4, mat_idx=0)

        # Marco circular del reloj + esfera luminosa (mat_idx=1 en bm_windows = reloj crema brillante)
        rot_clk = (90.0, 0.0, 0.0) if face_dir in ("-Y", "+Y") else (0.0, 90.0, 0.0)
        add_prism(bm, c_pos, 1.48, 1.48, 0.30, segments=14, rot_deg=rot_clk, mat_idx=1)
        if face_dir in ("-Y", out_face):
            clk_shift = Vector((0.0, -0.32, 0.0)) if face_dir == "-Y" else Vector((side * 0.22, 0.0, 0.0))
            add_prism(
                bm_windows,
                (c_pos[0] + clk_shift.x, c_pos[1] + clk_shift.y, c_pos[2]),
                1.20,
                1.20,
                0.18,
                segments=14,
                rot_deg=rot_clk,
                mat_idx=1,
            )
            # Manecillas oscuras del reloj (10:10) delante de la esfera luminosa
            hc = Vector(c_pos) + (Vector((0.0, -0.54, 0.0)) if face_dir == "-Y" else Vector((side * 0.36, 0.0, 0.0)))
            if face_dir == "-Y":
                add_box(bm, (hc.x + 0.28, hc.y, hc.z + 0.28), (0.85, 0.08, 0.10), (0.0, -45.0, 0.0), mat_idx=3)
                add_box(bm, (hc.x - 0.22, hc.y, hc.z + 0.18), (0.62, 0.08, 0.12), (0.0, 35.0, 0.0), mat_idx=3)
            else:
                add_box(bm, (hc.x, hc.y + 0.28, hc.z + 0.28), (0.08, 0.85, 0.10), (45.0, 0.0, 0.0), mat_idx=3)
                add_box(bm, (hc.x, hc.y - 0.22, hc.z + 0.18), (0.08, 0.62, 0.12), (-35.0, 0.0, 0.0), mat_idx=3)

        # Gablete triangular agudo coronando cada cara del campanario
        add_gable_triangle(bm, g_base, width=4.6, height=4.2, depth=0.44, facing=face_dir, mat_idx=0, trim_mat_idx=1)

    # Cornisa superior de arranque de la aguja
    add_box(bm, (tx, ty, z3 + 8.3), (5.8, 5.6, 0.50), mat_idx=1)

    # --- 4 CONTRAFUERTES ESQUINEROS ESCALONADOS + 4 TORRECILLAS/PINÁCULOS ---
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # Tramo bajo
            add_box(bm, (tx + sx * 3.25, ty + sy * 3.15, ATRIUM_Z + 5.2), (1.15, 1.15, 10.4), mat_idx=1)
            # Tramo medio (retranqueado)
            add_box(bm, (tx + sx * 2.95, ty + sy * 2.85, z2 + 4.2), (0.95, 0.95, 8.4), mat_idx=1)
            # Tramo superior
            add_box(bm, (tx + sx * 2.68, ty + sy * 2.58, z3 + 4.2), (0.82, 0.82, 8.4), mat_idx=1)
            # Pináculo aguja esquinero (rodea la aguja principal, clave en la silueta!)
            add_pinnacle(bm, (tx + sx * 2.65, ty + sy * 2.55, z3 + 8.4), width=0.88, shaft_h=2.2, spire_h=4.6, mat_stone=0, mat_cap=1)

    # --- CUERPO 4: AGUJA NEOGÓTICA OCTOGONAL AFILADA CON CRESTERÍA (Z = +27.6 a +37.5 m) ---
    z4 = ATRIUM_Z + 27.6
    # Tambor octogonal calado base de la aguja
    add_prism(bm, (tx, ty, z4), 2.35, 2.05, 2.2, segments=8, angle_offset=math.pi / 8.0, mat_idx=0)
    # Gran aguja piramidal octogonal afilada en pizarra/cobre oxidado azul-verdoso (#31464B)
    add_prism(bm, (tx, ty, z4 + 2.2), 2.08, 0.16, 7.7, segments=8, angle_offset=math.pi / 8.0, mat_idx=2)
    # 8 nervios con crestería (crockets) exactamente pegados a las aristas de la aguja
    for i in range(8):
        ang = (2.0 * math.pi * i / 8.0) + math.pi / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        for ci in range(6):
            t_c = (ci + 0.5) / 6.0
            r_c = 2.08 * (1.0 - t_c) + 0.16 * t_c + 0.06
            z_c = z4 + 2.2 + 7.7 * t_c
            s_c = 0.24 * (1.0 - 0.55 * t_c)
            add_box(bm, (tx + r_c * ca, ty + r_c * sa, z_c), (s_c, s_c, s_c * 1.4), (0.0, 0.0, math.degrees(ang)), mat_idx=0)

    return _finalize_part_object(name, bm, mats)


def build_nave_and_buttresses(
    mats: list[bpy.types.Material],
    bm_windows: bmesh.types.BMesh,
) -> bpy.types.Object:
    """
    Construye la nave central, capillas laterales con gabletes, contrafuertes, arbotantes,
    transepto con rosetones laterales, techo oscuro a dos aguas con buhardillas y ábside poligonal.
    """
    bm = bmesh.new()
    # 0=PiedraPrincipal, 1=PiedraMolduraClara, 2=TechoPizarraOscura, 3=PiedraOscuraBase

    # 1. NAVE CENTRAL ALTA (Y = -6.8 a +17.4 -> largo 24.2 m, ancho 10.0 m, alto 15.6 m)
    nave_h = 15.6
    add_box(bm, (0.0, 5.3, ATRIUM_Z + nave_h * 0.5), (10.0, 24.2, nave_h), mat_idx=0)

    # Techo a dos aguas pronunciado de pizarra metálica oscura (Z = ATRIUM_Z + 15.6 a +20.6)
    roof_z = ATRIUM_Z + nave_h
    roof_h = 5.0
    slope_w = math.hypot(5.4, roof_h)
    slope_ang = math.degrees(math.atan2(roof_h, 5.4))
    for side in (-1.0, 1.0):
        add_box(
            bm,
            (side * 2.7, 5.3, roof_z + roof_h * 0.5),
            (slope_w, 24.4, 0.36),
            (0.0, side * slope_ang, 0.0),
            mat_idx=2,
        )
        # 5 buhardillas triangulares (dormers) a lo largo de la falda del techo (exacto a Imagen 2)
        for bi in range(5):
            by = -4.2 + bi * 3.4
            add_gable_triangle(bm, (side * 3.2, by, roof_z + 1.55), width=1.25, height=1.35, depth=1.05, facing="-X" if side < 0 else "+X", mat_idx=2, trim_mat_idx=1, add_coping=False)
            add_box(bm_windows, (side * 3.72, by, roof_z + 2.05), (0.12, 0.52, 0.68), mat_idx=0)

    # 2. NAVES LATERALES / 5 CAPILLAS CON GABLETES + CONTRAFUERTES + ARBOTANTES (Y = -6.2 a +10.8)
    aisle_h = 8.4
    for side in (-1.0, 1.0):
        face_dir = "-X" if side < 0 else "+X"
        # Muro continuo de naves laterales (X = ±5.0 a ±9.6)
        add_box(bm, (side * 7.3, 2.3, ATRIUM_Z + aisle_h * 0.5), (4.6, 17.0, aisle_h), mat_idx=0)
        add_box(bm, (side * 7.3, 2.3, ATRIUM_Z + 0.85), (4.85, 17.2, 1.7), mat_idx=3)
        # Tejadillo inclinado de nave lateral
        add_box(bm, (side * 7.3, 2.3, ATRIUM_Z + aisle_h + 0.55), (4.9, 17.0, 0.30), (0.0, side * 16.0, 0.0), mat_idx=2)

        # 5 Tramos de capillas: ventanal ojival bajo con tracería + gablete con crestería + claristorio + óculo
        for bi in range(5):
            by = -4.5 + bi * 3.4
            # Ventanal ojival de capilla baja + parteluz y travesaños
            add_pointed_arch_frame(bm, (side * 9.65, by, ATRIUM_Z + 1.7), 1.95, 3.4, 2.05, 0.26, 0.48, face_dir, 5, mat_idx=1)
            add_lancet_tracery(bm, (side * 9.64, by, ATRIUM_Z + 1.72), 1.88, 3.32, 1.98, face_dir, mat_idx=1, include_transoms=True)
            add_pointed_window_pane(bm_windows, (side * 9.52, by, ATRIUM_Z + 1.75), 1.85, 3.3, 1.95, 0.14, face_dir, 4, mat_idx=0)
            # Gablete triangular agudo con crestería sobre cada capilla (ritmo icónico de Imagen 2!)
            add_gable_triangle(bm, (side * 9.75, by, ATRIUM_Z + 7.2), width=3.15, height=2.95, depth=0.40, facing=face_dir, mat_idx=0, trim_mat_idx=1, crocket_count=3)

            # Ventanal de claristorio (segundo nivel en X = ±5.05) + óculo luminoso superior (Imagen 2)
            add_pointed_arch_frame(bm, (side * 5.05, by, ATRIUM_Z + 9.4), 1.65, 2.4, 1.45, 0.22, 0.40, face_dir, 4, mat_idx=1)
            add_pointed_window_pane(bm_windows, (side * 4.96, by, ATRIUM_Z + 9.45), 1.55, 2.3, 1.35, 0.14, face_dir, 4, mat_idx=0)
            # Pequeño rosetón/trébol luminoso sobre cada ventanal del claristorio
            add_prism(bm, (side * 5.12, by, ATRIUM_Z + 14.15), 0.78, 0.78, 0.28, segments=8, rot_deg=(0.0, 90.0, 0.0), mat_idx=1)
            add_prism(bm_windows, (side * 5.20, by, ATRIUM_Z + 14.15), 0.56, 0.56, 0.16, segments=8, rot_deg=(0.0, 90.0, 0.0), mat_idx=0)

        # 6 Contrafuertes exteriores + Arbotantes (arcos rampantes hacia el claristorio)
        for fi in range(6):
            fy = -6.2 + fi * 3.4
            # Pilastra de contrafuerte escalonada
            add_box(bm, (side * 10.1, fy, ATRIUM_Z + 5.2), (1.35, 0.85, 10.4), mat_idx=1)
            add_box(bm, (side * 10.6, fy, ATRIUM_Z + 2.6), (0.75, 0.95, 5.2), mat_idx=3)
            # Pináculo rematando el contrafuerte
            add_pinnacle(bm, (side * 10.1, fy, ATRIUM_Z + 10.4), width=0.85, shaft_h=1.4, spire_h=2.5, mat_stone=0, mat_cap=1)
            # Arbotante (flying buttress) inclinado conectando contrafuerte X=±9.8 con claristorio X=±5.0
            add_box(bm, (side * 7.4, fy, ATRIUM_Z + 11.4), (5.2, 0.45, 0.72), (0.0, side * 24.0, 0.0), mat_idx=1)
            add_box(bm, (side * 7.4, fy, ATRIUM_Z + 13.0), (5.0, 0.36, 0.55), (0.0, side * 20.0, 0.0), mat_idx=1)

    # 3. TRANSEPTO SALIENTE (Y = +10.8 a +16.8, ancho total 25.2 m = 90 studs)
    tr_y = 13.8
    add_box(bm, (0.0, tr_y, ATRIUM_Z + nave_h * 0.5), (24.6, 6.2, nave_h), mat_idx=0)
    # Techo a dos aguas del transepto
    for sy in (-1.0, 1.0):
        add_box(
            bm,
            (0.0, tr_y + sy * 1.65, roof_z + roof_h * 0.44),
            (24.8, math.hypot(3.3, roof_h * 0.88), 0.34),
            (-sy * math.degrees(math.atan2(roof_h * 0.88, 3.3)), 0.0, 0.0),
            mat_idx=2,
        )

    for side in (-1.0, 1.0):
        face_dir = "-X" if side < 0 else "+X"
        fx = side * 12.4
        # Portal lateral del transepto + gablete
        add_pointed_arch_frame(bm, (fx + side * 0.25, tr_y, ATRIUM_Z), 3.6, 2.8, 2.5, 0.34, 0.65, face_dir, 5, mat_idx=1)
        add_gable_triangle(bm, (fx + side * 0.35, tr_y, ATRIUM_Z + 5.2), width=5.2, height=3.6, depth=0.45, facing=face_dir, mat_idx=0, trim_mat_idx=1)
        # Gran Rosetón Lateral del Transepto (exacto a Imagen 2!) con vitral azul cobalto + carmesí
        add_rose_window_tracery(bm, (fx + side * 0.22, tr_y, ATRIUM_Z + 11.4), radius=2.35, depth=0.50, spokes=12, facing=face_dir, mat_idx=1)
        add_prism(bm_windows, (fx - side * 0.05, tr_y, ATRIUM_Z + 11.4), 2.30, 2.30, 0.16, segments=14, rot_deg=(0.0, 90.0, 0.0), mat_idx=2)
        add_prism(bm_windows, (fx + side * 0.02, tr_y, ATRIUM_Z + 11.4), 1.25, 1.25, 0.14, segments=14, rot_deg=(0.0, 90.0, 0.0), mat_idx=3)
        # Frontón triangular del transepto + torrecillas esquineras
        add_gable_triangle(bm, (fx + side * 0.15, tr_y, ATRIUM_Z + nave_h), width=6.6, height=5.4, depth=0.65, facing=face_dir, mat_idx=0, trim_mat_idx=1)
        for sy in (-1.0, 1.0):
            add_pinnacle(bm, (fx, tr_y + sy * 3.15, ATRIUM_Z + nave_h), width=1.05, shaft_h=2.0, spire_h=3.8, mat_stone=0, mat_cap=1)

    # 4. ÁBSIDE POLIGONAL TRASERO (Y = +16.9 a +22.4)
    add_prism(bm, (0.0, 18.2, ATRIUM_Z), 5.2, 5.2, nave_h, segments=6, angle_offset=math.pi / 6.0, mat_idx=0)
    add_prism(bm, (0.0, 18.2, ATRIUM_Z + nave_h), 5.45, 0.35, roof_h, segments=6, angle_offset=math.pi / 6.0, mat_idx=2)
    # 3 ventanales altos en el ábside
    for ang_deg in (-55.0, 0.0, 55.0):
        ar = math.radians(ang_deg)
        ax = 4.95 * math.sin(ar)
        ay = 18.2 + 4.95 * math.cos(ar)
        add_box(bm_windows, (ax, ay, ATRIUM_Z + 8.4), (1.3, 0.18, 5.8), (0.0, 0.0, -ang_deg), mat_idx=0)

    return _finalize_part_object("Basilica_NaveAndButtresses", bm, mats)


def build_central_tower(
    mats: list[bpy.types.Material],
    bm_windows: bmesh.types.BMesh,
) -> bpy.types.Object:
    """
    Construye la icónica Torre/Aguja Central sobre el crucero (Flèche / Torre del Cóndor)
    en X = 0, Y = +13.8 m, desde Z = 20.8 m hasta Z = 34.4 m.
    """
    bm = bmesh.new()
    # 0=PiedraPrincipal, 1=PiedraMolduraClara, 2=TechoPizarraOscura, 3=BronceEnvejecido

    cy = 13.8
    z0 = ATRIUM_Z + 19.2  # 20.88 m (arranca sobre el crucero del techo)

    # Base cuadrada/octogonal de transición sobre el crucero
    add_prism(bm, (0.0, cy, z0), 2.55, 2.35, 1.8, segments=8, angle_offset=math.pi / 8.0, mat_idx=0)
    add_prism(bm, (0.0, cy, z0 + 1.8), 2.55, 2.55, 0.35, segments=8, angle_offset=math.pi / 8.0, mat_idx=1)

    # Linterna octogonal calada (8 pilares esbeltos + vitral cálido interior, exacto a Imagen 2!)
    z_lan = z0 + 2.15
    lan_h = 3.8
    for i in range(8):
        ang = (2.0 * math.pi * i / 8.0) + math.pi / 8.0
        px = 1.95 * math.cos(ang)
        py = cy + 1.95 * math.sin(ang)
        add_box(bm, (px, py, z_lan + lan_h * 0.5), (0.42, 0.42, lan_h), (0.0, 0.0, math.degrees(ang)), mat_idx=1)

    # Núcleo luminoso cálido de la linterna del crucero (brilla como en Imagen 2 al atardecer)
    add_prism(bm_windows, (0.0, cy, z_lan + 0.15), 1.68, 1.68, lan_h - 0.30, segments=8, angle_offset=math.pi / 8.0, mat_idx=0)

    # Cornisa + 4 mini-pináculos esquineros alrededor de la aguja central
    add_prism(bm, (0.0, cy, z_lan + lan_h), 2.35, 2.35, 0.42, segments=8, angle_offset=math.pi / 8.0, mat_idx=1)
    for ang_deg in (45.0, 135.0, 225.0, 315.0):
        ar = math.radians(ang_deg)
        add_pinnacle(bm, (2.15 * math.cos(ar), cy + 2.15 * math.sin(ar), z_lan + lan_h + 0.42), 0.48, 0.9, 2.2, mat_stone=1, mat_cap=1)

    # Aguja central altísima de metal/pizarra oxidada oscura con crestería gótica en las 8 aristas
    z_sp = z_lan + lan_h + 0.42
    add_prism(bm, (0.0, cy, z_sp), 1.82, 0.09, 6.8, segments=8, angle_offset=math.pi / 8.0, mat_idx=2)
    for i in range(8):
        ang = (2.0 * math.pi * i / 8.0) + math.pi / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        for ci in range(5):
            tc = (ci + 0.5) / 5.0
            rc = 1.82 * (1.0 - tc) + 0.09 * tc + 0.05
            zc = z_sp + 6.8 * tc
            sc = 0.20 * (1.0 - 0.55 * tc)
            add_box(bm, (rc * ca, cy + rc * sa, zc), (sc, sc, sc * 1.4), (0.0, 0.0, math.degrees(ang)), mat_idx=1)
    add_prism(bm, (0.0, cy, z_sp + 6.8), 0.22, 0.08, 0.55, segments=8, mat_idx=3)

    return _finalize_part_object("Basilica_CentralTower", bm, mats)


def build_gargoyles_and_details(mats: list[bpy.types.Material]) -> bpy.types.Object:
    """
    Cruces neogóticas monumentales, crestería metálica de cumbrera, pináculos de remate
    y gárgolas andinas estilizadas proyectándose desde cornisas y torres.
    """
    bm = bmesh.new()
    # 0=BronceEnvejecido, 1=PiedraOscuraGargolas

    # 1. Cruces neogóticas en las 2 torres gemelas (Z = 37.5 a 39.2 m -> 140.0 studs exactos!)
    for side in (-1.0, 1.0):
        add_gothic_cross(bm, (side * 7.6, -9.6, ATRIUM_Z + 37.5 - ATRIUM_Z + 1.68), height=1.70, mat_idx=0)

    # Cruz del frontón central frontal
    add_gothic_cross(bm, (0.0, -12.75, ATRIUM_Z + 25.6), height=1.85, mat_idx=0)
    # Cruz sobre el gablete del portal central
    add_gothic_cross(bm, (0.0, -13.78, ATRIUM_Z + 11.4), height=1.15, mat_idx=0)
    # Cruz de la Torre Central (Crucero)
    add_gothic_cross(bm, (0.0, 13.8, ATRIUM_Z + 32.85), height=1.55, mat_idx=0)
    # Cruces en los frontones del transepto
    for side in (-1.0, 1.0):
        add_gothic_cross(bm, (side * 12.55, 13.8, ATRIUM_Z + 21.0), height=1.35, mat_idx=0)

    # 2. Crestería metálica neogótica a lo largo de la cumbrera del techo de la nave
    ridge_z = ATRIUM_Z + 15.6 + 5.0 + 0.12
    add_box(bm, (0.0, 5.3, ridge_z + 0.16), (0.16, 24.0, 0.32), mat_idx=0)
    for i in range(13):
        ry = -6.0 + i * 1.9
        add_prism(bm, (0.0, ry, ridge_z + 0.32), 0.14, 0.02, 0.65, segments=4, mat_idx=0)

    # 3. Gárgolas andinas estilizadas (cóndores/pumas alados) en cornisas de torres y contrafuertes
    # En las esquinas de las torres gemelas (cornisa Cuerpo 2, Z = ATRIUM_Z + 18.9)
    z_g_tower = ATRIUM_Z + 18.9
    for side in (-1.0, 1.0):
        tx = side * 7.6
        ty = -9.6
        add_stylized_gargoyle(bm, (tx + side * 3.1, ty - 2.9, z_g_tower), facing_angle_deg=side * 45.0, scale=1.15, mat_idx=1)
        add_stylized_gargoyle(bm, (tx + side * 3.1, ty + 2.9, z_g_tower), facing_angle_deg=side * 135.0, scale=1.15, mat_idx=1)

    # En los contrafuertes laterales de la nave (3 por lado, Z = ATRIUM_Z + 10.2)
    z_g_nave = ATRIUM_Z + 10.2
    for side in (-1.0, 1.0):
        ang = -90.0 if side < 0 else 90.0
        for fy in (-2.8, 4.0, 10.8):
            add_stylized_gargoyle(bm, (side * 10.6, fy, z_g_nave), facing_angle_deg=ang, scale=0.95, mat_idx=1)

    return _finalize_part_object("Basilica_GargoylesAndDetails", bm, mats)


def _finalize_part_object(
    name: str,
    bm: bmesh.types.BMesh,
    materials: Sequence[bpy.types.Material],
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    ru.link_object(obj)
    for m in materials:
        obj.data.materials.append(m)
    ru.set_smooth_shading(obj, False)
    return obj


# =============================================================================
# RENDERIZADO DE 3 VISTAS DE CONTROL DE CALIDAD (FRONT, 3/4, DETAIL)
# =============================================================================

def render_basilica_previews(target_objs: Sequence[bpy.types.Object]) -> dict[str, Path]:
    ru.ensure_output_dirs()
    scene = bpy.context.scene
    avail_engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail_engines else avail_engines[0]
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 960
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = 0.35

    # Mundo crepuscular andino (contraste dramático de fantasía oscura para leer filigrana y vitrales)
    world = bpy.data.worlds.new("BasilicaTwilightWorld")
    scene.world = world
    if not getattr(world, "use_nodes", True):
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.065, 0.08, 0.125, 1.0)
        bg.inputs["Strength"].default_value = 0.65

    temp_objs: list[bpy.types.Object] = []

    # Suelo de piedra oscuro bajo el atrio
    bm_g = bmesh.new()
    bmesh.ops.create_circle(bm_g, cap_ends=True, radius=95.0, segments=48)
    mat_g = ru.create_pbr_material("PreviewGround", (0.075, 0.078, 0.085, 1.0), roughness=0.85)
    g_obj = ru.create_mesh_object("PreviewGround", bm_g, mat_g)
    g_obj.location = (0.0, 2.0, -0.02)
    temp_objs.append(g_obj)

    def aim(obj: bpy.types.Object, target: Vector) -> None:
        obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()

    # Luz solar de atardecer andino (Sun) + relleno azulado frío + rim trasera
    sun_d = bpy.data.lights.new("AndeanSun", type="SUN")
    sun_d.energy = 3.2
    sun_d.color = (1.0, 0.88, 0.74)
    sun_d.angle = math.radians(2.5)
    sun_o = bpy.data.objects.new("AndeanSun", sun_d)
    sun_o.location = (-35.0, -45.0, 42.0)
    ru.link_object(sun_o)
    aim(sun_o, Vector((0.0, 2.0, 14.0)))
    temp_objs.append(sun_o)

    fill_d = bpy.data.lights.new("SkyFill", type="AREA")
    fill_d.energy = 120000.0
    fill_d.color = (0.68, 0.80, 1.0)
    fill_d.size = 40.0
    fill_o = bpy.data.objects.new("SkyFill", fill_d)
    fill_o.location = (45.0, -35.0, 28.0)
    ru.link_object(fill_o)
    aim(fill_o, Vector((0.0, 2.0, 16.0)))
    temp_objs.append(fill_o)

    rim_d = bpy.data.lights.new("BackRim", type="AREA")
    rim_d.energy = 90000.0
    rim_d.color = (0.90, 0.86, 1.0)
    rim_d.size = 35.0
    rim_o = bpy.data.objects.new("BackRim", rim_d)
    rim_o.location = (-20.0, 48.0, 36.0)
    ru.link_object(rim_o)
    aim(rim_o, Vector((0.0, 2.0, 18.0)))
    temp_objs.append(rim_o)

    cam_d = bpy.data.cameras.new("BasilicaCam")
    cam_o = bpy.data.objects.new("BasilicaCam", cam_d)
    ru.link_object(cam_o)
    scene.camera = cam_o
    temp_objs.append(cam_o)

    # 1. Vista Frontal Completa v2 (incluye silueta humana roja temporal de 1.54 m al pie de la escalinata)
    min_all, max_all = ru.compute_world_bounds(target_objs)
    bm_human = bmesh.new()
    # Silueta humana de 1.54 m (5.5 studs) al pie de la escalinata frontal para referencia de escala
    add_box(bm_human, (0.0, min_all.y - 2.2, 0.72), (0.44, 0.24, 1.16), mat_idx=0)
    add_prism(bm_human, (0.0, min_all.y - 2.2, 1.30), 0.12, 0.11, 0.24, segments=10, mat_idx=0)
    mat_human = ru.create_pbr_material("HumanScaleRefRed", "#FF1E1E", roughness=0.3, emission_color="#FF2222", emission_strength=2.5, use_packed_texture=False)
    human_obj = ru.create_mesh_object("Temp_HumanScale_154cm", bm_human, mat_human)
    temp_objs.append(human_obj)

    paths = {
        "front_v2": ru.PREVIEWS_DIR / "01_basilica_front_v2.png",
        "3q": ru.PREVIEWS_DIR / "01_basilica_3q.png",
        "detail": ru.PREVIEWS_DIR / "01_basilica_detail.png",
    }

    cam_d.lens = 35.0
    cam_o.location = Vector((0.0, min_all.y - 98.0, 31.0))
    aim(cam_o, Vector((0.0, -8.0, 31.0)))
    scene.render.filepath = str(paths["front_v2"])
    bpy.ops.render.render(write_still=True)

    # 2. Vista Isométrica 3/4 (fachada + nave + contrafuertes + torres 65m + crucero 58m)
    cam_d.lens = 34.0
    cam_o.location = Vector((-78.0, min_all.y - 62.0, 36.0))
    aim(cam_o, Vector((0.0, 6.0, 28.0)))
    scene.render.filepath = str(paths["3q"])
    bpy.ops.render.render(write_still=True)

    # 3. Acercamiento Detalle (portales ojivales 9m, rosetón azul/carmesí/ámbar y silueta humana 1.54m)
    cam_d.lens = 40.0
    cam_o.location = Vector((-14.0, min_all.y - 34.0, 10.5))
    aim(cam_o, Vector((0.0, min_all.y + 8.0, 13.0)))
    scene.render.filepath = str(paths["detail"])
    bpy.ops.render.render(write_still=True)

    for o in temp_objs:
        bpy.data.objects.remove(o, do_unlink=True)

    return paths


# =============================================================================
# ENSAMBLAJE PRINCIPAL, ESCALA MONUMENTAL 65m Y EXPORTACIÓN MULTI-OBJETO
# =============================================================================

def build_01_basilica() -> None:
    ru.clear_scene()

    # Paleta PBR con texturas PNG 256x256 empacadas (Regla Antiblanco Roblox)
    mat_stone_dark = ru.create_pbr_material("BasaltoVolcanicoBase", "#444246", metallic=0.0, roughness=0.90, grain=0.055)
    mat_stone_main = ru.create_pbr_material("PiedraAndinaLabrada", "#8A8276", metallic=0.0, roughness=0.84, grain=0.055)
    mat_stone_trim = ru.create_pbr_material("PiedraMolduraMarfil", "#B3A896", metallic=0.0, roughness=0.76, grain=0.045)
    mat_atrium_floor = ru.create_pbr_material("PavimentoAtrioAndino", "#575356", metallic=0.0, roughness=0.84, grain=0.05)
    mat_roof_slate = ru.create_pbr_material("TechoCobrePizarra", "#31464B", metallic=0.35, roughness=0.52, grain=0.045)
    mat_door_wood = ru.create_pbr_material("MaderaCaobaPorton", "#4A2E20", metallic=0.0, roughness=0.76, grain=0.05)
    mat_bronze = ru.create_pbr_material("BronceEnvejecido", "#9B7D48", metallic=0.85, roughness=0.35, grain=0.035)
    mat_gargoyle = ru.create_pbr_material("PiedraGargolaOscura", "#4E4B4F", metallic=0.05, roughness=0.80, grain=0.05)

    # 3 colores de vitrales góticos + reloj luminoso
    mat_glass_amber = ru.create_pbr_material(
        "VitralGoticoAmbar", "#D4933E", metallic=0.05, roughness=0.18,
        emission_color="#D4933E", emission_strength=1.8, grain=0.03,
    )
    mat_clock_glow = ru.create_pbr_material(
        "RelojBasilicaLuminoso", "#EDE3CC", metallic=0.0, roughness=0.22,
        emission_color="#FFE8B8", emission_strength=2.2, grain=0.02,
    )
    mat_glass_cobalt = ru.create_pbr_material(
        "VitralAzulCobalto", "#2C4E86", metallic=0.05, roughness=0.18,
        emission_color="#2C4E86", emission_strength=1.6, grain=0.03,
    )
    mat_glass_crimson = ru.create_pbr_material(
        "VitralCarmesi", "#8A2B32", metallic=0.05, roughness=0.18,
        emission_color="#A8323B", emission_strength=1.7, grain=0.03,
    )

    bm_windows = bmesh.new()

    obj_plinth = build_plinth_and_stairs([mat_stone_dark, mat_stone_trim, mat_atrium_floor])
    obj_facade = build_main_facade([mat_stone_main, mat_stone_trim, mat_door_wood, mat_stone_dark], bm_windows)
    obj_tower_l = build_front_tower("Basilica_Tower_Left", -1.0, [mat_stone_main, mat_stone_trim, mat_roof_slate, mat_stone_dark], bm_windows)
    obj_tower_r = build_front_tower("Basilica_Tower_Right", 1.0, [mat_stone_main, mat_stone_trim, mat_roof_slate, mat_stone_dark], bm_windows)
    obj_nave = build_nave_and_buttresses([mat_stone_main, mat_stone_trim, mat_roof_slate, mat_stone_dark], bm_windows)
    obj_central = build_central_tower([mat_stone_main, mat_stone_trim, mat_roof_slate, mat_bronze], bm_windows)
    obj_windows = _finalize_part_object(
        "Basilica_WindowsEmissive",
        bm_windows,
        [mat_glass_amber, mat_clock_glow, mat_glass_cobalt, mat_glass_crimson],
    )
    obj_details = build_gargoyles_and_details([mat_bronze, mat_gargoyle])

    all_objs = [
        obj_plinth,
        obj_facade,
        obj_tower_l,
        obj_tower_r,
        obj_nave,
        obj_central,
        obj_windows,
        obj_details,
    ]

    # ESCALA MONUMENTAL SOLICITADA:
    # Ancho ~38 m (~135 studs), Profundidad ~64 m (~228 studs), Torres Gemelas ~65 m (~232 studs),
    # Torre Central del Crucero ~58 m (~207 studs), Portal central ~9 m (~32 studs).
    sx, sy, sz = 1.22, 1.52, 1.584
    bpy.ops.object.select_all(action="DESELECT")
    for obj in all_objs:
        obj.select_set(True)
        obj.scale = (sx, sy, sz)
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = all_objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Ajustar altura de la torre central del crucero para que alcance ~58 m (~207 studs)
    _, c_max = ru.compute_world_bounds([obj_central])
    if c_max.z < 57.5:
        dz_central = 58.0 - c_max.z
        obj_central.location.z += dz_central
        bpy.ops.object.select_all(action="DESELECT")
        obj_central.select_set(True)
        bpy.context.view_layer.objects.active = obj_central
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Origen exacto en la base del atrio (Z = 0) y UVs/normales limpias
    bpy.ops.object.select_all(action="DESELECT")
    for obj in all_objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = all_objs[0]
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")

    per_mesh_stats = {}
    total_tris = 0
    all_under_limit = True
    for obj in all_objs:
        ru.ensure_box_uvs(obj, uv_scale=0.18)
        ru.recalculate_normals_outside(obj)
        t_count = ru.count_triangles([obj])
        per_mesh_stats[obj.name] = t_count
        total_tris += t_count
        if t_count >= 9500:
            all_under_limit = False

    min_v, max_v = ru.compute_world_bounds(all_objs)
    size_m = max_v - min_v
    size_studs = size_m * ru.M_TO_STUD

    # Exportar SOLO las 8 sub-mallas de la Basílica (sin la silueta humana temporal)
    glb_path = ru.export_glb(all_objs, "01_Basilica.glb")
    preview_paths = render_basilica_previews(all_objs)

    report = {
        "asset": "01_Basilica",
        "glb_path": str(glb_path),
        "glb_size_kb": round(glb_path.stat().st_size / 1024.0, 1),
        "per_mesh_triangles": per_mesh_stats,
        "total_triangles": total_tris,
        "all_submeshes_under_9500": all_under_limit,
        "dimensions_m": [round(size_m.x, 2), round(size_m.y, 2), round(size_m.z, 2)],
        "dimensions_studs": [round(size_studs.x, 1), round(size_studs.y, 1), round(size_studs.z, 1)],
        "min_z_m": round(min_v.z, 4),
        "previews": {k: str(v) for k, v in preview_paths.items()},
    }
    print("=== BASILICA_01_REPORT ===")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    build_01_basilica()
