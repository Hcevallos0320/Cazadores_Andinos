"""
build_basilica_interior.py — Reconstrucción Definitiva de la Basílica del Voto Nacional (Blender 5.3.0)
Escala ampliada (84 m x 32 m) + 2 Habitaciones Piso 1 + 2 Salas Piso 2 + Puente Piso 3
+ Cámara Octagonal del Mini-Jefe (Torre de la Linterna con ventanales amarillos y puerta cerrada)
+ Bajada a las Catacumbas + Techo 100% sellado (cero cielo visible) + Barandales en Interior_NoCollide_Decor.

Reglas cumplidas:
  - CERO huecos booleanos (pisos y muros divididos en bloques rectangulares sólidos independientes).
  - Altura libre >= 4.2 m en todas las escaleras y desembarcos abiertos >= 4.0 m.
  - Regla Anti-Blanco (texturas PNG 256x256 empacadas con img.pack() + UV Unwrap + ShaderNodeTexImage).
  - Máximo 9.000 triángulos por sub-objeto.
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

# ======================================================================================
# Dimensiones Maestras (metros; en Roblox Studio se escala a ~3.5714 studs/m)
# ======================================================================================
NAVE_L = 84.0        # Y: [-42.0, +42.0] (Sur = Entrada -42, Norte = Altar +42)
TOTAL_W = 32.0       # X: [-16.0, +16.0]
L2_Z = 9.5           # Piso 2: Galerías altas, Coro y 2 Salas Norte
L3_Z = 20.5          # Piso 3: Puente de madera sobre las bóvedas
L4_Z = 24.5          # Piso 4: Cámara del Mini-Jefe (Torre de la Linterna)
ROOF_TOP = 29.2      # Cumbrera superior de la nave
PILLAR_X = 8.4       # Hileras de columnas góticas esbeltas (pasillos laterales de 7.6 m!)
BAY_YS = [-28.0, -18.67, -9.33, 0.0, 9.33, 18.67, 28.0]  # 6 tramos de bóvedas


# ======================================================================================
# Texturas PNG 256x256 empacadas (Regla Anti-Blanco: cero nodos procedurales al shader)
# ======================================================================================
def create_ashlar_stone_material(
    name: str,
    base_hex: str,
    mortar_hex: str,
    roughness: float = 0.80,
) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    br, bg, bb = ru.hex_to_srgb(base_hex)
    mr, mg, mb = ru.hex_to_srgb(mortar_hex)
    rng = random.Random(int(hashlib.md5(name.encode()).hexdigest()[:8], 16))

    rows, cols = 8, 4
    row_h = size // rows
    col_w = size // cols
    block_tone = [[rng.uniform(-0.07, 0.06) for _ in range(cols + 1)] for _ in range(rows)]

    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        r_i = y // row_h
        ly = y % row_h
        shift = (col_w // 2) if (r_i % 2 == 1) else 0
        for x in range(size):
            sx = (x + shift) % size
            c_i = sx // col_w
            lx = sx % col_w
            if ly < 2 or lx < 2:
                n = rng.uniform(-0.02, 0.02)
                r, g, b = mr + n, mg + n, mb + n
            else:
                bt = block_tone[r_i][c_i]
                n = rng.uniform(-0.032, 0.032) + bt
                r, g, b = br + n, bg + n * 0.97, bb + n * 0.94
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
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def create_marble_diamond_material(name: str = "Mat_L1_MarbleDiamonds") -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    c_cream = ru.hex_to_srgb("#E5DEC9")
    c_terra = ru.hex_to_srgb("#8C4A32")
    c_slate = ru.hex_to_srgb("#4A4D52")
    c_grout = ru.hex_to_srgb("#28272B")
    rng = random.Random(9012)

    pixels = [0.0] * (size * size * 4)
    idx = 0
    half = size * 0.5
    for y in range(size):
        for x in range(size):
            dx = abs((x % half) - half * 0.5) / (half * 0.5)
            dy = abs((y % half) - half * 0.5) / (half * 0.5)
            manh = dx + dy
            if abs(manh - 1.0) < 0.045 or (x % 128) < 2 or (y % 128) < 2:
                base = c_grout
            elif manh < 0.52:
                tile_id = (int(x // half) + int(y // half)) % 2
                base = c_terra if tile_id == 0 else c_slate
            elif manh < 0.96:
                base = c_cream
            else:
                base = c_slate if ((int(x // half) + int(y // half)) % 2 == 0) else c_terra
            vein = math.sin(x * 0.05 + y * 0.04) * 0.02 + rng.uniform(-0.02, 0.02)
            pixels[idx] = min(1.0, max(0.0, base[0] + vein))
            pixels[idx + 1] = min(1.0, max(0.0, base[1] + vein))
            pixels[idx + 2] = min(1.0, max(0.0, base[2] + vein))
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
    bsdf.inputs["Roughness"].default_value = 0.26
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.32
    return mat


def create_stained_glass_material(name: str = "Mat_L2_StainedGlass") -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    palette = [
        ru.hex_to_srgb("#1E4DA8"),
        ru.hex_to_srgb("#B81D33"),
        ru.hex_to_srgb("#E39B2B"),
        ru.hex_to_srgb("#F2C94C"),
        ru.hex_to_srgb("#2E6E9E"),
    ]
    lead = ru.hex_to_srgb("#14151A")
    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        for x in range(size):
            nx = (x / size) * 2.0 - 1.0
            ny = (y / size) * 2.0 - 1.0
            rad = math.hypot(nx, ny)
            ang = math.atan2(ny, nx)
            ring = int(rad * 6.0)
            sec = int(((ang + math.pi) / (2.0 * math.pi)) * 12.0)
            if abs(rad * 6.0 - round(rad * 6.0)) < 0.08 or abs(((ang + math.pi) * 12.0 / (2.0 * math.pi)) - round((ang + math.pi) * 12.0 / (2.0 * math.pi))) < 0.08:
                col = lead
            else:
                col = palette[(ring * 3 + sec) % len(palette)]
            pixels[idx] = col[0]
            pixels[idx + 1] = col[1]
            pixels[idx + 2] = col[2]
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
    if "Emission Color" in bsdf.inputs:
        nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.15
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.18
    return mat


def create_lantern_glass_material(name: str = "Mat_L4_LanternAmberGlass") -> bpy.types.Material:
    """Vitral emisivo amarillo/ámbar dorado (#FFD15C, Emission 2.0) con tracería gótica empacada."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    c_bright = ru.hex_to_srgb("#FFD15C")
    c_warm = ru.hex_to_srgb("#F5B038")
    c_lead = ru.hex_to_srgb("#2A2218")
    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        for x in range(size):
            # Paneles de vidrio emplomado en diamante dorado
            u = (x % 32) / 32.0
            v = (y % 48) / 48.0
            diag = abs((u - 0.5) * 2.0) + abs((v - 0.5) * 2.0)
            if abs(diag - 1.0) < 0.08 or (x % 64) < 3 or (y % 64) < 3:
                col = c_lead
            elif diag < 0.72:
                col = c_bright
            else:
                col = c_warm
            pixels[idx] = col[0]
            pixels[idx + 1] = col[1]
            pixels[idx + 2] = col[2]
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
    if "Emission Color" in bsdf.inputs:
        nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.0
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.16
    return mat


# ======================================================================================
# Constructor BMesh modular con múltiples materiales por objeto
# ======================================================================================
class MeshBuilder:
    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.materials: list[bpy.types.Material] = []
        self._mat_map: dict[str, int] = {}

    def mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._mat_map:
            self._mat_map[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._mat_map[mat.name]

    def _tag_faces(self, geom: list, mat: bpy.types.Material) -> None:
        mi = self.mat_idx(mat)
        for el in geom:
            if isinstance(el, bmesh.types.BMFace):
                el.material_index = mi

    def add_box(
        self,
        center: Sequence[float],
        size: Sequence[float],
        mat: bpy.types.Material,
        rot_euler: Sequence[float] = (0.0, 0.0, 0.0),
    ) -> None:
        sx, sy, sz = size
        m = (
            Matrix.Translation(Vector(center))
            @ Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
            @ Matrix.Diagonal((sx, sy, sz, 1.0))
        )
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._tag_faces(faces, mat)

    def add_cylinder(
        self,
        center: Sequence[float],
        radius1: float,
        radius2: float,
        depth: float,
        segments: int,
        mat: bpy.types.Material,
        rot_euler: Sequence[float] = (0.0, 0.0, 0.0),
    ) -> None:
        m = (
            Matrix.Translation(Vector(center))
            @ Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        res = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=radius1,
            radius2=radius2,
            depth=depth,
            matrix=m,
        )
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._tag_faces(faces, mat)

    def add_uv_sphere(
        self,
        center: Sequence[float],
        radius: float,
        mat: bpy.types.Material,
        scale_xyz: Sequence[float] = (1.0, 1.0, 1.0),
    ) -> None:
        m = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=8, v_segments=6, radius=radius, matrix=m)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._tag_faces(faces, mat)

    def add_beam(
        self,
        p0: Vector,
        p1: Vector,
        width: float,
        height: float,
        mat: bpy.types.Material,
    ) -> None:
        delta = p1 - p0
        length = delta.length
        if length < 1e-4:
            return
        mid = (p0 + p1) * 0.5
        quat = Vector((1.0, 0.0, 0.0)).rotation_difference(delta.normalized())
        m = Matrix.Translation(mid) @ quat.to_matrix().to_4x4() @ Matrix.Diagonal((length, width, height, 1.0))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._tag_faces(faces, mat)

    def add_pointed_arch(
        self,
        p_start: Vector,
        p_end: Vector,
        apex_z: float,
        thickness: float,
        depth: float,
        mat: bpy.types.Material,
        segs_per_side: int = 5,
    ) -> None:
        mid_xy = (p_start + p_end) * 0.5
        apex = Vector((mid_xy.x, mid_xy.y, apex_z))
        for base in (p_start, p_end):
            pts = []
            for i in range(segs_per_side + 1):
                t = i / segs_per_side
                xy = base.lerp(apex, t)
                z = base.z + (apex_z - base.z) * math.sin(t * math.pi * 0.5)
                pts.append(Vector((xy.x, xy.y, z)))
            for i in range(segs_per_side):
                self.add_beam(pts[i], pts[i + 1], thickness, depth, mat)

    def add_quad_prism(
        self,
        p0: Vector,
        p1: Vector,
        p2: Vector,
        p3: Vector,
        normal_offset: Vector,
        mat: bpy.types.Material,
    ) -> None:
        """Prisma sólido cerrado de 8 vértices (extrusión de un cuadrilátero p0..p3 por ±normal_offset/2)."""
        half = normal_offset * 0.5
        a0, a1, a2, a3 = (self.bm.verts.new(p - half) for p in (p0, p1, p2, p3))
        b0, b1, b2, b3 = (self.bm.verts.new(p + half) for p in (p0, p1, p2, p3))
        mi = self.mat_idx(mat)
        quads = [
            (a0, a1, a2, a3),
            (b3, b2, b1, b0),
            (a0, b0, b1, a1),
            (a1, b1, b2, a2),
            (a2, b2, b3, a3),
            (a3, b3, b0, a0),
        ]
        for q in quads:
            try:
                f = self.bm.faces.new(q)
                f.material_index = mi
            except ValueError:
                pass

    def add_arch_spandrels(
        self,
        center_xy: Vector,
        axis_dir: Vector,
        wall_normal: Vector,
        width: float,
        z_spring: float,
        z_apex: float,
        z_top: float,
        wall_thickness: float,
        mat: bpy.types.Material,
        segs_per_side: int = 6,
    ) -> None:
        """Rellena las enjutas (spandrels) entre la curva ojival exacta y z_top sin dejar esquinas cuadradas."""
        half_w = width * 0.5
        n_vec = wall_normal.normalized() * wall_thickness
        u_dir = axis_dir.normalized()

        for side in (-1.0, 1.0):
            for i in range(segs_per_side):
                t0 = i / segs_per_side
                t1 = (i + 1) / segs_per_side
                u0 = side * half_w * (1.0 - t0)
                u1 = side * half_w * (1.0 - t1)
                z0 = z_spring + (z_apex - z_spring) * math.sin(t0 * math.pi * 0.5)
                z1 = z_spring + (z_apex - z_spring) * math.sin(t1 * math.pi * 0.5)
                p_b0 = center_xy + u_dir * u0 + Vector((0.0, 0.0, z0))
                p_b1 = center_xy + u_dir * u1 + Vector((0.0, 0.0, z1))
                p_t1 = center_xy + u_dir * u1 + Vector((0.0, 0.0, z_top))
                p_t0 = center_xy + u_dir * u0 + Vector((0.0, 0.0, z_top))
                self.add_quad_prism(p_b0, p_b1, p_t1, p_t0, n_vec, mat)

    def add_clean_arch_molding(
        self,
        center_xy: Vector,
        axis_dir: Vector,
        wall_normal: Vector,
        width: float,
        z_spring: float,
        z_apex: float,
        molding_radial: float,
        molding_depth: float,
        arch_mat: bpy.types.Material,
        keystone_mat: bpy.types.Material,
        segs_per_side: int = 6,
    ) -> None:
        """Arquivolta ojival extruida continuamente (cero bloques rotados chocando) + clave central (keystone)."""
        half_w = width * 0.5
        n_vec = wall_normal.normalized() * molding_depth
        u_dir = axis_dir.normalized()

        for side in (-1.0, 1.0):
            inner_pts: list[Vector] = []
            outer_pts: list[Vector] = []
            for i in range(segs_per_side + 1):
                t = i / segs_per_side
                u = side * half_w * (1.0 - t)
                z = z_spring + (z_apex - z_spring) * math.sin(t * math.pi * 0.5)
                # Vector normal exterior en el plano del arco para dar grosor radial limpio
                du = -side * half_w
                dz = (z_apex - z_spring) * (math.pi * 0.5) * math.cos(t * math.pi * 0.5)
                tang = (u_dir * du + Vector((0.0, 0.0, dz))).normalized()
                # Normal radial apuntando hacia afuera del vano
                out_dir = Vector((-side * tang.z * u_dir.x, -side * tang.z * u_dir.y, abs(tang.x * u_dir.x + tang.y * u_dir.y))).normalized()
                if i == segs_per_side:
                    out_dir = Vector((0.0, 0.0, 1.0))
                p_in = center_xy + u_dir * u + Vector((0.0, 0.0, z))
                p_out = p_in + out_dir * molding_radial
                inner_pts.append(p_in)
                outer_pts.append(p_out)
            for i in range(segs_per_side):
                self.add_quad_prism(inner_pts[i], inner_pts[i + 1], outer_pts[i + 1], outer_pts[i], n_vec, arch_mat)

        # Clave central (keystone) trapezoidal limpia en la punta del arco
        kp_b0 = center_xy - u_dir * 0.16 + Vector((0.0, 0.0, z_apex - 0.18))
        kp_b1 = center_xy + u_dir * 0.16 + Vector((0.0, 0.0, z_apex - 0.18))
        kp_t1 = center_xy + u_dir * 0.28 + Vector((0.0, 0.0, z_apex + molding_radial + 0.18))
        kp_t0 = center_xy - u_dir * 0.28 + Vector((0.0, 0.0, z_apex + molding_radial + 0.18))
        self.add_quad_prism(kp_b0, kp_b1, kp_t1, kp_t0, wall_normal.normalized() * (molding_depth + 0.12), keystone_mat)

    def add_neogothic_railing(
        self,
        p_start: Vector,
        p_end: Vector,
        stone_mat: bpy.types.Material,
        iron_mat: bpy.types.Material,
        handrail_mat: bpy.types.Material,
        cap_mat: bpy.types.Material,
        spacing: float = 0.60,
        height: float = 1.08,
        include_end_posts: bool = True,
    ) -> None:
        """Barandilla neogótica realista: zócalo de piedra + pilastras + balaustres de hierro c/0.6m + pasamanos moldurado."""
        delta = p_end - p_start
        length = delta.length
        if length < 0.4:
            return
        # 1. Zócalo / bordillo lateral de piedra oscura siguiendo la pendiente
        self.add_beam(p_start + Vector((0, 0, 0.11)), p_end + Vector((0, 0, 0.11)), 0.18, 0.22, stone_mat)
        # 2. Pasamanos superior moldurado (caoba / bronce) + sub-riel de hierro
        self.add_beam(p_start + Vector((0, 0, height)), p_end + Vector((0, 0, height)), 0.14, 0.09, handrail_mat)
        self.add_beam(p_start + Vector((0, 0, height - 0.08)), p_end + Vector((0, 0, height - 0.08)), 0.08, 0.05, iron_mat)
        # 3. Postes principales (pilastras) de piedra en inicio y fin
        if include_end_posts:
            for pt in (p_start, p_end):
                self.add_box((pt.x, pt.y, pt.z + height * 0.52), (0.28, 0.28, height * 1.04), stone_mat)
                self.add_box((pt.x, pt.y, pt.z + height + 0.10), (0.34, 0.34, 0.10), cap_mat)
        # 4. Balaustres verticales de hierro forjado oscuro espaciados cada ~0.6 m
        count = max(2, int(length / spacing))
        for i in range(1, count):
            t = i / count
            bp = p_start.lerp(p_end, t)
            bar_h = height - 0.22
            self.add_box((bp.x, bp.y, bp.z + 0.20 + bar_h * 0.5), (0.045, 0.045, bar_h), iron_mat)

    def add_stair_flight(
        self,
        start_pos: Vector,
        end_pos: Vector,
        width: float,
        steps: int,
        step_mat: bpy.types.Material,
        rail_mat: bpy.types.Material | None = None,
        rail_builder: "MeshBuilder | None" = None,
        stone_curb_mat: bpy.types.Material | None = None,
        iron_mat: bpy.types.Material | None = None,
        cap_mat: bpy.types.Material | None = None,
        rail_spacing: float = 0.60,
    ) -> None:
        """Escalera caminable sólida con último peldaño al ras exacto de end_pos.z.
        Los barandales neogóticos detallados se envían a rail_builder (Interior_NoCollide_Decor)."""
        delta = end_pos - start_pos
        horiz = Vector((delta.x, delta.y, 0.0))
        run_len = horiz.length
        dir_xy = horiz.normalized()
        side_xy = Vector((-dir_xy.y, dir_xy.x, 0.0))
        rise = delta.z
        step_run = run_len / steps
        step_rise = rise / steps
        step_h = abs(step_rise) + 0.08

        for i in range(steps):
            t = (i + 0.5) / steps
            px = start_pos.x + delta.x * t
            py = start_pos.y + delta.y * t
            top_z = start_pos.z + step_rise * (i + 1) if rise >= 0 else start_pos.z + step_rise * i
            pz = top_z - step_h * 0.5
            rot_z = math.atan2(dir_xy.y, dir_xy.x)
            self.add_box(
                (px, py, pz),
                (step_run + 0.14, width, step_h),
                step_mat,
                rot_euler=(0.0, 0.0, rot_z),
            )
        if rail_mat is not None:
            target_b = rail_builder if rail_builder is not None else self
            s_mat = stone_curb_mat or step_mat
            i_mat = iron_mat or rail_mat
            c_mat = cap_mat or rail_mat
            for side in (-1.0, 1.0):
                off = side_xy * (side * (width * 0.5 - 0.12))
                target_b.add_neogothic_railing(
                    start_pos + off,
                    end_pos + off,
                    stone_mat=s_mat,
                    iron_mat=i_mat,
                    handrail_mat=rail_mat,
                    cap_mat=c_mat,
                    spacing=rail_spacing,
                )

    def finalize(self, col: bpy.types.Collection, uv_scale: float = 0.25, smooth: bool = False) -> bpy.types.Object:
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


def make_materials() -> dict[str, bpy.types.Material]:
    return {
        "marble_floor": create_marble_diamond_material(),
        "stained_glass": create_stained_glass_material(),
        "lantern_glass": create_lantern_glass_material(),
        "ashlar_cream": create_ashlar_stone_material("BI3_AshlarCream", "#B8AF9E", "#5A544B", roughness=0.78),
        "ashlar_dark": create_ashlar_stone_material("BI3_AshlarDark", "#5C5852", "#2C2A28", roughness=0.84),
        "ashlar_vault": create_ashlar_stone_material("BI3_AshlarVault", "#9A9284", "#4D4840", roughness=0.80),
        "catacomb_stone": create_ashlar_stone_material("BI3_CatacombStone", "#3C3A40", "#1A191D", roughness=0.88),
        "gold": ru.create_pbr_material("BI3_GildedGold", "#B89644", metallic=0.86, roughness=0.32, grain=0.03),
        "bronze": ru.create_pbr_material("BI3_AgedBronze", "#8C6D3B", metallic=0.78, roughness=0.40, grain=0.035),
        "wrought_iron": ru.create_pbr_material("BI3_WroughtIron", "#26292E", metallic=0.80, roughness=0.44, grain=0.035),
        "steel": ru.create_pbr_material("BI3_RoofSteel", "#363B42", metallic=0.85, roughness=0.38, grain=0.035),
        "iron": ru.create_pbr_material("BI3_CryptIron", "#24262B", metallic=0.88, roughness=0.42, grain=0.035),
        "wood_bridge": ru.create_pbr_material("BI3_BridgePlanks", "#5C3D28", roughness=0.74, grain=0.055),
        "wood_pew": ru.create_pbr_material("BI3_DarkWood", "#422618", roughness=0.68, grain=0.045),
        "red_velvet": ru.create_pbr_material("BI3_WineVelvet", "#6E1E24", roughness=0.84, grain=0.04),
        "marble_altar": ru.create_pbr_material("BI3_AltarMarble", "#DED7C6", roughness=0.34, coat_weight=0.3, grain=0.03),
        "wax": ru.create_pbr_material("BI3_CandleWax", "#EAE0C8", roughness=0.55, grain=0.03),
        "flame": ru.create_pbr_material(
            "BI3_CandleFlame", "#FFAE38", roughness=0.15,
            emission_color="#FFAE38", emission_strength=4.5, grain=0.02,
        ),
    }


def build_expanded_basilica(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []
    hw = TOTAL_W * 0.5   # 16.0
    hl = NAVE_L * 0.5    # 42.0
    ft = 0.40

    # Objetos de barandillas neogóticas, pasamanos y molduras decorativas (CanCollide = false en Studio)
    b_decor = MeshBuilder("Interior_NoCollide_Decor")
    b_decor_gal = MeshBuilder("Interior_NoCollide_GalleriesRail")

    # ------------------------------------------------------------------
    # 1. L1_Floor (4 losas rectangulares sólidas rodeando la bajada abierta a Catacumbas)
    #    Hueco Catacumbas: X ∈ [9.2, 14.0], Y ∈ [27.0, 39.5]
    # ------------------------------------------------------------------
    b_fl_main = MeshBuilder("L1_Floor_Main")
    b_fl_main.add_box((0.0, -7.5, -ft * 0.5), (TOTAL_W, 69.0, ft), mats["marble_floor"])
    objs.append(b_fl_main.finalize(col, uv_scale=0.15))

    b_fl_side_a = MeshBuilder("L1_Floor_SideA")
    b_fl_side_a.add_box((-3.4, 34.5, -ft * 0.5), (25.2, 15.0, ft), mats["marble_floor"])
    objs.append(b_fl_side_a.finalize(col, uv_scale=0.15))

    b_fl_side_b = MeshBuilder("L1_Floor_SideB")
    b_fl_side_b.add_box((15.0, 34.5, -ft * 0.5), (2.0, 15.0, ft), mats["marble_floor"])
    objs.append(b_fl_side_b.finalize(col, uv_scale=0.15))

    b_fl_back = MeshBuilder("L1_Floor_Back")
    b_fl_back.add_box((11.6, 40.75, -ft * 0.5), (4.8, 2.5, ft), mats["marble_floor"])
    objs.append(b_fl_back.finalize(col, uv_scale=0.15))

    # ------------------------------------------------------------------
    # 2. L1_Walls CON ARCOS GÓTICOS REALES INTEGRADOS (ENJUTAS CURVAS + CERO HUECOS CUADRADOS)
    #    - Piso 1 Oeste/Este: arco ojival real Y ∈ [-2.5, +2.5], arranque Z=3.4, ápice Z=5.8
    #    - Piso 2 Oeste/Este: arco ojival real Y ∈ [+20.8, +25.2], arranque Z=12.2, ápice Z=14.7
    #    - Clerestorio Oeste: paso 100% ABIERTO con arco gótico (3.8 m x 4.5 m+) en Y ∈ [27.9, 31.7] hacia Piso 3!
    # ------------------------------------------------------------------
    b_w = MeshBuilder("L1_Walls")
    wt = 0.85
    for side in (-1.0, 1.0):
        wx = side * (hw + wt * 0.5)
        # Tramo Sur: Y ∈ [-42.85, -2.5] (largo 40.35, centro -22.675)
        b_w.add_box((wx, -22.675, 15.5), (wt, 40.35, 31.0), mats["ashlar_cream"])
        # Portal Piso 1 (Y ∈ [-2.5, +2.5]): enjutas curvas de Z=3.4..5.8 + muro superior Z=5.8..31.0
        b_w.add_arch_spandrels(
            Vector((wx, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
            width=5.0, z_spring=3.4, z_apex=5.8, z_top=6.2, wall_thickness=wt, mat=mats["ashlar_cream"], segs_per_side=6,
        )
        b_w.add_box((wx, 0.0, 18.6), (wt, 5.0, 24.8), mats["ashlar_cream"])
        # Tramo Medio: Y ∈ [+2.5, +20.8] (largo 18.3, centro 11.65)
        b_w.add_box((wx, 11.65, 15.5), (wt, 18.3, 31.0), mats["ashlar_cream"])
        # Portal Piso 2 (Y ∈ [20.8, 25.2], ancho 4.4 m): muro inferior Z ∈ [0, 9.5] + enjutas curvas Z=12.2..14.7 + dintel Z=14.7..31.0
        b_w.add_box((wx, 23.0, L2_Z * 0.5), (wt, 4.4, L2_Z), mats["ashlar_cream"])
        b_w.add_arch_spandrels(
            Vector((wx, 23.0, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
            width=4.4, z_spring=L2_Z + 2.7, z_apex=L2_Z + 5.2, z_top=L2_Z + 5.6, wall_thickness=wt, mat=mats["ashlar_cream"], segs_per_side=6,
        )
        b_w.add_box((wx, 23.0, 23.05), (wt, 4.4, 15.9), mats["ashlar_cream"])
        # Tramo Norte: Y ∈ [+25.2, +42.85] (largo 17.65, centro 34.025)
        b_w.add_box((wx, 34.025, 15.5), (wt, 17.65, 31.0), mats["ashlar_cream"])

        # Arquivoltas continuas extruidas (cero bloques chocando) + clave central (keystone) en Interior_NoCollide_Decor
        b_decor.add_clean_arch_molding(
            Vector((wx, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
            width=5.0, z_spring=3.4, z_apex=5.8, molding_radial=0.38, molding_depth=wt + 0.18,
            arch_mat=mats["ashlar_dark"], keystone_mat=mats["gold"], segs_per_side=6,
        )
        b_decor.add_clean_arch_molding(
            Vector((wx, 23.0, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
            width=4.4, z_spring=L2_Z + 2.7, z_apex=L2_Z + 5.2, molding_radial=0.34, molding_depth=wt + 0.18,
            arch_mat=mats["ashlar_dark"], keystone_mat=mats["gold"], segs_per_side=6,
        )

        # Clerestorio superior sobre las arcadas (X = ±PILLAR_X, Z ∈ [14.4, 21.0])
        # EN OESTE (side = -1): RECORTADO EN Y ∈ [27.9, 31.7] (3.8 m ancho x 4.5+ m alto libre) PARA PASO AL PISO 3!
        if side < 0.0:
            # Tramo Sur del clerestorio Oeste: Y ∈ [-42.0, +27.9] (largo 69.9, centro -7.05)
            b_w.add_box((-PILLAR_X, -7.05, 17.7), (0.62, 69.9, 6.6), mats["ashlar_cream"])
            # Tramo Norte del clerestorio Oeste: Y ∈ [+31.7, +42.0] (largo 10.3, centro 36.85)
            b_w.add_box((-PILLAR_X, 36.85, 17.7), (0.62, 10.3, 6.6), mats["ashlar_cream"])
            # Arco gótico decorativo enmarcando el paso abierto Stairs_L2_L3 -> L3_RoofBridge (Z libre hasta 24.5 m!)
            b_decor.add_clean_arch_molding(
                Vector((-PILLAR_X, 29.8, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
                width=3.8, z_spring=21.2, z_apex=23.4, molding_radial=0.34, molding_depth=0.78,
                arch_mat=mats["ashlar_dark"], keystone_mat=mats["gold"], segs_per_side=5,
            )
        else:
            b_w.add_box((PILLAR_X, 0.0, 17.7), (0.62, NAVE_L, 6.6), mats["ashlar_cream"])

    # Muro Sur (Entrada principal)
    b_w.add_box((0.0, -hl - wt * 0.5, 15.0), (TOTAL_W + wt * 2, wt, 30.0), mats["ashlar_cream"])
    b_w.add_box((0.0, -hl + 0.25, 3.4), (5.8, 0.5, 6.8), mats["wood_pew"])
    b_decor.add_box((0.0, -hl + 0.52, 3.4), (0.28, 0.16, 6.8), mats["gold"])

    # Muro Norte (Ábside) dividido para dejar abierto el acceso a la Torre de la Linterna en Z ∈ [24.5, 29.8], X ∈ [-2.2, +2.2]
    b_w.add_box((0.0, hl + wt * 0.5, 12.25), (TOTAL_W + wt * 2, wt, 24.5), mats["ashlar_cream"])
    for side in (-1.0, 1.0):
        # Alas superiores del muro Norte a los costados de la puerta de la Linterna
        b_w.add_box((side * 9.5, hl + wt * 0.5, 27.5), (14.6, wt, 6.0), mats["ashlar_cream"])
    objs.append(b_w.finalize(col, uv_scale=0.18))

    # ------------------------------------------------------------------
    # 3. HABITACIONES LATERALES PISO 1 (18 m x 14 m c/u, conectadas por arcos abiertos de 5 m)
    #    - Oeste: L1_Room_Sacristia (X ∈ [-30.0, -16.0], Y ∈ [-9.0, +9.0], Z ∈ [0.0, 7.5])
    #    - Este:  L1_Room_Reliquias (X ∈ [+16.0, +30.0], Y ∈ [-9.0, +9.0], Z ∈ [0.0, 7.5])
    # ------------------------------------------------------------------
    b_sac = MeshBuilder("L1_Room_Sacristia")
    # Piso sólido de piedra oscura al ras exacto de Z = 0.0 (cruza el umbral del arco)
    b_sac.add_box((-22.8, 0.0, -ft * 0.5), (14.8, 18.0, ft), mats["catacomb_stone"])
    # Muros exteriores Oeste, Sur y Norte
    b_sac.add_box((-30.4, 0.0, 3.9), (0.85, 18.8, 7.8), mats["ashlar_dark"])
    b_sac.add_box((-23.2, -9.4, 3.9), (14.8, 0.85, 7.8), mats["ashlar_dark"])
    b_sac.add_box((-23.2, 9.4, 3.9), (14.8, 0.85, 7.8), mats["ashlar_dark"])
    # Mobiliario de Sacristía pegado a muros (estanterías y mesas de madera, centro libre para Cantuña y combate)
    for sy in (-6.0, 0.0, 6.0):
        b_sac.add_box((-29.2, sy, 1.7), (1.0, 3.4, 3.4), mats["wood_pew"])
        b_decor.add_box((-28.65, sy, 2.2), (0.14, 3.2, 0.10), mats["gold"])
    b_sac.add_box((-24.0, 7.5, 0.55), (5.5, 1.6, 1.10), mats["wood_pew"])
    b_sac.add_box((-24.0, -7.5, 0.55), (5.5, 1.6, 1.10), mats["wood_pew"])
    objs.append(b_sac.finalize(col, uv_scale=0.22))

    b_rel = MeshBuilder("L1_Room_Reliquias")
    b_rel.add_box((22.8, 0.0, -ft * 0.5), (14.8, 18.0, ft), mats["catacomb_stone"])
    b_rel.add_box((30.4, 0.0, 3.9), (0.85, 18.8, 7.8), mats["ashlar_dark"])
    b_rel.add_box((23.2, -9.4, 3.9), (14.8, 0.85, 7.8), mats["ashlar_dark"])
    b_rel.add_box((23.2, 9.4, 3.9), (14.8, 0.85, 7.8), mats["ashlar_dark"])
    # 4 pilares bajos de osario bien espaciados + relicarios contra el muro Este
    for px in (20.5, 26.5):
        for py in (-5.0, 5.0):
            b_rel.add_cylinder((px, py, 3.75), 0.42, 0.38, 7.5, 8, mats["ashlar_cream"])
            b_rel.add_cylinder((px, py, 0.55), 0.60, 0.50, 1.1, 8, mats["ashlar_dark"])
    for ry in (-5.0, 0.0, 5.0):
        b_rel.add_box((29.1, ry, 0.85), (1.3, 2.2, 1.70), mats["ashlar_cream"])
        b_decor.add_box((29.1, ry, 1.85), (0.9, 1.4, 0.25), mats["gold"])
    objs.append(b_rel.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 4. L1_Pillars (Columnas góticas esbeltas ya adelgazadas -35%)
    # ------------------------------------------------------------------
    b_pil = MeshBuilder("L1_Pillars")
    for py in BAY_YS:
        for side in (-1.0, 1.0):
            px = side * PILLAR_X
            b_pil.add_cylinder((px, py, 0.70), 0.80, 0.70, 1.4, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 8.9), 0.48, 0.45, 16.2, 10, mats["ashlar_cream"])
            for ang_d in (0, 90, 180, 270):
                ar = math.radians(ang_d)
                b_pil.add_cylinder((px + math.cos(ar) * 0.44, py + math.sin(ar) * 0.44, 8.9), 0.15, 0.14, 16.0, 6, mats["ashlar_cream"])
            b_pil.add_cylinder((px, py, L2_Z - 0.15), 0.56, 0.74, 0.60, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 16.9), 0.55, 0.78, 0.80, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 16.4), 0.60, 0.60, 0.18, 8, mats["gold"])
            # Estandartes en Interior_NoCollide_Decor
            bx = px - side * 0.68
            b_decor.add_box((bx, py, 6.4), (0.08, 1.05, 2.8), mats["red_velvet"])
            b_decor.add_box((bx, py, 7.85), (0.14, 1.25, 0.14), mats["gold"])
    objs.append(b_pil.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 5. L1_Arches (Arcos ojivales con doble arquivolta)
    # ------------------------------------------------------------------
    b_arch = MeshBuilder("L1_Arches")
    for i in range(len(BAY_YS) - 1):
        y0, y1 = BAY_YS[i], BAY_YS[i + 1]
        for side in (-1.0, 1.0):
            px = side * PILLAR_X
            b_arch.add_pointed_arch(Vector((px, y0, 5.4)), Vector((px, y1, 5.4)), 9.0, 0.95, 0.45, mats["ashlar_dark"], 4)
            b_arch.add_pointed_arch(Vector((px - side * 0.22, y0, 5.6)), Vector((px - side * 0.22, y1, 5.6)), 9.25, 0.48, 0.38, mats["ashlar_cream"], 4)
            b_arch.add_pointed_arch(Vector((px, y0, 12.6)), Vector((px, y1, 12.6)), 16.1, 0.85, 0.42, mats["ashlar_dark"], 4)
            b_arch.add_pointed_arch(Vector((px - side * 0.20, y0, 12.8)), Vector((px - side * 0.20, y1, 12.8)), 16.35, 0.42, 0.34, mats["ashlar_cream"], 4)
    objs.append(b_arch.finalize(col, uv_scale=0.25))

    # ------------------------------------------------------------------
    # 6. L1_Pews (Bancas madera oscura dejando pasillo central amplio >= 10 m libres)
    # ------------------------------------------------------------------
    b_pew = MeshBuilder("L1_Pews")
    pew_ys = [-24.0, -21.2, -18.4, -15.6, -12.8, -10.0, 5.5, 8.3, 11.1, 13.9, 16.7, 19.5]
    for py in pew_ys:
        for side in (-1.0, 1.0):
            px = side * 6.2
            pw = 2.40
            b_pew.add_box((px, py, 0.46), (pw, 0.56, 0.10), mats["wood_pew"])
            b_pew.add_box((px, py, 0.54), (pw - 0.14, 0.44, 0.07), mats["red_velvet"])
            b_pew.add_box((px, py - 0.25, 0.90), (pw, 0.10, 0.78), mats["wood_pew"])
            for es in (-1.0, 1.0):
                b_pew.add_box((px + es * (pw * 0.46), py - 0.02, 0.48), (0.12, 0.60, 0.96), mats["wood_pew"])
    objs.append(b_pew.finalize(col, uv_scale=0.4))

    # ------------------------------------------------------------------
    # 7. L1_Altar (Altar Mayor octagonal de 3 escalones + retablo neogótico)
    # ------------------------------------------------------------------
    b_alt = MeshBuilder("L1_Altar")
    ay = 34.5
    b_alt.add_cylinder((0.0, ay, 0.16), 7.6, 7.6, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    b_alt.add_cylinder((0.0, ay, 0.48), 6.5, 6.5, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    b_alt.add_cylinder((0.0, ay, 0.80), 5.4, 5.4, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    az = 0.96
    b_alt.add_box((0.0, ay + 0.5, az + 0.65), (4.8, 1.7, 1.30), mats["marble_altar"])
    b_alt.add_box((0.0, ay + 0.5, az + 1.36), (5.2, 2.0, 0.16), mats["gold"])
    b_alt.add_box((0.0, ay - 0.36, az + 0.65), (3.6, 0.08, 0.88), mats["red_velvet"])
    ry = ay + 2.6
    b_alt.add_box((0.0, ry, az + 3.6), (8.0, 0.55, 7.2), mats["ashlar_dark"])
    for rx, rh in ((-2.5, 5.4), (0.0, 6.8), (2.5, 5.4)):
        b_alt.add_pointed_arch(Vector((rx - 1.0, ry - 0.32, az + 1.2)), Vector((rx + 1.0, ry - 0.32, az + 1.2)), az + rh, 0.28, 0.35, mats["gold"], 4)
        b_alt.add_cylinder((rx - 1.0, ry - 0.32, az + 2.8), 0.14, 0.12, 3.2, 6, mats["gold"])
        b_alt.add_cylinder((rx + 1.0, ry - 0.32, az + 2.8), 0.14, 0.12, 3.2, 6, mats["gold"])
    b_alt.add_box((0.0, ay + 1.2, az + 3.2), (0.28, 0.24, 3.4), mats["gold"])
    b_alt.add_box((0.0, ay + 1.2, az + 3.95), (1.85, 0.24, 0.28), mats["gold"])
    objs.append(b_alt.finalize(col, uv_scale=0.35))

    # ------------------------------------------------------------------
    # 8. Stairs_L1_L2 (2 escaleras amplias de 3.5 m con barandillas neogóticas realistas en Interior_NoCollide_Decor)
    # ------------------------------------------------------------------
    b_s12 = MeshBuilder("Stairs_L1_L2")
    for side in (-1.0, 1.0):
        sx = side * 14.1
        b_s12.add_stair_flight(
            Vector((sx, -14.0, 0.0)),
            Vector((sx, -33.55, L2_Z)),
            3.5,
            30,
            mats["ashlar_dark"],
            rail_mat=mats["wood_pew"],
            rail_builder=b_decor,
            stone_curb_mat=mats["ashlar_dark"],
            iron_mat=mats["wrought_iron"],
            cap_mat=mats["bronze"],
            rail_spacing=0.60,
        )
    objs.append(b_s12.finalize(col, uv_scale=0.3))

    # ------------------------------------------------------------------
    # 9. L2_Galleries AMPLIADAS (ancho caminable >= 5.5 m - 7.6 m + nichos + barandillas neogóticas de hierro)
    # ------------------------------------------------------------------
    b_l2_choir = MeshBuilder("L2_Galleries_Choir")
    b_l2_choir.add_box((0.0, -37.75, L2_Z - 0.30), (TOTAL_W, 8.5, 0.60), mats["ashlar_cream"])
    objs.append(b_l2_choir.finalize(col, uv_scale=0.22))

    # Barandilla neogótica del Coro en Interior_NoCollide_GalleriesRail
    b_decor_gal.add_neogothic_railing(
        Vector((-PILLAR_X, -33.65, L2_Z)),
        Vector((PILLAR_X, -33.65, L2_Z)),
        stone_mat=mats["ashlar_dark"],
        iron_mat=mats["wrought_iron"],
        handrail_mat=mats["bronze"],
        cap_mat=mats["gold"],
        spacing=0.60,
    )

    for side_tag, side in (("L2_Galleries_West", -1.0), ("L2_Galleries_East", 1.0)):
        b_g = MeshBuilder(side_tag)
        # Pasarela Sur ampliada junto al barandal (X ∈ [±8.4, ±12.1] -> 3.7 m junto a la escalera sin tapar X=±14.1)
        b_g.add_box((side * 10.25, -23.5, L2_Z - 0.30), (3.7, 20.0, 0.60), mats["ashlar_cream"])
        # Galería lateral principal amplia (7.6 m libres de X=±8.4 a X=±16.0, Y ∈ [-13.5, +32.5])
        b_g.add_box((side * 12.2, 9.5, L2_Z - 0.30), (7.6, 46.0, 0.60), mats["ashlar_cream"])
        # Pilastras / nichos góticos adosados al muro exterior en Piso 2 (sin obstruir el arco de salas en Y ∈ [20.8, 25.2])
        for ny in (-8.0, 2.0, 12.0, 30.0):
            b_g.add_box((side * (hw - 0.45), ny, L2_Z + 3.2), (0.9, 0.75, 6.4), mats["ashlar_dark"])
        objs.append(b_g.finalize(col, uv_scale=0.22))

        # Barandilla neogótica mirando hacia la nave en Interior_NoCollide_GalleriesRail
        rx = side * 8.65
        b_decor_gal.add_neogothic_railing(
            Vector((rx, -33.65, L2_Z)),
            Vector((rx, 32.0, L2_Z)),
            stone_mat=mats["ashlar_dark"],
            iron_mat=mats["wrought_iron"],
            handrail_mat=mats["bronze"],
            cap_mat=mats["gold"],
            spacing=0.65,
        )

    # ------------------------------------------------------------------
    # 10. 2 ALAS SUPERIORES AMPLIADAS EN PISO 2 (18 m x 16 m c/u + galería intermedia con arcos reales!)
    #     - L2_Room_NorthWest: X ∈ [-32.0, -16.0] (16 m), Y ∈ [+14.0, +32.0] (18 m), Z ∈ [9.5, 16.5]
    #     - L2_Room_NorthEast: X ∈ [+16.0, +32.0] (16 m), Y ∈ [+14.0, +32.0] (18 m), Z ∈ [9.5, 16.5]
    # ------------------------------------------------------------------
    for room_name, side in (("L2_Room_NorthWest", -1.0), ("L2_Room_NorthEast", 1.0)):
        b_r2 = MeshBuilder(room_name)
        # Piso sólido de 16 m x 18 m al ras exacto de L2_Z = 9.5
        b_r2.add_box((side * 23.8, 23.0, L2_Z - 0.30), (16.8, 18.0, 0.60), mats["ashlar_dark"])
        # Muros exteriores (alto 7.2 m: Z = 9.5 -> 16.7)
        b_r2.add_box((side * 32.4, 23.0, L2_Z + 3.6), (0.85, 18.8, 7.2), mats["ashlar_cream"])
        b_r2.add_box((side * 24.2, 13.6, L2_Z + 3.6), (16.8, 0.85, 7.2), mats["ashlar_cream"])
        b_r2.add_box((side * 24.2, 32.4, L2_Z + 3.6), (16.8, 0.85, 7.2), mats["ashlar_cream"])
        # Galería / cámara intermedia dividida por columnata con 2 arcos ojivales reales (X = ±24.5)
        div_x = side * 24.5
        for py in (14.5, 23.0, 31.5):
            b_r2.add_box((div_x, py, L2_Z + 3.6), (0.75, 1.0, 7.2), mats["ashlar_dark"])
        for ay in (18.75, 27.25):
            # Enjutas curvas reales + arquivolta limpia sobre cada arco de 7.5 m de la galería intermedia
            b_r2.add_arch_spandrels(
                Vector((div_x, ay, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
                width=7.5, z_spring=L2_Z + 3.2, z_apex=L2_Z + 5.6, z_top=L2_Z + 7.2, wall_thickness=0.72, mat=mats["ashlar_cream"], segs_per_side=5,
            )
            b_decor.add_clean_arch_molding(
                Vector((div_x, ay, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)),
                width=7.5, z_spring=L2_Z + 3.2, z_apex=L2_Z + 5.6, molding_radial=0.30, molding_depth=0.86,
                arch_mat=mats["ashlar_dark"], keystone_mat=mats["gold"], segs_per_side=5,
            )
        # 2 vitrales altos en el muro exterior de la sala ampliada
        for vy in (18.75, 27.25):
            b_r2.add_box((side * 31.9, vy, L2_Z + 3.5), (0.18, 3.0, 4.6), mats["stained_glass"])
        objs.append(b_r2.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 11. L1_Rooms_Ceilings (Techos 100% sellados de las 2 habitaciones L1 y las 2 alas ampliadas L2)
    # ------------------------------------------------------------------
    b_rc = MeshBuilder("L1_Rooms_Ceilings")
    for side in (-1.0, 1.0):
        # Techo L1_Room_Sacristia / L1_Room_Reliquias (Z = 7.5)
        b_rc.add_box((side * 23.2, 0.0, 7.65), (15.4, 19.4, 0.65), mats["ashlar_vault"])
        for by in (-6.0, 0.0, 6.0):
            b_rc.add_box((side * 23.2, by, 7.15), (14.4, 0.55, 0.45), mats["ashlar_dark"])
        # Techo L2_Room_NorthWest / L2_Room_NorthEast ampliados 18 m x 16 m (Z = 16.7)
        b_rc.add_box((side * 24.2, 23.0, L2_Z + 7.35), (17.4, 19.4, 0.65), mats["ashlar_vault"])
        for by in (17.0, 23.0, 29.0):
            b_rc.add_box((side * 24.2, by, L2_Z + 6.85), (16.4, 0.55, 0.45), mats["ashlar_dark"])
    objs.append(b_rc.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 12. L2_StainedGlass (Vitrales laterales, clerestorio, ábside y Gran Rosetón)
    # ------------------------------------------------------------------
    b_sg = MeshBuilder("L2_StainedGlass")
    for i in range(len(BAY_YS) - 1):
        ym = (BAY_YS[i] + BAY_YS[i + 1]) * 0.5
        for side in (-1.0, 1.0):
            # Evitar tapar el arco abierto de L2_Room_NorthWest/East en Y ∈ [21, 25]
            if not (19.0 <= ym <= 27.0):
                wx = side * (hw - 0.18)
                b_sg.add_box((wx, ym, L2_Z + 3.4), (0.18, 2.8, 5.2), mats["stained_glass"])
                b_sg.add_box((wx - side * 0.14, ym, L2_Z + 3.4), (0.18, 0.18, 5.2), mats["ashlar_dark"])
            cx = side * (PILLAR_X - 0.38)
            b_sg.add_box((cx, ym, 17.7), (0.16, 2.6, 4.4), mats["stained_glass"])
            b_sg.add_box((cx - side * 0.12, ym, 17.7), (0.16, 0.16, 4.4), mats["ashlar_dark"])

    # 3 vitrales del ábside
    for ax in (-5.0, 0.0, 5.0):
        b_sg.add_box((ax, hl - 0.18, 12.8), (2.8, 0.22, 13.0), mats["stained_glass"])
        b_sg.add_box((ax, hl - 0.34, 12.8), (0.20, 0.22, 13.0), mats["ashlar_dark"])

    # Gran Rosetón Circular sobre el Coro (Sur)
    rz, ry_r, rad_rose = 16.4, -hl + 0.30, 5.0
    b_sg.add_cylinder((0.0, ry_r, rz), rad_rose, rad_rose, 0.22, 20, mats["stained_glass"], rot_euler=(math.radians(90), 0.0, 0.0))
    b_sg.add_cylinder((0.0, ry_r + 0.22, rz), 1.0, 1.0, 0.32, 12, mats["ashlar_cream"], rot_euler=(math.radians(90), 0.0, 0.0))
    for k in range(12):
        ang = (2.0 * math.pi * k) / 12.0
        ang_next = (2.0 * math.pi * (k + 1)) / 12.0
        p0 = Vector((0.0, ry_r + 0.22, rz))
        p1 = Vector((math.cos(ang) * rad_rose, ry_r + 0.22, rz + math.sin(ang) * rad_rose))
        p2 = Vector((math.cos(ang_next) * rad_rose, ry_r + 0.22, rz + math.sin(ang_next) * rad_rose))
        b_sg.add_beam(p0, p1, 0.18, 0.24, mats["ashlar_cream"])
        b_sg.add_beam(p1, p2, 0.36, 0.36, mats["ashlar_cream"])
    objs.append(b_sg.finalize(col, uv_scale=0.14))

    # ------------------------------------------------------------------
    # 13. L3_Vaults (6 tramos de bóvedas de crucería en X con claves doradas)
    # ------------------------------------------------------------------
    b_v = MeshBuilder("L3_Vaults")
    v_spring, v_apex = 16.9, 20.1
    for py in BAY_YS:
        b_v.add_pointed_arch(Vector((-PILLAR_X, py, v_spring)), Vector((PILLAR_X, py, v_spring)), v_apex, 0.56, 0.65, mats["ashlar_cream"], 5)
    for i in range(len(BAY_YS) - 1):
        y0, y1 = BAY_YS[i], BAY_YS[i + 1]
        ym = (y0 + y1) * 0.5
        b_v.add_pointed_arch(Vector((-PILLAR_X, y0, v_spring)), Vector((PILLAR_X, y1, v_spring)), v_apex, 0.38, 0.46, mats["ashlar_cream"], 5)
        b_v.add_pointed_arch(Vector((PILLAR_X, y0, v_spring)), Vector((-PILLAR_X, y1, v_spring)), v_apex, 0.38, 0.46, mats["ashlar_cream"], 5)
        b_v.add_cylinder((0.0, ym, v_apex - 0.12), 0.65, 0.65, 0.38, 8, mats["gold"])
        for side in (-1.0, 1.0):
            b_v.add_box((side * 4.4, ym, 18.8), (9.2, (y1 - y0) + 0.1, 0.42), mats["ashlar_vault"], rot_euler=(0.0, side * math.radians(22), 0.0))
    b_v.add_box((0.0, 0.0, v_apex + 0.05), (0.45, NAVE_L - 12.0, 0.42), mats["ashlar_cream"])
    objs.append(b_v.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 14. Stairs_L2_L3 (Escalera despejada con barandillas neogóticas y paso 100% abierto al Piso 3!)
    # ------------------------------------------------------------------
    b_s23 = MeshBuilder("Stairs_L2_L3")
    b_s23.add_stair_flight(
        Vector((-10.8, 10.0, L2_Z)), Vector((-10.8, 27.8, 15.0)), 3.2, 20, mats["ashlar_dark"],
        rail_mat=mats["bronze"], rail_builder=b_decor, stone_curb_mat=mats["ashlar_dark"],
        iron_mat=mats["wrought_iron"], cap_mat=mats["gold"], rail_spacing=0.60,
    )
    b_s23.add_box((-10.8, 29.8, 14.775), (4.0, 4.0, 0.45), mats["ashlar_dark"])
    b_s23.add_stair_flight(
        Vector((-8.8, 29.8, 15.0)), Vector((-1.75, 29.8, L3_Z)), 3.2, 20, mats["steel"],
        rail_mat=mats["bronze"], rail_builder=b_decor, stone_curb_mat=mats["ashlar_dark"],
        iron_mat=mats["wrought_iron"], cap_mat=mats["gold"], rail_spacing=0.60,
    )
    objs.append(b_s23.finalize(col, uv_scale=0.3))

    # ------------------------------------------------------------------
    # 15. L3_RoofBridge (Puente central de madera 3.6 m + barandillas neogóticas + cerchas despejando Y ∈ [27.5, 32.0])
    # ------------------------------------------------------------------
    b_l3 = MeshBuilder("L3_RoofBridge")
    b_l3.add_box((0.0, -1.5, L3_Z - 0.18), (3.6, 69.0, 0.36), mats["wood_bridge"])
    # Barandillas neogóticas del puente en Interior_NoCollide_GalleriesRail (vano Oeste de 4.6 m en Y ∈ [27.4, 32.0])
    b_decor_gal.add_neogothic_railing(
        Vector((1.72, -35.5, L3_Z)), Vector((1.72, 32.5, L3_Z)),
        stone_mat=mats["ashlar_dark"], iron_mat=mats["wrought_iron"], handrail_mat=mats["wood_pew"], cap_mat=mats["bronze"], spacing=0.65,
    )
    b_decor_gal.add_neogothic_railing(
        Vector((-1.72, -35.5, L3_Z)), Vector((-1.72, 27.4, L3_Z)),
        stone_mat=mats["ashlar_dark"], iron_mat=mats["wrought_iron"], handrail_mat=mats["wood_pew"], cap_mat=mats["bronze"], spacing=0.65,
    )

    # 8 Cerchas triangulares metálicas (Y = -36 .. +20 -> última cercha en +20 para dejar 100% libre la llegada en Y = +29.8!)
    for ty in range(-36, 25, 8):
        p_l = Vector((-PILLAR_X - 0.4, float(ty), L3_Z + 0.2))
        p_r = Vector((PILLAR_X + 0.4, float(ty), L3_Z + 0.2))
        p_top = Vector((0.0, float(ty), ROOF_TOP - 0.35))
        b_l3.add_beam(p_l, p_top, 0.30, 0.34, mats["steel"])
        b_l3.add_beam(p_r, p_top, 0.30, 0.34, mats["steel"])
        b_l3.add_beam(Vector((-4.4, float(ty), 24.8)), Vector((4.4, float(ty), 24.8)), 0.22, 0.22, mats["steel"])
        b_l3.add_beam(Vector((-4.4, float(ty), 24.8)), Vector((-1.8, float(ty), L3_Z + 0.1)), 0.18, 0.18, mats["steel"])
        b_l3.add_beam(Vector((4.4, float(ty), 24.8)), Vector((1.8, float(ty), L3_Z + 0.1)), 0.18, 0.18, mats["steel"])
    objs.append(b_l3.finalize(col, uv_scale=0.35))

    # ------------------------------------------------------------------
    # 16. Stairs_L3_L4 + CÁMARA DEL MINI-JEFE: TORRE DE LA LINTERNA (L4_MiniBoss_Chamber) + MiniBoss_LockedGate
    # ------------------------------------------------------------------
    b_s34 = MeshBuilder("Stairs_L3_L4")
    b_s34.add_stair_flight(
        Vector((0.0, 33.0, L3_Z)), Vector((0.0, 41.2, L4_Z)), 3.6, 14, mats["ashlar_dark"],
        rail_mat=mats["bronze"], rail_builder=b_decor, stone_curb_mat=mats["ashlar_dark"],
        iron_mat=mats["wrought_iron"], cap_mat=mats["gold"], rail_spacing=0.60,
    )
    # Descanso frente a la reja cerrada
    b_s34.add_box((0.0, 41.9, L4_Z - 0.25), (4.6, 1.8, 0.50), mats["ashlar_dark"])
    objs.append(b_s34.finalize(col, uv_scale=0.28))

    # Sub-objeto independiente: MiniBoss_LockedGate (Reja/Portón Monumental de Hierro y Oro, CanCollide = true!)
    b_gate = MeshBuilder("MiniBoss_LockedGate")
    gy_mb = 42.35
    b_gate.add_box((0.0, gy_mb, L4_Z + 2.6), (4.4, 0.36, 5.2), mats["iron"])
    for gx in (-1.8, -1.2, -0.6, 0.0, 0.6, 1.2, 1.8):
        b_gate.add_cylinder((gx, gy_mb - 0.20, L4_Z + 2.6), 0.07, 0.07, 5.0, 6, mats["steel"])
    for gz in (L4_Z + 1.0, L4_Z + 2.6, L4_Z + 4.2):
        b_gate.add_box((0.0, gy_mb - 0.20, gz), (4.4, 0.16, 0.18), mats["gold"])
    # Sello dorado central de la Llave de la Linterna
    b_gate.add_cylinder((0.0, gy_mb - 0.28, L4_Z + 2.5), 0.55, 0.55, 0.16, 8, mats["gold"], rot_euler=(math.radians(90), 0.0, 0.0))
    b_gate.add_cylinder((0.0, gy_mb + 0.28, L4_Z + 2.5), 0.55, 0.55, 0.16, 8, mats["gold"], rot_euler=(math.radians(90), 0.0, 0.0))
    objs.append(b_gate.finalize(col, uv_scale=0.3))

    # L4_MiniBoss_Chamber — Arena Octagonal de 18 m de diámetro x 12 m de alto con ventanales amarillos emisivos!
    b_mb = MeshBuilder("L4_MiniBoss_Chamber")
    mb_cy = 51.0
    mb_r = 9.2       # Diámetro 18.4 m (apotema = 9.2 * cos(22.5°) = 8.50 m -> borde Sur en Y = 42.50!)
    mb_h = 12.0      # Z = 24.5 -> 36.5
    # Suelo octagonal sólido de piedra grabada + anillo dorado central
    b_mb.add_cylinder((0.0, mb_cy, L4_Z - 0.30), mb_r + 0.4, mb_r + 0.4, 0.60, 8, mats["catacomb_stone"], rot_euler=(0, 0, math.radians(22.5)))
    b_decor.add_cylinder((0.0, mb_cy, L4_Z + 0.03), 4.6, 4.6, 0.05, 16, mats["gold"])
    b_decor.add_cylinder((0.0, mb_cy, L4_Z + 0.05), 4.2, 4.2, 0.05, 16, mats["catacomb_stone"])

    # 8 pilares de esquina y 8 caras del octágono (cara Sur k=6 con entrada abierta de 4.4 m x 5.2 m; 7 caras con ventanales amarillos!)
    side_len = 2.0 * mb_r * math.sin(math.pi / 8.0)  # ~7.04 m
    apothem = mb_r * math.cos(math.pi / 8.0)         # ~8.50 m
    for k in range(8):
        ang_v = math.radians(k * 45.0 + 22.5)
        vx = math.cos(ang_v) * mb_r
        vy = mb_cy + math.sin(ang_v) * mb_r
        b_mb.add_cylinder((vx, vy, L4_Z + mb_h * 0.5), 0.72, 0.64, mb_h, 8, mats["ashlar_cream"])
        b_mb.add_cylinder((vx, vy, L4_Z + 0.7), 0.90, 0.76, 1.4, 8, mats["ashlar_dark"])

        # Centro y ángulo de la cara k
        ang_f = math.radians(k * 45.0)
        fx = math.cos(ang_f) * apothem
        fy = mb_cy + math.sin(ang_f) * apothem
        rot_f = ang_f + math.pi * 0.5
        if k == 6:
            # Cara Sur (entrada desde Stairs_L3_L4, Y ≈ 42.5): dividir en 2 jambas + dintel superior sobre Z = 29.7
            for s in (-1.0, 1.0):
                b_mb.add_box((s * 3.1, fy, L4_Z + mb_h * 0.5), (1.8, 0.85, mb_h), mats["ashlar_cream"])
            b_mb.add_box((0.0, fy, L4_Z + 8.6), (4.6, 0.85, 6.8), mats["ashlar_cream"])
            b_decor.add_pointed_arch(Vector((-2.2, fy - 0.35, L4_Z + 3.0)), Vector((2.2, fy - 0.35, L4_Z + 3.0)), L4_Z + 5.4, 0.42, 0.55, mats["gold"], 4)
        else:
            # 7 caras con zócalo sólido + alto ventanal gótico emisivo amarillo/ámbar dorado (#FFD15C, Emission 2.0) + friso superior
            b_mb.add_box((fx, fy, L4_Z + 1.25), (side_len + 0.4, 0.85, 2.5), mats["ashlar_dark"], rot_euler=(0, 0, rot_f))
            b_mb.add_box((fx, fy, L4_Z + 6.4), (side_len - 0.6, 0.45, 7.8), mats["lantern_glass"], rot_euler=(0, 0, rot_f))
            # Parteluz gótico central en cada ventanal
            b_mb.add_box((fx, fy, L4_Z + 6.4), (0.36, 0.65, 7.8), mats["ashlar_dark"], rot_euler=(0, 0, rot_f))
            b_mb.add_box((fx, fy, L4_Z + 11.15), (side_len + 0.4, 0.85, 1.8), mats["ashlar_cream"], rot_euler=(0, 0, rot_f))
    objs.append(b_mb.finalize(col, uv_scale=0.20))

    # ------------------------------------------------------------------
    # 17. TECHOS 100% SELLADOS (L2_SideCeilings + L3_RoofShell + L4_LanternRoof — CERO CIELO VISIBLE!)
    # ------------------------------------------------------------------
    b_sc = MeshBuilder("L2_SideCeilings")
    for side in (-1.0, 1.0):
        # Cierra completamente galerías Oeste/Este (X ∈ [±8.0, ±16.8], Y ∈ [-42.8, +42.8], Z = 23.8 m)
        b_sc.add_box((side * 12.4, 0.0, 23.8), (8.8, NAVE_L + 1.8, 0.65), mats["ashlar_vault"])
        for py in BAY_YS:
            b_sc.add_box((side * 12.4, py, 23.35), (7.6, 0.55, 0.45), mats["ashlar_dark"])
    objs.append(b_sc.finalize(col, uv_scale=0.22))

    b_rs = MeshBuilder("L3_RoofShell")
    # Faldones inclinados continuos cubriendo todo el ancho (X ∈ [-16.8, +16.8]) y largo (Y ∈ [-43.0, +43.0])
    for side in (-1.0, 1.0):
        b_rs.add_box(
            (side * 8.2, 0.0, 26.5),
            (18.2, NAVE_L + 2.2, 0.60),
            mats["ashlar_dark"],
            rot_euler=(0.0, side * math.radians(22), 0.0),
        )
    # Hastial Sur completo arriba del Gran Rosetón
    b_rs.add_box((0.0, -hl - 0.42, 26.2), (TOTAL_W + 2.2, 0.90, 8.6), mats["ashlar_cream"])
    # Tapa superior horizontal sellando la cumbrera de toda la nave (Z = 30.1)
    b_rs.add_box((0.0, 0.0, 30.1), (TOTAL_W + 2.4, NAVE_L + 2.6, 0.65), mats["ashlar_dark"])
    # Cierre del paso hacia la Linterna (Y = 42.0 -> 43.2) para 0% filtración de cielo sobre Stairs_L3_L4
    b_rs.add_box((0.0, 42.4, 30.1), (7.0, 2.2, 0.65), mats["ashlar_dark"])
    for side in (-1.0, 1.0):
        b_rs.add_box((side * 2.6, 42.4, 27.3), (0.85, 2.2, 6.2), mats["ashlar_cream"])
    objs.append(b_rs.finalize(col, uv_scale=0.25))

    b_lr = MeshBuilder("L4_LanternRoof")
    # Bóveda octagonal + pirámide cerrada sobre la Cámara de la Linterna (Z = 36.5 -> 39.8)
    b_lr.add_cylinder((0.0, mb_cy, L4_Z + mb_h + 0.35), mb_r + 0.6, mb_r + 0.6, 0.70, 8, mats["ashlar_vault"], rot_euler=(0, 0, math.radians(22.5)))
    b_lr.add_cylinder((0.0, mb_cy, L4_Z + mb_h + 2.1), mb_r + 0.4, 0.4, 3.0, 8, mats["ashlar_dark"], rot_euler=(0, 0, math.radians(22.5)))
    # 8 nervaduras radiales internas doradas convergiendo en la clave central
    for k in range(8):
        ang_v = math.radians(k * 45.0 + 22.5)
        p0 = Vector((math.cos(ang_v) * (mb_r - 0.3), mb_cy + math.sin(ang_v) * (mb_r - 0.3), L4_Z + mb_h - 0.2))
        p1 = Vector((0.0, mb_cy, L4_Z + mb_h + 0.1))
        b_lr.add_beam(p0, p1, 0.32, 0.38, mats["gold"])
    objs.append(b_lr.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 18. CATACUMBAS (3 sub-mallas independientes con boca superior 100% abierta)
    # ------------------------------------------------------------------
    cx = 11.6
    b_cat_st = MeshBuilder("Catacombs_Stairs")
    b_cat_st.add_stair_flight(Vector((cx, 27.2, 0.0)), Vector((cx, 39.2, -6.0)), 3.6, 22, mats["catacomb_stone"], mats["iron"], rail_builder=b_decor)
    b_cat_st.add_box((cx, 43.0, -6.30), (6.4, 8.2, 0.60), mats["catacomb_stone"])
    objs.append(b_cat_st.finalize(col, uv_scale=0.25))

    b_cat_w = MeshBuilder("Catacombs_Walls")
    for side in (-1.0, 1.0):
        b_cat_w.add_box((cx + side * 2.45, 37.0, -3.2), (0.85, 20.5, 6.8), mats["catacomb_stone"])
        for ny, nz in ((31.0, -1.6), (36.0, -4.1), (41.5, -5.0)):
            b_cat_w.add_box((cx + side * 1.95, ny, nz), (0.35, 0.85, 0.14), mats["ashlar_dark"])
            b_cat_w.add_cylinder((cx + side * 1.88, ny, nz + 0.25), 0.07, 0.06, 0.36, 6, mats["wax"])
            b_cat_w.add_uv_sphere((cx + side * 1.88, ny, nz + 0.50), 0.07, mats["flame"], scale_xyz=(0.7, 0.7, 1.5))
    b_cat_w.add_box((cx, 47.2, -3.2), (6.4, 0.9, 6.8), mats["catacomb_stone"])
    objs.append(b_cat_w.finalize(col, uv_scale=0.25))

    b_cat_g = MeshBuilder("Catacombs_Gate")
    gy = 46.55
    b_cat_g.add_pointed_arch(Vector((cx - 1.75, gy - 0.2, -6.0)), Vector((cx + 1.75, gy - 0.2, -6.0)), -1.6, 0.55, 0.55, mats["ashlar_dark"], 5)
    b_cat_g.add_box((cx, gy, -3.8), (3.4, 0.35, 4.4), mats["iron"])
    for bx in (-1.1, -0.55, 0.0, 0.55, 1.1):
        b_cat_g.add_cylinder((cx + bx, gy - 0.20, -3.8), 0.06, 0.06, 4.2, 6, mats["steel"])
    for side in (-1.0, 1.0):
        b_cat_g.add_cylinder((cx + side * 0.42, gy - 0.28, -4.0), 0.16, 0.16, 0.08, 8, mats["gold"], rot_euler=(math.radians(90), 0, 0))
    objs.append(b_cat_g.finalize(col, uv_scale=0.25))

    # Finalizar Interior_NoCollide_Decor e Interior_NoCollide_GalleriesRail
    objs.append(b_decor.finalize(col, uv_scale=0.30))
    objs.append(b_decor_gal.finalize(col, uv_scale=0.30))

    return objs


def setup_eevee(res_x: int, res_y: int) -> None:
    scene = bpy.context.scene
    avail = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail else avail[0]
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    vt = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
    scene.view_settings.exposure = 0.28

    world = bpy.data.worlds.new("BasilicaV3World")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.04, 0.05, 0.09, 1.0)
        bg.inputs["Strength"].default_value = 0.55


def point_at(obj: bpy.types.Object, target: Vector) -> None:
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_qa_views() -> None:
    setup_eevee(1280, 720)
    temp: list[bpy.types.Object] = []

    def add_pt(name: str, loc: Vector, energy: float, color: tuple[float, float, float]) -> None:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        ld.use_shadow = False
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        temp.append(lo)

    for y in (-26.0, -8.0, 10.0, 28.0):
        add_pt(f"NaveWarm_{y}", Vector((0.0, y, 5.5)), 1800.0, (1.0, 0.78, 0.48))
        add_pt(f"VaultBlue_{y}", Vector((0.0, y, 17.0)), 2400.0, (0.74, 0.84, 1.0))
    add_pt("SacristiaLight", Vector((-22.5, 0.0, 4.8)), 1400.0, (1.0, 0.74, 0.42))
    add_pt("ReliquiasLight", Vector((22.5, 0.0, 4.8)), 1400.0, (1.0, 0.74, 0.42))
    add_pt("LanternLight1", Vector((0.0, 51.0, L4_Z + 6.5)), 2600.0, (1.0, 0.84, 0.42))
    add_pt("LanternLight2", Vector((0.0, 44.5, L4_Z + 3.5)), 1200.0, (1.0, 0.80, 0.45))

    # Luces adicionales en Piso 2 ampliado y paso Stairs_L2_L3 -> L3_RoofBridge
    add_pt("L2RoomWLight", Vector((-24.0, 23.0, L2_Z + 4.5)), 1800.0, (1.0, 0.80, 0.50))
    add_pt("L2GalleryLight", Vector((-12.0, 16.0, L2_Z + 5.0)), 1800.0, (0.95, 0.86, 0.72))
    add_pt("L2L3PassLight", Vector((-6.0, 29.8, 19.5)), 2200.0, (1.0, 0.88, 0.68))
    add_pt("L3BridgeEndLight", Vector((0.0, 26.0, L3_Z + 3.5)), 1800.0, (0.90, 0.92, 1.0))

    cam_d = bpy.data.cameras.new("QACam")
    cam_o = bpy.data.objects.new("QACam", cam_d)
    ru.link_object(cam_o)
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    # 1. qa_arch_fixed.png — Primer plano de un arco gótico real (Sacristía) con enjutas curvas y clave central
    cam_d.lens = 24.0
    cam_o.location = Vector((-9.5, -3.2, 3.0))
    point_at(cam_o, Vector((-16.5, 0.0, 3.8)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_arch_fixed.png")
    bpy.ops.render.render(write_still=True)

    # 2. qa_stairs_railing.png — Barandillas neogóticas realistas + llegada 100% abierta de Stairs_L2_L3 al Puente L3
    cam_d.lens = 21.0
    cam_o.location = Vector((-11.2, 29.8, 17.0))
    point_at(cam_o, Vector((0.5, 29.8, L3_Z + 1.4)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_stairs_railing.png")
    bpy.ops.render.render(write_still=True)

    # 3. qa_L2_expanded.png — Piso 2 ampliado (galería + ala 18x16 con arcos reales y techo 100% sellado)
    cam_d.lens = 19.0
    cam_o.location = Vector((-13.2, 15.0, L2_Z + 2.8))
    point_at(cam_o, Vector((-25.5, 24.5, L2_Z + 3.8)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_L2_expanded.png")
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
    ru.ensure_output_dirs()
    ru.clear_scene()
    mats = make_materials()
    col = bpy.data.collections.new("Basilica_Interior_V3")
    bpy.context.scene.collection.children.link(col)
    objs = build_expanded_basilica(col, mats)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    sub_stats = {o.name: ru.count_triangles([o]) for o in objs}
    max_sub = max(sub_stats.values())
    min_v, max_v = ru.compute_world_bounds(objs)
    sz_m = max_v - min_v
    sz_s = sz_m * ru.M_TO_STUD

    out_glb = ru.export_glb(objs, "Basilica_Interior.glb")
    render_qa_views()

    report = {
        "Basilica_Interior.glb": {
            "path": str(out_glb),
            "total_triangles": sum(sub_stats.values()),
            "max_subobject_triangles": max_sub,
            "all_under_9000": max_sub < 9000,
            "subobjects": sub_stats,
            "dimensions_m": [round(sz_m.x, 2), round(sz_m.y, 2), round(sz_m.z, 2)],
            "dimensions_studs": [round(sz_s.x, 1), round(sz_s.y, 1), round(sz_s.z, 1)],
            "min_z_m": round(min_v.z, 3),
            "max_z_m": round(max_v.z, 3),
        }
    }

    print("=== BASILICA_INTERIOR_V3_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== BASILICA_INTERIOR_V3_QA_JSON_END ===")


if __name__ == "__main__":
    main()
