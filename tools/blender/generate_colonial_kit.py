#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
===============================================================================
CAZADORES ANDINOS — Pipeline Procedural Blender Python (Fase 2)
Archivo: tools/blender/generate_colonial_kit.py
Propósito:
    Genera proceduralmente en Blender (3.6 LTS / 4.x) el kit arquitectónico
    modular del Centro Histórico Colonial de Quito (1 unidad = 1 stud Roblox),
    aplicando materiales PBR Principled BSDF, modificadores Bevel con normales
    ponderadas, proyección UV limpia (Smart UV Project) y exportación directa
    a .glb y/o .fbx lista para Roblox Studio (Asset Manager / 3D Importer).

Piezas generadas:
    1. ArcoColonial          — Arco de medio punto sobre pilares con dovelas y clave
    2. ColumnaSalomonica     — Fuste helicoidal barroco (6 espiras), basa ática y capitel
    3. BalconHierroForjado   — Plataforma sobre ménsulas talladas y barandal de forja
    4. MuroPiedraVolcanica   — Módulo de sillar de andesita almohadillado con zócalo y cornisa
    5. TejadoTejaTerracota   — Faldón colonial con canecillos de cedro y teja árabe curva
    6. PortadaBarroca        — Portada monumental quiteña con columnas, portón claveteado y frontón

Uso por línea de comandos (Headless CLI):
    blender --background --python tools/blender/generate_colonial_kit.py -- --output assets/meshes --format both

Uso dentro de Blender UI:
    Abrir en la pestaña Scripting y presionar "Run Script".
===============================================================================
"""

import argparse
import math
import os
import sys

try:
    import bpy
    import bmesh
    from mathutils import Vector, Matrix, Euler
except ImportError as exc:
    raise SystemExit(
        "[ERROR] Este script debe ejecutarse dentro de Blender (bpy).\n"
        "Comando sugerido:\n"
        "  blender --background --python tools/blender/generate_colonial_kit.py -- --output assets/meshes"
    ) from exc


# -----------------------------------------------------------------------------
# Utilidades de Compatibilidad Blender 3.6 / 4.x y Geometría Limpia
# -----------------------------------------------------------------------------

def clear_scene() -> None:
    """Limpia por completo objetos, mallas y materiales huérfanos de la escena."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    for block_collection in (bpy.data.meshes, bpy.data.materials, bpy.data.collections):
        for block in list(block_collection):
            if block.users == 0:
                block_collection.remove(block)

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 0.28  # ~1 stud Roblox = 0.28 m físicos


def get_or_create_collection(name: str) -> bpy.types.Collection:
    """Obtiene o crea una colección en la escena activa."""
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def create_pbr_material(
    name: str,
    base_color: tuple,
    roughness: float = 0.75,
    metallic: float = 0.0,
    specular: float = 0.35,
) -> bpy.types.Material:
    """Crea un material Principled BSDF compatible con Blender 3.6 y Blender 4.x."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")

    rgba = (base_color[0], base_color[1], base_color[2], 1.0)
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    elif "Specular" in bsdf.inputs:
        bsdf.inputs["Specular"].default_value = specular

    return mat


def build_palette() -> dict:
    """Paleta de materiales coloniales quiteños (andesita, sillar, cedro, forja, teja, bronce)."""
    return {
        "andesita_oscura": create_pbr_material("MAT_AndesitaVolcanica", (0.22, 0.21, 0.20), roughness=0.88),
        "sillar_andino": create_pbr_material("MAT_SillarAndino", (0.58, 0.54, 0.49), roughness=0.82),
        "cal_hueso": create_pbr_material("MAT_EncaladoColonial", (0.82, 0.78, 0.71), roughness=0.78),
        "cedro_oscuro": create_pbr_material("MAT_CedroTallado", (0.24, 0.13, 0.08), roughness=0.68),
        "hierro_forjado": create_pbr_material("MAT_HierroForjado", (0.09, 0.10, 0.11), roughness=0.42, metallic=0.88),
        "teja_terracota": create_pbr_material("MAT_TejaTerracota", (0.56, 0.23, 0.15), roughness=0.76),
        "bronce_viejo": create_pbr_material("MAT_BronceEnvejecido", (0.52, 0.39, 0.18), roughness=0.36, metallic=0.92),
    }


def add_box_to_bmesh(
    bm: bmesh.types.BMesh,
    size: tuple,
    center: tuple = (0.0, 0.0, 0.0),
    rot_euler: tuple = (0.0, 0.0, 0.0),
    mat_index: int = 0,
) -> None:
    """Inserta un prisma rectangular transformado dentro de un BMesh con índice de material."""
    sx, sy, sz = size
    geom = bmesh.ops.create_cube(bm, size=1.0)
    verts = geom["verts"]

    scale_mat = Matrix.Diagonal((sx, sy, sz, 1.0))
    rot_mat = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_mat = Matrix.Translation(Vector(center))
    xform = trans_mat @ rot_mat @ scale_mat

    bmesh.ops.transform(bm, matrix=xform, verts=verts)
    vert_set = set(verts)
    for face in bm.faces:
        if all(v in vert_set for v in face.verts):
            face.material_index = mat_index


def add_cylinder_to_bmesh(
    bm: bmesh.types.BMesh,
    radius_bottom: float,
    radius_top: float,
    depth: float,
    segments: int = 20,
    center: tuple = (0.0, 0.0, 0.0),
    rot_euler: tuple = (0.0, 0.0, 0.0),
    mat_index: int = 0,
) -> None:
    """Inserta un cilindro o tronco de cono cerrado en el BMesh."""
    geom = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
    )
    verts = geom["verts"]
    rot_mat = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_mat = Matrix.Translation(Vector(center))
    bmesh.ops.transform(bm, matrix=trans_mat @ rot_mat, verts=verts)

    vert_set = set(verts)
    for face in bm.faces:
        if all(v in vert_set for v in face.verts):
            face.material_index = mat_index


def finalize_mesh_object(
    name: str,
    bm: bmesh.types.BMesh,
    materials: list,
    collection: bpy.types.Collection,
    bevel_width: float = 0.04,
    bevel_segments: int = 2,
    location: tuple = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    """Convierte BMesh en Object, asigna materiales, aplica Bevel + normales y genera UVs limpias."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(f"SM_{name}")
    bm.to_mesh(mesh)
    bm.free()

    for mat in materials:
        mesh.materials.append(mat)

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.location = Vector(location)

    # Activar objeto para aplicar modificadores y Smart UV Project
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    if bevel_width > 0.0:
        bevel = obj.modifiers.new(name="BevelColonial", type="BEVEL")
        bevel.width = bevel_width
        bevel.segments = bevel_segments
        bevel.limit_method = "ANGLE"
        bevel.angle_limit = math.radians(32.0)
        bevel.harden_normals = False
        bpy.ops.object.modifier_apply(modifier=bevel.name)

    # Sombreado suave por ángulo compatible con Blender 3.6 y 4.1+
    if hasattr(bpy.ops.object, "shade_smooth_by_angle"):
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38.0))
    else:
        bpy.ops.object.shade_smooth()
        if hasattr(obj.data, "use_auto_smooth"):
            obj.data.use_auto_smooth = True
            obj.data.auto_smooth_angle = math.radians(38.0)

    # Desplegado UV automático sin solapamientos para texturizado / horneado en Roblox
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")

    return obj


# -----------------------------------------------------------------------------
# 1. ArcoColonial (16 studs ancho x 14 studs alto x 3 studs espesor)
# -----------------------------------------------------------------------------

def generate_arco_colonial(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Arco colonial de medio punto sobre pilares de piedra con impostas, dovelas radiales y clave."""
    bm = bmesh.new()
    mats = [palette["andesita_oscura"], palette["sillar_andino"], palette["cal_hueso"]]

    span = 16.0
    clear_half = 5.2
    pillar_w = 2.6
    depth = 2.8
    impost_z = 7.6

    for side in (-1.0, 1.0):
        px = side * (clear_half + pillar_w * 0.5)
        # Plinto volcánico inferior
        add_box_to_bmesh(bm, (pillar_w + 0.5, depth + 0.5, 1.4), (px, 0.0, 0.7), mat_index=0)
        # Fuste del pilar de sillar
        add_box_to_bmesh(bm, (pillar_w, depth, impost_z - 1.8), (px, 0.0, 1.4 + (impost_z - 1.8) * 0.5), mat_index=1)
        # Imposta moldurada
        add_box_to_bmesh(bm, (pillar_w + 0.7, depth + 0.6, 0.65), (px, 0.0, impost_z - 0.05), mat_index=0)

    # Dovelas radiales del arco de medio punto (13 dovelas; la central es la clave resaltada)
    num_voussoirs = 13
    r_inner = clear_half
    r_outer = clear_half + 1.8
    r_mid = 0.5 * (r_inner + r_outer)
    d_theta = math.pi / num_voussoirs

    for i in range(num_voussoirs):
        theta = (i + 0.5) * d_theta
        is_keystone = (i == num_voussoirs // 2)
        radial_h = (r_outer - r_inner) + (0.45 if is_keystone else 0.0)
        chord_w = 2.0 * r_mid * math.sin(d_theta * 0.5) * 0.96
        v_depth = depth + (0.35 if is_keystone else 0.12)

        cx = math.cos(theta) * (r_mid + (0.15 if is_keystone else 0.0))
        cz = impost_z + math.sin(theta) * (r_mid + (0.15 if is_keystone else 0.0))
        # Rotación en Y (plano X-Z en Blender)
        angle_y = (math.pi * 0.5) - theta
        add_box_to_bmesh(
            bm,
            (chord_w, v_depth, radial_h),
            (cx, 0.0, cz),
            rot_euler=(0.0, angle_y, 0.0),
            mat_index=0 if is_keystone else 1,
        )

        # Relleno de enjutas (spandrel) hacia el dintel superior
        spandrel_top = 13.6
        top_arch_z = impost_z + math.sin(theta) * r_outer
        fill_h = max(0.35, spandrel_top - top_arch_z)
        add_box_to_bmesh(
            bm,
            (span / num_voussoirs * 1.03, depth - 0.2, fill_h),
            ((i - (num_voussoirs - 1) * 0.5) * (span / num_voussoirs), 0.0, spandrel_top - fill_h * 0.5),
            mat_index=2,
        )

    # Cornisa corrida superior
    add_box_to_bmesh(bm, (span + 0.8, depth + 0.7, 0.7), (0.0, 0.0, 13.95), mat_index=1)

    return finalize_mesh_object("ArcoColonial", bm, mats, col, bevel_width=0.04, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# 2. ColumnaSalomonica (16 studs alto, fuste helicoidal real de 6 espiras)
# -----------------------------------------------------------------------------

def generate_columna_salomonica(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Columna salomónica barroca quiteña con pedestal, basa ática, fuste helicoidal y capitel."""
    bm = bmesh.new()
    mats = [palette["andesita_oscura"], palette["sillar_andino"], palette["bronce_viejo"]]

    # Pedestal cuadrado tallado y basa ática
    add_box_to_bmesh(bm, (3.2, 3.2, 0.7), (0.0, 0.0, 0.35), mat_index=0)
    add_box_to_bmesh(bm, (2.6, 2.6, 2.0), (0.0, 0.0, 1.70), mat_index=1)
    add_box_to_bmesh(bm, (3.0, 3.0, 0.4), (0.0, 0.0, 2.90), mat_index=0)
    add_cylinder_to_bmesh(bm, 1.35, 1.35, 0.35, segments=24, center=(0.0, 0.0, 3.28), mat_index=1)
    add_cylinder_to_bmesh(bm, 1.18, 1.18, 0.28, segments=24, center=(0.0, 0.0, 3.60), mat_index=1)

    # Fuste helicoidal verdadero (de Z = 3.74 a Z = 13.94, 6 espiras completas)
    z_start = 3.74
    shaft_h = 10.2
    rings = 56
    radial_segs = 24
    twists = 6.0
    eccentricity = 0.30

    ring_verts = []
    for r_idx in range(rings + 1):
        t = r_idx / rings
        z = z_start + t * shaft_h
        # Éntasis suave (ligero estrechamiento superior) y amortiguación en extremos
        envelope = math.sin(math.pi * t) ** 0.45
        base_radius = (1.02 - 0.14 * t) + 0.06 * math.sin(twists * 2.0 * math.pi * t)
        helix_angle = twists * 2.0 * math.pi * t
        cx = math.cos(helix_angle) * eccentricity * envelope
        cy = math.sin(helix_angle) * eccentricity * envelope

        current_ring = []
        for s_idx in range(radial_segs):
            phi = (s_idx / radial_segs) * 2.0 * math.pi
            # Estriado barroco suave a lo largo de la espira
            flute = 1.0 + 0.035 * math.cos(6.0 * (phi - helix_angle * 0.25))
            vx = cx + math.cos(phi) * base_radius * flute
            vy = cy + math.sin(phi) * base_radius * flute
            current_ring.append(bm.verts.new((vx, vy, z)))
        ring_verts.append(current_ring)

    for r_idx in range(rings):
        for s_idx in range(radial_segs):
            s_next = (s_idx + 1) % radial_segs
            v1 = ring_verts[r_idx][s_idx]
            v2 = ring_verts[r_idx][s_next]
            v3 = ring_verts[r_idx + 1][s_next]
            v4 = ring_verts[r_idx + 1][s_idx]
            face = bm.faces.new((v1, v2, v3, v4))
            # Anillos dorados decorativos en los tercios del fuste
            face.material_index = 2 if (r_idx in (17, 18, 36, 37)) else 1

    # Cerrar tapas del fuste
    f_bot = bm.faces.new(list(reversed(ring_verts[0])))
    f_bot.material_index = 1
    f_top = bm.faces.new(ring_verts[-1])
    f_top.material_index = 1

    # Collarino y Capitel Corintio/Compuesto con volutas
    add_cylinder_to_bmesh(bm, 1.05, 1.12, 0.25, segments=24, center=(0.0, 0.0, 14.05), mat_index=2)
    add_cylinder_to_bmesh(bm, 0.96, 1.48, 1.25, segments=20, center=(0.0, 0.0, 14.80), mat_index=1)
    for vx in (-1.15, 1.15):
        for vy in (-1.15, 1.15):
            add_cylinder_to_bmesh(
                bm, 0.32, 0.32, 0.45, segments=14,
                center=(vx, vy, 15.32), rot_euler=(math.pi * 0.5, 0.0, math.pi * 0.25), mat_index=2
            )
    add_box_to_bmesh(bm, (3.0, 3.0, 0.45), (0.0, 0.0, 15.72), mat_index=0)

    return finalize_mesh_object("ColumnaSalomonica", bm, mats, col, bevel_width=0.025, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# 3. BalconHierroForjado (10 studs ancho x 4 studs vuelo)
# -----------------------------------------------------------------------------

def generate_balcon_hierro_forjado(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Balcón colonial quiteño con ménsulas de cedro tallado, losa moldurada y forja artística."""
    bm = bmesh.new()
    mats = [palette["cedro_oscuro"], palette["sillar_andino"], palette["hierro_forjado"], palette["bronce_viejo"]]

    width = 10.0
    proj = 3.8
    deck_z = 2.2

    # 4 Ménsulas escalonadas de cedro tallado (canecillos de soporte)
    for mx in (-4.1, -1.4, 1.4, 4.1):
        add_box_to_bmesh(bm, (0.55, proj * 0.92, 0.65), (mx, proj * 0.46, deck_z - 0.52), mat_index=0)
        add_box_to_bmesh(bm, (0.50, proj * 0.62, 0.55), (mx, proj * 0.31, deck_z - 1.05), mat_index=0)
        add_cylinder_to_bmesh(
            bm, 0.28, 0.28, 0.56, segments=14,
            center=(mx, proj * 0.85, deck_z - 0.55), rot_euler=(0.0, math.pi * 0.5, 0.0), mat_index=0
        )

    # Losa de piedra sillar con goterón perimetral
    add_box_to_bmesh(bm, (width, proj, 0.42), (0.0, proj * 0.5, deck_z), mat_index=1)
    add_box_to_bmesh(bm, (width + 0.35, proj + 0.20, 0.18), (0.0, proj * 0.5 + 0.08, deck_z + 0.22), mat_index=1)

    # Barandal perimetral de hierro forjado negro con nudos de bronce
    rail_h = 3.6
    z_bot = deck_z + 0.45
    z_top = deck_z + rail_h

    # Pasamanos y travesaños inferiores (frente y laterales)
    add_box_to_bmesh(bm, (width, 0.16, 0.14), (0.0, proj - 0.15, z_bot), mat_index=2)
    add_box_to_bmesh(bm, (width + 0.2, 0.22, 0.18), (0.0, proj - 0.15, z_top), mat_index=2)
    for side in (-1.0, 1.0):
        sx = side * (width * 0.5 - 0.12)
        add_box_to_bmesh(bm, (0.16, proj - 0.15, 0.14), (sx, (proj - 0.15) * 0.5, z_bot), mat_index=2)
        add_box_to_bmesh(bm, (0.22, proj - 0.10, 0.18), (sx, (proj - 0.10) * 0.5, z_top), mat_index=2)
        # Postes esquineros con remate de pomo de bronce
        add_box_to_bmesh(bm, (0.24, 0.24, rail_h + 0.2), (sx, proj - 0.15, deck_z + rail_h * 0.5 + 0.1), mat_index=2)
        add_cylinder_to_bmesh(bm, 0.22, 0.05, 0.35, segments=12, center=(sx, proj - 0.15, z_top + 0.26), mat_index=3)

    # Barrotes frontales y laterales con collarín central forjado
    bar_h = z_top - z_bot
    bar_mid = 0.5 * (z_top + z_bot)
    num_front = 17
    for i in range(num_front):
        bx = -((width - 0.8) * 0.5) + i * ((width - 0.8) / (num_front - 1))
        add_cylinder_to_bmesh(bm, 0.055, 0.055, bar_h, segments=10, center=(bx, proj - 0.15, bar_mid), mat_index=2)
        if i % 2 == 1:
            add_cylinder_to_bmesh(bm, 0.13, 0.13, 0.16, segments=12, center=(bx, proj - 0.15, bar_mid), mat_index=3)

    for side in (-1.0, 1.0):
        sx = side * (width * 0.5 - 0.12)
        for j in range(1, 6):
            by = j * ((proj - 0.35) / 6.0)
            add_cylinder_to_bmesh(bm, 0.055, 0.055, bar_h, segments=10, center=(sx, by, bar_mid), mat_index=2)

    return finalize_mesh_object("BalconHierroForjado", bm, mats, col, bevel_width=0.018, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# 4. MuroPiedraVolcanica (16 studs ancho x 14 studs alto x 2.4 studs espesor)
# -----------------------------------------------------------------------------

def generate_muro_piedra_volcanica(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Módulo de muro colonial de piedra volcánica con zócalo, sillares almohadillados y cornisa."""
    bm = bmesh.new()
    mats = [palette["andesita_oscura"], palette["sillar_andino"]]

    width = 16.0
    height = 14.0
    thick = 2.2

    # Núcleo estructural con mortero retraído
    add_box_to_bmesh(bm, (width, thick, height), (0.0, 0.0, height * 0.5), mat_index=0)
    # Zócalo inferior de basalto tallado
    add_box_to_bmesh(bm, (width + 0.2, thick + 0.35, 2.4), (0.0, 0.0, 1.2), mat_index=0)

    # Hiladas de sillares almohadillados en ambas caras (aparejo isódomo alternado)
    courses = 7
    course_z0 = 2.55
    course_h = (height - 3.6) / courses
    for row in range(courses):
        cz = course_z0 + (row + 0.5) * course_h
        num_blocks = 6 if (row % 2 == 0) else 7
        block_w = width / num_blocks
        for b_idx in range(num_blocks):
            bx = -width * 0.5 + (b_idx + 0.5) * block_w
            actual_w = block_w - 0.12
            actual_h = course_h - 0.10
            for face_sign in (-1.0, 1.0):
                add_box_to_bmesh(
                    bm,
                    (actual_w, 0.24, actual_h),
                    (bx, face_sign * (thick * 0.5 + 0.08), cz),
                    mat_index=1,
                )

    # Cornisa superior escalonada
    add_box_to_bmesh(bm, (width + 0.3, thick + 0.45, 0.55), (0.0, 0.0, height - 0.65), mat_index=1)
    add_box_to_bmesh(bm, (width + 0.5, thick + 0.80, 0.55), (0.0, 0.0, height - 0.15), mat_index=0)

    return finalize_mesh_object("MuroPiedraVolcanica", bm, mats, col, bevel_width=0.035, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# 5. TejadoTejaTerracota (16 studs ancho x 12 studs faldón inclinado)
# -----------------------------------------------------------------------------

def generate_tejado_teja_terracota(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Módulo de cubierta colonial con entablado, canecillos de cedro y teja árabe curva (canal y cobija)."""
    bm = bmesh.new()
    mats = [palette["cedro_oscuro"], palette["teja_terracota"]]

    width = 16.0
    run_y = 11.0
    rise_z = 4.2
    pitch = math.atan2(rise_z, run_y)
    slope_len = math.hypot(run_y, rise_z)

    # Tablazón estructural de cedro bajo las tejas
    mid_y = run_y * 0.5
    mid_z = 1.2 + rise_z * 0.5
    add_box_to_bmesh(
        bm, (width, slope_len, 0.32),
        (0.0, mid_y, mid_z), rot_euler=(pitch, 0.0, 0.0), mat_index=0
    )

    # Viga solera y 9 canecillos / vigas de alero sobresalientes
    num_rafters = 9
    for r_i in range(num_rafters):
        rx = -width * 0.5 + 0.8 + r_i * ((width - 1.6) / (num_rafters - 1))
        add_box_to_bmesh(
            bm, (0.38, slope_len + 1.8, 0.45),
            (rx, mid_y - 0.65, mid_z - 0.36), rot_euler=(pitch, 0.0, 0.0), mat_index=0
        )

    # Hiladas de teja árabe (cobijas curvas semicilíndricas solapadas)
    cols = 18
    rows = 7
    col_step = (width - 0.6) / cols
    row_step = slope_len / rows

    for r_idx in range(rows):
        s_dist = (r_idx + 0.5) * row_step
        ty = -0.3 + math.cos(pitch) * s_dist
        tz = 1.38 + math.sin(pitch) * s_dist
        for c_idx in range(cols):
            tx = -(width - 0.6) * 0.5 + (c_idx + 0.5) * col_step
            # Teja cobija superior ligeramente troncocónica
            add_cylinder_to_bmesh(
                bm,
                radius_bottom=0.34,
                radius_top=0.27,
                depth=row_step * 1.12,
                segments=10,
                center=(tx, ty, tz + 0.14),
                rot_euler=(pitch - math.pi * 0.5, 0.0, 0.0),
                mat_index=1,
            )

    # Cumbrera superior de teja maestra
    add_cylinder_to_bmesh(
        bm, 0.45, 0.45, width + 0.2, segments=12,
        center=(0.0, run_y - 0.15, 1.45 + rise_z),
        rot_euler=(0.0, math.pi * 0.5, 0.0),
        mat_index=1,
    )

    return finalize_mesh_object("TejadoTejaTerracota", bm, mats, col, bevel_width=0.015, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# 6. PortadaBarroca (22 studs ancho x 28 studs alto, portada monumental quiteña)
# -----------------------------------------------------------------------------

def generate_portada_barroca(palette: dict, col: bpy.types.Collection, offset_x: float = 0.0) -> bpy.types.Object:
    """Portada barroca monumental con jambas, portón de cedro claveteado, columnas y frontón quebrado."""
    bm = bmesh.new()
    mats = [
        palette["andesita_oscura"],
        palette["sillar_andino"],
        palette["cedro_oscuro"],
        palette["bronce_viejo"],
    ]

    # Respaldo de sillería y zócalo volcánico
    add_box_to_bmesh(bm, (22.0, 3.0, 22.0), (0.0, 0.0, 11.0), mat_index=1)
    add_box_to_bmesh(bm, (22.8, 3.6, 3.2), (0.0, 0.2, 1.6), mat_index=0)

    # Portón central de cedro claveteado en arco (ancho 10, alto 16)
    add_box_to_bmesh(bm, (10.0, 0.8, 15.6), (0.0, 1.35, 8.0), mat_index=2)
    add_box_to_bmesh(bm, (0.28, 1.0, 15.6), (0.0, 1.45, 8.0), mat_index=2)
    # Casetones y clavos de bronce coloniales
    for px in (-2.5, 2.5):
        for pz in (3.5, 7.2, 10.9):
            add_box_to_bmesh(bm, (3.4, 0.25, 2.6), (px, 1.72, pz), mat_index=2)
            for nx in (-1.1, 0.0, 1.1):
                for nz in (-0.8, 0.8):
                    add_cylinder_to_bmesh(
                        bm, 0.14, 0.06, 0.18, segments=8,
                        center=(px + nx, 1.88, pz + nz),
                        rot_euler=(-math.pi * 0.5, 0.0, 0.0),
                        mat_index=3,
                    )

    # Jambas escalonadas y arquivolta de piedra tallada
    for side in (-1.0, 1.0):
        add_box_to_bmesh(bm, (1.6, 1.4, 12.5), (side * 5.6, 1.7, 6.25), mat_index=0)
    for i in range(11):
        theta = (i + 0.5) * (math.pi / 11.0)
        ax = math.cos(theta) * 5.6
        az = 12.2 + math.sin(theta) * 5.6
        is_key = (i == 5)
        add_box_to_bmesh(
            bm,
            (1.55, 1.6 if is_key else 1.35, 1.9 if is_key else 1.5),
            (ax, 1.85, az),
            rot_euler=(0.0, math.pi * 0.5 - theta, 0.0),
            mat_index=0 if is_key else 1,
        )

    # 4 Columnas barrocas anilladas flanqueando la portada sobre pedestales altos
    for cx in (-9.4, -7.0, 7.0, 9.4):
        add_box_to_bmesh(bm, (1.9, 2.0, 3.6), (cx, 2.1, 1.8), mat_index=0)
        add_cylinder_to_bmesh(bm, 0.68, 0.60, 14.2, segments=20, center=(cx, 2.2, 10.7), mat_index=1)
        for ring_z in (5.8, 9.2, 12.6, 16.0):
            add_cylinder_to_bmesh(bm, 0.78, 0.78, 0.35, segments=20, center=(cx, 2.2, ring_z), mat_index=3)
        add_box_to_bmesh(bm, (1.7, 1.7, 1.1), (cx, 2.2, 18.2), mat_index=1)

    # Entablamento moldurado sobresaliente
    add_box_to_bmesh(bm, (23.2, 4.2, 1.4), (0.0, 0.7, 19.5), mat_index=1)
    add_box_to_bmesh(bm, (24.0, 4.8, 1.1), (0.0, 0.9, 20.75), mat_index=0)

    # Frontón quebrado barroco, hornacina central y cruz de remate
    for side in (-1.0, 1.0):
        add_box_to_bmesh(
            bm, (7.6, 3.4, 1.4),
            (side * 6.2, 0.6, 22.8),
            rot_euler=(0.0, side * math.radians(24.0), 0.0),
            mat_index=0,
        )
    # Templete central de remate y cruz monumental
    add_box_to_bmesh(bm, (6.4, 3.2, 5.2), (0.0, 0.6, 23.6), mat_index=1)
    add_box_to_bmesh(bm, (7.2, 3.8, 0.8), (0.0, 0.8, 26.5), mat_index=0)
    add_box_to_bmesh(bm, (0.55, 0.55, 3.4), (0.0, 0.8, 28.4), mat_index=0)
    add_box_to_bmesh(bm, (2.1, 0.55, 0.55), (0.0, 0.8, 29.1), mat_index=0)

    return finalize_mesh_object("PortadaBarroca", bm, mats, col, bevel_width=0.04, location=(offset_x, 0.0, 0.0))


# -----------------------------------------------------------------------------
# Exportación Individual (.glb / .fbx) para Roblox Studio
# -----------------------------------------------------------------------------

def export_kit_assets(objects: list, out_dir: str, fmt: str) -> None:
    """Exporta cada pieza centrada en su propio pivote (0,0,0) a .glb y/o .fbx."""
    os.makedirs(out_dir, exist_ok=True)

    for obj in objects:
        saved_loc = obj.location.copy()
        obj.location = Vector((0.0, 0.0, 0.0))

        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

        tri_count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        if tri_count > 10000:
            print(f"[WARN] {obj.name} supera el límite de 10k tris de Roblox ({tri_count} tris).")

        if fmt in ("glb", "both"):
            glb_path = os.path.join(out_dir, f"{obj.name}.glb")
            bpy.ops.export_scene.gltf(
                filepath=glb_path,
                use_selection=True,
                export_format="GLB",
                export_apply=True,
                export_yup=True,
            )
            print(f"[OK] Exportado GLB: {glb_path} ({tri_count} tris)")

        if fmt in ("fbx", "both"):
            fbx_path = os.path.join(out_dir, f"{obj.name}.fbx")
            bpy.ops.export_scene.fbx(
                filepath=fbx_path,
                use_selection=True,
                apply_scale_options="FBX_SCALE_ALL",
                axis_forward="-Z",
                axis_up="Y",
                mesh_smooth_type="FACE",
                path_mode="AUTO",
            )
            print(f"[OK] Exportado FBX: {fbx_path} ({tri_count} tris)")

        obj.location = saved_loc


def parse_cli_args() -> argparse.Namespace:
    """Extrae argumentos pasados tras '--' al invocar Blender por CLI."""
    argv = sys.argv
    custom_args = argv[argv.index("--") + 1 :] if "--" in argv else []
    parser = argparse.ArgumentParser(description="Generador del Kit Modular Colonial Quiteño")
    parser.add_argument(
        "--output",
        type=str,
        default=os.path.join(os.path.dirname(__file__), "exports"),
        help="Carpeta destino para exportar los modelos .glb / .fbx",
    )
    parser.add_argument(
        "--format",
        choices=("glb", "fbx", "both", "none"),
        default="both",
        help="Formato de exportación para Roblox Studio",
    )
    return parser.parse_args(custom_args)


def main() -> None:
    args = parse_cli_args()
    clear_scene()

    kit_collection = get_or_create_collection("ColonialKit_Quito")
    palette = build_palette()

    generated = [
        generate_arco_colonial(palette, kit_collection, offset_x=-50.0),
        generate_columna_salomonica(palette, kit_collection, offset_x=-30.0),
        generate_balcon_hierro_forjado(palette, kit_collection, offset_x=-14.0),
        generate_muro_piedra_volcanica(palette, kit_collection, offset_x=6.0),
        generate_tejado_teja_terracota(palette, kit_collection, offset_x=28.0),
        generate_portada_barroca(palette, kit_collection, offset_x=54.0),
    ]

    if args.format != "none":
        export_kit_assets(generated, os.path.abspath(args.output), args.format)

    print(f"[COMPLETADO] Kit Colonial Quiteño generado ({len(generated)} piezas modulares).")


if __name__ == "__main__":
    main()
