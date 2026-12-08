"""
build_colonial_lantern.py — Farol Colonial Quiteño de Hierro Forjado (Vertical Slice de Arte).
Altura objetivo: 14 studs (~3.92 m en escala Roblox: 1 stud = 0.28 m).
Genera:
  - assets/exports/ColonialLantern.glb
  - assets/previews/ColonialLantern_iso.png
  - assets/previews/ColonialLantern_side.png
  - assets/previews/ColonialLantern_preview.png
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Sequence

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import roblox_utils as ru


def make_lathe_bmesh(
    profile_rz: Sequence[tuple[float, float]],
    segments: int = 8,
    cap_bottom: bool = True,
    cap_top: bool = True,
    flute_depth: float = 0.0,
    flute_count: int = 0,
    angle_offset: float = 0.0,
) -> bmesh.types.BMesh:
    """Crea un volumen de revolución en bmesh a partir de un perfil [(radio, z), ...]."""
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []

    for r_base, z in profile_rz:
        ring: list[bmesh.types.BMVert] = []
        for i in range(segments):
            theta = (2.0 * math.pi * i / segments) + angle_offset
            r = r_base
            if flute_depth > 0.0 and flute_count > 0 and r_base > 0.005:
                # Estriado suave alternado
                flute = 0.5 * (1.0 - math.cos(flute_count * theta))
                r = max(0.002, r_base - flute_depth * flute)
            x = r * math.cos(theta)
            y = r * math.sin(theta)
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)

    bm.verts.ensure_lookup_table()

    for r_idx in range(len(rings) - 1):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    if cap_bottom and len(rings) > 0:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and len(rings) > 0:
        bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def make_swept_bar_bmesh(
    points: Sequence[Vector],
    half_width: float = 0.014,
    half_thickness: float = 0.011,
    chamfer: float = 0.003,
) -> bmesh.types.BMesh:
    """Barre una barra de hierro forjado de sección octogonal biselada a lo largo de una curva 3D."""
    bm = bmesh.new()
    hw, ht, c = half_width, half_thickness, chamfer
    # Sección octogonal biselada (8 puntos) en plano local (U=normal en plano XZ, V=Y)
    section_2d = [
        (hw - c, ht),
        (hw, ht - c),
        (hw, -ht + c),
        (hw - c, -ht),
        (-hw + c, -ht),
        (-hw, -ht + c),
        (-hw, ht - c),
        (-hw + c, ht),
    ]

    rings: list[list[bmesh.types.BMVert]] = []
    n_pts = len(points)
    y_axis = Vector((0.0, 1.0, 0.0))

    for idx, p in enumerate(points):
        if idx == 0:
            tangent = (points[1] - points[0]).normalized()
        elif idx == n_pts - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[idx + 1] - points[idx - 1]).normalized()

        normal_u = tangent.cross(y_axis)
        if normal_u.length < 1e-5:
            normal_u = Vector((1.0, 0.0, 0.0))
        else:
            normal_u.normalize()
        normal_v = normal_u.cross(tangent).normalized()

        ring = []
        for u, v in section_2d:
            pos = p + normal_u * u + normal_v * v
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    sec_len = len(section_2d)
    for r_idx in range(len(rings) - 1):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        for i in range(sec_len):
            j = (i + 1) % sec_len
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def sample_cubic_bezier(p0: Vector, p1: Vector, p2: Vector, p3: Vector, steps: int = 18) -> list[Vector]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        p = (mt ** 3) * p0 + 3 * (mt ** 2) * t * p1 + 3 * mt * (t ** 2) * p2 + (t ** 3) * p3
        pts.append(p)
    return pts


def sample_spiral_volute(
    center: Vector,
    r_start: float,
    r_end: float,
    angle_start_deg: float,
    angle_end_deg: float,
    steps: int = 20,
) -> list[Vector]:
    pts = []
    a0 = math.radians(angle_start_deg)
    a1 = math.radians(angle_end_deg)
    for i in range(steps + 1):
        t = i / steps
        ang = a0 + (a1 - a0) * t
        rad = r_start + (r_end - r_start) * t
        pts.append(center + Vector((rad * math.cos(ang), 0.0, rad * math.sin(ang))))
    return pts


def build_colonial_lantern() -> list[bpy.types.Object]:
    ru.clear_scene()

    # Materiales PBR con texturas PNG 256x256 empacadas (Regla Antiblanco Roblox)
    mat_stone = ru.create_pbr_material(
        "AndesitaVolcanica",
        base_color="#4A484C",
        metallic=0.0,
        roughness=0.86,
        specular_ior_level=0.35,
        grain=0.055,
    )
    mat_iron = ru.create_pbr_material(
        "HierroForjadoOscuro",
        base_color="#26282C",
        metallic=0.80,
        roughness=0.45,
        coat_weight=0.12,
        grain=0.04,
    )
    mat_bronze = ru.create_pbr_material(
        "BronceEnvejecido",
        base_color="#8C7245",
        metallic=0.85,
        roughness=0.36,
        grain=0.035,
    )
    mat_glass = ru.create_pbr_material(
        "CristalAmbarEmisivo",
        base_color="#FFB84D",
        metallic=0.0,
        roughness=0.16,
        emission_color="#FFB84D",
        emission_strength=2.0,
        alpha=0.90,
        grain=0.025,
    )

    created_objs: list[bpy.types.Object] = []

    # -------------------------------------------------------------------------
    # 1. BASE OCTOGONAL DE PIEDRA VOLCÁNICA ANDESITA (Z = 0.00 a 0.64 m)
    # -------------------------------------------------------------------------
    stone_profile = [
        (0.285, 0.00),
        (0.285, 0.09),
        (0.255, 0.12),
        (0.235, 0.16),
        (0.205, 0.19),
        (0.190, 0.48),
        (0.220, 0.52),
        (0.225, 0.58),
        (0.175, 0.64),
    ]
    bm_stone = make_lathe_bmesh(stone_profile, segments=8, angle_offset=math.pi / 8.0)
    stone_obj = ru.create_mesh_object("Base_PiedraVolcanica", bm_stone, mat_stone)
    ru.add_bevel_modifier(stone_obj, width=0.009, segments=2, angle_limit_deg=28.0)
    ru.set_smooth_shading(stone_obj, False)
    created_objs.append(stone_obj)

    # -------------------------------------------------------------------------
    # 2. COLLARÍN INFERIOR Y POSTE ESTRIADO DE HIERRO FORJADO (Z = 0.64 a 3.36 m)
    # -------------------------------------------------------------------------
    collar_base_profile = [
        (0.165, 0.64),
        (0.160, 0.69),
        (0.125, 0.76),
        (0.135, 0.80),
        (0.095, 0.88),
        (0.105, 0.92),
        (0.082, 0.96),
    ]
    bm_collar = make_lathe_bmesh(collar_base_profile, segments=16)
    collar_obj = ru.create_mesh_object("Collarin_BaseHierro", bm_collar, mat_iron)
    ru.set_smooth_shading(collar_obj, True)
    created_objs.append(collar_obj)

    # Fuste estriado (12 estrías, 24 segmentos radiales) de Z = 0.96 a 3.20 m
    shaft_profile = [
        (0.080, 0.96),
        (0.074, 1.50),
        (0.066, 2.02),
        (0.060, 2.60),
        (0.052, 3.20),
    ]
    bm_shaft = make_lathe_bmesh(
        shaft_profile,
        segments=24,
        flute_depth=0.0085,
        flute_count=12,
    )
    shaft_obj = ru.create_mesh_object("Poste_Estriado", bm_shaft, mat_iron)
    ru.set_smooth_shading(shaft_obj, True)
    created_objs.append(shaft_obj)

    # Anillos ornamentales de bronce envejecido en fuste (medio y superior)
    for idx, (z_ring, r_ring) in enumerate([(2.04, 0.084), (3.18, 0.076)]):
        ring_prof = [
            (r_ring * 0.78, z_ring - 0.055),
            (r_ring, z_ring - 0.025),
            (r_ring * 1.06, z_ring),
            (r_ring, z_ring + 0.025),
            (r_ring * 0.78, z_ring + 0.055),
        ]
        bm_r = make_lathe_bmesh(ring_prof, segments=16)
        r_obj = ru.create_mesh_object(f"Anillo_Bronce_{idx}", bm_r, mat_bronze)
        ru.set_smooth_shading(r_obj, True)
        created_objs.append(r_obj)

    # Capitel y pináculo superior del poste (Z = 3.22 a 3.92 m -> 14.00 studs exactos)
    finial_profile = [
        (0.056, 3.22),
        (0.082, 3.28),
        (0.088, 3.33),
        (0.062, 3.38),
        (0.040, 3.44),
        (0.068, 3.51),
        (0.068, 3.56),
        (0.036, 3.63),
        (0.024, 3.74),
        (0.010, 3.86),
        (0.002, 3.92),
    ]
    bm_finial = make_lathe_bmesh(finial_profile, segments=14)
    finial_obj = ru.create_mesh_object("Remate_PosteSuperior", bm_finial, mat_iron)
    ru.set_smooth_shading(finial_obj, True)
    created_objs.append(finial_obj)

    # -------------------------------------------------------------------------
    # 3. MÉNSULA CURVA FORJADA CON VOLUTAS (X = 0.05 a +0.78 m)
    # -------------------------------------------------------------------------
    # Brazo principal cuello de cisne
    main_arm_pts = sample_cubic_bezier(
        Vector((0.045, 0.0, 3.16)),
        Vector((0.26, 0.0, 3.60)),
        Vector((0.64, 0.0, 3.66)),
        Vector((0.76, 0.0, 3.38)),
        steps=18,
    )
    arm_obj = ru.create_mesh_object(
        "Mensula_BrazoPrincipal",
        make_swept_bar_bmesh(main_arm_pts, half_width=0.018, half_thickness=0.013, chamfer=0.004),
        mat_iron,
    )
    ru.set_smooth_shading(arm_obj, True)
    created_objs.append(arm_obj)

    # Tirante inferior en arco invertido
    lower_brace_pts = sample_cubic_bezier(
        Vector((0.050, 0.0, 2.58)),
        Vector((0.18, 0.0, 2.95)),
        Vector((0.40, 0.0, 3.26)),
        Vector((0.66, 0.0, 3.45)),
        steps=16,
    )
    brace_obj = ru.create_mesh_object(
        "Mensula_TiranteInferior",
        make_swept_bar_bmesh(lower_brace_pts, half_width=0.014, half_thickness=0.010, chamfer=0.003),
        mat_iron,
    )
    ru.set_smooth_shading(brace_obj, True)
    created_objs.append(brace_obj)

    # Voluta espiral principal (en el hueco de la ménsula)
    volute1_pts = sample_spiral_volute(
        center=Vector((0.27, 0.0, 3.23)),
        r_start=0.145,
        r_end=0.032,
        angle_start_deg=175.0,
        angle_end_deg=-210.0,
        steps=22,
    )
    vol1_obj = ru.create_mesh_object(
        "Mensula_VolutaSuperior",
        make_swept_bar_bmesh(volute1_pts, half_width=0.010, half_thickness=0.009, chamfer=0.002),
        mat_iron,
    )
    ru.set_smooth_shading(vol1_obj, True)
    created_objs.append(vol1_obj)

    # Voluta espiral secundaria (junto al fuste inferior)
    volute2_pts = sample_spiral_volute(
        center=Vector((0.14, 0.0, 2.94)),
        r_start=0.095,
        r_end=0.024,
        angle_start_deg=-130.0,
        angle_end_deg=235.0,
        steps=18,
    )
    vol2_obj = ru.create_mesh_object(
        "Mensula_VolutaInferior",
        make_swept_bar_bmesh(volute2_pts, half_width=0.009, half_thickness=0.008, chamfer=0.002),
        mat_iron,
    )
    ru.set_smooth_shading(vol2_obj, True)
    created_objs.append(vol2_obj)

    # -------------------------------------------------------------------------
    # 4. CUERPO HEXAGONAL DE FAROL COLGANTE (Centro X = 0.76 m, Z = 2.48 a 3.38 m)
    # -------------------------------------------------------------------------
    lx = 0.76

    # Gancho y argolla de suspensión en bronce
    bm_hook = make_lathe_bmesh(
        [
            (0.022, 3.30),
            (0.032, 3.33),
            (0.032, 3.37),
            (0.018, 3.40),
        ],
        segments=10,
    )
    hook_obj = ru.create_mesh_object("Farol_ArgollaSuspension", bm_hook, mat_bronze)
    hook_obj.location = (lx, 0.0, 0.0)
    ru.set_smooth_shading(hook_obj, True)
    created_objs.append(hook_obj)

    # Capitel / techo hexagonal acampanado con chimenea y remate puntiagudo (Z = 3.04 a 3.32 m)
    cap_profile = [
        (0.215, 3.04),
        (0.220, 3.065),
        (0.185, 3.085),
        (0.140, 3.14),
        (0.090, 3.20),
        (0.055, 3.24),
        (0.062, 3.265),
        (0.036, 3.29),
        (0.014, 3.32),
    ]
    bm_cap = make_lathe_bmesh(cap_profile, segments=6)
    cap_obj = ru.create_mesh_object("Farol_TechoHexagonal", bm_cap, mat_iron)
    cap_obj.location = (lx, 0.0, 0.0)
    ru.add_bevel_modifier(cap_obj, width=0.005, segments=1, angle_limit_deg=25.0)
    ru.set_smooth_shading(cap_obj, False)
    created_objs.append(cap_obj)

    # Base hexagonal moldeada + pináculo colgante inferior (Z = 2.48 a 2.66 m)
    cup_profile = [
        (0.003, 2.48),
        (0.026, 2.54),
        (0.042, 2.57),
        (0.025, 2.60),
        (0.095, 2.62),
        (0.125, 2.64),
        (0.132, 2.665),
    ]
    bm_cup = make_lathe_bmesh(cup_profile, segments=6)
    cup_obj = ru.create_mesh_object("Farol_BaseHexagonal", bm_cup, mat_iron)
    cup_obj.location = (lx, 0.0, 0.0)
    ru.add_bevel_modifier(cup_obj, width=0.004, segments=1, angle_limit_deg=25.0)
    ru.set_smooth_shading(cup_obj, False)
    created_objs.append(cup_obj)

    # 6 Costillas esquineras forjadas del farol hexagonal (Z = 2.66 a 3.045 m)
    bm_ribs = bmesh.new()
    r_bot = 0.124
    r_top = 0.194
    z_bot = 2.66
    z_top = 3.045

    for i in range(6):
        ang = math.radians(i * 60.0)
        p0 = Vector((lx + r_bot * math.cos(ang), r_bot * math.sin(ang), z_bot))
        p1 = Vector((lx + r_top * math.cos(ang), r_top * math.sin(ang), z_top))
        axis_v = (p1 - p0).normalized()
        radial = Vector((math.cos(ang), math.sin(ang), 0.0))
        tang = axis_v.cross(radial).normalized()
        rad_n = tang.cross(axis_v).normalized()

        hw, ht = 0.011, 0.011
        corners = [(-hw, -ht), (hw, -ht), (hw, ht), (-hw, ht)]
        v_bot = [bm_ribs.verts.new(p0 + rad_n * u + tang * v) for u, v in corners]
        v_top = [bm_ribs.verts.new(p1 + rad_n * u + tang * v) for u, v in corners]
        for k in range(4):
            kn = (k + 1) % 4
            bm_ribs.faces.new((v_bot[k], v_bot[kn], v_top[kn], v_top[k]))
        bm_ribs.faces.new(list(reversed(v_bot)))
        bm_ribs.faces.new(v_top)

    ribs_obj = ru.create_mesh_object("Farol_CostillasHierro", bm_ribs, mat_iron)
    ru.set_smooth_shading(ribs_obj, False)
    created_objs.append(ribs_obj)

    # Cristales hexagonales translúcidos emisivos cálidos (asentados dentro de las 6 costillas)
    glass_profile = [
        (0.112, 2.668),
        (0.178, 3.038),
    ]
    bm_glass = make_lathe_bmesh(glass_profile, segments=6, cap_bottom=True, cap_top=True)
    glass_obj = ru.create_mesh_object("Farol_CristalesAmbar", bm_glass, mat_glass)
    glass_obj.location = (lx, 0.0, 0.0)
    ru.set_smooth_shading(glass_obj, False)
    created_objs.append(glass_obj)

    # -------------------------------------------------------------------------
    # 5. SEPARAR EN 3 SUB-MALLAS LIMPIAS (Lantern_StoneBase, Lantern_IronPost, Lantern_Glass)
    #    Y ESCALAR EXACTAMENTE A 4.20 m (~15.0 studs) CON PIVOTE BASE Z = 0
    # -------------------------------------------------------------------------
    for obj in created_objs:
        ru.apply_all_modifiers(obj)
        ru.recalculate_normals_outside(obj)

    def join_group(objs_in: list[bpy.types.Object], final_name: str) -> bpy.types.Object:
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs_in:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs_in[0]
        if len(objs_in) > 1:
            bpy.ops.object.join()
        res = bpy.context.active_object
        res.name = final_name
        res.data.name = f"{final_name}_Mesh"
        return res

    stone_part = join_group([stone_obj], "Lantern_StoneBase")
    iron_parts = [o for o in created_objs if o not in (stone_obj, glass_obj)]
    iron_part = join_group(iron_parts, "Lantern_IronPost")
    glass_part = join_group([glass_obj], "Lantern_Glass")

    export_objs = [stone_part, iron_part, glass_part]

    # Escalar uniformemente a 4.20 m (~15 studs exactos) y asegurar Z = 0 en la base
    min_v, max_v = ru.compute_world_bounds(export_objs)
    scale_factor = 4.20 / max(0.01, (max_v.z - min_v.z))

    bpy.ops.object.select_all(action="DESELECT")
    for o in export_objs:
        o.select_set(True)
        o.scale = (scale_factor, scale_factor, scale_factor)
        o.location = (o.location.x * scale_factor, o.location.y * scale_factor, o.location.z * scale_factor)
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = export_objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    min_v, _ = ru.compute_world_bounds(export_objs)
    if abs(min_v.z) > 1e-5:
        for o in export_objs:
            o.location.z -= min_v.z
        bpy.context.view_layer.update()

    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")

    per_mesh_tris = {}
    for o in export_objs:
        ru.ensure_box_uvs(o)
        ru.recalculate_normals_outside(o)
        per_mesh_tris[o.name] = ru.count_triangles([o])

    qa = ru.validate_roblox_mesh(export_objs, max_tris=ru.MAX_ROBLOX_TRIS)
    glb_path = ru.export_glb(export_objs, "ColonialLantern.glb")
    previews = ru.render_studio_previews(export_objs, "ColonialLantern", resolution=(768, 1024))

    report = {
        "asset": "ColonialLantern",
        "glb_path": str(glb_path),
        "glb_size_kb": round(glb_path.stat().st_size / 1024.0, 1),
        "per_mesh_triangles": per_mesh_tris,
        "previews": {k: str(v) for k, v in previews.items()},
        "qa": qa,
    }
    print("=== COLONIAL_LANTERN_REPORT ===")
    print(json.dumps(report, indent=2))
    return export_objs


if __name__ == "__main__":
    build_colonial_lantern()
