"""
build_shop_npcs.py — Modelado 3D de 3 Vendedores de Tiendas en Blender 5.3.0 (Regla Anti-Blanco).
Exporta 3 modelos .glb multi-objeto (Head, Torso, Arms, Legs, Accessories) con altura 1.70-1.74 m,
pivote en Z = 0, < 9.000 triángulos por sub-objeto (12.000-24.000 total) y texturas PNG 256x256 empacadas:
  1. assets/exports/NPC_PotionVendor.glb  — Chamán Oscuro (La Botica Oscura)
  2. assets/exports/NPC_WeaponVendor.glb  — Espadachín Vendado y Encadenado (La Forja del Cazador)
  3. assets/exports/NPC_ShieldVendor.glb  — Monja Gótica (Armería Andina, vestimenta cerrada apta Roblox)

Genera 4 renders de Auto-QA visual en assets/previews/:
  - npc_potions_preview.png
  - npc_weapons_preview.png
  - npc_shields_preview.png
  - npcs_lineup_preview.png
"""

from __future__ import annotations

import hashlib
import json
import math
import random
import sys
from pathlib import Path
from typing import Sequence

import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import roblox_utils as ru


def create_rune_bandage_material(name: str, base_hex: str, rune_hex: str) -> bpy.types.Material:
    """Genera textura PNG 256x256 empacada con bandas de vendas oscuras e inscripciones carmesí estilizadas."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    size = 256
    img_name = f"Tex_{name}"
    img = bpy.data.images.new(name=img_name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    br, bg, bb = ru.hex_to_srgb(base_hex)
    rr, rg, rb = ru.hex_to_srgb(rune_hex)
    rng = random.Random(int(hashlib.md5(name.encode()).hexdigest()[:8], 16))

    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        band_edge = (y % 28) < 2
        rune_row = 7 <= (y % 28) <= 21
        for x in range(size):
            n = rng.uniform(-0.035, 0.035)
            r, g, b = br + n, bg + n, bb + n
            if band_edge:
                r *= 0.62
                g *= 0.62
                b *= 0.62
            elif rune_row:
                # Glifos estilizados tipo sellos/runas en cada venda
                cell_x = (x + (y // 28) * 13) % 24
                cell_y = (y % 28) - 7
                is_glyph = (
                    (cell_x in (4, 5) and 2 <= cell_y <= 12)
                    or (cell_y in (3, 4) and 4 <= cell_x <= 15)
                    or (cell_x in (11, 12) and 5 <= cell_y <= 13)
                    or (cell_y in (9, 10) and 6 <= cell_x <= 16)
                )
                if is_glyph:
                    r, g, b = rr + n * 0.5, rg + n * 0.5, rb + n * 0.5
            pixels[idx] = min(1.0, max(0.0, r))
            pixels[idx + 1] = min(1.0, max(0.0, g))
            pixels[idx + 2] = min(1.0, max(0.0, b))
            pixels[idx + 3] = 1.0
            idx += 4

    img.pixels.foreach_set(pixels)
    img.pack()

    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = img
    nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.84
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


class OrganicBuilder:
    """Constructor BMesh orgánico multi-material para personajes estilizados."""

    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.materials: list[bpy.types.Material] = []
        self._mat_index: dict[str, int] = {}

    def mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._mat_index:
            self._mat_index[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._mat_index[mat.name]

    def _assign(self, faces: Sequence[bmesh.types.BMFace], mat: bpy.types.Material) -> None:
        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx

    def add_sphere(
        self,
        center: tuple[float, float, float],
        radius: float,
        mat: bpy.types.Material,
        scale_xyz: tuple[float, float, float] = (1.0, 1.0, 1.0),
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
        u_seg: int = 16,
        v_seg: int = 12,
    ) -> None:
        ms = Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0))
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=u_seg, v_segments=v_seg, radius=radius, matrix=mt @ mr @ ms)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign(faces, mat)

    def add_box(
        self,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        ms = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mt @ mr @ ms)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign(faces, mat)

    def add_loft(
        self,
        rings: Sequence[tuple[Vector, float, float]],
        segments: int,
        mat: bpy.types.Material,
        cap_bottom: bool = True,
        cap_top: bool = True,
        pleat_amp: float = 0.0,
        pleat_freq: int = 8,
    ) -> None:
        """Crea una malla orgánica suave a partir de anillos (centro, radio_x, radio_y)."""
        ring_verts: list[list[bmesh.types.BMVert]] = []
        for r_i, (center, rx, ry) in enumerate(rings):
            rv: list[bmesh.types.BMVert] = []
            for s in range(segments):
                ang = (2.0 * math.pi * s) / segments
                mod = 1.0 + pleat_amp * math.sin(ang * pleat_freq + r_i * 0.25)
                vx = center.x + math.cos(ang) * rx * mod
                vy = center.y + math.sin(ang) * ry * mod
                rv.append(self.bm.verts.new((vx, vy, center.z)))
            ring_verts.append(rv)

        faces: list[bmesh.types.BMFace] = []
        for i in range(len(ring_verts) - 1):
            r0 = ring_verts[i]
            r1 = ring_verts[i + 1]
            for s in range(segments):
                sn = (s + 1) % segments
                faces.append(self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s])))

        if cap_bottom and ring_verts:
            faces.append(self.bm.faces.new(list(reversed(ring_verts[0]))))
        if cap_top and ring_verts:
            faces.append(self.bm.faces.new(ring_verts[-1]))

        self._assign(faces, mat)

    def add_open_veil(
        self,
        rings: Sequence[tuple[Vector, float, float]],
        segments: int,
        mat: bpy.types.Material,
        start_deg: float = -25.0,
        end_deg: float = 205.0,
        thickness: float = 0.014,
    ) -> None:
        """Crea un velo abierto al frente (-Y) para que el rostro, ojos y flequillo queden 100% visibles."""
        outer_rings: list[list[bmesh.types.BMVert]] = []
        inner_rings: list[list[bmesh.types.BMVert]] = []
        for center, rx, ry in rings:
            r_out: list[bmesh.types.BMVert] = []
            r_in: list[bmesh.types.BMVert] = []
            for s in range(segments + 1):
                t = s / segments
                ang = math.radians(start_deg + (end_deg - start_deg) * t)
                ca, sa = math.cos(ang), math.sin(ang)
                r_out.append(self.bm.verts.new((center.x + ca * rx, center.y + sa * ry, center.z)))
                r_in.append(self.bm.verts.new((center.x + ca * max(0.02, rx - thickness), center.y + sa * max(0.02, ry - thickness), center.z)))
            outer_rings.append(r_out)
            inner_rings.append(r_in)

        faces: list[bmesh.types.BMFace] = []
        for i in range(len(outer_rings) - 1):
            o0, o1 = outer_rings[i], outer_rings[i + 1]
            in0, in1 = inner_rings[i], inner_rings[i + 1]
            for s in range(segments):
                faces.append(self.bm.faces.new((o0[s], o0[s + 1], o1[s + 1], o1[s])))
                faces.append(self.bm.faces.new((in0[s + 1], in0[s], in1[s], in1[s + 1])))
            # Bordes frontales del velo cerrados con grosor
            faces.append(self.bm.faces.new((in0[0], o0[0], o1[0], in1[0])))
            faces.append(self.bm.faces.new((o0[-1], in0[-1], in1[-1], o1[-1])))
        self._assign(faces, mat)

    def add_tube_along_points(
        self,
        points: Sequence[tuple[Vector, float]],
        segments: int,
        mat: bpy.types.Material,
        flatten_y: float = 1.0,
    ) -> None:
        """Extruye un tubo orgánico suave a lo largo de una curva 3D (ideal para rastas, mechones, brazos, vendas)."""
        if len(points) < 2:
            return
        ring_verts: list[list[bmesh.types.BMVert]] = []
        n_pts = len(points)
        for i, (pt, rad) in enumerate(points):
            if i == 0:
                tangent = (points[1][0] - pt).normalized()
            elif i == n_pts - 1:
                tangent = (pt - points[i - 1][0]).normalized()
            else:
                tangent = (points[i + 1][0] - points[i - 1][0]).normalized()
            if tangent.length < 1e-5:
                tangent = Vector((0.0, 0.0, -1.0))

            ref = Vector((0.0, 1.0, 0.0)) if abs(tangent.y) < 0.9 else Vector((1.0, 0.0, 0.0))
            side = tangent.cross(ref).normalized()
            up = side.cross(tangent).normalized()

            rv: list[bmesh.types.BMVert] = []
            for s in range(segments):
                ang = (2.0 * math.pi * s) / segments
                offset = side * (math.cos(ang) * rad) + up * (math.sin(ang) * rad * flatten_y)
                rv.append(self.bm.verts.new(pt + offset))
            ring_verts.append(rv)

        faces: list[bmesh.types.BMFace] = []
        for i in range(len(ring_verts) - 1):
            r0 = ring_verts[i]
            r1 = ring_verts[i + 1]
            for s in range(segments):
                sn = (s + 1) % segments
                faces.append(self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s])))
        faces.append(self.bm.faces.new(list(reversed(ring_verts[0]))))
        faces.append(self.bm.faces.new(ring_verts[-1]))
        self._assign(faces, mat)

    def add_torus_ring(
        self,
        center: Vector,
        major_r: float,
        minor_r: float,
        major_seg: int,
        minor_seg: int,
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(center)
        xf = mt @ mr

        rings: list[list[bmesh.types.BMVert]] = []
        for i in range(major_seg):
            theta = (2.0 * math.pi * i) / major_seg
            ct, st = math.cos(theta), math.sin(theta)
            ring: list[bmesh.types.BMVert] = []
            for j in range(minor_seg):
                phi = (2.0 * math.pi * j) / minor_seg
                cp, sp = math.cos(phi), math.sin(phi)
                r = major_r + minor_r * cp
                p = xf @ Vector((r * ct, r * st, minor_r * sp))
                ring.append(self.bm.verts.new(p))
            rings.append(ring)

        faces: list[bmesh.types.BMFace] = []
        for i in range(major_seg):
            inext = (i + 1) % major_seg
            for j in range(minor_seg):
                jnext = (j + 1) % minor_seg
                faces.append(self.bm.faces.new((rings[i][j], rings[inext][j], rings[inext][jnext], rings[i][jnext])))
        self._assign(faces, mat)

    def add_chain(
        self,
        start: Vector,
        end: Vector,
        sag: float,
        link_count: int,
        mat: bpy.types.Material,
        link_r: float = 0.022,
    ) -> None:
        """Cadena metálica real con eslabones alternados a 90°."""
        for i in range(link_count):
            t = i / max(1, link_count - 1)
            pos = start.lerp(end, t)
            pos.z -= sag * 4.0 * t * (1.0 - t)
            rot_y = math.radians(90) if (i % 2 == 0) else 0.0
            self.add_torus_ring(pos, link_r, link_r * 0.28, 10, 6, mat, rot_euler=(math.radians(90), rot_y, 0.0))

    def finalize(self, col: bpy.types.Collection, uv_scale: float = 2.0, smooth: bool = True) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for m in self.materials:
            mesh.materials.append(m)

        obj = bpy.data.objects.new(self.name, mesh)
        ru.link_object(obj, col)
        ru.ensure_box_uvs(obj, uv_scale=uv_scale)
        ru.set_smooth_shading(obj, smooth)
        return obj


def _add_stylized_head_base(
    b: OrganicBuilder,
    z_center: float,
    skin_mat: bpy.types.Material,
    eye_mat: bpy.types.Material,
    lip_mat: bpy.types.Material,
    with_brows: bool = True,
) -> None:
    """Cabeza humana estilizada con cráneo, mandíbula, nariz, ojos y labios."""
    # Cráneo + mandíbula esculpida
    b.add_sphere((0.0, 0.0, z_center + 0.02), 0.108, skin_mat, scale_xyz=(0.88, 0.96, 1.08), u_seg=18, v_seg=14)
    b.add_sphere((0.0, -0.022, z_center - 0.055), 0.072, skin_mat, scale_xyz=(0.82, 0.85, 0.92), u_seg=14, v_seg=10)
    # Cuello
    b.add_loft(
        [
            (Vector((0.0, 0.005, z_center - 0.19)), 0.052, 0.052),
            (Vector((0.0, 0.002, z_center - 0.13)), 0.048, 0.048),
            (Vector((0.0, 0.0, z_center - 0.08)), 0.052, 0.050),
        ],
        12,
        skin_mat,
    )
    # Nariz
    b.add_sphere((0.0, -0.102, z_center - 0.005), 0.016, skin_mat, scale_xyz=(0.72, 1.1, 1.25), u_seg=10, v_seg=8)
    # Labios
    b.add_sphere((0.0, -0.094, z_center - 0.052), 0.024, lip_mat, scale_xyz=(1.2, 0.55, 0.42), u_seg=10, v_seg=8)
    # Ojos
    for side in (-1.0, 1.0):
        b.add_sphere((side * 0.036, -0.092, z_center + 0.015), 0.015, eye_mat, scale_xyz=(1.15, 0.7, 0.65), u_seg=10, v_seg=8)
        if with_brows:
            b.add_box((side * 0.038, -0.096, z_center + 0.038), (0.038, 0.012, 0.009), lip_mat, rot_euler=(0.0, side * math.radians(-8), 0.0))


# ======================================================================================
# 1. NPC_PotionVendor.glb — Chamán Oscuro (La Botica Oscura, altura ~1.72 m)
# ======================================================================================
def build_potion_vendor(col: bpy.types.Collection) -> list[bpy.types.Object]:
    m_skin = ru.create_pbr_material("PV_Skin", "#5A3C2E", roughness=0.68, grain=0.04)
    m_paint_w = ru.create_pbr_material("PV_SkullPaintWhite", "#DDD8CE", roughness=0.78, grain=0.04)
    m_paint_b = ru.create_pbr_material("PV_SkullPaintBlack", "#1A181C", roughness=0.82, grain=0.04)
    m_dreads = ru.create_pbr_material("PV_Dreadlocks", "#1E1614", roughness=0.82, grain=0.05)
    m_red_bead = ru.create_pbr_material("PV_RedBeads", "#B81D24", roughness=0.35, coat_weight=0.4, grain=0.03)
    m_gold = ru.create_pbr_material("PV_GoldRings", "#C9A24B", metallic=0.88, roughness=0.32, grain=0.03)
    m_coat = ru.create_pbr_material("PV_DarkCoat", "#1B191E", roughness=0.88, grain=0.025)
    m_shirt = ru.create_pbr_material("PV_WornShirt", "#B9B0A0", roughness=0.86, grain=0.05)
    m_bone = ru.create_pbr_material("PV_SkullBone", "#D8CEBC", roughness=0.66, grain=0.05)
    m_leather = ru.create_pbr_material("PV_LeatherSash", "#593221", roughness=0.72, grain=0.05)
    m_metal = ru.create_pbr_material("PV_WornMetal", "#56585E", metallic=0.82, roughness=0.42, grain=0.04)
    m_boots = ru.create_pbr_material("PV_DarkBoots", "#1E1B1A", roughness=0.78, grain=0.05)
    m_eye = ru.create_pbr_material("PV_Eyes", "#DCE6F0", roughness=0.25, emission_color="#B8D0E8", emission_strength=0.6)

    # --- 1. Head ---
    b_head = OrganicBuilder("Head")
    hz = 1.56
    _add_stylized_head_base(b_head, hz, m_skin, m_eye, m_paint_b, with_brows=False)
    # Pintura ritual estilo calavera (blanco en frente/pómulos, negro alrededor de ojos)
    b_head.add_sphere((0.0, -0.090, hz + 0.045), 0.058, m_paint_w, scale_xyz=(1.15, 0.35, 0.65), u_seg=14, v_seg=10)
    for side in (-1.0, 1.0):
        b_head.add_sphere((side * 0.042, -0.088, hz - 0.025), 0.042, m_paint_w, scale_xyz=(0.95, 0.42, 0.95), u_seg=12, v_seg=8)
        b_head.add_sphere((side * 0.036, -0.095, hz + 0.015), 0.024, m_paint_b, scale_xyz=(1.18, 0.35, 0.85), u_seg=12, v_seg=8)
        # Aros dorados grandes en las orejas
        b_head.add_torus_ring(Vector((side * 0.098, -0.01, hz - 0.045)), 0.028, 0.007, 12, 6, m_gold, rot_euler=(0.0, math.radians(90), 0.0))

    # Abundantes rastas largas cayendo por hombros, pecho y espalda + cuentas rojas y aros dorados
    dread_angles = [
        (-0.85, -0.35, 1.08, True), (-0.65, -0.45, 1.02, True), (-0.42, -0.55, 1.12, True),
        (0.42, -0.55, 1.10, True), (0.65, -0.45, 1.00, True), (0.85, -0.35, 1.06, True),
        (-0.98, 0.0, 1.04, False), (-0.90, 0.35, 0.96, False), (-0.62, 0.68, 0.94, False),
        (-0.28, 0.85, 0.92, False), (0.0, 0.90, 0.90, False), (0.28, 0.85, 0.92, False),
        (0.62, 0.68, 0.95, False), (0.90, 0.35, 0.98, False), (0.98, 0.0, 1.04, False),
    ]
    for idx_d, (dx, dy, end_z, front_lock) in enumerate(dread_angles):
        p0 = Vector((dx * 0.095, dy * 0.095, hz + 0.095))
        p1 = Vector((dx * 0.145, dy * 0.145, hz + 0.02))
        spread = 0.21 if front_lock else 0.18
        p2 = Vector((dx * spread, dy * spread - (0.04 if front_lock else -0.02), (hz + end_z) * 0.5))
        p3 = Vector((dx * (spread + 0.02), dy * (spread + 0.01) - (0.05 if front_lock else -0.03), end_z))
        b_head.add_tube_along_points([(p0, 0.022), (p1, 0.020), (p2, 0.017), (p3, 0.010)], 8, m_dreads)
        # Cuentas rojas y aros dorados en las rastas frontales
        if front_lock:
            b_head.add_sphere((p2.x, p2.y, p2.z + 0.04), 0.021, m_red_bead, u_seg=10, v_seg=8)
            b_head.add_torus_ring(Vector((p2.x, p2.y, p2.z - 0.03)), 0.019, 0.005, 10, 6, m_gold)
            if idx_d % 2 == 0:
                b_head.add_sphere((p3.x, p3.y, p3.z + 0.04), 0.018, m_red_bead, u_seg=8, v_seg=6)
    # Casquete superior de cabello
    b_head.add_sphere((0.0, 0.008, hz + 0.045), 0.114, m_dreads, scale_xyz=(0.94, 1.02, 0.85), u_seg=16, v_seg=10)
    head_obj = b_head.finalize(col)

    # --- 2. Torso ---
    b_torso = OrganicBuilder("Torso")
    # Camisa desgastada interior (cerrada y modesta)
    b_torso.add_loft(
        [
            (Vector((0.0, 0.0, 0.88)), 0.145, 0.105),
            (Vector((0.0, 0.0, 1.08)), 0.155, 0.115),
            (Vector((0.0, 0.0, 1.30)), 0.185, 0.125),
            (Vector((0.0, 0.0, 1.41)), 0.145, 0.100),
        ],
        16,
        m_shirt,
    )
    # Abrigo largo oscuro rasgado con cuello ancho abierto en capas sobre los hombros
    b_torso.add_loft(
        [
            (Vector((0.0, 0.02, 0.82)), 0.215, 0.145),
            (Vector((0.0, 0.015, 1.06)), 0.200, 0.140),
            (Vector((0.0, 0.01, 1.34)), 0.245, 0.155),
            (Vector((0.0, 0.02, 1.44)), 0.200, 0.130),
        ],
        18,
        m_coat,
        pleat_amp=0.035,
        pleat_freq=10,
    )
    # Solapas anchas del cuello del abrigo
    for side in (-1.0, 1.0):
        b_torso.add_box(
            (side * 0.175, -0.055, 1.385), (0.14, 0.055, 0.18), m_coat,
            rot_euler=(math.radians(15), side * math.radians(28), side * math.radians(-22)),
        )
    torso_obj = b_torso.finalize(col)

    # --- 3. Arms ---
    b_arms = OrganicBuilder("Arms")
    for side in (-1.0, 1.0):
        sh = Vector((side * 0.22, 0.0, 1.35))
        el = Vector((side * 0.30, 0.01, 1.08))
        wr = Vector((side * 0.34, -0.04, 0.83))
        ha = Vector((side * 0.35, -0.05, 0.74))
        # Manga amplia oscura hasta muñeca + hombro redondeado
        b_arms.add_sphere((sh.x, sh.y, sh.z), 0.072, m_coat, u_seg=12, v_seg=8)
        b_arms.add_tube_along_points([(sh, 0.072), (el, 0.068), (wr, 0.058)], 12, m_coat)
        # Brazalete de cuero rojo-marrón en muñeca
        b_arms.add_tube_along_points([(wr + Vector((0, 0, 0.02)), 0.052), (wr - Vector((0, 0, 0.03)), 0.048)], 10, m_leather)
        # Mano estilizada unida a la muñeca
        b_arms.add_sphere((ha.x, ha.y, ha.z + 0.05), 0.042, m_skin, scale_xyz=(0.82, 0.65, 1.25), u_seg=10, v_seg=8)
    arms_obj = b_arms.finalize(col)

    # --- 4. Legs ---
    b_legs = OrganicBuilder("Legs")
    # Faldón del abrigo abierto cayendo hasta media pantorrilla
    b_legs.add_loft(
        [
            (Vector((0.0, 0.025, 0.30)), 0.28, 0.20),
            (Vector((0.0, 0.02, 0.58)), 0.24, 0.17),
            (Vector((0.0, 0.015, 0.86)), 0.21, 0.145),
        ],
        18,
        m_coat,
        cap_bottom=False,
        pleat_amp=0.055,
        pleat_freq=10,
    )
    # Piernas y botas oscuras apoyadas planas en Z = 0.0
    for side in (-1.0, 1.0):
        hip = Vector((side * 0.105, 0.0, 0.86))
        knee = Vector((side * 0.115, -0.01, 0.46))
        ankle = Vector((side * 0.120, 0.0, 0.10))
        b_legs.add_tube_along_points([(hip, 0.082), (knee, 0.065), (ankle, 0.054)], 12, m_boots)
        b_legs.add_box((side * 0.120, -0.045, 0.045), (0.105, 0.23, 0.09), m_boots)
    legs_obj = b_legs.finalize(col)

    # --- 5. Accessories ---
    b_acc = OrganicBuilder("Accessories")
    # Collar de cuentas rojas en el pecho
    n_beads = 20
    for i in range(n_beads):
        t = i / (n_beads - 1)
        ang = math.radians(-80 + 160 * t)
        bx = math.sin(ang) * 0.125
        bz = 1.39 - math.cos(ang) * 0.24
        by = -0.125 - math.cos(ang) * 0.025
        b_acc.add_sphere((bx, by, bz), 0.015, m_red_bead, u_seg=10, v_seg=8)
    # Cráneo tallado en hueso (#D8CEBC) en el centro del pecho
    b_acc.add_sphere((0.0, -0.155, 1.24), 0.058, m_bone, scale_xyz=(0.95, 0.78, 1.02), u_seg=14, v_seg=10)
    b_acc.add_box((0.0, -0.155, 1.185), (0.062, 0.052, 0.042), m_bone)
    for side in (-1.0, 1.0):
        b_acc.add_sphere((side * 0.022, -0.194, 1.24), 0.014, m_paint_b, u_seg=8, v_seg=6)
    b_acc.add_sphere((0.0, -0.196, 1.212), 0.009, m_paint_b, u_seg=8, v_seg=6)

    # Plumas oscuras en ambos hombros (estilo chamán)
    for side in (-1.0, 1.0):
        for f_i in range(5):
            ang_z = side * math.radians(15 + f_i * 14)
            fz = 1.38 - f_i * 0.032
            b_acc.add_box(
                (side * (0.25 + f_i * 0.015), 0.02 + f_i * 0.012, fz),
                (0.16, 0.018, 0.042),
                m_dreads,
                rot_euler=(math.radians(10), side * math.radians(-28 - f_i * 7), ang_z),
            )

    # Faja de cuero marrón (#593221) con aro metálico colgante y borla roja
    b_acc.add_loft(
        [
            (Vector((0.0, 0.0, 0.80)), 0.222, 0.155),
            (Vector((0.0, 0.0, 0.91)), 0.215, 0.150),
        ],
        18,
        m_leather,
    )
    b_acc.add_torus_ring(Vector((0.09, -0.165, 0.82)), 0.052, 0.012, 14, 8, m_metal, rot_euler=(math.radians(82), 0.0, math.radians(-18)))
    for c_i in range(3):
        b_acc.add_sphere((0.09, -0.165, 0.72 - c_i * 0.045), 0.018, m_bone, u_seg=8, v_seg=6)
    for b_i in range(6):
        b_acc.add_sphere((-0.09, -0.162, 0.78 - b_i * 0.036), 0.014, m_red_bead, u_seg=8, v_seg=6)

    acc_obj = b_acc.finalize(col)
    return [head_obj, torso_obj, arms_obj, legs_obj, acc_obj]


# ======================================================================================
# 2. NPC_WeaponVendor.glb — Espadachín Vendado y Encadenado (La Forja, altura ~1.74 m)
# ======================================================================================
def build_weapon_vendor(col: bpy.types.Collection) -> list[bpy.types.Object]:
    m_skin = ru.create_pbr_material("WV_PaleSkin", "#C8C6C2", roughness=0.62, grain=0.035)
    m_hair = ru.create_pbr_material("WV_JetHair", "#16161A", roughness=0.72, grain=0.04)
    m_bandage = create_rune_bandage_material("WV_RuneBandages", "#383539", "#8E1B20")
    m_crimson = ru.create_pbr_material("WV_CrimsonWrap", "#8E1B20", roughness=0.78, grain=0.045)
    m_chain = ru.create_pbr_material("WV_IronChain", "#383A40", metallic=0.85, roughness=0.38, grain=0.04)
    m_hakama = ru.create_pbr_material("WV_HakamaCharcoal", "#222326", roughness=0.88, grain=0.055)
    m_sash = ru.create_pbr_material("WV_AgedWhiteSash", "#C9C2B6", roughness=0.84, grain=0.05)
    m_scabbard = ru.create_pbr_material("WV_DarkScabbard", "#1D1A22", roughness=0.45, coat_weight=0.35, grain=0.03)
    m_hilt = ru.create_pbr_material("WV_PurpleHilt", "#4A2E5C", roughness=0.68, grain=0.05)
    m_bronze = ru.create_pbr_material("WV_KatanaBronze", "#9B8048", metallic=0.86, roughness=0.35, grain=0.03)
    m_sandal = ru.create_pbr_material("WV_Sandals", "#2A2420", roughness=0.82, grain=0.05)

    # --- 1. Head ---
    b_head = OrganicBuilder("Head")
    hz = 1.58
    _add_stylized_head_base(b_head, hz, m_skin, m_hair, m_crimson, with_brows=False)
    # Venda gris-oscura con runas carmesí cubriendo los ojos
    b_head.add_loft(
        [
            (Vector((0.0, -0.002, hz - 0.005)), 0.104, 0.114),
            (Vector((0.0, -0.002, hz + 0.048)), 0.108, 0.116),
        ],
        18,
        m_bandage,
    )
    # Melena muy larga y suelta negro-azabache cayendo hasta debajo de la cintura
    b_head.add_sphere((0.0, 0.012, hz + 0.042), 0.114, m_hair, scale_xyz=(0.96, 1.04, 0.88), u_seg=16, v_seg=10)
    hair_strands = [
        (-0.85, -0.25, 0.82), (-0.55, -0.45, 0.96), (0.55, -0.45, 0.96), (0.85, -0.25, 0.82),
        (-1.05, 0.10, 0.64), (-0.95, 0.45, 0.56), (-0.65, 0.72, 0.50), (-0.32, 0.88, 0.46),
        (0.0, 0.92, 0.44), (0.32, 0.88, 0.46), (0.65, 0.72, 0.50), (0.95, 0.45, 0.56), (1.05, 0.10, 0.64),
    ]
    for dx, dy, end_z in hair_strands:
        p0 = Vector((dx * 0.09, dy * 0.09, hz + 0.09))
        p1 = Vector((dx * 0.15, dy * 0.14, hz - 0.08))
        p2 = Vector((dx * 0.24, dy * 0.20 + (0.06 if dy > 0 else -0.02), (hz + end_z) * 0.5))
        p3 = Vector((dx * 0.34, dy * 0.25 + (0.10 if dy > 0 else -0.03), end_z))
        b_head.add_tube_along_points([(p0, 0.028), (p1, 0.026), (p2, 0.022), (p3, 0.008)], 8, m_hair, flatten_y=0.65)
    head_obj = b_head.finalize(col)

    # --- 2. Torso ---
    b_torso = OrganicBuilder("Torso")
    # Cuello vendado en carmesí + torso envuelto en vendas oscuras con runas rojas
    b_torso.add_loft(
        [
            (Vector((0.0, 0.0, 0.90)), 0.145, 0.105),
            (Vector((0.0, 0.0, 1.08)), 0.160, 0.115),
            (Vector((0.0, 0.0, 1.32)), 0.195, 0.128),
            (Vector((0.0, 0.0, 1.43)), 0.140, 0.095),
        ],
        18,
        m_bandage,
    )
    b_torso.add_loft(
        [
            (Vector((0.0, 0.0, 1.38)), 0.082, 0.075),
            (Vector((0.0, 0.0, 1.47)), 0.064, 0.062),
        ],
        14,
        m_crimson,
    )
    torso_obj = b_torso.finalize(col)

    # --- 3. Arms ---
    b_arms = OrganicBuilder("Arms")
    for side in (-1.0, 1.0):
        sh = Vector((side * 0.21, 0.0, 1.37))
        el = Vector((side * 0.27, 0.01, 1.09))
        wr = Vector((side * 0.30, -0.03, 0.84))
        ha = Vector((side * 0.31, -0.04, 0.74))
        b_arms.add_sphere((sh.x, sh.y, sh.z), 0.058, m_bandage, u_seg=12, v_seg=8)
        b_arms.add_tube_along_points([(sh, 0.056), (el, 0.046), (wr, 0.038)], 12, m_bandage)
        # Muñequeras carmesí/hierro
        b_arms.add_tube_along_points([(wr + Vector((0, 0, 0.05)), 0.044), (wr - Vector((0, 0, 0.02)), 0.042)], 12, m_crimson)
        b_arms.add_torus_ring(wr, 0.045, 0.008, 12, 6, m_chain)
        # Mano pálida estilizada unida a la muñeca
        b_arms.add_sphere((ha.x, ha.y, ha.z + 0.055), 0.040, m_skin, scale_xyz=(0.76, 0.58, 1.35), u_seg=10, v_seg=8)
    arms_obj = b_arms.finalize(col)

    # --- 4. Legs ---
    b_legs = OrganicBuilder("Legs")
    # Falda plisada / hakama larga gris-carbón (#222326) con bordes raídos
    b_legs.add_loft(
        [
            (Vector((0.0, 0.0, 0.18)), 0.32, 0.22),
            (Vector((0.0, 0.0, 0.45)), 0.25, 0.18),
            (Vector((0.0, 0.0, 0.72)), 0.20, 0.145),
            (Vector((0.0, 0.0, 0.92)), 0.16, 0.12),
        ],
        20,
        m_hakama,
        cap_bottom=False,
        pleat_amp=0.075,
        pleat_freq=10,
    )
    # Tobillos vendados + sandalias oscuras apoyadas planas en Z = 0.0
    for side in (-1.0, 1.0):
        b_legs.add_loft(
            [
                (Vector((side * 0.115, 0.0, 0.06)), 0.044, 0.044),
                (Vector((side * 0.115, 0.0, 0.22)), 0.048, 0.048),
            ],
            10,
            m_crimson,
        )
        # Suela de sandalia + pie pálido
        b_legs.add_box((side * 0.115, -0.04, 0.018), (0.095, 0.22, 0.036), m_sandal)
        b_legs.add_sphere((side * 0.115, -0.04, 0.048), 0.042, m_skin, scale_xyz=(0.95, 2.0, 0.65), u_seg=10, v_seg=8)
        b_legs.add_box((side * 0.115, -0.06, 0.062), (0.092, 0.022, 0.015), m_sandal)
    legs_obj = b_legs.finalize(col)

    # --- 5. Accessories ---
    b_acc = OrganicBuilder("Accessories")
    # Cinta blanca envejecida atada a la cintura con colas cayendo al frente
    b_acc.add_loft(
        [
            (Vector((0.0, 0.0, 0.85)), 0.178, 0.132),
            (Vector((0.0, 0.0, 0.95)), 0.172, 0.128),
        ],
        18,
        m_sash,
    )
    for side in (-1.0, 1.0):
        b_acc.add_tube_along_points(
            [
                (Vector((side * 0.05, -0.135, 0.90)), 0.032),
                (Vector((side * 0.11, -0.175, 0.62)), 0.036),
                (Vector((side * 0.16, -0.215, 0.28)), 0.028),
            ],
            8,
            m_sash,
            flatten_y=0.35,
        )

    # Cadenas de hierro envejecido (cuello -> cintura, muñecas colgando)
    b_acc.add_chain(Vector((0.0, -0.10, 1.40)), Vector((0.0, -0.16, 0.84)), sag=0.02, link_count=13, mat=m_chain, link_r=0.022)
    b_acc.add_chain(Vector((-0.29, -0.03, 0.82)), Vector((-0.24, -0.08, 0.34)), sag=0.03, link_count=11, mat=m_chain, link_r=0.022)
    b_acc.add_chain(Vector((0.29, -0.03, 0.82)), Vector((0.24, -0.08, 0.34)), sag=0.03, link_count=11, mat=m_chain, link_r=0.022)

    # Espada/katana larga en vaina oscura con empuñadura trenzada morado-oscuro cruzada en la espalda
    scab_bot = Vector((-0.34, 0.17, 0.18))
    scab_top = Vector((0.14, 0.16, 1.38))
    hilt_top = Vector((0.28, 0.16, 1.72))
    b_acc.add_tube_along_points([(scab_bot, 0.024), (scab_top, 0.028)], 10, m_scabbard, flatten_y=0.65)
    b_acc.add_sphere((scab_bot.x, scab_bot.y, scab_bot.z), 0.026, m_bronze, u_seg=10, v_seg=8)
    # Tsuba (guarda de bronce)
    b_acc.add_sphere((scab_top.x, scab_top.y, scab_top.z), 0.052, m_bronze, scale_xyz=(1.0, 0.32, 1.0), rot_euler=(0.0, math.radians(-22), 0.0), u_seg=12, v_seg=8)
    # Empuñadura trenzada morado-oscuro (#4A2E5C)
    b_acc.add_tube_along_points([(scab_top, 0.023), (hilt_top, 0.021)], 10, m_hilt, flatten_y=0.72)
    b_acc.add_sphere((hilt_top.x, hilt_top.y, hilt_top.z), 0.024, m_bronze, u_seg=10, v_seg=8)

    acc_obj = b_acc.finalize(col)
    return [head_obj, torso_obj, arms_obj, legs_obj, acc_obj]


# ======================================================================================
# 3. NPC_ShieldVendor.glb — Monja Gótica (Armería Andina, altura ~1.70 m, cuello cerrado)
# ======================================================================================
def build_shield_vendor(col: bpy.types.Collection) -> list[bpy.types.Object]:
    m_skin = ru.create_pbr_material("SV_PaleSkin", "#D0D2D6", roughness=0.58, grain=0.03)
    m_hair = ru.create_pbr_material("SV_BurgundyHair", "#5E1A1E", roughness=0.65, grain=0.04)
    m_eyes = ru.create_pbr_material(
        "SV_AmberEyes", "#F2B738", roughness=0.18,
        emission_color="#F2B738", emission_strength=3.6, grain=0.02,
    )
    m_liner = ru.create_pbr_material("SV_DarkLiner", "#18161A", roughness=0.80, grain=0.03)
    m_habit = ru.create_pbr_material("SV_BlackHabit", "#141418", roughness=0.88, grain=0.02)
    m_band = ru.create_pbr_material("SV_EmbossBand", "#222228", roughness=0.72, grain=0.025)
    m_bronze = ru.create_pbr_material("SV_AgedBronze", "#9E8044", metallic=0.85, roughness=0.34, grain=0.035)

    # --- 1. Head ---
    b_head = OrganicBuilder("Head")
    hz = 1.54
    _add_stylized_head_base(b_head, hz, m_skin, m_eyes, m_liner, with_brows=False)
    # Delineado oscuro gótico debajo de los ojos emisivos ámbar
    for side in (-1.0, 1.0):
        b_head.add_box((side * 0.036, -0.098, hz + 0.004), (0.032, 0.008, 0.009), m_liner)
        b_head.add_box((side * 0.036, -0.097, hz - 0.008), (0.008, 0.008, 0.022), m_liner)

    # Flequillo recto borgoña (#5E1A1E) + mechones lacios cayendo a ambos lados del rostro
    b_head.add_box((0.0, -0.092, hz + 0.056), (0.145, 0.038, 0.054), m_hair)
    for side in (-1.0, 1.0):
        for off in (0.0, 0.022):
            b_head.add_tube_along_points(
                [
                    (Vector((side * (0.078 + off), -0.048, hz + 0.06)), 0.024),
                    (Vector((side * (0.088 + off), -0.058, hz - 0.06)), 0.022),
                    (Vector((side * (0.094 + off), -0.064, hz - 0.24)), 0.016),
                    (Vector((side * (0.090 + off), -0.058, hz - 0.34)), 0.008),
                ],
                8,
                m_hair,
                flatten_y=0.55,
            )

    # Toca / banda frontal labrada sobre la frente (encima del flequillo) + coronilla cubierta
    b_head.add_loft(
        [
            (Vector((0.0, -0.004, hz + 0.072)), 0.112, 0.118),
            (Vector((0.0, -0.002, hz + 0.118)), 0.106, 0.112),
        ],
        18,
        m_band,
    )
    b_head.add_sphere((0.0, 0.008, hz + 0.095), 0.112, m_habit, scale_xyz=(0.98, 1.04, 0.65), u_seg=16, v_seg=10)
    # Velo largo negro carbón ABIERTO AL FRENTE (-Y) para que el rostro, ojos ámbar y pelo rojo se vean al 100%
    b_head.add_open_veil(
        [
            (Vector((0.0, 0.05, 1.06)), 0.27, 0.20),
            (Vector((0.0, 0.035, 1.32)), 0.21, 0.16),
            (Vector((0.0, 0.015, hz + 0.02)), 0.145, 0.142),
            (Vector((0.0, 0.008, hz + 0.115)), 0.116, 0.118),
        ],
        16,
        m_habit,
        start_deg=-24.0,
        end_deg=204.0,
        thickness=0.015,
    )
    head_obj = b_head.finalize(col)

    # --- 2. Torso ---
    b_torso = OrganicBuilder("Torso")
    # Hábito gótico negro de cuello COMPLETAMENTE CERRADO (apto para Roblox)
    b_torso.add_loft(
        [
            (Vector((0.0, 0.0, 0.88)), 0.132, 0.098),
            (Vector((0.0, 0.0, 1.06)), 0.145, 0.110),
            (Vector((0.0, 0.0, 1.24)), 0.175, 0.125),
            (Vector((0.0, 0.0, 1.37)), 0.165, 0.108),
            (Vector((0.0, 0.0, 1.44)), 0.072, 0.068),
        ],
        20,
        m_habit,
    )
    # Esclavina corta de monja sobre los hombros
    b_torso.add_loft(
        [
            (Vector((0.0, 0.0, 1.20)), 0.235, 0.155),
            (Vector((0.0, 0.0, 1.38)), 0.195, 0.130),
            (Vector((0.0, 0.0, 1.43)), 0.085, 0.078),
        ],
        18,
        m_habit,
        cap_bottom=False,
    )
    torso_obj = b_torso.finalize(col)

    # --- 3. Arms ---
    b_arms = OrganicBuilder("Arms")
    for side in (-1.0, 1.0):
        sh = Vector((side * 0.19, 0.0, 1.34))
        el = Vector((side * 0.25, 0.01, 1.06))
        wr = Vector((side * 0.28, -0.03, 0.82))
        ha = Vector((side * 0.29, -0.035, 0.77))
        b_arms.add_sphere((sh.x, sh.y, sh.z), 0.054, m_habit, u_seg=12, v_seg=8)
        b_arms.add_tube_along_points([(sh, 0.052), (el, 0.044), (wr, 0.048)], 12, m_habit)
        b_arms.add_sphere((ha.x, ha.y, ha.z + 0.01), 0.036, m_skin, scale_xyz=(0.75, 0.56, 1.35), u_seg=10, v_seg=8)
    arms_obj = b_arms.finalize(col)

    # --- 4. Legs ---
    b_legs = OrganicBuilder("Legs")
    # Falda gótica larga con vuelo hasta Z = 0.0 (apoyada limpia en el suelo)
    b_legs.add_loft(
        [
            (Vector((0.0, 0.03, 0.00)), 0.42, 0.34),
            (Vector((0.0, 0.02, 0.25)), 0.33, 0.25),
            (Vector((0.0, 0.01, 0.55)), 0.23, 0.175),
            (Vector((0.0, 0.0, 0.80)), 0.165, 0.125),
            (Vector((0.0, 0.0, 0.90)), 0.138, 0.104),
        ],
        24,
        m_habit,
        cap_bottom=True,
        pleat_amp=0.055,
        pleat_freq=10,
    )
    legs_obj = b_legs.finalize(col)

    # --- 5. Accessories ---
    b_acc = OrganicBuilder("Accessories")
    # Cinto gótico en V con broche de bronce envejecido (#9E8044)
    b_acc.add_loft(
        [
            (Vector((0.0, 0.0, 0.85)), 0.148, 0.112),
            (Vector((0.0, 0.0, 0.91)), 0.142, 0.108),
        ],
        18,
        m_band,
    )
    b_acc.add_sphere((0.0, -0.122, 0.86), 0.042, m_bronze, scale_xyz=(1.1, 0.45, 1.2), u_seg=12, v_seg=8)

    # Doble cruz gótica metálica de bronce envejecido colgando desde la cintura frontal
    # Cruz superior pequeña
    b_acc.add_box((0.0, -0.155, 0.72), (0.028, 0.018, 0.16), m_bronze)
    b_acc.add_box((0.0, -0.155, 0.75), (0.11, 0.018, 0.026), m_bronze)
    # Eslabón conector
    b_acc.add_torus_ring(Vector((0.0, -0.168, 0.62)), 0.018, 0.005, 10, 6, m_bronze, rot_euler=(math.radians(90), 0.0, 0.0))
    # Cruz inferior grande y estilizada
    b_acc.add_box((0.0, -0.188, 0.43), (0.036, 0.020, 0.34), m_bronze)
    b_acc.add_box((0.0, -0.188, 0.50), (0.175, 0.020, 0.034), m_bronze)
    # Remate puntiagudo inferior de la cruz
    b_acc.add_box((0.0, -0.188, 0.25), (0.024, 0.018, 0.06), m_bronze)

    acc_obj = b_acc.finalize(col)
    return [head_obj, torso_obj, arms_obj, legs_obj, acc_obj]


# ======================================================================================
# Renders de Auto-QA (EEVEE)
# ======================================================================================
def setup_studio(res_x: int, res_y: int) -> None:
    scene = bpy.context.scene
    avail = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail else avail[0]
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    vt = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("NPCStudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.11, 0.12, 0.15, 1.0)
        bg.inputs["Strength"].default_value = 0.85


def point_at(obj: bpy.types.Object, target: Vector) -> None:
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_single_npc(objs: Sequence[bpy.types.Object], out_path: Path) -> None:
    setup_studio(800, 1080)
    temp: list[bpy.types.Object] = []

    b_fl = OrganicBuilder("TempFloor")
    fl_mat = ru.create_pbr_material("TempNPCFloor", "#24252B", roughness=0.82, use_packed_texture=False)
    b_fl.add_box((0.0, 0.0, -0.025), (5.0, 5.0, 0.05), fl_mat)
    temp.append(b_fl.finalize(bpy.context.scene.collection, smooth=False))

    def add_area(name: str, loc: Vector, target: Vector, energy: float, color: tuple[float, float, float], size: float) -> None:
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.color = color
        ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        point_at(lo, target)
        temp.append(lo)

    center = Vector((0.0, 0.0, 0.90))
    add_area("Key", Vector((1.6, -2.4, 2.2)), center, 260.0, (1.0, 0.95, 0.88), 1.4)
    add_area("Fill", Vector((-2.0, -1.6, 1.5)), center, 130.0, (0.76, 0.86, 1.0), 1.8)
    add_area("Rim", Vector((-0.6, 2.2, 2.0)), center, 210.0, (0.95, 0.96, 1.0), 1.2)

    cam_d = bpy.data.cameras.new("NPCCam")
    cam_d.lens = 52.0
    cam_o = bpy.data.objects.new("NPCCam", cam_d)
    ru.link_object(cam_o)
    cam_o.location = Vector((1.05, -2.85, 1.05))
    point_at(cam_o, Vector((0.0, 0.0, 0.88)))
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    bpy.context.scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def render_lineup(groups: list[tuple[list[bpy.types.Object], float]], out_path: Path) -> None:
    setup_studio(1440, 900)
    temp: list[bpy.types.Object] = []

    for objs, x_off in groups:
        for o in objs:
            o.location.x = x_off

    b_fl = OrganicBuilder("TempLineupFloor")
    fl_mat = ru.create_pbr_material("TempLineupFloorMat", "#24252B", roughness=0.82, use_packed_texture=False)
    b_fl.add_box((0.0, 0.0, -0.025), (8.0, 6.0, 0.05), fl_mat)
    temp.append(b_fl.finalize(bpy.context.scene.collection, smooth=False))

    def add_area(name: str, loc: Vector, target: Vector, energy: float, color: tuple[float, float, float], size: float) -> None:
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.color = color
        ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        point_at(lo, target)
        temp.append(lo)

    center = Vector((0.0, 0.0, 0.90))
    add_area("LKey", Vector((2.2, -3.5, 2.8)), center, 520.0, (1.0, 0.95, 0.88), 2.4)
    add_area("LFill", Vector((-2.8, -2.5, 1.8)), center, 240.0, (0.76, 0.86, 1.0), 2.6)
    add_area("LRim", Vector((0.0, 3.0, 2.4)), center, 380.0, (0.95, 0.96, 1.0), 2.2)

    cam_d = bpy.data.cameras.new("LineupCam")
    cam_d.lens = 45.0
    cam_o = bpy.data.objects.new("LineupCam", cam_d)
    ru.link_object(cam_o)
    cam_o.location = Vector((0.0, -3.85, 1.05))
    point_at(cam_o, Vector((0.0, 0.0, 0.88)))
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    bpy.context.scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def add_vendor_overhaul_props(glb_name: str, col: bpy.types.Collection) -> bpy.types.Object:
    """Agrega accesorios coloniales/andinos distintivos por vendedor (frascos, delantal/herramientas, escudo a la espalda)."""
    b = OrganicBuilder(glb_name.replace(".glb", "") + "_SignatureProps")
    m_leather = ru.create_pbr_material("Over_WornLeather", "#3D271C", roughness=0.76, grain=0.055)
    m_iron = ru.create_pbr_material("Over_ForgedIron", "#2C2F36", metallic=0.86, roughness=0.38, grain=0.04)
    m_bronze = ru.create_pbr_material("Over_AgedBronze", "#9E7E3E", metallic=0.82, roughness=0.34, grain=0.035)
    m_red = ru.create_pbr_material("Over_PotionCrimson", "#D62828", roughness=0.18, emission_color="#D62828", emission_strength=1.4, grain=0.02)
    m_cyan = ru.create_pbr_material("Over_PotionCyan", "#3BC8E8", roughness=0.18, emission_color="#3BC8E8", emission_strength=1.4, grain=0.02)
    m_wood = ru.create_pbr_material("Over_DarkOak", "#4B2E1E", roughness=0.72, grain=0.05)

    if "Potion" in glb_name:
        # Frascos luminosos colgados del cinturón + bolsa de hierbas andinas
        for sx, col_m in ((-0.20, m_red), (-0.12, m_cyan), (0.14, m_red), (0.21, m_cyan)):
            b.add_sphere((sx, -0.16, 0.84), 0.048, col_m, scale_xyz=(0.85, 0.85, 1.25))
            b.add_box((sx, -0.16, 0.90), (0.03, 0.03, 0.035), m_wood)
            b.add_box((sx, -0.14, 0.92), (0.02, 0.04, 0.06), m_leather)
        b.add_box((0.0, 0.16, 0.86), (0.22, 0.10, 0.18), m_leather)
    elif "Weapon" in glb_name:
        # Delantal de herrero de cuero gastado + martillo y tenazas al cinturón
        b.add_box((0.0, -0.16, 0.72), (0.34, 0.04, 0.56), m_leather)
        b.add_box((0.0, -0.16, 0.98), (0.38, 0.05, 0.06), m_bronze)
        # Martillo de forja en la cadera derecha
        b.add_box((0.23, -0.04, 0.78), (0.03, 0.03, 0.34), m_wood, rot_euler=(0.15, 0.1, 0.0))
        b.add_box((0.23, -0.07, 0.94), (0.08, 0.14, 0.07), m_iron)
        # Tenazas en la cadera izquierda
        b.add_box((-0.23, -0.02, 0.78), (0.03, 0.04, 0.32), m_iron)
    elif "Shield" in glb_name:
        # Escudo gótico andino colgado a la espalda + tabardo con borde de bronce
        b.add_box((0.0, 0.21, 1.12), (0.46, 0.06, 0.62), m_iron)
        b.add_box((0.0, 0.24, 1.12), (0.48, 0.03, 0.06), m_bronze)
        b.add_box((0.0, 0.24, 1.12), (0.06, 0.03, 0.64), m_bronze)
        b.add_sphere((0.0, 0.25, 1.12), 0.07, m_bronze, scale_xyz=(1.0, 0.55, 1.0))
        b.add_box((0.0, -0.16, 0.78), (0.26, 0.03, 0.44), m_bronze)

    return b.finalize(col, smooth=False)


def main() -> None:
    ru.ensure_output_dirs()

    specs = [
        ("NPC_PotionVendor.glb", "npc_potions_preview.png", build_potion_vendor, -1.15),
        ("NPC_WeaponVendor.glb", "npc_weapons_preview.png", build_weapon_vendor, 0.0),
        ("NPC_ShieldVendor.glb", "npc_shields_preview.png", build_shield_vendor, 1.15),
    ]

    report: dict[str, dict] = {}

    for glb_name, png_name, builder_fn, _ in specs:
        ru.clear_scene()
        col = bpy.data.collections.new(glb_name.replace(".glb", ""))
        bpy.context.scene.collection.children.link(col)
        objs = builder_fn(col)
        objs.append(add_vendor_overhaul_props(glb_name, col))

        # Aplicar rotación y escala
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Asegurar min_z exacto en 0.0
        min_v, max_v = ru.compute_world_bounds(objs)
        if abs(min_v.z) > 1e-4:
            for o in objs:
                o.location.z -= min_v.z
            bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
            min_v, max_v = ru.compute_world_bounds(objs)

        sub_stats: dict[str, int] = {}
        max_sub = 0
        for o in objs:
            t = ru.count_triangles([o])
            sub_stats[o.name] = t
            max_sub = max(max_sub, t)

        total_tris = sum(sub_stats.values())
        size_m = max_v - min_v
        size_studs = size_m * ru.M_TO_STUD

        out_glb = ru.export_glb(objs, glb_name)
        report[glb_name] = {
            "path": str(out_glb),
            "total_triangles": total_tris,
            "max_subobject_triangles": max_sub,
            "all_under_9000": max_sub < 9000,
            "subobjects": sub_stats,
            "dimensions_m": [round(size_m.x, 3), round(size_m.y, 3), round(size_m.z, 3)],
            "dimensions_studs": [round(size_studs.x, 2), round(size_studs.y, 2), round(size_studs.z, 2)],
            "min_z_m": round(min_v.z, 4),
        }

    # Lineup combinado de los 3 NPCs lado a lado -> qa_vendors_overhaul.png
    ru.clear_scene()
    groups: list[tuple[list[bpy.types.Object], float]] = []
    for glb_name, _, builder_fn, x_off in specs:
        col = bpy.data.collections.new(f"Lineup_{glb_name}")
        bpy.context.scene.collection.children.link(col)
        objs = builder_fn(col)
        objs.append(add_vendor_overhaul_props(glb_name, col))
        min_v, _ = ru.compute_world_bounds(objs)
        if abs(min_v.z) > 1e-4:
            for o in objs:
                o.location.z -= min_v.z
        groups.append((objs, x_off))

    render_lineup(groups, ru.PREVIEWS_DIR / "qa_vendors_overhaul.png")

    print("=== SHOP_NPCS_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== SHOP_NPCS_QA_JSON_END ===")


if __name__ == "__main__":
    main()
