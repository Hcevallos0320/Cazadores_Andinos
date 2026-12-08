"""
build_starter_shops.py — Generador de 3 Tiendas Coloniales Quiteñas Caminables en Blender 5.3.0.
Exporta 3 modelos .glb multi-objeto con colisiones caminables (puerta 3.0m x 3.2m 100% libre)
y texturas PNG 256x256 empacadas (Regla Anti-Blanco para Roblox Studio):
  1. assets/exports/Shop_Weapons.glb  — La Forja del Cazador
  2. assets/exports/Shop_Armor.glb    — Armería Andina
  3. assets/exports/Shop_Potions.glb  — La Botica Oscura

Genera además 4 renders de Auto-QA visual en assets/previews/:
  - shops_street_preview.png (3 tiendas alineadas + silueta roja temporal de 1.54 m en la puerta)
  - shop_weapons_interior.png
  - shop_armor_interior.png
  - shop_potions_interior.png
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

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import roblox_utils as ru

# Dimensiones canónicas (metros; 1 m ≈ 3.57 studs, jugador R15 = 1.54 m)
SHOP_W = 9.0          # X: [-4.5, +4.5] (~32.1 studs)
SHOP_D = 8.0          # Y: [-4.0, +4.0] (~28.6 studs); Frente en Y = -4.0, Fondo en Y = +4.0
FLOOR_H = 0.14        # Base en Z = 0.0, piso caminable en Z = 0.14
CLEAR_H = 4.50        # Altura interior libre (~16.1 studs)
WALL_TOP = FLOOR_H + CLEAR_H  # 4.64 m
WALL_T = 0.38         # Grosor sólido de muros coloniales
DOOR_W = 3.0          # X: [-1.5, +1.5] (~10.7 studs)
DOOR_H = 3.20         # Z: [0.14, 3.34] (~11.4 studs)
PLINTH_H = 1.18       # Zócalo inferior de piedra


class MultiMatBuilder:
    """Constructor BMesh limpio con soporte multi-material y primitivas arquitectónicas biseladas."""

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

    def _assign_mat(self, faces: Sequence[bmesh.types.BMFace], mat: bpy.types.Material) -> None:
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
        sx, sy, sz = size
        mat_scale = Matrix.Diagonal((sx, sy, sz, 1.0))
        mat_rot = Matrix.Identity(4)
        if any(rot_euler):
            mat_rot = (
                Matrix.Rotation(rot_euler[2], 4, "Z")
                @ Matrix.Rotation(rot_euler[1], 4, "Y")
                @ Matrix.Rotation(rot_euler[0], 4, "X")
            )
        mat_t = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mat_t @ mat_rot @ mat_scale)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign_mat(faces, mat)

    def add_cylinder(
        self,
        center: tuple[float, float, float],
        radius_bottom: float,
        radius_top: float,
        height: float,
        segments: int,
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        mat_rot = Matrix.Identity(4)
        if any(rot_euler):
            mat_rot = (
                Matrix.Rotation(rot_euler[2], 4, "Z")
                @ Matrix.Rotation(rot_euler[1], 4, "Y")
                @ Matrix.Rotation(rot_euler[0], 4, "X")
            )
        mat_t = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=radius_bottom,
            radius2=radius_top,
            depth=height,
            matrix=mat_t @ mat_rot,
        )
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign_mat(faces, mat)

    def add_uv_sphere(
        self,
        center: tuple[float, float, float],
        radius: float,
        mat: bpy.types.Material,
        scale_xyz: tuple[float, float, float] = (1.0, 1.0, 1.0),
        u_segments: int = 12,
        v_segments: int = 8,
    ) -> None:
        mat_s = Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0))
        mat_t = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_uvsphere(
            self.bm,
            u_segments=u_segments,
            v_segments=v_segments,
            radius=radius,
            matrix=mat_t @ mat_s,
        )
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign_mat(faces, mat)

    def add_prism_gable(
        self,
        y_center: float,
        depth: float,
        width: float,
        z_base: float,
        z_peak: float,
        mat: bpy.types.Material,
    ) -> None:
        """Crea un prisma triangular sólido (hastial / volumen de techo a dos aguas)."""
        hw = width * 0.5
        hd = depth * 0.5
        v0 = self.bm.verts.new((-hw, y_center - hd, z_base))
        v1 = self.bm.verts.new((hw, y_center - hd, z_base))
        v2 = self.bm.verts.new((0.0, y_center - hd, z_peak))
        v3 = self.bm.verts.new((-hw, y_center + hd, z_base))
        v4 = self.bm.verts.new((hw, y_center + hd, z_base))
        v5 = self.bm.verts.new((0.0, y_center + hd, z_peak))

        faces = [
            self.bm.faces.new((v0, v1, v2)),
            self.bm.faces.new((v4, v3, v5)),
            self.bm.faces.new((v0, v3, v4, v1)),
            self.bm.faces.new((v1, v4, v5, v2)),
            self.bm.faces.new((v3, v0, v2, v5)),
        ]
        self._assign_mat(faces, mat)

    def finalize(self, collection: bpy.types.Collection, uv_scale: float = 0.55) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for m in self.materials:
            mesh.materials.append(m)

        obj = bpy.data.objects.new(self.name, mesh)
        ru.link_object(obj, collection)
        ru.ensure_box_uvs(obj, uv_scale=uv_scale)
        ru.set_smooth_shading(obj, False)
        return obj


def make_common_materials() -> dict[str, bpy.types.Material]:
    """Paleta compartida con texturas PNG empacadas 256x256 (CERO blanco plano)."""
    return {
        "stone_dark": ru.create_pbr_material("Mat_VolcanicStone", "#48464A", metallic=0.0, roughness=0.86, grain=0.065),
        "stone_gray": ru.create_pbr_material("Mat_ColonialStone", "#525055", metallic=0.0, roughness=0.84, grain=0.06),
        "cobble": ru.create_pbr_material("Mat_ShopCobble", "#3B393E", metallic=0.0, roughness=0.88, grain=0.07),
        "wood_floor": ru.create_pbr_material("Mat_WoodFloor", "#4E3626", metallic=0.0, roughness=0.72, grain=0.055),
        "wood_dark": ru.create_pbr_material("Mat_DarkTimber", "#3A2418", metallic=0.0, roughness=0.74, grain=0.05),
        "wood_mahogany": ru.create_pbr_material("Mat_Mahogany", "#4A2D1F", metallic=0.0, roughness=0.58, grain=0.045),
        "stucco_warm": ru.create_pbr_material("Mat_StuccoWarm", "#C9BFA8", metallic=0.0, roughness=0.88, grain=0.045),
        "stucco_bone": ru.create_pbr_material("Mat_StuccoBone", "#D6CFC2", metallic=0.0, roughness=0.86, grain=0.04),
        "stucco_cream": ru.create_pbr_material("Mat_StuccoCream", "#CFC6B4", metallic=0.0, roughness=0.86, grain=0.045),
        "terracotta": ru.create_pbr_material("Mat_TerracottaTile", "#7A3B2E", metallic=0.0, roughness=0.78, grain=0.06),
        "terracotta_dark": ru.create_pbr_material("Mat_TerracottaDark", "#5E2B21", metallic=0.0, roughness=0.82, grain=0.055),
        "iron": ru.create_pbr_material("Mat_WroughtIron", "#2C2E33", metallic=0.85, roughness=0.44, grain=0.04),
        "steel": ru.create_pbr_material("Mat_ForgedSteel", "#787D85", metallic=0.90, roughness=0.30, grain=0.035),
        "bronze": ru.create_pbr_material("Mat_AndeanBronze", "#9B7D48", metallic=0.82, roughness=0.36, grain=0.04),
        "crimson_cloth": ru.create_pbr_material("Mat_CrimsonCloth", "#6E2228", metallic=0.0, roughness=0.82, grain=0.05),
        "moss_slate": ru.create_pbr_material("Mat_MossSlateTrim", "#2E4745", metallic=0.0, roughness=0.68, grain=0.045),
        "glass_warm": ru.create_pbr_material(
            "Mat_WarmWindowGlass", "#D9B275", metallic=0.0, roughness=0.22,
            emission_color="#C99652", emission_strength=0.45, grain=0.03,
        ),
        "ember_glow": ru.create_pbr_material(
            "Mat_ForgeEmbers", "#FF6A2B", metallic=0.0, roughness=0.35,
            emission_color="#FF6A2B", emission_strength=4.5, grain=0.06,
        ),
        "potion_red": ru.create_pbr_material(
            "Mat_PotionRed", "#E63232", metallic=0.0, roughness=0.18,
            emission_color="#E63232", emission_strength=2.8, grain=0.025,
        ),
        "potion_amber": ru.create_pbr_material(
            "Mat_PotionAmber", "#F0A52B", metallic=0.0, roughness=0.18,
            emission_color="#F0A52B", emission_strength=2.8, grain=0.025,
        ),
        "potion_cyan": ru.create_pbr_material(
            "Mat_PotionCyan", "#2EC4E6", metallic=0.0, roughness=0.18,
            emission_color="#2EC4E6", emission_strength=2.8, grain=0.025,
        ),
        "cork": ru.create_pbr_material("Mat_BottleCork", "#8F6B47", metallic=0.0, roughness=0.85, grain=0.05),
    }


def _add_colonial_window(
    b: MultiMatBuilder,
    x_center: float,
    y_wall: float,
    z_center: float,
    w: float,
    h: float,
    trim_mat: bpy.types.Material,
    glass_mat: bpy.types.Material,
    iron_mat: bpy.types.Material,
    with_shutters: bool = True,
    with_vitrine_box: bool = False,
) -> None:
    """Añade una ventana colonial quiteña en relieve con marco, barrotes y contraventanas."""
    y_front = y_wall - WALL_T * 0.5 - 0.04
    frame_t = 0.11

    # Marco perimetral
    b.add_box((x_center, y_front, z_center + h * 0.5), (w + 0.16, 0.14, frame_t), trim_mat)
    b.add_box((x_center, y_front - 0.03, z_center - h * 0.5), (w + 0.24, 0.22, frame_t + 0.04), trim_mat)
    b.add_box((x_center - w * 0.5, y_front, z_center), (frame_t, 0.14, h), trim_mat)
    b.add_box((x_center + w * 0.5, y_front, z_center), (frame_t, 0.14, h), trim_mat)

    # Panel de vidrio cálido + parteluces
    b.add_box((x_center, y_front + 0.03, z_center), (w - 0.1, 0.05, h - 0.1), glass_mat)
    b.add_box((x_center, y_front - 0.02, z_center), (0.05, 0.07, h - 0.08), trim_mat)
    b.add_box((x_center, y_front - 0.02, z_center), (w - 0.08, 0.07, 0.05), trim_mat)

    # Reja colonial de hierro forjado
    if not with_vitrine_box:
        for gx in (-0.42, 0.0, 0.42):
            b.add_cylinder((x_center + gx * (w * 0.65), y_front - 0.07, z_center), 0.018, 0.018, h - 0.1, 6, iron_mat)

    # Contraventanas abiertas a los lados
    if with_shutters:
        sh_w = w * 0.34
        for side in (-1.0, 1.0):
            sx = x_center + side * (w * 0.5 + sh_w * 0.5 + 0.06)
            b.add_box((sx, y_front - 0.02, z_center), (sh_w, 0.06, h - 0.04), trim_mat)

    # Repisa exterior de vitrina (para la Botica)
    if with_vitrine_box:
        b.add_box((x_center, y_front - 0.16, z_center - h * 0.5 - 0.02), (w + 0.18, 0.36, 0.09), trim_mat)


def _add_hanging_sign_bracket(
    b: MultiMatBuilder,
    x_pos: float,
    y_wall: float,
    z_pos: float,
    iron_mat: bpy.types.Material,
    board_mat: bpy.types.Material,
    accent_mat: bpy.types.Material,
    emblem_type: str,
) -> None:
    """Construye soporte de hierro forjado + letrero colgante con silueta 3D temática."""
    # Brazo horizontal saliendo hacia la calle (-Y)
    b.add_box((x_pos, y_wall - 0.08, z_pos), (0.10, 0.12, 0.45), iron_mat)
    b.add_box((x_pos, y_wall - 0.65, z_pos + 0.15), (0.06, 1.20, 0.06), iron_mat)
    # Tirante diagonal
    b.add_box((x_pos, y_wall - 0.40, z_pos - 0.02), (0.045, 0.72, 0.045), iron_mat, rot_euler=(math.radians(32), 0.0, 0.0))

    # Cadenas cortas
    sign_y = y_wall - 0.85
    sign_z = z_pos - 0.42
    for dy in (-0.28, 0.28):
        b.add_cylinder((x_pos, sign_y + dy, z_pos - 0.02), 0.018, 0.018, 0.34, 6, iron_mat)

    # Tablero del letrero (mirando de frente a la calle -Y y visible lateralmente)
    b.add_box((x_pos, sign_y, sign_z), (0.08, 0.96, 0.62), board_mat)
    # Marco de hierro del tablero
    b.add_box((x_pos, sign_y, sign_z + 0.31), (0.11, 1.02, 0.05), iron_mat)
    b.add_box((x_pos, sign_y, sign_z - 0.31), (0.11, 1.02, 0.05), iron_mat)

    # Silueta temática en relieve a ambos lados del tablero
    for sx_off in (-0.055, 0.055):
        ex = x_pos + sx_off
        if emblem_type == "sword":
            # Espada diagonal
            b.add_box((ex, sign_y, sign_z + 0.03), (0.03, 0.08, 0.44), accent_mat, rot_euler=(math.radians(35), 0.0, 0.0))
            b.add_box((ex, sign_y - 0.08, sign_z - 0.09), (0.035, 0.24, 0.05), accent_mat, rot_euler=(math.radians(35), 0.0, 0.0))
        elif emblem_type == "shield":
            # Escudo heráldico
            b.add_box((ex, sign_y, sign_z + 0.05), (0.035, 0.36, 0.26), accent_mat)
            b.add_box((ex, sign_y, sign_z - 0.10), (0.035, 0.24, 0.16), accent_mat)
            b.add_box((ex, sign_y, sign_z - 0.19), (0.035, 0.12, 0.09), accent_mat)
        elif emblem_type == "potion":
            # Matraz de poción
            b.add_uv_sphere((ex, sign_y, sign_z - 0.06), 0.16, accent_mat, scale_xyz=(0.25, 1.0, 1.0), u_segments=10, v_segments=6)
            b.add_box((ex, sign_y, sign_z + 0.14), (0.04, 0.09, 0.14), accent_mat)
            b.add_box((ex, sign_y, sign_z + 0.21), (0.045, 0.14, 0.04), iron_mat)


def _add_potion_bottle(
    b: MultiMatBuilder,
    pos: tuple[float, float, float],
    scale: float,
    liquid_mat: bpy.types.Material,
    cork_mat: bpy.types.Material,
) -> None:
    x, y, z = pos
    r = 0.09 * scale
    b.add_uv_sphere((x, y, z + r), r, liquid_mat, scale_xyz=(1.0, 1.0, 1.05), u_segments=7, v_segments=4)
    b.add_cylinder((x, y, z + r * 2.15), r * 0.38, r * 0.34, r * 0.75, 6, liquid_mat)
    b.add_cylinder((x, y, z + r * 2.60), r * 0.42, r * 0.38, r * 0.26, 6, cork_mat)


def _build_shell_and_roof(
    col: bpy.types.Collection,
    mats: dict[str, bpy.types.Material],
    plinth_mat: bpy.types.Material,
    stucco_mat: bpy.types.Material,
    trim_mat: bpy.types.Material,
    floor_mat: bpy.types.Material,
    shop_kind: str,
) -> list[bpy.types.Object]:
    """
    Construye los 8 objetos arquitectónicos sólidos independientes para colisiones caminables:
      Shop_Floor, Shop_Wall_Back, Shop_Wall_Left, Shop_Wall_Right,
      Shop_Wall_Front_Left, Shop_Wall_Front_Right, Shop_Wall_Front_Top, Shop_Roof
    """
    objs: list[bpy.types.Object] = []
    hw = SHOP_W * 0.5      # 4.5
    hd = SHOP_D * 0.5      # 4.0
    door_hw = DOOR_W * 0.5 # 1.5
    upper_h = WALL_TOP - PLINTH_H
    upper_zc = PLINTH_H + upper_h * 0.5

    # 1. Shop_Floor (base exacta en Z = 0.0)
    b_floor = MultiMatBuilder("Shop_Floor")
    b_floor.add_box((0.0, 0.0, FLOOR_H * 0.5), (SHOP_W, SHOP_D, FLOOR_H), floor_mat)
    # Umbral de piedra colonial en la entrada (suave para caminar)
    b_floor.add_box((0.0, -hd - 0.18, FLOOR_H * 0.45), (DOOR_W + 0.6, 0.42, FLOOR_H * 0.9), plinth_mat)
    # Rodapiés interiores laterales y traseros
    b_floor.add_box((0.0, hd - WALL_T - 0.04, FLOOR_H + 0.09), (SHOP_W - WALL_T * 2, 0.08, 0.18), mats["wood_dark"])
    b_floor.add_box((-hw + WALL_T + 0.04, 0.0, FLOOR_H + 0.09), (0.08, SHOP_D - WALL_T * 2, 0.18), mats["wood_dark"])
    b_floor.add_box((hw - WALL_T - 0.04, 0.0, FLOOR_H + 0.09), (0.08, SHOP_D - WALL_T * 2, 0.18), mats["wood_dark"])
    objs.append(b_floor.finalize(col))

    # 2. Shop_Wall_Back (Y = +hd - WALL_T/2)
    y_back = hd - WALL_T * 0.5
    b_back = MultiMatBuilder("Shop_Wall_Back")
    b_back.add_box((0.0, y_back, PLINTH_H * 0.5), (SHOP_W, WALL_T, PLINTH_H), plinth_mat)
    b_back.add_box((0.0, y_back, upper_zc), (SHOP_W, WALL_T, upper_h), stucco_mat)
    b_back.add_box((0.0, y_back - WALL_T * 0.5 - 0.04, PLINTH_H), (SHOP_W - WALL_T * 2, 0.08, 0.10), trim_mat)
    b_back.add_box((0.0, y_back - WALL_T * 0.5 - 0.06, WALL_TOP - 0.14), (SHOP_W - WALL_T * 2, 0.16, 0.20), mats["wood_dark"])
    objs.append(b_back.finalize(col))

    # 3. Shop_Wall_Left & 4. Shop_Wall_Right
    side_len = SHOP_D - WALL_T * 2
    for side_name, sx in (("Shop_Wall_Left", -hw + WALL_T * 0.5), ("Shop_Wall_Right", hw - WALL_T * 0.5)):
        b_side = MultiMatBuilder(side_name)
        b_side.add_box((sx, 0.0, PLINTH_H * 0.5), (WALL_T, side_len, PLINTH_H), plinth_mat)
        b_side.add_box((sx, 0.0, upper_zc), (WALL_T, side_len, upper_h), stucco_mat)
        # Viga superior interior + pilastra central decorativa
        inward = 1.0 if sx < 0 else -1.0
        b_side.add_box((sx + inward * (WALL_T * 0.5 + 0.05), 0.0, WALL_TOP - 0.14), (0.14, side_len, 0.20), mats["wood_dark"])
        b_side.add_box((sx + inward * (WALL_T * 0.5 + 0.03), 0.0, WALL_TOP * 0.5), (0.10, 0.24, WALL_TOP - 0.2), trim_mat)
        objs.append(b_side.finalize(col))

    # 5. Shop_Wall_Front_Left & 6. Shop_Wall_Front_Right (dejan X ∈ [-1.5, +1.5] 100% libre)
    y_front = -hd + WALL_T * 0.5
    front_seg_w = hw - door_hw  # 3.0 m
    for seg_name, x_c, side_sign in (
        ("Shop_Wall_Front_Left", -(door_hw + front_seg_w * 0.5), -1.0),
        ("Shop_Wall_Front_Right", +(door_hw + front_seg_w * 0.5), +1.0),
    ):
        b_fl = MultiMatBuilder(seg_name)
        b_fl.add_box((x_c, y_front, PLINTH_H * 0.5), (front_seg_w, WALL_T, PLINTH_H), plinth_mat)
        b_fl.add_box((x_c, y_front, upper_zc), (front_seg_w, WALL_T, upper_h), stucco_mat)
        # Moldura horizontal entre zócalo y estuco
        b_fl.add_box((x_c, y_front - WALL_T * 0.5 - 0.03, PLINTH_H), (front_seg_w + 0.04, 0.08, 0.10), plinth_mat)
        # Pilastra esquinera exterior
        b_fl.add_box((side_sign * (hw - 0.14), y_front - WALL_T * 0.5 - 0.03, WALL_TOP * 0.5), (0.28, 0.08, WALL_TOP), plinth_mat)
        # Jamba de madera en el borde de la puerta
        b_fl.add_box((side_sign * (door_hw + 0.08), y_front - 0.04, (FLOOR_H + DOOR_H) * 0.5), (0.16, WALL_T + 0.12, DOOR_H), trim_mat)

        # Ventana colonial o vitrina frontal
        win_z = 2.45
        if shop_kind == "potions":
            _add_colonial_window(
                b_fl, x_c - side_sign * 0.08, y_front, win_z, 1.55, 1.45,
                trim_mat, mats["glass_warm"], mats["iron"], with_shutters=True, with_vitrine_box=True,
            )
            # Frascos visibles en la vitrina frontal desde la calle
            for idx_b, bx_off in enumerate((-0.42, 0.0, 0.42)):
                p_mat = (mats["potion_red"], mats["potion_amber"], mats["potion_cyan"])[idx_b]
                _add_potion_bottle(
                    b_fl,
                    (x_c - side_sign * 0.08 + bx_off, y_front - WALL_T * 0.5 - 0.20, win_z - 0.70),
                    1.15, p_mat, mats["cork"],
                )
        elif shop_kind == "armor":
            _add_colonial_window(
                b_fl, x_c - side_sign * 0.08, y_front, win_z, 1.38, 1.42,
                trim_mat, mats["glass_warm"], mats["iron"], with_shutters=True, with_vitrine_box=False,
            )
            # Apliques de bronce en el marco
            b_fl.add_box((side_sign * (door_hw + 0.08), y_front - WALL_T * 0.5 - 0.09, 2.2), (0.14, 0.04, 0.14), mats["bronze"])
        else:
            _add_colonial_window(
                b_fl, x_c - side_sign * 0.08, y_front, win_z, 1.30, 1.35,
                trim_mat, mats["glass_warm"], mats["iron"], with_shutters=False, with_vitrine_box=False,
            )

        objs.append(b_fl.finalize(col))

    # 7. Shop_Wall_Front_Top (dintel sobre la puerta: X ∈ [-1.5, +1.5], Z ∈ [3.34, 4.64])
    lintel_z0 = FLOOR_H + DOOR_H  # 3.34
    lintel_h = WALL_TOP - lintel_z0  # 1.30
    b_top = MultiMatBuilder("Shop_Wall_Front_Top")
    b_top.add_box((0.0, y_front, lintel_z0 + lintel_h * 0.5), (DOOR_W, WALL_T, lintel_h), stucco_mat)
    # Viga dintel tallada + cornisa superior
    b_top.add_box((0.0, y_front - 0.04, lintel_z0 + 0.12), (DOOR_W + 0.36, WALL_T + 0.14, 0.24), trim_mat)
    b_top.add_box((0.0, y_front - WALL_T * 0.5 - 0.06, lintel_z0 + 0.30), (DOOR_W + 0.52, 0.16, 0.09), trim_mat)
    if shop_kind == "armor":
        b_top.add_box((0.0, y_front - WALL_T * 0.5 - 0.10, lintel_z0 + 0.12), (0.34, 0.05, 0.20), mats["bronze"])
    objs.append(b_top.finalize(col))

    # 8. Shop_Roof (techo de teja colonial inclinado con alero frontal y vigas vistas)
    b_roof = MultiMatBuilder("Shop_Roof")
    roof_w = SHOP_W + 0.90  # 9.90 m
    roof_d = SHOP_D + 1.70  # 9.70 m (alero generoso al frente)
    roof_yc = -0.35         # desplazado hacia adelante para proteger la entrada
    z_eave = WALL_TOP - 0.06
    z_peak = WALL_TOP + 1.85

    # Hastial / base sólida del techo
    b_roof.add_prism_gable(roof_yc, roof_d - 0.5, SHOP_W + 0.08, WALL_TOP - 0.04, z_peak - 0.08, stucco_mat)
    # Vigas interiores expuestas (cielo raso colonial)
    for by in (-3.0, -1.2, 0.6, 2.4):
        b_roof.add_box((0.0, by, WALL_TOP - 0.08), (SHOP_W - 0.4, 0.18, 0.20), mats["wood_dark"])
    # Canecillos (ménsulas bajo el alero frontal)
    for cx in (-4.1, -2.7, -1.35, 0.0, 1.35, 2.7, 4.1):
        b_roof.add_box((cx, -hd - 0.48, WALL_TOP - 0.12), (0.14, 1.05, 0.16), mats["wood_dark"])

    # Dos faldones inclinados de teja terracota
    half_span = roof_w * 0.5
    rise = z_peak - z_eave
    slope_len = math.hypot(half_span, rise) + 0.25
    slope_ang = math.atan2(rise, half_span)

    for side in (-1.0, 1.0):
        mid_x = side * (half_span * 0.5)
        mid_z = z_eave + rise * 0.5 + 0.05
        b_roof.add_box(
            (mid_x, roof_yc, mid_z),
            (slope_len, roof_d, 0.16),
            mats["terracotta"],
            rot_euler=(0.0, side * slope_ang, 0.0),
        )
        # Costillas de teja colonial a lo largo de la pendiente (bajo poligonaje, alta lectura)
        n_ribs = 11
        for i in range(n_ribs):
            ry = (roof_yc - roof_d * 0.46) + i * (roof_d * 0.92 / (n_ribs - 1))
            b_roof.add_box(
                (mid_x, ry, mid_z + 0.09),
                (slope_len - 0.06, 0.16, 0.09),
                mats["terracotta_dark"] if i % 2 == 0 else mats["terracotta"],
                rot_euler=(0.0, side * slope_ang, 0.0),
            )

    # Cumbrera superior de teja
    b_roof.add_cylinder(
        (0.0, roof_yc, z_peak + 0.12), 0.16, 0.16, roof_d + 0.08, 8, mats["terracotta_dark"],
        rot_euler=(math.radians(90), 0.0, 0.0),
    )
    objs.append(b_roof.finalize(col))

    return objs


def _build_weapons_interior_and_props(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    """Shop_Counter + Shop_SignAndProps para La Forja del Cazador."""
    # 9. Shop_Counter (en Y = +1.45 -> deja > 1.8 m libres detrás para el vendedor)
    b_cnt = MultiMatBuilder("Shop_Counter")
    cz = FLOOR_H
    b_cnt.add_box((0.0, 1.45, cz + 0.44), (3.50, 0.78, 0.88), mats["stone_dark"])
    b_cnt.add_box((0.0, 1.45, cz + 0.94), (3.72, 0.96, 0.14), mats["wood_dark"])
    # Bandas de hierro remachado en el mostrador
    for bx in (-1.45, 0.0, 1.45):
        b_cnt.add_box((bx, 1.04, cz + 0.45), (0.12, 0.05, 0.84), mats["iron"])
    # Espada de muestra apoyada sobre el mostrador
    b_cnt.add_box((0.35, 1.45, cz + 1.03), (1.15, 0.09, 0.03), mats["steel"], rot_euler=(0.0, 0.0, math.radians(10)))
    b_cnt.add_box((-0.20, 1.35, cz + 1.04), (0.06, 0.28, 0.05), mats["bronze"], rot_euler=(0.0, 0.0, math.radians(10)))
    cnt_obj = b_cnt.finalize(col)

    # 10. Shop_SignAndProps
    b_pr = MultiMatBuilder("Shop_SignAndProps")
    y_front = -SHOP_D * 0.5 + WALL_T * 0.5

    # Letrero colgante exterior con silueta de espada
    _add_hanging_sign_bracket(b_pr, 2.15, y_front - WALL_T * 0.5, 3.65, mats["iron"], mats["wood_dark"], mats["steel"], "sword")

    # Yunque pequeño junto a la entrada (exterior izquierdo)
    ax, ay = -2.35, -SHOP_D * 0.5 - 0.62
    b_pr.add_cylinder((ax, ay, 0.26), 0.30, 0.27, 0.52, 10, mats["wood_dark"])
    b_pr.add_box((ax, ay, 0.58), (0.46, 0.26, 0.14), mats["iron"])
    b_pr.add_box((ax, ay, 0.70), (0.64, 0.30, 0.16), mats["iron"])
    b_pr.add_cylinder((ax + 0.42, ay, 0.71), 0.11, 0.02, 0.30, 8, mats["iron"], rot_euler=(0.0, math.radians(90), 0.0))

    # 2 Armeros/estantes laterales interiores con espadas y alabardas
    for side in (-1.0, 1.0):
        rx = side * (SHOP_W * 0.5 - WALL_T - 0.36)
        ry = 0.35
        b_pr.add_box((rx, ry, cz + 0.10), (0.52, 2.20, 0.20), mats["wood_dark"])
        b_pr.add_box((rx, ry - 0.98, cz + 1.10), (0.14, 0.14, 2.00), mats["wood_dark"])
        b_pr.add_box((rx, ry + 0.98, cz + 1.10), (0.14, 0.14, 2.00), mats["wood_dark"])
        b_pr.add_box((rx, ry, cz + 1.45), (0.12, 2.10, 0.10), mats["wood_dark"])
        b_pr.add_box((rx, ry, cz + 2.05), (0.42, 2.20, 0.12), mats["wood_dark"])
        # 4 armas forjadas en cada armero
        for wy in (-0.66, -0.22, 0.22, 0.66):
            b_pr.add_box((rx - side * 0.06, ry + wy, cz + 1.05), (0.04, 0.08, 1.45), mats["steel"])
            b_pr.add_box((rx - side * 0.06, ry + wy, cz + 0.48), (0.05, 0.24, 0.05), mats["iron"])

    # Panoplia de madera con espadas cruzadas en el muro trasero (sobre el puesto del vendedor)
    by_back = SHOP_D * 0.5 - WALL_T - 0.06
    b_pr.add_box((0.25, by_back, cz + 2.35), (1.75, 0.08, 1.05), mats["wood_dark"])
    for ang in (math.radians(38), math.radians(-38)):
        b_pr.add_box((0.25, by_back - 0.06, cz + 2.35), (0.08, 0.04, 1.55), mats["steel"], rot_euler=(0.0, ang, 0.0))
        b_pr.add_box((0.25, by_back - 0.07, cz + 2.35), (0.30, 0.05, 0.05), mats["bronze"], rot_euler=(0.0, ang, 0.0))

    # Brasero / pequeña forja en esquina trasera izquierda con brillo naranja cálido (#FF6A2B)
    fx, fy = -3.15, 2.65
    b_pr.add_box((fx, fy, cz + 0.46), (1.30, 1.25, 0.92), mats["stone_dark"])
    b_pr.add_box((fx, fy, cz + 0.96), (1.42, 1.36, 0.10), mats["iron"])
    # Carbón y brasas emisivas
    b_pr.add_box((fx, fy, cz + 1.03), (0.96, 0.92, 0.14), mats["ember_glow"])
    b_pr.add_uv_sphere((fx - 0.15, fy + 0.05, cz + 1.12), 0.22, mats["ember_glow"], scale_xyz=(1.3, 1.1, 0.65))
    b_pr.add_uv_sphere((fx + 0.18, fy - 0.10, cz + 1.10), 0.18, mats["ember_glow"], scale_xyz=(1.2, 1.0, 0.6))
    # Campana extractora de hierro sobre la forja
    b_pr.add_cylinder((fx, fy, cz + 2.35), 0.78, 0.28, 0.95, 4, mats["iron"], rot_euler=(0.0, 0.0, math.radians(45)))
    b_pr.add_cylinder((fx, fy, cz + 3.60), 0.26, 0.26, 1.65, 8, mats["iron"])

    props_obj = b_pr.finalize(col)
    return [cnt_obj, props_obj]


def _build_armor_interior_and_props(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    """Shop_Counter + Shop_SignAndProps para Armería Andina."""
    # 9. Shop_Counter elegante con paño carmesí (#6E2228) y detalles bronce (#9B7D48)
    b_cnt = MultiMatBuilder("Shop_Counter")
    cz = FLOOR_H
    b_cnt.add_box((0.0, 1.45, cz + 0.46), (3.60, 0.80, 0.92), mats["wood_mahogany"])
    b_cnt.add_box((0.0, 1.45, cz + 0.96), (3.82, 0.98, 0.12), mats["wood_mahogany"])
    # Paño carmesí cayendo por el frente del mostrador
    b_cnt.add_box((0.0, 1.45, cz + 1.035), (1.55, 1.02, 0.03), mats["crimson_cloth"])
    b_cnt.add_box((0.0, 0.94, cz + 0.66), (1.55, 0.04, 0.72), mats["crimson_cloth"])
    # Ribetes de bronce
    b_cnt.add_box((0.0, 0.92, cz + 0.34), (1.56, 0.05, 0.06), mats["bronze"])
    for bx in (-1.55, 1.55):
        b_cnt.add_box((bx, 1.03, cz + 0.48), (0.12, 0.05, 0.78), mats["bronze"])
    cnt_obj = b_cnt.finalize(col)

    # 10. Shop_SignAndProps
    b_pr = MultiMatBuilder("Shop_SignAndProps")
    y_front = -SHOP_D * 0.5 + WALL_T * 0.5

    # Letrero colgante exterior con silueta de escudo
    _add_hanging_sign_bracket(b_pr, 2.15, y_front - WALL_T * 0.5, 3.65, mats["iron"], mats["wood_mahogany"], mats["bronze"], "shield")

    # 2 Pedestales de madera con soportes en T y corazas/hombreras exhibidas
    for side in (-1.0, 1.0):
        px, py = side * 2.55, -0.45
        # Pedestal escalonado
        b_pr.add_box((px, py, cz + 0.14), (0.96, 0.96, 0.28), mats["wood_mahogany"])
        b_pr.add_box((px, py, cz + 0.32), (0.82, 0.82, 0.10), mats["bronze"])
        # Poste vertical + barra en T
        b_pr.add_cylinder((px, py, cz + 1.15), 0.06, 0.05, 1.55, 8, mats["wood_mahogany"])
        b_pr.add_box((px, py, cz + 1.66), (0.92, 0.09, 0.09), mats["wood_mahogany"])
        # Coraza y hombreras metálicas montadas en el soporte en T
        b_pr.add_box((px, py, cz + 1.44), (0.50, 0.28, 0.56), mats["steel"])
        b_pr.add_box((px, py - 0.15, cz + 1.46), (0.10, 0.04, 0.42), mats["bronze"])
        for ps in (-0.34, 0.34):
            b_pr.add_uv_sphere((px + ps, py, cz + 1.66), 0.17, mats["steel"], scale_xyz=(1.05, 0.9, 0.85), u_segments=10, v_segments=6)
        # Yelmo en la punta
        b_pr.add_uv_sphere((px, py, cz + 1.98), 0.16, mats["steel"], scale_xyz=(0.95, 1.05, 1.12), u_segments=10, v_segments=6)

    # Estanterías laterales con telas carmesí y escudos decorativos
    for side in (-1.0, 1.0):
        sx = side * (SHOP_W * 0.5 - WALL_T - 0.32)
        sy = 1.65
        b_pr.add_box((sx, sy, cz + 1.15), (0.52, 2.15, 2.30), mats["wood_mahogany"])
        for sz in (0.65, 1.35, 2.00):
            b_pr.add_box((sx - side * 0.06, sy, cz + sz), (0.56, 2.02, 0.08), mats["wood_dark"])
        # Rollos de tela carmesí y escudos en los estantes
        for ty in (-0.55, 0.0, 0.55):
            b_pr.add_cylinder(
                (sx - side * 0.10, sy + ty, cz + 0.82), 0.14, 0.14, 0.42, 8, mats["crimson_cloth"],
                rot_euler=(0.0, math.radians(90), 0.0),
            )
            b_pr.add_cylinder(
                (sx - side * 0.14, sy + ty, cz + 1.62), 0.24, 0.24, 0.07, 10, mats["bronze"],
                rot_euler=(0.0, math.radians(90), 0.0),
            )

    # Estandarte carmesí + escudo de bronce en el muro trasero detrás del mostrador
    by_back = SHOP_D * 0.5 - WALL_T - 0.06
    b_pr.add_box((0.0, by_back, cz + 2.45), (1.35, 0.05, 1.65), mats["crimson_cloth"])
    b_pr.add_box((0.0, by_back - 0.03, cz + 3.28), (1.55, 0.08, 0.08), mats["bronze"])
    b_pr.add_cylinder(
        (0.0, by_back - 0.06, cz + 2.45), 0.42, 0.42, 0.08, 12, mats["bronze"],
        rot_euler=(math.radians(90), 0.0, 0.0),
    )

    props_obj = b_pr.finalize(col)
    return [cnt_obj, props_obj]


def _build_potions_interior_and_props(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    """Shop_Counter + Shop_SignAndProps para La Botica Oscura."""
    # 9. Shop_Counter de madera tallada con 3 frascos grandes encima (rojo, ámbar, cian)
    b_cnt = MultiMatBuilder("Shop_Counter")
    cz = FLOOR_H
    b_cnt.add_box((0.0, 1.45, cz + 0.45), (3.55, 0.78, 0.90), mats["wood_dark"])
    b_cnt.add_box((0.0, 1.45, cz + 0.95), (3.80, 0.96, 0.12), mats["wood_mahogany"])
    # Paneles tallados verde musgo/pizarra en el frente del mostrador
    for px in (-1.10, 0.0, 1.10):
        b_cnt.add_box((px, 1.04, cz + 0.46), (0.86, 0.05, 0.64), mats["moss_slate"])
    # 3 frascos grandes luminosos sobre el mostrador
    _add_potion_bottle(b_cnt, (-0.95, 1.38, cz + 1.01), 1.85, mats["potion_red"], mats["cork"])
    _add_potion_bottle(b_cnt, (0.00, 1.38, cz + 1.01), 2.05, mats["potion_amber"], mats["cork"])
    _add_potion_bottle(b_cnt, (0.95, 1.38, cz + 1.01), 1.85, mats["potion_cyan"], mats["cork"])
    cnt_obj = b_cnt.finalize(col)

    # 10. Shop_SignAndProps
    b_pr = MultiMatBuilder("Shop_SignAndProps")
    y_front = -SHOP_D * 0.5 + WALL_T * 0.5

    # Letrero colgante exterior con silueta de matraz
    _add_hanging_sign_bracket(b_pr, 2.15, y_front - WALL_T * 0.5, 3.65, mats["iron"], mats["moss_slate"], mats["potion_cyan"], "potion")

    # Estanterías laterales altas llenas de pociones emisivas (rojas, ámbar y cian)
    potion_cycle = [mats["potion_red"], mats["potion_amber"], mats["potion_cyan"]]
    for side in (-1.0, 1.0):
        sx = side * (SHOP_W * 0.5 - WALL_T - 0.30)
        sy = -0.15
        # Estructura de estantería apotecaria
        b_pr.add_box((sx + side * 0.14, sy, cz + 1.45), (0.10, 3.10, 2.90), mats["wood_dark"])
        for post_y in (-1.50, 0.0, 1.50):
            b_pr.add_box((sx - side * 0.16, sy + post_y, cz + 1.45), (0.12, 0.12, 2.90), mats["wood_dark"])
        shelf_heights = (0.55, 1.15, 1.75, 2.35)
        for s_idx, sh in enumerate(shelf_heights):
            b_pr.add_box((sx, sy, cz + sh), (0.52, 3.10, 0.08), mats["wood_mahogany"])
            # 6 frascos por balda
            for b_idx in range(6):
                by = sy - 1.20 + b_idx * 0.48
                p_mat = potion_cycle[(s_idx + b_idx) % 3]
                _add_potion_bottle(b_pr, (sx - side * 0.06, by, cz + sh + 0.04), 1.15, p_mat, mats["cork"])

    # Estante trasero detrás del mostrador (pegado al muro trasero para no estorbar al vendedor)
    by_back = SHOP_D * 0.5 - WALL_T - 0.28
    b_pr.add_box((0.0, by_back, cz + 1.55), (3.40, 0.46, 0.09), mats["wood_mahogany"])
    b_pr.add_box((0.0, by_back, cz + 2.25), (3.40, 0.46, 0.09), mats["wood_mahogany"])
    for b_idx in range(7):
        bx = -1.35 + b_idx * 0.45
        _add_potion_bottle(b_pr, (bx, by_back - 0.04, cz + 1.60), 1.25, potion_cycle[b_idx % 3], mats["cork"])
        _add_potion_bottle(b_pr, (bx, by_back - 0.04, cz + 2.30), 1.15, potion_cycle[(b_idx + 1) % 3], mats["cork"])

    props_obj = b_pr.finalize(col)
    return [cnt_obj, props_obj]


def build_shop(kind: str, mats: dict[str, bpy.types.Material]) -> tuple[bpy.types.Collection, list[bpy.types.Object]]:
    col = bpy.data.collections.new(f"Col_{kind}")
    bpy.context.scene.collection.children.link(col)

    if kind == "weapons":
        objs = _build_shell_and_roof(col, mats, mats["stone_dark"], mats["stucco_warm"], mats["wood_dark"], mats["cobble"], "weapons")
        objs += _build_weapons_interior_and_props(col, mats)
    elif kind == "armor":
        objs = _build_shell_and_roof(col, mats, mats["stone_gray"], mats["stucco_bone"], mats["wood_mahogany"], mats["wood_floor"], "armor")
        objs += _build_armor_interior_and_props(col, mats)
    else:
        objs = _build_shell_and_roof(col, mats, mats["stone_gray"], mats["stucco_cream"], mats["moss_slate"], mats["wood_floor"], "potions")
        objs += _build_potions_interior_and_props(col, mats)

    # Aplicar transformaciones limpiamente
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return col, objs


def setup_eevee_scene(res_x: int = 1280, res_y: int = 720) -> None:
    scene = bpy.context.scene
    avail = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail else avail[0]
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    vt_items = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in vt_items else "Filmic"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("ShopsPreviewWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.11, 0.16, 1.0)
        bg.inputs["Strength"].default_value = 0.85


def point_at(obj: bpy.types.Object, target: Vector) -> None:
    direction = target - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def render_interior_view(objs: Sequence[bpy.types.Object], out_path: Path, shop_kind: str) -> None:
    """Renderiza vista desde la puerta abierta mirando al mostrador y repisas."""
    setup_eevee_scene(1024, 768)
    temp: list[bpy.types.Object] = []

    # Luz cálida interior + relleno suave desde la puerta
    def add_pt(name: str, loc: Vector, energy: float, color: tuple[float, float, float], radius: float = 0.6) -> None:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        ld.shadow_soft_size = radius
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        temp.append(lo)

    add_pt("IntCeiling", Vector((0.0, 0.2, 3.95)), 380.0, (1.0, 0.90, 0.74), 0.9)
    add_pt("IntDoorFill", Vector((0.0, -3.5, 2.5)), 220.0, (0.82, 0.88, 1.0), 1.0)
    if shop_kind == "weapons":
        add_pt("ForgeAccent", Vector((-2.9, 2.5, 1.8)), 260.0, (1.0, 0.45, 0.18), 0.5)
    elif shop_kind == "potions":
        add_pt("PotionGlow", Vector((0.0, 1.2, 1.8)), 160.0, (0.55, 0.92, 1.0), 0.7)

    cam_d = bpy.data.cameras.new("IntCam")
    cam_d.lens = 24.0
    cam_o = bpy.data.objects.new("IntCam", cam_d)
    ru.link_object(cam_o)
    cam_o.location = Vector((0.0, -4.65, 1.85))
    point_at(cam_o, Vector((0.0, 1.45, 1.35)))
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    bpy.context.scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def create_scale_silhouette(x_pos: float, y_pos: float) -> bpy.types.Object:
    """Silueta roja temporal de 1.54 m (altura jugador R15) para validar escala en puerta."""
    red_mat = ru.create_pbr_material(
        "Mat_TempScaleRed", "#FF2222", metallic=0.0, roughness=0.4,
        emission_color="#FF2222", emission_strength=1.2, use_packed_texture=False,
    )
    b = MultiMatBuilder("Temp_PlayerSilhouette_154m")
    # Piernas (0.0 -> 0.72)
    b.add_box((x_pos - 0.12, y_pos, 0.36), (0.16, 0.18, 0.72), red_mat)
    b.add_box((x_pos + 0.12, y_pos, 0.36), (0.16, 0.18, 0.72), red_mat)
    # Torso (0.72 -> 1.26)
    b.add_box((x_pos, y_pos, 0.99), (0.44, 0.22, 0.54), red_mat)
    # Brazos
    b.add_box((x_pos - 0.30, y_pos, 0.98), (0.14, 0.16, 0.52), red_mat)
    b.add_box((x_pos + 0.30, y_pos, 0.98), (0.14, 0.16, 0.52), red_mat)
    # Cabeza (1.26 -> 1.54)
    b.add_box((x_pos, y_pos, 1.40), (0.26, 0.26, 0.28), red_mat)
    return b.finalize(bpy.context.scene.collection)


def render_street_preview(
    all_shops: list[tuple[str, list[bpy.types.Object], float]],
    out_path: Path,
) -> None:
    """Renderiza las 3 tiendas alineadas como Paseo Comercial + silueta roja de 1.54 m."""
    setup_eevee_scene(1440, 810)
    temp: list[bpy.types.Object] = []

    # Desplazar temporalmente en X para formar la calle
    for _, objs, x_off in all_shops:
        for o in objs:
            o.location.x = x_off

    # Calle empedrada temporal
    street_mat = ru.create_pbr_material("Mat_TempStreet", "#28272C", metallic=0.0, roughness=0.88, use_packed_texture=False)
    b_st = MultiMatBuilder("Temp_StreetPlane")
    b_st.add_box((0.0, -4.0, -0.05), (42.0, 22.0, 0.10), street_mat)
    temp.append(b_st.finalize(bpy.context.scene.collection))

    # Silueta roja temporal de 1.54 m en la puerta de la tienda central (Armería Andina)
    temp.append(create_scale_silhouette(0.0, -3.95))

    # Iluminación de atardecer/crepúsculo quiteño para lectura nítida de colores
    sun_d = bpy.data.lights.new("StreetSun", type="SUN")
    sun_d.energy = 3.2
    sun_d.color = (1.0, 0.92, 0.80)
    sun_o = bpy.data.objects.new("StreetSun", sun_d)
    sun_o.rotation_euler = (math.radians(48), math.radians(15), math.radians(-32))
    ru.link_object(sun_o)
    temp.append(sun_o)

    # Luces cálidas dentro de cada puerta para que el interior brille desde la calle
    for _, _, x_off in all_shops:
        ld = bpy.data.lights.new(f"ShopGlow_{x_off}", type="POINT")
        ld.energy = 340.0
        ld.color = (1.0, 0.82, 0.58)
        lo = bpy.data.objects.new(f"ShopGlow_{x_off}", ld)
        lo.location = Vector((x_off, -1.0, 3.3))
        ru.link_object(lo)
        temp.append(lo)

    cam_d = bpy.data.cameras.new("StreetCam")
    cam_d.lens = 28.0
    cam_o = bpy.data.objects.new("StreetCam", cam_d)
    ru.link_object(cam_o)
    cam_o.location = Vector((-14.2, -23.5, 5.6))
    point_at(cam_o, Vector((0.0, -1.8, 2.3)))
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    bpy.context.scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    # Eliminar temporales y restaurar posiciones
    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)
    for _, objs, _ in all_shops:
        for o in objs:
            o.location.x = 0.0


def main() -> None:
    ru.ensure_output_dirs()

    shop_specs = [
        ("weapons", "Shop_Weapons.glb", "shop_weapons_interior.png", -10.2),
        ("armor", "Shop_Armor.glb", "shop_armor_interior.png", 0.0),
        ("potions", "Shop_Potions.glb", "shop_potions_interior.png", 10.2),
    ]

    report: dict[str, dict] = {}

    # 1. Construir, exportar (.glb con nombres exactos sin .001/.002) y renderizar interior de cada tienda
    for kind, glb_name, int_png, _ in shop_specs:
        ru.clear_scene()
        mats = make_common_materials()
        _, objs = build_shop(kind, mats)

        sub_stats: dict[str, int] = {}
        max_sub = 0
        for o in objs:
            t = ru.count_triangles([o])
            sub_stats[o.name] = t
            max_sub = max(max_sub, t)

        total_tris = sum(sub_stats.values())
        min_v, max_v = ru.compute_world_bounds(objs)
        size_m = max_v - min_v
        size_studs = size_m * ru.M_TO_STUD

        out_glb = ru.export_glb(objs, glb_name)

        report[glb_name] = {
            "path": str(out_glb),
            "total_triangles": total_tris,
            "max_subobject_triangles": max_sub,
            "all_under_9000": max_sub < 9000,
            "subobjects": sub_stats,
            "dimensions_m": [round(size_m.x, 2), round(size_m.y, 2), round(size_m.z, 2)],
            "dimensions_studs": [round(size_studs.x, 1), round(size_studs.y, 1), round(size_studs.z, 1)],
            "min_z_m": round(min_v.z, 4),
        }

        render_interior_view(objs, ru.PREVIEWS_DIR / int_png, kind)

    # 2. Escena combinada solo para el render de calle (3 tiendas + silueta roja de 1.54 m)
    ru.clear_scene()
    mats_all = make_common_materials()
    built_shops: list[tuple[str, list[bpy.types.Object], float]] = []
    for kind, _, _, street_x in shop_specs:
        _, objs = build_shop(kind, mats_all)
        built_shops.append((kind, objs, street_x))

    render_street_preview(built_shops, ru.PREVIEWS_DIR / "shops_street_preview.png")

    print("=== STARTER_SHOPS_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== STARTER_SHOPS_QA_JSON_END ===")


if __name__ == "__main__":
    main()
