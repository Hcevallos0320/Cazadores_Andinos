"""
build_hunter_sword.py — Espada del Cazador (Katana Inquisidora Andina).
Arma principal para el combate de Fase 3.
Escala Roblox: 1 stud = 0.28 m | Largo total objetivo: ~5.2 studs (~1.46 m).
Pivote/Origen: exactamente en el centro de la empuñadura (0, 0, 0).
Genera:
  - assets/exports/HunterSword.glb
  - assets/previews/HunterSword_iso.png
  - assets/previews/HunterSword_side.png
  - assets/previews/HunterSword_preview.png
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


def make_lathe_oval(
    profile_rz: Sequence[tuple[float, float]],
    segments: int = 16,
    scale_x: float = 1.0,
    scale_y: float = 1.0,
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for r, z in profile_rz:
        ring = []
        for i in range(segments):
            th = 2.0 * math.pi * i / segments
            ring.append(bm.verts.new((r * scale_x * math.cos(th), r * scale_y * math.sin(th), z)))
        rings.append(ring)

    for idx in range(len(rings) - 1):
        r0, r1 = rings[idx], rings[idx + 1]
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def build_curved_blade(
    mat_steel_dark: bpy.types.Material,
    mat_steel_edge: bpy.types.Material,
) -> bpy.types.Object:
    """
    Construye una hoja curvada estilo katana inquisidora con sección pentagonal real:
    lomo grueso, acanaladura/bisel lateral, filo plateado agudo y punta kissaki.
    """
    bm = bmesh.new()
    z_start = 0.22
    z_end = 1.24
    length = z_end - z_start
    steps = 28

    rings: list[list[bmesh.types.BMVert]] = []

    for s in range(steps + 1):
        t = s / steps
        z = z_start + length * t

        # Curvatura elegante tipo katana hacia -X (el filo mira hacia +X)
        curve_x = -0.055 * (t ** 2.1)

        # Ancho de hoja (se estrecha suavemente y cierra en punta kissaki desde t=0.86)
        if t < 0.86:
            width = 0.044 * (1.0 - 0.16 * t)
            thick = 0.0085 * (1.0 - 0.35 * t)
        else:
            kt = (t - 0.86) / 0.14
            width = 0.044 * (1.0 - 0.16 * 0.86) * (1.0 - kt ** 1.35)
            thick = 0.0085 * (1.0 - 0.35 * 0.86) * (1.0 - kt * 0.85)

        if s == steps:
            # Vértice único de la punta kissaki
            tip_x = curve_x - width * 0.15
            tip_v = bm.verts.new((tip_x, 0.0, z))
            rings.append([tip_v])
            continue

        # Sección transversal de 6 vértices (lomo en -X, aristas laterales, filo en +X)
        x_spine = curve_x - width * 0.42
        x_ridge = curve_x + width * 0.12
        x_edge = curve_x + width * 0.58

        y_spine = thick * 0.72
        y_ridge = thick * 1.0

        # Orden horario visto desde +Z
        pts = [
            (x_spine, -y_spine, z),  # 0: lomo izq
            (x_spine, y_spine, z),   # 1: lomo der
            (x_ridge, y_ridge, z),   # 2: bisel der
            (x_edge, 0.0, z),        # 3: filo agudo
            (x_ridge, -y_ridge, z),  # 4: bisel izq
        ]
        rings.append([bm.verts.new(p) for p in pts])

    # Conectar anillos con asignación de material: 0=acero oscuro, 1=filo plateado
    for s in range(steps - 1):
        r0 = rings[s]
        r1 = rings[s + 1]
        for i in range(5):
            j = (i + 1) % 5
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            # Caras del bisel del filo: índices (2->3) y (3->4)
            f.material_index = 1 if i in (2, 3) else 0

    # Cerrar punta kissaki
    last_ring = rings[-2]
    tip_v = rings[-1][0]
    for i in range(5):
        j = (i + 1) % 5
        f = bm.faces.new((last_ring[i], last_ring[j], tip_v))
        f.material_index = 1 if i in (2, 3) else 0

    # Tapar base dentro del habaki
    bm.faces.new(list(reversed(rings[0]))).material_index = 0

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Hoja_EspadaCazador")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("Hoja_EspadaCazador", mesh)
    ru.link_object(obj)
    obj.data.materials.append(mat_steel_dark)
    obj.data.materials.append(mat_steel_edge)
    ru.set_smooth_shading(obj, False)
    return obj


def build_crossguard(
    mat_iron: bpy.types.Material,
    mat_bronze: bpy.types.Material,
    mat_rune: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Construye la guardia inquisidora gótica con alas curvadas, escudo central y cruz luminosa."""
    objs: list[bpy.types.Object] = []

    # 1. Bloque central esculpido (escudete romboidal biselado en Z = 0.155 a 0.215)
    bm_center = bmesh.new()
    bmesh.ops.create_cube(bm_center, size=1.0)
    bmesh.ops.scale(bm_center, vec=(0.088, 0.044, 0.062), verts=bm_center.verts)
    bmesh.ops.translate(bm_center, vec=(0.0, 0.0, 0.182), verts=bm_center.verts)
    center_obj = ru.create_mesh_object("Guardia_EscudeteCentral", bm_center, mat_iron)
    ru.add_bevel_modifier(center_obj, width=0.008, segments=2, angle_limit_deg=25.0)
    objs.append(center_obj)

    # 2. Dos brazos/gavilan curvos de la guardia hacia +X y -X con punta elegante hacia la hoja
    for side in (-1.0, 1.0):
        bm_wing = bmesh.new()
        w_steps = 10
        w_rings = []
        for i in range(w_steps + 1):
            t = i / w_steps
            x = side * (0.036 + 0.135 * t)
            # Curva elegante hacia arriba (+Z hacia la hoja)
            z_mid = 0.182 + 0.032 * (t ** 1.8) - 0.006 * math.sin(math.pi * t)
            hz = 0.017 * (1.0 - 0.45 * t) + (0.006 if i == w_steps - 1 else 0.0)
            hy = 0.015 * (1.0 - 0.38 * t)
            if i == w_steps:
                # Remate en punta estilizada
                hz *= 0.35
                hy *= 0.35
            pts = [
                (x, -hy, z_mid - hz),
                (x, hy, z_mid - hz),
                (x, hy * 1.15, z_mid),
                (x, hy, z_mid + hz),
                (x, -hy, z_mid + hz),
                (x, -hy * 1.15, z_mid),
            ]
            w_rings.append([bm_wing.verts.new(p) for p in pts])

        for idx in range(w_steps):
            r0, r1 = w_rings[idx], w_rings[idx + 1]
            for k in range(6):
                kn = (k + 1) % 6
                bm_wing.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
        bm_wing.faces.new(list(reversed(w_rings[0])))
        bm_wing.faces.new(w_rings[-1])

        wing_obj = ru.create_mesh_object(f"Guardia_Gavilan_{'R' if side > 0 else 'L'}", bm_wing, mat_iron)
        ru.add_bevel_modifier(wing_obj, width=0.0025, segments=1, angle_limit_deg=35.0)
        ru.set_smooth_shading(wing_obj, False)
        objs.append(wing_obj)

        # Remate esférico/punta de bronce en los extremos de la guardia
        bm_tip = make_lathe_oval(
            [(0.004, -0.014), (0.014, -0.004), (0.015, 0.004), (0.005, 0.015)],
            segments=10,
        )
        tip_obj = ru.create_mesh_object(f"Guardia_RemateBronce_{'R' if side > 0 else 'L'}", bm_tip, mat_bronze)
        tip_obj.location = (side * 0.175, 0.0, 0.216)
        tip_obj.rotation_euler = (0.0, side * math.radians(55.0), 0.0)
        ru.set_smooth_shading(tip_obj, True)
        objs.append(tip_obj)

    # 3. Cruz Inquisidora incrustada luminosa en ambas caras del escudete (Y = ±0.023)
    bm_cross = bmesh.new()
    for y_side in (-1.0, 1.0):
        # Brazo vertical de la cruz
        res_v = bmesh.ops.create_cube(bm_cross, size=1.0)
        bmesh.ops.scale(bm_cross, vec=(0.011, 0.006, 0.046), verts=res_v["verts"])
        bmesh.ops.translate(bm_cross, vec=(0.0, y_side * 0.022, 0.184), verts=res_v["verts"])
        # Brazo horizontal de la cruz
        res_h = bmesh.ops.create_cube(bm_cross, size=1.0)
        bmesh.ops.scale(bm_cross, vec=(0.032, 0.006, 0.010), verts=res_h["verts"])
        bmesh.ops.translate(bm_cross, vec=(0.0, y_side * 0.022, 0.192), verts=res_h["verts"])

    cross_obj = ru.create_mesh_object("Guardia_CruzInquisidora", bm_cross, mat_rune)
    ru.add_bevel_modifier(cross_obj, width=0.0015, segments=1, angle_limit_deg=30.0)
    objs.append(cross_obj)

    # 4. Habaki / Cuello de hoja en bronce envejecido (Z = 0.205 a 0.270)
    habaki_prof = [
        (0.034, 0.205),
        (0.031, 0.222),
        (0.035, 0.232),
        (0.029, 0.246),
        (0.027, 0.270),
    ]
    bm_hab = make_lathe_oval(habaki_prof, segments=8, scale_x=1.05, scale_y=0.48)
    hab_obj = ru.create_mesh_object("Habaki_Bronce", bm_hab, mat_bronze)
    ru.add_bevel_modifier(hab_obj, width=0.002, segments=1, angle_limit_deg=30.0)
    objs.append(hab_obj)

    return objs


def build_hilt_and_pommel(
    mat_leather: bpy.types.Material,
    mat_iron: bpy.types.Material,
    mat_bronze: bpy.types.Material,
    mat_gem: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Construye la empuñadura anatómica envuelta en cuero y el pomo gótico con gema zafiro."""
    objs: list[bpy.types.Object] = []

    # 1. Núcleo ovalado de empuñadura (Z = -0.145 a +0.155 -> centro exacto en Z = 0)
    grip_prof = [
        (0.021, -0.145),
        (0.019, -0.060),
        (0.020, 0.000),
        (0.021, 0.080),
        (0.023, 0.155),
    ]
    bm_core = make_lathe_oval(grip_prof, segments=14, scale_x=1.18, scale_y=0.82)
    core_obj = ru.create_mesh_object("Empunadura_Nucleo", bm_core, mat_leather)
    ru.set_smooth_shading(core_obj, True)
    objs.append(core_obj)

    # 2. 9 bandas en relieve de vendaje de cuero diagonal (tacto y lectura en silueta)
    bm_wraps = bmesh.new()
    for i in range(9):
        zc = -0.118 + i * 0.030
        res = bmesh.ops.create_cone(
            bm_wraps,
            cap_ends=True,
            cap_tris=False,
            segments=12,
            radius1=0.0245,
            radius2=0.0235,
            depth=0.019,
        )
        verts = res["verts"]
        bmesh.ops.scale(bm_wraps, vec=(1.22, 0.88, 1.0), verts=verts)
        tilt = math.radians(12.0 if i % 2 == 0 else -12.0)
        bmesh.ops.rotate(bm_wraps, cent=(0.0, 0.0, 0.0), matrix=Matrix.Rotation(tilt, 3, "Y"), verts=verts)
        bmesh.ops.translate(bm_wraps, vec=(0.0, 0.0, zc), verts=verts)

    wraps_obj = ru.create_mesh_object("Empunadura_BandasCuero", bm_wraps, mat_leather)
    ru.add_bevel_modifier(wraps_obj, width=0.0025, segments=1, angle_limit_deg=35.0)
    ru.set_smooth_shading(wraps_obj, True)
    objs.append(wraps_obj)

    # 3. Anillos de bronce superior e inferior de la empuñadura (Fuchi y Kashira)
    for idx, z_r in enumerate((-0.142, 0.145)):
        bm_ring = make_lathe_oval(
            [(0.023, z_r - 0.012), (0.028, z_r), (0.024, z_r + 0.012)],
            segments=12,
            scale_x=1.22,
            scale_y=0.90,
        )
        r_obj = ru.create_mesh_object(f"Empunadura_VirolaBronce_{idx}", bm_ring, mat_bronze)
        ru.set_smooth_shading(r_obj, True)
        objs.append(r_obj)

    # 4. Pomo gótico octogonal acampanado (Z = -0.225 a -0.148)
    pommel_prof = [
        (0.010, -0.225),
        (0.030, -0.205),
        (0.038, -0.184),
        (0.034, -0.166),
        (0.024, -0.148),
    ]
    bm_pom = make_lathe_oval(pommel_prof, segments=8, scale_x=1.08, scale_y=0.92)
    pom_obj = ru.create_mesh_object("Pomo_Gotico", bm_pom, mat_iron)
    ru.add_bevel_modifier(pom_obj, width=0.004, segments=1, angle_limit_deg=28.0)
    ru.set_smooth_shading(pom_obj, False)
    objs.append(pom_obj)

    # 5. Gema zafiro tallada incrustada en la base del pomo (Z = -0.228)
    bm_gem = bmesh.new()
    bmesh.ops.create_icosphere(bm_gem, subdivisions=1, radius=0.021)
    bmesh.ops.scale(bm_gem, vec=(1.0, 0.85, 1.35), verts=bm_gem.verts)
    bmesh.ops.translate(bm_gem, vec=(0.0, 0.0, -0.226), verts=bm_gem.verts)
    gem_obj = ru.create_mesh_object("Pomo_GemaZafiro", bm_gem, mat_gem)
    ru.set_smooth_shading(gem_obj, False)
    objs.append(gem_obj)

    return objs


def build_hunter_sword() -> list[bpy.types.Object]:
    ru.clear_scene()

    # Paleta PBR Cazadores Andinos
    mat_steel_dark = ru.create_pbr_material(
        "AceroVolcanicoOscuro",
        base_color=(0.11, 0.12, 0.145, 1.0),
        metallic=0.92,
        roughness=0.28,
        coat_weight=0.20,
    )
    mat_steel_edge = ru.create_pbr_material(
        "FiloPlataTemplada",
        base_color=(0.76, 0.79, 0.84, 1.0),
        metallic=0.96,
        roughness=0.14,
    )
    mat_iron = ru.create_pbr_material(
        "HierroInquisidor",
        base_color=(0.055, 0.058, 0.068, 1.0),
        metallic=0.88,
        roughness=0.38,
    )
    mat_bronze = ru.create_pbr_material(
        "BronceSacro",
        base_color=(0.48, 0.34, 0.14, 1.0),
        metallic=0.88,
        roughness=0.30,
    )
    mat_leather = ru.create_pbr_material(
        "CueroOscuroEmpunadura",
        base_color=(0.11, 0.055, 0.04, 1.0),
        metallic=0.0,
        roughness=0.76,
    )
    mat_rune = ru.create_pbr_material(
        "RunaCelestialEmisiva",
        base_color=(0.82, 0.94, 1.0, 1.0),
        metallic=0.0,
        roughness=0.12,
        emission_color=(0.48, 0.82, 1.0, 1.0),
        emission_strength=4.5,
    )
    mat_gem = ru.create_pbr_material(
        "GemaZafiroEmisiva",
        base_color=(0.14, 0.45, 1.0, 1.0),
        metallic=0.1,
        roughness=0.10,
        emission_color=(0.18, 0.56, 1.0, 1.0),
        emission_strength=3.6,
    )

    all_parts: list[bpy.types.Object] = []
    all_parts.append(build_curved_blade(mat_steel_dark, mat_steel_edge))
    all_parts.extend(build_crossguard(mat_iron, mat_bronze, mat_rune))
    all_parts.extend(build_hilt_and_pommel(mat_leather, mat_iron, mat_bronze, mat_gem))

    # Aplicar modificadores y recalcular normales
    for obj in all_parts:
        ru.apply_all_modifiers(obj)
        ru.recalculate_normals_outside(obj)

    # Unir en un solo MeshPart manteniendo el origen EXACTAMENTE en la empuñadura (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in all_parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = all_parts[0]
    bpy.ops.object.join()

    sword = bpy.context.active_object
    sword.name = "HunterSword"
    sword.data.name = "HunterSword_Mesh"

    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    ru.recalculate_normals_outside(sword)

    qa = ru.validate_roblox_mesh([sword], max_tris=ru.MAX_ROBLOX_TRIS)
    glb_path = ru.export_glb([sword], "HunterSword.glb")
    previews = ru.render_studio_previews([sword], "HunterSword", resolution=(768, 1024))

    report = {
        "asset": "HunterSword",
        "origin": "grip_center (0, 0, 0)",
        "glb_path": str(glb_path),
        "glb_size_kb": round(glb_path.stat().st_size / 1024.0, 1),
        "previews": {k: str(v) for k, v in previews.items()},
        "qa": qa,
    }
    print("=== HUNTER_SWORD_REPORT ===")
    print(json.dumps(report, indent=2))
    return [sword]


if __name__ == "__main__":
    build_hunter_sword()
