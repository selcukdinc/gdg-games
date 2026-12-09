"""
Build the v2.0 new arena packs & themed crate props in Blender:
  1) Yilbasi Diyari (arn_winter):
     - games/bug-bash-arena/assets/arenas/winter/floor_winter.glb
     - games/bug-bash-arena/assets/arenas/winter/decor_winter.glb
     - games/bug-bash-arena/assets/models/blk_gift.glb
  2) Magma Cekirdegi (arn_core):
     - games/bug-bash-arena/assets/arenas/core/floor_core.glb
     - games/bug-bash-arena/assets/arenas/core/decor_core.glb
     - games/bug-bash-arena/assets/models/blk_magma_crate.glb

Run headless:
  blender -b -P games/bug-bash-arena/assets/_src/build_arenas_v2.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ARENAS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "arenas"))
MODELS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "models"))
WINTER_DIR = os.path.join(ARENAS_DIR, "winter")
CORE_DIR = os.path.join(ARENAS_DIR, "core")
os.makedirs(WINTER_DIR, exist_ok=True)
os.makedirs(CORE_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_rgba(hex_str: str, alpha: float = 1.0):
    h = hex_str.lstrip("#")
    return (
        srgb_to_linear(int(h[0:2], 16) / 255.0),
        srgb_to_linear(int(h[2:4], 16) / 255.0),
        srgb_to_linear(int(h[4:6], 16) / 255.0),
        alpha,
    )


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, hex_col: str, metallic: float = 0.0, roughness: float = 0.72,
             em_hex: str = None, em_str: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_col)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if em_hex and em_str > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_rgba(em_hex)
        bsdf.inputs["Emission Strength"].default_value = em_str
    return mat


def add_bm(src: bmesh.types.BMesh, dst: bmesh.types.BMesh, mat_idx: int, xf: Matrix = None):
    if xf is not None:
        bmesh.ops.transform(src, matrix=xf, verts=src.verts)
    tmp = bpy.data.meshes.new("_tmp")
    src.to_mesh(tmp)
    src.free()
    prev = len(dst.faces)
    dst.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    dst.faces.ensure_lookup_table()
    for f in dst.faces[prev:]:
        f.material_index = mat_idx


def box_bm(sx: float, sy: float, sz: float, bevel: float = 0.0, segs: int = 1) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, offset_type="OFFSET",
                        segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True)
    return bm


def cone_bm(r1: float, r2: float, depth: float, segs: int = 14) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                          radius1=r1, radius2=r2, depth=depth)
    return bm


def sphere_bm(r: float, u_seg: int = 14, v_seg: int = 10, scale=(1.0, 1.0, 1.0)) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=r)
    if scale != (1.0, 1.0, 1.0):
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    return bm


def link_mesh(name: str, bm: bmesh.types.BMesh, mats: list, smooth: bool = False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def export_glb(path: str):
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", export_yup=True,
        export_apply=False, export_animations=False, export_materials="EXPORT",
    )


def count_tris() -> int:
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def build_checkered_floor(out_path: str, hex_a: str, hex_b: str, grout_hex: str,
                          rough: float = 0.78, grout_em: str = None, grout_em_str: float = 0.0):
    """13x11 beveled tiles with top surface strictly at z = 0.0."""
    clear_scene()
    m_a = make_mat("TileA", hex_a, roughness=rough)
    m_b = make_mat("TileB", hex_b, roughness=rough)
    m_g = make_mat("Grout", grout_hex, roughness=0.65, em_hex=grout_em, em_str=grout_em_str)

    bm = bmesh.new()
    # Recessed grout slab
    slab = box_bm(13.04, 11.04, 0.14)
    add_bm(slab, bm, 2, Matrix.Translation((0.0, 0.0, -0.09)))
    # 13x11 individual slightly beveled tiles (top at z = 0.0)
    for gy in range(11):
        for gx in range(13):
            wx = gx - 6.0
            wy = gy - 5.0
            mat_i = (gx + gy) % 2
            tile = box_bm(0.955, 0.955, 0.06, bevel=0.014, segs=1)
            add_bm(tile, bm, mat_i, Matrix.Translation((wx, wy, -0.03)))
    link_mesh("ArenaFloor", bm, [m_a, m_b, m_g], smooth=False)
    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")


def add_frame(bm, mat_idx: int, z_top: float, z_bot: float, thick: float = 0.5):
    h = z_top - z_bot
    zc = (z_top + z_bot) * 0.5
    for sy in (-1.0, 1.0):
        add_bm(box_bm(13.0 + 2 * thick, thick, h, bevel=0.05), bm, mat_idx,
               Matrix.Translation((0.0, sy * (5.5 + thick * 0.5), zc)))
    for sx in (-1.0, 1.0):
        add_bm(box_bm(thick, 11.0, h, bevel=0.05), bm, mat_idx,
               Matrix.Translation((sx * (6.5 + thick * 0.5), 0.0, zc)))


# ---------------------------------------------------------------------------
# 1. YILBASI DIYARI (arn_winter)
# ---------------------------------------------------------------------------

def add_pine_tree(bm, base_pos: Vector, scale: float, idx_trunk: int, idx_pine: int,
                  idx_snow: int, idx_star: int, orn_indices: list):
    # Trunk
    add_bm(cone_bm(0.24 * scale, 0.18 * scale, 0.9 * scale, 10), bm, idx_trunk,
           Matrix.Translation(base_pos + Vector((0, 0, 0.45 * scale))))
    # 3 layered pine cones with snow caps
    tiers = [(0.95, 1.30, 1.15), (1.75, 1.00, 1.05), (2.45, 0.70, 0.95)]
    for i, (z_off, rad, h) in enumerate(tiers):
        add_bm(cone_bm(rad * scale, 0.08 * scale, h * scale, 12), bm, idx_pine,
               Matrix.Translation(base_pos + Vector((0, 0, z_off * scale + h * 0.45 * scale))))
        # Snow trim ring
        add_bm(cone_bm(rad * 0.88 * scale, rad * 0.32 * scale, h * 0.24 * scale, 12), bm, idx_snow,
               Matrix.Translation(base_pos + Vector((0, 0, z_off * scale + h * 0.78 * scale))))
        # Glowing holiday ornaments
        for k in range(5):
            ang = k * (2 * math.pi / 5.0) + i * 0.7
            ox = math.cos(ang) * rad * 0.82 * scale
            oy = math.sin(ang) * rad * 0.82 * scale
            oz = (z_off + 0.18) * scale
            add_bm(sphere_bm(0.11 * scale, 10, 8), bm, orn_indices[(i + k) % len(orn_indices)],
                   Matrix.Translation(base_pos + Vector((ox, oy, oz))))
    # Golden star topper
    add_bm(sphere_bm(0.20 * scale, 10, 8, scale=(1.0, 0.5, 1.35)), bm, idx_star,
           Matrix.Translation(base_pos + Vector((0, 0, 3.45 * scale))))


def add_gift_decor(bm, pos: Vector, size: Vector, yaw: float, idx_box: int, idx_rib: int):
    xf = Matrix.Translation(pos + Vector((0, 0, size.z * 0.5))) @ Matrix.Rotation(yaw, 4, "Z")
    add_bm(box_bm(size.x, size.y, size.z, bevel=0.05), bm, idx_box, xf)
    add_bm(box_bm(size.x + 0.03, size.y * 0.18, size.z + 0.03, bevel=0.01), bm, idx_rib, xf)
    add_bm(box_bm(size.x * 0.18, size.y + 0.03, size.z + 0.03, bevel=0.01), bm, idx_rib, xf)
    # Bow loops on top
    for sx in (-1.0, 1.0):
        bow = sphere_bm(size.x * 0.16, 10, 8, scale=(1.3, 0.7, 0.85))
        add_bm(bow, bm, idx_rib, xf @ Matrix.Translation((sx * size.x * 0.14, 0, size.z * 0.56)))


def add_snowman(bm, pos: Vector, idx_snow: int, idx_coal: int, idx_carrot: int, idx_scarf: int):
    add_bm(sphere_bm(0.55, 16, 12), bm, idx_snow, Matrix.Translation(pos + Vector((0, 0, 0.48))))
    add_bm(sphere_bm(0.40, 16, 12), bm, idx_snow, Matrix.Translation(pos + Vector((0, 0, 1.18))))
    add_bm(sphere_bm(0.28, 16, 12), bm, idx_snow, Matrix.Translation(pos + Vector((0, 0, 1.72))))
    # Scarf ring
    add_bm(cone_bm(0.32, 0.30, 0.14, 16), bm, idx_scarf, Matrix.Translation(pos + Vector((0, 0, 1.48))))
    # Carrot nose pointing toward arena center (-X, -Y)
    nose = cone_bm(0.06, 0.01, 0.28, 10)
    rot_n = Euler((math.radians(90), 0, math.radians(-35))).to_matrix().to_4x4()
    add_bm(nose, bm, idx_carrot, Matrix.Translation(pos + Vector((-0.18, -0.24, 1.73))) @ rot_n)
    # Coal eyes & buttons
    for off in [(-0.14, -0.22, 1.82), (0.04, -0.26, 1.82), (-0.12, -0.35, 1.24), (-0.14, -0.38, 1.02)]:
        add_bm(sphere_bm(0.045, 8, 6), bm, idx_coal, Matrix.Translation(pos + Vector(off)))


def build_winter_decor(out_path: str):
    clear_scene()
    m_snow = make_mat("W_Snow", "#EEF5FC", roughness=0.72)
    m_wood = make_mat("W_Wood", "#7A4F2B", roughness=0.78)
    m_trunk = make_mat("W_Trunk", "#5C3A1E", roughness=0.84)
    m_pine = make_mat("W_Pine", "#1E6B43", roughness=0.72)
    m_red = make_mat("W_Red", "#EA4335", roughness=0.45, em_hex="#EA4335", em_str=0.45)
    m_gold = make_mat("W_Gold", "#FFD54F", roughness=0.35, em_hex="#FFCA28", em_str=1.65)
    m_blue = make_mat("W_Blue", "#42A5F5", roughness=0.45, em_hex="#42A5F5", em_str=0.55)
    m_green = make_mat("W_Green", "#34A853", roughness=0.45, em_hex="#34A853", em_str=0.55)
    m_coal = make_mat("W_Coal", "#20242C", roughness=0.6)
    m_carrot = make_mat("W_Carrot", "#FF6D00", roughness=0.5)
    mats = [m_snow, m_wood, m_trunk, m_pine, m_red, m_gold, m_blue, m_green, m_coal, m_carrot]

    bm = bmesh.new()
    base_z = -0.18
    # Snowy base landscape slab
    add_bm(box_bm(30.0, 21.0, 0.55, bevel=0.12), bm, 0, Matrix.Translation((0.0, 0.2, base_z - 0.275)))
    # Cozy cabin-wood perimeter frame around 13x11 arena
    add_frame(bm, mat_idx=1, z_top=0.08, z_bot=base_z, thick=0.52)

    # Warm glowing fairy-light posts around perimeter (strictly outside arena)
    light_spots = [
        (-7.1, 6.1), (-3.5, 6.1), (0.0, 6.1), (3.5, 6.1), (7.1, 6.1),
        (-7.1, -6.1), (-3.5, -6.1), (0.0, -6.1), (3.5, -6.1), (7.1, -6.1),
        (-7.1, 2.0), (-7.1, -2.0), (7.1, 2.0), (7.1, -2.0),
    ]
    for i, (lx, ly) in enumerate(light_spots):
        add_bm(cone_bm(0.08, 0.06, 0.55, 8), bm, 1, Matrix.Translation((lx, ly, base_z + 0.28)))
        bulb_mat = [5, 4, 6, 7][i % 4]
        add_bm(sphere_bm(0.14, 10, 8), bm, bulb_mat, Matrix.Translation((lx, ly, base_z + 0.62)))

    # Decorated holiday pine trees at outer corners
    orn = [4, 5, 6, 7]
    add_pine_tree(bm, Vector((-9.0, 4.6, base_z)), 1.25, 2, 3, 0, 5, orn)
    add_pine_tree(bm, Vector((-9.4, -2.4, base_z)), 1.00, 2, 3, 0, 5, orn)
    add_pine_tree(bm, Vector((9.1, 4.4, base_z)), 1.30, 2, 3, 0, 5, orn)
    add_pine_tree(bm, Vector((8.8, -3.2, base_z)), 0.95, 2, 3, 0, 5, orn)
    add_pine_tree(bm, Vector((-4.2, 7.8, base_z)), 1.10, 2, 3, 0, 5, orn)
    add_pine_tree(bm, Vector((4.4, 7.6, base_z)), 1.15, 2, 3, 0, 5, orn)

    # Stacked giant holiday gift boxes
    add_gift_decor(bm, Vector((-8.2, 1.4, base_z)), Vector((1.1, 1.1, 0.95)), 0.25, 4, 5)
    add_gift_decor(bm, Vector((-8.8, 0.2, base_z)), Vector((0.85, 0.85, 0.72)), -0.3, 6, 0)
    add_gift_decor(bm, Vector((8.3, 1.8, base_z)), Vector((1.05, 1.05, 0.90)), -0.2, 7, 4)
    add_gift_decor(bm, Vector((0.2, 7.6, base_z)), Vector((1.2, 1.0, 0.95)), 0.12, 4, 5)

    # Cute Snowman cheering on the right
    add_snowman(bm, Vector((8.5, -0.4, base_z)), 0, 8, 9, 4)

    link_mesh("WinterDecor", bm, mats, smooth=False)
    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")


# ---------------------------------------------------------------------------
# 2. MAGMA CEKIRDEGI / OVERHEAT DATACENTER (arn_core)
# ---------------------------------------------------------------------------

def add_reactor_pylon(bm, pos: Vector, height: float, idx_metal: int, idx_dark: int, idx_lava: int, idx_hazard: int):
    add_bm(box_bm(1.6, 1.6, height, bevel=0.10), bm, idx_metal, Matrix.Translation(pos + Vector((0, 0, height * 0.5))))
    # Hazard collar near base
    add_bm(box_bm(1.72, 1.72, 0.28, bevel=0.04), bm, idx_hazard, Matrix.Translation(pos + Vector((0, 0, 0.35))))
    # Glowing cooling vents
    for k in range(3):
        z = 0.9 + k * 0.65
        if z < height - 0.3:
            add_bm(box_bm(1.66, 0.95, 0.22), bm, idx_lava, Matrix.Translation(pos + Vector((0, 0, z))))
            add_bm(box_bm(0.95, 1.66, 0.22), bm, idx_lava, Matrix.Translation(pos + Vector((0, 0, z))))
    # Cap dome
    add_bm(cone_bm(0.65, 0.45, 0.45, 12), bm, idx_dark, Matrix.Translation(pos + Vector((0, 0, height + 0.22))))


def build_core_decor(out_path: str):
    clear_scene()
    m_obsidian = make_mat("C_Obsidian", "#1A1C22", metallic=0.15, roughness=0.72)
    m_metal = make_mat("C_Metal", "#2E333E", metallic=0.65, roughness=0.42)
    m_dark = make_mat("C_Dark", "#1F222A", metallic=0.55, roughness=0.48)
    m_lava = make_mat("C_Lava", "#FF5722", roughness=0.30, em_hex="#FF5722", em_str=2.2)
    m_gold = make_mat("C_CoreGlow", "#FFCA28", roughness=0.25, em_hex="#FF9800", em_str=1.9)
    m_hazard = make_mat("C_Hazard", "#F9AB00", roughness=0.52)
    mats = [m_obsidian, m_metal, m_dark, m_lava, m_gold, m_hazard]

    bm = bmesh.new()
    base_z = -0.22
    # Molten lava sea below arena
    add_bm(box_bm(30.0, 21.0, 0.40), bm, 3, Matrix.Translation((0.0, 0.2, base_z - 0.35)))
    # Obsidian rocky outer shelves
    for sx, sy, w, d in [(-10.5, 0.0, 5.2, 16.0), (10.5, 0.0, 5.2, 16.0), (0.0, 8.6, 22.0, 4.4)]:
        add_bm(box_bm(w, d, 0.60, bevel=0.14), bm, 0, Matrix.Translation((sx, sy, base_z - 0.10)))
    # Heavy industrial metallic border around 13x11 arena
    add_frame(bm, mat_idx=1, z_top=0.09, z_bot=base_z - 0.15, thick=0.55)
    # Glowing molten heat strips along outer border edge
    for sy in (-1.0, 1.0):
        add_bm(box_bm(14.1, 0.09, 0.06), bm, 4, Matrix.Translation((0.0, sy * 6.08, 0.04)))
    for sx in (-1.0, 1.0):
        add_bm(box_bm(0.09, 12.1, 0.06), bm, 4, Matrix.Translation((sx * 7.08, 0.0, 0.04)))

    # Overheated reactor/server pylons around the perimeter
    pylons = [
        (Vector((-9.1, 4.2, base_z)), 3.2),
        (Vector((-9.3, -2.5, base_z)), 2.5),
        (Vector((9.1, 4.0, base_z)), 3.4),
        (Vector((9.0, -2.8, base_z)), 2.6),
        (Vector((-4.5, 7.9, base_z)), 2.9),
        (Vector((4.5, 7.9, base_z)), 2.9),
    ]
    for pos, h in pylons:
        add_reactor_pylon(bm, pos, h, 1, 2, 3, 5)

    # Industrial bridges/pipes spanning lava moat
    for y_pos in (-2.5, 2.5):
        for sx in (-1.0, 1.0):
            add_bm(box_bm(2.2, 0.9, 0.22, bevel=0.04), bm, 2, Matrix.Translation((sx * 7.9, y_pos, base_z + 0.08)))

    link_mesh("CoreDecor", bm, mats, smooth=False)
    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")


# ---------------------------------------------------------------------------
# 3. THEME-MATCHED CRATE PROPS (blk_gift.glb, blk_magma_crate.glb)
# ---------------------------------------------------------------------------

def build_gift_crate(out_path: str):
    """Holiday gift-wrapped breakable crate (1x1x0.92m, pivot bottom center, Body mesh)."""
    clear_scene()
    m_box = make_mat("Gift_Box", "#D93829", roughness=0.52)
    m_rib = make_mat("Gift_Ribbon", "#FFD54F", roughness=0.35, em_hex="#FFCA28", em_str=0.35)
    m_lid = make_mat("Gift_Lid", "#B71C1C", roughness=0.50)
    bm = bmesh.new()
    add_bm(box_bm(0.84, 0.84, 0.68, bevel=0.055, segs=2), bm, 0, Matrix.Translation((0, 0, 0.34)))
    add_bm(box_bm(0.90, 0.90, 0.16, bevel=0.04, segs=2), bm, 2, Matrix.Translation((0, 0, 0.73)))
    # Crossed golden ribbons
    add_bm(box_bm(0.92, 0.16, 0.83, bevel=0.015), bm, 1, Matrix.Translation((0, 0, 0.415)))
    add_bm(box_bm(0.16, 0.92, 0.83, bevel=0.015), bm, 1, Matrix.Translation((0, 0, 0.415)))
    # Bow on top
    for sx in (-1.0, 1.0):
        add_bm(sphere_bm(0.14, 12, 8, scale=(1.25, 0.72, 0.78)), bm, 1, Matrix.Translation((sx * 0.13, 0, 0.87)))
    link_mesh("Body", bm, [m_box, m_rib, m_lid], smooth=False)
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={count_tris()}")


def build_magma_crate(out_path: str):
    """Overheated magma/reactor breakable crate (1x1x0.90m, pivot bottom center, Body mesh)."""
    clear_scene()
    m_frame = make_mat("MC_Frame", "#343944", metallic=0.55, roughness=0.45)
    m_core = make_mat("MC_Core", "#FF6D00", roughness=0.32, em_hex="#FF5722", em_str=1.65)
    m_haz = make_mat("MC_Haz", "#F9AB00", roughness=0.55)
    bm = bmesh.new()
    add_bm(box_bm(0.86, 0.86, 0.84, bevel=0.06, segs=2), bm, 0, Matrix.Translation((0, 0, 0.42)))
    # Glowing core slits on all 4 sides + top
    add_bm(box_bm(0.90, 0.48, 0.24, bevel=0.02), bm, 1, Matrix.Translation((0, 0, 0.44)))
    add_bm(box_bm(0.48, 0.90, 0.24, bevel=0.02), bm, 1, Matrix.Translation((0, 0, 0.44)))
    add_bm(box_bm(0.42, 0.42, 0.08, bevel=0.02), bm, 1, Matrix.Translation((0, 0, 0.84)))
    # Hazard corner cap
    add_bm(box_bm(0.74, 0.74, 0.06, bevel=0.02), bm, 2, Matrix.Translation((0, 0, 0.81)))
    link_mesh("Body", bm, [m_frame, m_core, m_haz], smooth=False)
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={count_tris()}")


if __name__ == "__main__":
    build_checkered_floor(os.path.join(WINTER_DIR, "floor_winter.glb"), "#F2F7FC", "#D4E4F4", "#98B8D8", rough=0.68)
    build_winter_decor(os.path.join(WINTER_DIR, "decor_winter.glb"))
    build_gift_crate(os.path.join(MODELS_DIR, "blk_gift.glb"))

    build_checkered_floor(os.path.join(CORE_DIR, "floor_core.glb"), "#272A34", "#323642", "#FF5722",
                          rough=0.62, grout_em="#FF5722", grout_em_str=1.85)
    build_core_decor(os.path.join(CORE_DIR, "decor_core.glb"))
    build_magma_crate(os.path.join(MODELS_DIR, "blk_magma_crate.glb"))
