"""
build_basilica_interior.py — Reconstrucción de Alta Fidelidad (3 Pisos + Catacumbas) de la
Basílica del Voto Nacional en Blender 5.3.0 (Regla Anti-Blanco + mampostería de piedra sillar empacada).

Exporta:
  - assets/exports/Basilica_Interior.glb (72 m largo x 28 m ancho x 28 m alto + descenso a -6 m)
    13 sub-objetos caminables independientes (< 9.000 tris c/u):
      L1_Floor, L1_Walls, L1_Pillars, L1_Arches, L1_Pews, L1_Altar,
      Stairs_L1_L2, L2_Galleries, L2_StainedGlass,
      L3_Vaults, Stairs_L2_L3, L3_RoofBridge, Catacombs_Descent
  - assets/exports/Floor_CandleCluster.glb (racimo modular de 6 velas derretidas)

Genera 4 renders Auto-QA en assets/previews/:
  - basilica_L1_nave.png
  - basilica_L2_gallery.png
  - basilica_L3_bridge.png
  - basilica_catacombs_entry.png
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

NAVE_L = 72.0        # Y: [-36.0, +36.0] (Sur = Entrada -36, Norte = Altar +36)
TOTAL_W = 28.0       # X: [-14.0, +14.0]
L2_Z = 9.0           # Piso 2: Galerías / Triforio y Coro
L3_Z = 20.2          # Piso 3: Puente de madera sobre las bóvedas
ROOF_TOP = 28.0      # Cumbrera metálica superior
PILLAR_X = 8.0       # Hileras de columnas en X = ±8.0 (nave central 16 m entre columnas)
BAY_YS = [-24.0, -16.0, -8.0, 0.0, 8.0, 16.0, 24.0]  # 6 tramos de bóvedas de crucería


# ======================================================================================
# Texturas PNG 256x256 empacadas (Piedra Sillar con juntas, Mármol Rombos y Vitrales)
# ======================================================================================
def create_ashlar_stone_material(
    name: str,
    base_hex: str,
    mortar_hex: str,
    roughness: float = 0.80,
) -> bpy.types.Material:
    """Textura PNG 256x256 de mampostería de piedra sillar con juntas y variación tonal por bloque."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    br, bg, bb = ru.hex_to_srgb(base_hex)
    mr, mg, mb = ru.hex_to_srgb(mortar_hex)
    rng = random.Random(int(hashlib.md5(name.encode()).hexdigest()[:8], 16))

    # Variación por bloque sillar (8 filas x 4 columnas)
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
    bsdf.inputs["Roughness"].default_value = 0.28
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.35
    return mat


def create_stained_glass_material(name: str = "Mat_L2_StainedGlass") -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    palette = (
        ru.hex_to_srgb("#1E4FB8"),
        ru.hex_to_srgb("#B81E2E"),
        ru.hex_to_srgb("#E69B2E"),
        ru.hex_to_srgb("#1E4FB8"),
        ru.hex_to_srgb("#F5D05A"),
        ru.hex_to_srgb("#9E1C28"),
    )
    c_lead = ru.hex_to_srgb("#141418")
    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        for x in range(size):
            cx, cy = (x - 128) / 128.0, (y - 128) / 128.0
            rad = math.hypot(cx, cy)
            ang = (math.atan2(cy, cx) + math.pi) / (2.0 * math.pi)
            if ((ang * 12.0) % 1.0) < 0.065 or ((rad * 5.0) % 1.0) < 0.065 or (x % 32) < 2 or (y % 32) < 2:
                col = c_lead
            else:
                col = palette[(int(ang * 12.0) + int(rad * 5.0)) % len(palette)]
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
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = 1.15
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.22
    return mat


class MeshBuilder:
    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.materials: list[bpy.types.Material] = []
        self._idx: dict[str, int] = {}

    def mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._idx:
            self._idx[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._idx[mat.name]

    def _assign(self, faces: Sequence[bmesh.types.BMFace], mat: bpy.types.Material) -> None:
        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx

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
        self._assign([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_beam(self, p0: Vector, p1: Vector, w: float, h: float, mat: bpy.types.Material) -> None:
        """Viga/nervadura orientada exactamente entre dos puntos 3D."""
        v = p1 - p0
        length = v.length
        if length < 1e-4:
            return
        mid = (p0 + p1) * 0.5
        d = v.normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(d.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        side = d.cross(ref).normalized()
        up = side.cross(d).normalized()
        rot_m = Matrix((
            (side.x, d.x, up.x, 0.0),
            (side.y, d.y, up.y, 0.0),
            (side.z, d.z, up.z, 0.0),
            (0.0, 0.0, 0.0, 1.0),
        ))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=Matrix.Translation(mid) @ rot_m @ Matrix.Diagonal((w, length + 0.06, h, 1.0)))
        verts = set(res["verts"])
        self._assign([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_cylinder(
        self,
        center: tuple[float, float, float],
        r1: float,
        r2: float,
        h: float,
        seg: int,
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=seg,
            radius1=r1, radius2=r2, depth=h, matrix=mt @ mr,
        )
        verts = set(res["verts"])
        self._assign([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_uv_sphere(
        self,
        center: tuple[float, float, float],
        radius: float,
        mat: bpy.types.Material,
        scale_xyz: tuple[float, float, float] = (1.0, 1.0, 1.0),
        u_seg: int = 8,
        v_seg: int = 6,
    ) -> None:
        ms = Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0))
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=u_seg, v_segments=v_seg, radius=radius, matrix=mt @ ms)
        verts = set(res["verts"])
        self._assign([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_pointed_arch(
        self,
        p_start: Vector,
        p_end: Vector,
        apex_z: float,
        w: float,
        h: float,
        mat: bpy.types.Material,
        steps: int = 5,
    ) -> None:
        mid = (p_start + p_end) * 0.5
        apex = Vector((mid.x, mid.y, apex_z))
        for a, b in ((p_start, apex), (p_end, apex)):
            pts: list[Vector] = []
            for i in range(steps + 1):
                t = i / steps
                xy = a.lerp(b, t)
                z = a.z + (b.z - a.z) * math.sin(t * math.pi * 0.5)
                pts.append(Vector((xy.x, xy.y, z)))
            for i in range(steps):
                self.add_beam(pts[i], pts[i + 1], w, h, mat)

    def add_stair_flight(
        self,
        start_pos: Vector,
        end_pos: Vector,
        width: float,
        steps: int,
        step_mat: bpy.types.Material,
        rail_mat: bpy.types.Material,
    ) -> None:
        """Escalera caminable sólida con peldaños cómodos y barandales laterales."""
        delta = end_pos - start_pos
        horiz = Vector((delta.x, delta.y, 0.0))
        run_len = horiz.length
        dir_xy = horiz.normalized()
        side_xy = Vector((-dir_xy.y, dir_xy.x, 0.0))
        rise = delta.z
        step_run = run_len / steps
        step_rise = rise / steps

        for i in range(steps):
            t = (i + 0.5) / steps
            px = start_pos.x + delta.x * t
            py = start_pos.y + delta.y * t
            pz = start_pos.z + step_rise * (i + 0.5)
            rot_z = math.atan2(dir_xy.y, dir_xy.x)
            self.add_box(
                (px, py, pz),
                (step_run + 0.14, width, abs(step_rise) + 0.18),
                step_mat,
                rot_euler=(0.0, 0.0, rot_z),
            )
        # Barandales laterales inclinados
        for side in (-1.0, 1.0):
            off = side_xy * (side * (width * 0.5 - 0.1))
            self.add_beam(start_pos + off + Vector((0, 0, 1.05)), end_pos + off + Vector((0, 0, 1.05)), 0.10, 0.12, rail_mat)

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
        "ashlar_cream": create_ashlar_stone_material("BI3_AshlarCream", "#B8AF9E", "#5A544B", roughness=0.78),
        "ashlar_dark": create_ashlar_stone_material("BI3_AshlarDark", "#5C5852", "#2C2A28", roughness=0.84),
        "ashlar_vault": create_ashlar_stone_material("BI3_AshlarVault", "#9A9284", "#4D4840", roughness=0.80),
        "catacomb_stone": create_ashlar_stone_material("BI3_CatacombStone", "#3C3A40", "#1A191D", roughness=0.88),
        "gold": ru.create_pbr_material("BI3_GildedGold", "#B89644", metallic=0.86, roughness=0.32, grain=0.03),
        "steel": ru.create_pbr_material("BI3_RoofSteel", "#363B42", metallic=0.85, roughness=0.38, grain=0.035),
        "iron": ru.create_pbr_material("BI3_CryptIron", "#24262B", metallic=0.88, roughness=0.42, grain=0.035),
        "wood_bridge": ru.create_pbr_material("BI3_BridgePlanks", "#5C3D28", roughness=0.74, grain=0.055),
        "wood_pew": ru.create_pbr_material("BI3_DarkWood", "#422618", roughness=0.68, grain=0.045),
        "red_velvet": ru.create_pbr_material("BI3_WineVelvet", "#6E1E24", roughness=0.84, grain=0.04),
        "marble_altar": ru.create_pbr_material("BI3_AltarMarble", "#DED7C6", roughness=0.34, coat_weight=0.3, grain=0.03),
        "wax": ru.create_pbr_material("BI3_CandleWax", "#EAE0C8", roughness=0.55, grain=0.03),
        "wick": ru.create_pbr_material("BI3_CandleWick", "#1C1A1A", roughness=0.90, grain=0.02),
        "flame": ru.create_pbr_material(
            "BI3_CandleFlame", "#FFAE38", roughness=0.15,
            emission_color="#FFAE38", emission_strength=4.5, grain=0.02,
        ),
    }


def build_three_floor_basilica(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []
    hw = TOTAL_W * 0.5   # 14.0
    hl = NAVE_L * 0.5    # 36.0
    ft = 0.35

    # ------------------------------------------------------------------
    # 1. L1_Floor dividido en 4 LOSAS RECTANGULARES SÓLIDAS SEPARADAS (cero hueco booleano -> cero piso invisible)
    #    Deja 100% libre el hueco de Catacumbas: X ∈ [7.8, 12.6], Y ∈ [22.0, 34.5]
    # ------------------------------------------------------------------
    b_fl_main = MeshBuilder("L1_Floor_Main")
    b_fl_main.add_box((0.0, -7.0, -ft * 0.5), (TOTAL_W, 58.0, ft), mats["marble_floor"])
    objs.append(b_fl_main.finalize(col, uv_scale=0.16))

    b_fl_side_a = MeshBuilder("L1_Floor_SideA")
    b_fl_side_a.add_box((-3.1, 29.0, -ft * 0.5), (21.8, 14.0, ft), mats["marble_floor"])
    objs.append(b_fl_side_a.finalize(col, uv_scale=0.16))

    b_fl_side_b = MeshBuilder("L1_Floor_SideB")
    b_fl_side_b.add_box((13.3, 29.0, -ft * 0.5), (1.4, 14.0, ft), mats["marble_floor"])
    objs.append(b_fl_side_b.finalize(col, uv_scale=0.16))

    b_fl_back = MeshBuilder("L1_Floor_Back")
    b_fl_back.add_box((10.2, 35.25, -ft * 0.5), (4.8, 1.5, ft), mats["marble_floor"])
    objs.append(b_fl_back.finalize(col, uv_scale=0.16))

    # ------------------------------------------------------------------
    # 2. L1_Walls (Muros exteriores + pilastras de capillas reducidas para pasillos >= 4m libres)
    # ------------------------------------------------------------------
    b_w = MeshBuilder("L1_Walls")
    wt = 0.85
    for side in (-1.0, 1.0):
        b_w.add_box((side * (hw + wt * 0.5), 0.0, 15.5), (wt, NAVE_L + wt * 2, 31.0), mats["ashlar_cream"])
        # Pilastras de capillas laterales (1.1 m, saltando Y=-24 y Y=-16 para no rozar Stairs_L1_L2)
        for py in BAY_YS:
            if py <= -15.0:
                continue
            b_w.add_box((side * (hw - 0.55), py, L2_Z * 0.5), (1.1, 0.65, L2_Z), mats["ashlar_dark"])
        b_w.add_box((side * PILLAR_X, 0.0, 17.2), (0.62, NAVE_L, 6.8), mats["ashlar_cream"])

    b_w.add_box((0.0, -hl - wt * 0.5, 14.5), (TOTAL_W + wt * 2, wt, 29.0), mats["ashlar_cream"])
    b_w.add_box((0.0, -hl + 0.25, 3.2), (5.4, 0.5, 6.4), mats["wood_pew"])
    b_w.add_box((0.0, -hl + 0.52, 3.2), (0.25, 0.16, 6.4), mats["gold"])

    b_w.add_box((0.0, hl + wt * 0.5, 14.5), (16.5, wt, 29.0), mats["ashlar_cream"])
    for side in (-1.0, 1.0):
        b_w.add_box((side * 10.8, hl - 2.6, 14.5), (8.6, wt, 29.0), mats["ashlar_cream"], rot_euler=(0.0, 0.0, side * math.radians(-38)))
    objs.append(b_w.finalize(col, uv_scale=0.18))

    # ------------------------------------------------------------------
    # 3. L1_Pillars (Adelgazadas -35% en X/Y -> pasillos laterales > 4.2 m libres y cero roce con escaleras)
    # ------------------------------------------------------------------
    b_pil = MeshBuilder("L1_Pillars")
    for py in BAY_YS:
        for side in (-1.0, 1.0):
            px = side * PILLAR_X
            b_pil.add_cylinder((px, py, 0.70), 0.80, 0.70, 1.4, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 8.6), 0.48, 0.45, 15.6, 10, mats["ashlar_cream"])
            for ang_d in (0, 90, 180, 270):
                ar = math.radians(ang_d)
                b_pil.add_cylinder((px + math.cos(ar) * 0.44, py + math.sin(ar) * 0.44, 8.6), 0.15, 0.14, 15.4, 6, mats["ashlar_cream"])
            b_pil.add_cylinder((px, py, 8.85), 0.56, 0.74, 0.60, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 16.4), 0.55, 0.78, 0.80, 8, mats["ashlar_dark"])
            b_pil.add_cylinder((px, py, 15.9), 0.60, 0.60, 0.18, 8, mats["gold"])
            bx = px - side * 0.68
            b_pil.add_box((bx, py, 6.2), (0.08, 1.05, 2.7), mats["red_velvet"])
            b_pil.add_box((bx, py, 7.60), (0.14, 1.25, 0.14), mats["gold"])
    objs.append(b_pil.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 4. L1_Arches (Arcos ojivales con arquivoltas en 2 niveles de profundidad)
    # ------------------------------------------------------------------
    b_arch = MeshBuilder("L1_Arches")
    for i in range(len(BAY_YS) - 1):
        y0, y1 = BAY_YS[i], BAY_YS[i + 1]
        for side in (-1.0, 1.0):
            px = side * PILLAR_X
            # Arcada baja (L1) con 2 arquivoltas escalonadas
            b_arch.add_pointed_arch(Vector((px, y0, 5.2)), Vector((px, y1, 5.2)), 8.6, 0.95, 0.45, mats["ashlar_dark"], 4)
            b_arch.add_pointed_arch(Vector((px - side * 0.22, y0, 5.4)), Vector((px - side * 0.22, y1, 5.4)), 8.85, 0.48, 0.38, mats["ashlar_cream"], 4)
            # Arcada alta (L2 Triforio) con 2 arquivoltas
            b_arch.add_pointed_arch(Vector((px, y0, 12.2)), Vector((px, y1, 12.2)), 15.6, 0.85, 0.42, mats["ashlar_dark"], 4)
            b_arch.add_pointed_arch(Vector((px - side * 0.20, y0, 12.4)), Vector((px - side * 0.20, y1, 12.4)), 15.85, 0.42, 0.34, mats["ashlar_cream"], 4)
    objs.append(b_arch.finalize(col, uv_scale=0.25))

    # ------------------------------------------------------------------
    # 5. L1_Pews (Bancas madera oscura + tapiz rojo vino dejando pasillo central >= 9.0 m libres)
    # ------------------------------------------------------------------
    b_pew = MeshBuilder("L1_Pews")
    pew_ys = [-20.0, -17.6, -15.2, -12.8, -10.4, -8.0, 2.0, 4.4, 6.8, 9.2, 11.6, 14.0]
    for py in pew_ys:
        for side in (-1.0, 1.0):
            px = side * 5.85  # Borde interno en ±4.65 -> 9.3 m (~33 studs) libres en el pasillo central!
            pw = 2.40
            b_pew.add_box((px, py, 0.46), (pw, 0.56, 0.10), mats["wood_pew"])
            b_pew.add_box((px, py, 0.54), (pw - 0.14, 0.44, 0.07), mats["red_velvet"])
            b_pew.add_box((px, py - 0.25, 0.90), (pw, 0.10, 0.78), mats["wood_pew"])
            for es in (-1.0, 1.0):
                b_pew.add_box((px + es * (pw * 0.46), py - 0.02, 0.48), (0.12, 0.60, 0.96), mats["wood_pew"])
    objs.append(b_pew.finalize(col, uv_scale=0.4))

    # ------------------------------------------------------------------
    # 6. L1_Altar (Altar octagonal de 3 escalones + retablo neogótico de 3 arcos dorados)
    # ------------------------------------------------------------------
    b_alt = MeshBuilder("L1_Altar")
    ay = 29.0
    b_alt.add_cylinder((0.0, ay, 0.16), 7.2, 7.2, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    b_alt.add_cylinder((0.0, ay, 0.48), 6.2, 6.2, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    b_alt.add_cylinder((0.0, ay, 0.80), 5.2, 5.2, 0.32, 8, mats["marble_altar"], rot_euler=(0, 0, math.radians(22.5)))
    az = 0.96
    # Mesa de altar + frontal rojo vino + borde dorado
    b_alt.add_box((0.0, ay + 0.5, az + 0.65), (4.6, 1.7, 1.30), mats["marble_altar"])
    b_alt.add_box((0.0, ay + 0.5, az + 1.36), (5.0, 2.0, 0.16), mats["gold"])
    b_alt.add_box((0.0, ay - 0.36, az + 0.65), (3.5, 0.08, 0.88), mats["red_velvet"])
    # Retablo neogótico de 3 arcos dorados detrás de la mesa
    ry = ay + 2.4
    b_alt.add_box((0.0, ry, az + 3.4), (7.6, 0.55, 6.8), mats["ashlar_dark"])
    for rx, rh in ((-2.4, 5.2), (0.0, 6.6), (2.4, 5.2)):
        b_alt.add_pointed_arch(Vector((rx - 1.0, ry - 0.32, az + 1.2)), Vector((rx + 1.0, ry - 0.32, az + 1.2)), az + rh, 0.28, 0.35, mats["gold"], 4)
        b_alt.add_cylinder((rx - 1.0, ry - 0.32, az + 2.8), 0.14, 0.12, 3.2, 6, mats["gold"])
        b_alt.add_cylinder((rx + 1.0, ry - 0.32, az + 2.8), 0.14, 0.12, 3.2, 6, mats["gold"])
    # Cruz monumental dorada + 2 candelabros
    b_alt.add_box((0.0, ay + 1.2, az + 3.2), (0.28, 0.24, 3.4), mats["gold"])
    b_alt.add_box((0.0, ay + 1.2, az + 3.95), (1.85, 0.24, 0.28), mats["gold"])
    for side in (-1.0, 1.0):
        b_alt.add_cylinder((side * 3.2, ay + 0.5, az + 1.2), 0.36, 0.12, 2.4, 8, mats["gold"])
        b_alt.add_cylinder((side * 3.2, ay + 0.5, az + 2.65), 0.14, 0.13, 0.55, 8, mats["wax"])
        b_alt.add_uv_sphere((side * 3.2, ay + 0.5, az + 3.02), 0.13, mats["flame"], scale_xyz=(0.65, 0.65, 1.5))
    objs.append(b_alt.finalize(col, uv_scale=0.35))

    # ------------------------------------------------------------------
    # 7. Stairs_L1_L2 (2 escaleras amplias de 2.8m en esquinas Sur: X = ±12.1, Y = -12 -> -28.5, Z = 0 -> 9.0)
    # ------------------------------------------------------------------
    b_s12 = MeshBuilder("Stairs_L1_L2")
    for side in (-1.0, 1.0):
        sx = side * 12.1
        b_s12.add_stair_flight(Vector((sx, -12.0, 0.0)), Vector((sx, -28.5, L2_Z)), 2.8, 28, mats["ashlar_dark"], mats["gold"])
    objs.append(b_s12.finalize(col, uv_scale=0.3))

    # ------------------------------------------------------------------
    # 8. L2_Galleries divididas en losas sólidas separadas para dejar 100% DESTAPADA toda la caja de Stairs_L1_L2!
    #    Vano abierto sobre escaleras: X ∈ [±10.5, ±14.0], Y ∈ [-28.5, -11.5] (> 10 m de altura libre!)
    # ------------------------------------------------------------------
    b_l2_choir = MeshBuilder("L2_Galleries_Choir")
    b_l2_choir.add_box((0.0, -32.25, L2_Z - 0.30), (TOTAL_W, 7.5, 0.60), mats["ashlar_cream"])
    b_l2_choir.add_box((0.0, -28.65, L2_Z + 1.08), (PILLAR_X * 2.0, 0.22, 0.16), mats["gold"])
    b_l2_choir.add_box((0.0, -28.65, L2_Z + 0.18), (PILLAR_X * 2.0, 0.22, 0.18), mats["ashlar_dark"])
    for gx in range(-12, 13):
        b_l2_choir.add_box((gx * 0.64, -28.65, L2_Z + 0.62), (0.09, 0.09, 0.88), mats["gold"])
    objs.append(b_l2_choir.finalize(col, uv_scale=0.22))

    for side_tag, side in (("L2_Galleries_West", -1.0), ("L2_Galleries_East", 1.0)):
        b_g = MeshBuilder(side_tag)
        # Pasarela interior junto al barandal que une el Coro (-28.5) con la galería (-11.5) SIN tapar X = ±12.1!
        b_g.add_box((side * 9.35, -20.0, L2_Z - 0.30), (2.1, 17.0, 0.60), mats["ashlar_cream"])
        # Galería lateral ancha desde Y = -11.5 hasta Y = +25.0 (ya fuera de la caja de escaleras)
        b_g.add_box((side * 11.1, 6.75, L2_Z - 0.30), (5.6, 36.5, 0.60), mats["ashlar_cream"])
        # Barandal dorado mirando hacia la nave central (en X = ±8.25)
        rx = side * 8.25
        b_g.add_box((rx, -1.75, L2_Z + 1.08), (0.20, 53.0, 0.16), mats["gold"])
        b_g.add_box((rx, -1.75, L2_Z + 0.18), (0.22, 53.0, 0.18), mats["ashlar_dark"])
        for gy in range(-26, 25, 2):
            b_g.add_box((rx, float(gy), L2_Z + 0.62), (0.09, 0.09, 0.88), mats["gold"])
        objs.append(b_g.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 9. L2_StainedGlass (Ventanales ojivales con parteluz + Gran Rosetón con 12 radios 3D)
    # ------------------------------------------------------------------
    b_sg = MeshBuilder("L2_StainedGlass")
    for i in range(len(BAY_YS) - 1):
        ym = (BAY_YS[i] + BAY_YS[i + 1]) * 0.5
        for side in (-1.0, 1.0):
            # Ventanal lateral en Piso 2 (en muro exterior X = ±13.85) con marco y parteluz
            wx = side * (hw - 0.18)
            b_sg.add_box((wx, ym, L2_Z + 3.2), (0.18, 2.8, 5.2), mats["stained_glass"])
            b_sg.add_box((wx - side * 0.14, ym, L2_Z + 3.2), (0.18, 0.18, 5.2), mats["ashlar_dark"])
            # Ventanal alto de clerestorio (X = ±7.65)
            cx = side * (PILLAR_X - 0.38)
            b_sg.add_box((cx, ym, 17.2), (0.16, 2.5, 4.4), mats["stained_glass"])
            b_sg.add_box((cx - side * 0.12, ym, 17.2), (0.16, 0.16, 4.4), mats["ashlar_dark"])
    # 3 vitrales altos del ábside detrás del retablo
    for ax in (-4.8, 0.0, 4.8):
        b_sg.add_box((ax, hl - 0.18, 12.2), (2.8, 0.22, 12.5), mats["stained_glass"])
        b_sg.add_box((ax, hl - 0.34, 12.2), (0.20, 0.22, 12.5), mats["ashlar_dark"])

    # Gran Rosetón Circular sobre el Coro (Y = -hl + 0.30, Z = 15.6) con anillo y 12 radios de piedra 3D
    rz = 15.6
    ry = -hl + 0.30
    rad_rose = 4.6
    b_sg.add_cylinder((0.0, ry, rz), rad_rose, rad_rose, 0.22, 20, mats["stained_glass"], rot_euler=(math.radians(90), 0.0, 0.0))
    # 12 radios de tracería en relieve 3D por delante del vidrio + núcleo central
    b_sg.add_cylinder((0.0, ry + 0.22, rz), 0.95, 0.95, 0.32, 12, mats["ashlar_cream"], rot_euler=(math.radians(90), 0.0, 0.0))
    for k in range(12):
        ang = (2.0 * math.pi * k) / 12.0
        p0 = Vector((0.0, ry + 0.22, rz))
        p1 = Vector((math.cos(ang) * rad_rose, ry + 0.22, rz + math.sin(ang) * rad_rose))
        b_sg.add_beam(p0, p1, 0.18, 0.24, mats["ashlar_cream"])
        # Segmentos del anillo perimetral de piedra
        ang_next = (2.0 * math.pi * (k + 1)) / 12.0
        p2 = Vector((math.cos(ang_next) * rad_rose, ry + 0.22, rz + math.sin(ang_next) * rad_rose))
        b_sg.add_beam(p1, p2, 0.36, 0.36, mats["ashlar_cream"])
    objs.append(b_sg.finalize(col, uv_scale=0.14))

    # ------------------------------------------------------------------
    # 10. L3_Vaults (6 tramos de bóvedas ojivales curvas con arcos fajones, nervaduras X y claves doradas)
    # ------------------------------------------------------------------
    b_v = MeshBuilder("L3_Vaults")
    vault_spring_z = 16.4
    vault_apex_z = 19.8

    # Arcos fajones transversales en cada par de pilares
    for py in BAY_YS:
        b_v.add_pointed_arch(Vector((-PILLAR_X, py, vault_spring_z)), Vector((PILLAR_X, py, vault_spring_z)), vault_apex_z, 0.56, 0.65, mats["ashlar_cream"], 5)

    # 6 tramos: nervaduras diagonales en X + plementería curva de piedra + clave dorada
    for i in range(len(BAY_YS) - 1):
        y0, y1 = BAY_YS[i], BAY_YS[i + 1]
        ym = (y0 + y1) * 0.5
        # Nervaduras diagonales en X cruzando el tramo hacia la clave central
        b_v.add_pointed_arch(Vector((-PILLAR_X, y0, vault_spring_z)), Vector((PILLAR_X, y1, vault_spring_z)), vault_apex_z, 0.38, 0.46, mats["ashlar_cream"], 5)
        b_v.add_pointed_arch(Vector((PILLAR_X, y0, vault_spring_z)), Vector((-PILLAR_X, y1, vault_spring_z)), vault_apex_z, 0.38, 0.46, mats["ashlar_cream"], 5)
        # Clave dorada central en la intersección de la X
        b_v.add_cylinder((0.0, ym, vault_apex_z - 0.12), 0.65, 0.65, 0.38, 8, mats["gold"])
        # Cascarón curvo de la bóveda (2 paños inclinados siguiendo el arco ojival, nunca techo plano)
        for side in (-1.0, 1.0):
            b_v.add_box(
                (side * 4.2, ym, 18.4),
                (8.8, (y1 - y0) + 0.1, 0.42),
                mats["ashlar_vault"],
                rot_euler=(0.0, side * math.radians(24), 0.0),
            )
    # Nervadura longitudinal central
    b_v.add_box((0.0, 0.0, vault_apex_z + 0.05), (0.45, NAVE_L - 8.0, 0.42), mats["ashlar_cream"])
    objs.append(b_v.finalize(col, uv_scale=0.22))

    # ------------------------------------------------------------------
    # 11. Stairs_L2_L3 (Escalera de piedra/hierro al fondo Norte del Piso 2 subiendo al Puente L3)
    # ------------------------------------------------------------------
    b_s23 = MeshBuilder("Stairs_L2_L3")
    # Sube desde la galería Oeste (X=-10.2, Y=+16, Z=9.0) hacia el descanso Norte (Z=14.6) y gira hacia el puente (X=0, Y=+24, Z=20.2)
    b_s23.add_stair_flight(Vector((-10.4, 10.0, L2_Z)), Vector((-10.4, 24.0, 14.6)), 2.4, 18, mats["ashlar_dark"], mats["steel"])
    b_s23.add_box((-10.4, 25.4, 14.4), (3.2, 3.2, 0.45), mats["ashlar_dark"])
    b_s23.add_stair_flight(Vector((-9.0, 25.4, 14.6)), Vector((-1.6, 25.4, L3_Z)), 2.4, 18, mats["steel"], mats["steel"])
    objs.append(b_s23.finalize(col, uv_scale=0.3))

    # ------------------------------------------------------------------
    # 12. L3_RoofBridge (Puente central de madera 3.2m + cerchas triangulares de acero hasta Z=28m)
    # ------------------------------------------------------------------
    b_l3 = MeshBuilder("L3_RoofBridge")
    # Puente de tablones de madera (3.2 m de ancho) recorriendo sobre las bóvedas (Y ∈ [-30, +27])
    b_l3.add_box((0.0, -1.5, L3_Z - 0.16), (3.2, 57.0, 0.32), mats["wood_bridge"])
    # Pasamanos de hierro forjado a ambos lados del puente
    for side in (-1.0, 1.0):
        bx = side * 1.52
        b_l3.add_box((bx, -1.5, L3_Z + 1.05), (0.09, 57.0, 0.09), mats["steel"])
        b_l3.add_box((bx, -1.5, L3_Z + 0.55), (0.07, 57.0, 0.07), mats["steel"])
        for py in range(-29, 27, 4):
            b_l3.add_box((bx, float(py), L3_Z + 0.54), (0.09, 0.09, 1.12), mats["steel"])

    # 9 Cerchas metálicas triangulares de acero (#363B42, Metallic 0.85) + cubierta superior del techo (Z=28m)
    for ty in range(-32, 33, 8):
        p_l = Vector((-PILLAR_X - 0.4, float(ty), L3_Z + 0.2))
        p_r = Vector((PILLAR_X + 0.4, float(ty), L3_Z + 0.2))
        p_top = Vector((0.0, float(ty), ROOF_TOP - 0.35))
        b_l3.add_beam(p_l, p_top, 0.30, 0.34, mats["steel"])
        b_l3.add_beam(p_r, p_top, 0.30, 0.34, mats["steel"])
        # Tirante horizontal superior y diagonales de refuerzo
        b_l3.add_beam(Vector((-4.2, float(ty), 24.0)), Vector((4.2, float(ty), 24.0)), 0.22, 0.22, mats["steel"])
        b_l3.add_beam(Vector((-4.2, float(ty), 24.0)), Vector((-1.6, float(ty), L3_Z + 0.1)), 0.18, 0.18, mats["steel"])
        b_l3.add_beam(Vector((4.2, float(ty), 24.0)), Vector((1.6, float(ty), L3_Z + 0.1)), 0.18, 0.18, mats["steel"])

    # Cubierta inclinada superior exterior del tejado metálico
    for side in (-1.0, 1.0):
        b_l3.add_box(
            (side * 4.5, 0.0, 24.4),
            (10.8, NAVE_L + 1.0, 0.35),
            mats["steel"],
            rot_euler=(0.0, side * math.radians(38), 0.0),
        )
    objs.append(b_l3.finalize(col, uv_scale=0.35))

    # ------------------------------------------------------------------
    # 13. Catacumbas separadas en 3 SUB-MALLAS INDEPENDIENTES (boca superior 100% abierta, cero techo sellado!)
    #     - Catacombs_Stairs (peldaños descendentes + vestíbulo inferior)
    #     - Catacombs_Walls  (muros laterales + nichos con velas, SIN tapa superior)
    #     - Catacombs_Gate   (arco y portón de cripta al fondo)
    # ------------------------------------------------------------------
    cx = 10.2
    b_cat_st = MeshBuilder("Catacombs_Stairs")
    b_cat_st.add_stair_flight(Vector((cx, 22.2, 0.0)), Vector((cx, 34.2, -6.0)), 3.6, 22, mats["catacomb_stone"], mats["iron"])
    b_cat_st.add_box((cx, 38.0, -6.30), (6.4, 8.2, 0.60), mats["catacomb_stone"])
    objs.append(b_cat_st.finalize(col, uv_scale=0.25))

    b_cat_w = MeshBuilder("Catacombs_Walls")
    for side in (-1.0, 1.0):
        b_cat_w.add_box((cx + side * 2.45, 32.0, -3.2), (0.85, 20.5, 6.8), mats["catacomb_stone"])
        for ny, nz in ((26.0, -1.6), (31.0, -4.1), (36.5, -5.0)):
            b_cat_w.add_box((cx + side * 1.95, ny, nz), (0.35, 0.85, 0.14), mats["ashlar_dark"])
            b_cat_w.add_cylinder((cx + side * 1.88, ny, nz + 0.25), 0.07, 0.06, 0.36, 6, mats["wax"])
            b_cat_w.add_uv_sphere((cx + side * 1.88, ny, nz + 0.50), 0.07, mats["flame"], scale_xyz=(0.7, 0.7, 1.5))
    b_cat_w.add_box((cx, 42.2, -3.2), (6.4, 0.9, 6.8), mats["catacomb_stone"])
    objs.append(b_cat_w.finalize(col, uv_scale=0.25))

    b_cat_g = MeshBuilder("Catacombs_Gate")
    gy = 41.55
    b_cat_g.add_pointed_arch(Vector((cx - 1.75, gy - 0.2, -6.0)), Vector((cx + 1.75, gy - 0.2, -6.0)), -1.6, 0.55, 0.55, mats["ashlar_dark"], 5)
    b_cat_g.add_box((cx, gy, -3.8), (3.4, 0.35, 4.4), mats["iron"])
    for bx in (-1.1, -0.55, 0.0, 0.55, 1.1):
        b_cat_g.add_cylinder((cx + bx, gy - 0.20, -3.8), 0.06, 0.06, 4.2, 6, mats["steel"])
    for side in (-1.0, 1.0):
        b_cat_g.add_cylinder((cx + side * 0.42, gy - 0.28, -4.0), 0.16, 0.16, 0.08, 8, mats["gold"], rot_euler=(math.radians(90), 0, 0))
    objs.append(b_cat_g.finalize(col, uv_scale=0.25))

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

    world = bpy.data.worlds.new("BasilicaV2World")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.04, 0.05, 0.09, 1.0)
        bg.inputs["Strength"].default_value = 0.55


def point_at(obj: bpy.types.Object, target: Vector) -> None:
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_4_views() -> None:
    setup_eevee(1280, 720)
    temp: list[bpy.types.Object] = []

    def add_pt(name: str, loc: Vector, energy: float, color: tuple[float, float, float], shadow: bool = False) -> None:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        ld.use_shadow = shadow
        ld.shadow_soft_size = 1.2
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        temp.append(lo)

    # Iluminación equilibrada sin saturar shadow buffer
    for y in (-22.0, -6.0, 10.0, 25.0):
        add_pt(f"NaveWarm_{y}", Vector((0.0, y, 5.5)), 1600.0, (1.0, 0.78, 0.48), False)
        add_pt(f"VaultBlue_{y}", Vector((0.0, y, 16.5)), 2200.0, (0.72, 0.82, 1.0), False)
    add_pt("L3BridgeLight1", Vector((0.0, -10.0, 23.5)), 1800.0, (0.88, 0.92, 1.0), False)
    add_pt("L3BridgeLight2", Vector((0.0, 12.0, 23.5)), 1800.0, (1.0, 0.85, 0.65), False)
    add_pt("CatacombLight1", Vector((10.2, 26.5, -0.5)), 480.0, (1.0, 0.65, 0.30), False)
    add_pt("CatacombLight2", Vector((10.2, 36.5, -3.5)), 560.0, (1.0, 0.58, 0.25), False)

    cam_d = bpy.data.cameras.new("QACam")
    cam_d.lens = 21.0
    cam_o = bpy.data.objects.new("QACam", cam_d)
    ru.link_object(cam_o)
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    # 1. Piso 1 — Nave Central mirando al Altar y Bóvedas en X
    cam_o.location = Vector((0.0, -27.5, 4.2))
    point_at(cam_o, Vector((0.0, 24.0, 7.8)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "basilica_L1_nave.png")
    bpy.ops.render.render(write_still=True)

    # 2. Piso 2 — Galería mirando sobre el barandal dorado hacia la nave y el Gran Rosetón
    cam_o.location = Vector((-9.8, 8.0, L2_Z + 2.4))
    point_at(cam_o, Vector((1.0, -34.0, 13.5)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "basilica_L2_gallery.png")
    bpy.ops.render.render(write_still=True)

    # 3. Piso 3 — Puente de madera dentro de las cerchas triangulares metálicas
    cam_o.location = Vector((0.0, -26.0, L3_Z + 2.3))
    point_at(cam_o, Vector((0.0, 20.0, L3_Z + 2.2)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "basilica_L3_bridge.png")
    bpy.ops.render.render(write_still=True)

    # 4. Catacumbas — Boca abierta confirmando que NO hay ninguna cara de piso tapando el hueco
    cam_d.lens = 24.0
    cam_o.location = Vector((10.2, 19.5, 3.0))
    point_at(cam_o, Vector((10.2, 36.0, -4.2)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "basilica_catacombs_entry.png")
    bpy.ops.render.render(write_still=True)

    # 5. QA Escalera L1->L2 mirando desde la base hacia arriba (paso 100% abierto al Piso 2)
    cam_d.lens = 22.0
    cam_o.location = Vector((-12.1, -9.5, 2.2))
    point_at(cam_o, Vector((-12.1, -28.5, 10.5)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "basilica_stairs_open_qa.png")
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
    ru.ensure_output_dirs()
    ru.clear_scene()
    mats = make_materials()
    col = bpy.data.collections.new("Basilica_Interior_V2")
    bpy.context.scene.collection.children.link(col)
    objs = build_three_floor_basilica(col, mats)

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
    render_4_views()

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

    print("=== BASILICA_INTERIOR_3FLOOR_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== BASILICA_INTERIOR_3FLOOR_QA_JSON_END ===")


if __name__ == "__main__":
    main()
