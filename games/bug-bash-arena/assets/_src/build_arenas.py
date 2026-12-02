"""
Build the 2 Merge Conflict (Bug Bash Arena) arena asset packs in Blender:
  1) Hackathon Masasi:
     - games/bug-bash-arena/assets/arenas/hackathon/floor_hackathon.glb
     - games/bug-bash-arena/assets/arenas/hackathon/decor_hackathon.glb
  2) Kampus Lab:
     - games/bug-bash-arena/assets/arenas/lab/floor_lab.glb
     - games/bug-bash-arena/assets/arenas/lab/decor_lab.glb

Run headless:
  blender -b -P games/bug-bash-arena/assets/_src/build_arenas.py

Contract: docs/ASSET_SPEC.md (§1, §3, §5, §8) & STYLE_GUIDE.md (§1, §2, §3)
  - Floor: 13x11 checkered tiles, x in [-6.5, 6.5], z in [-5.5, 5.5] (Blender y in [-5.5, 5.5]),
           top surface strictly at y = 0.0 (Blender z = 0.0).
  - Decor: strictly outside x in [-6.5, 6.5], z in [-5.5, 5.5] for y >= 0.
           Desk slab sits below y = -0.15 so floor rests cleanly on top.
  - Triangle budget: <= 60,000 tris per arena (target ~6,000 - 14,000).
  - Textures: 0 textures (pure glTF PBR materials + emissive).
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ARENAS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "arenas"))
HACK_DIR = os.path.join(ARENAS_DIR, "hackathon")
LAB_DIR = os.path.join(ARENAS_DIR, "lab")
os.makedirs(HACK_DIR, exist_ok=True)
os.makedirs(LAB_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_rgba(hex_str: str, alpha: float = 1.0):
    h = hex_str.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name: str, hex_color: str, metallic: float = 0.0, roughness: float = 0.78,
                  emission_hex: str = None, emission_strength: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_color)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_rgba(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_bm(bm_src: bmesh.types.BMesh, bm_dst: bmesh.types.BMesh, mat_idx: int,
           transform: Matrix = None):
    if transform is not None:
        bmesh.ops.transform(bm_src, matrix=transform, verts=bm_src.verts)
    tmp = bpy.data.meshes.new("_tmp")
    bm_src.to_mesh(tmp)
    bm_src.free()
    prev = len(bm_dst.faces)
    bm_dst.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    bm_dst.faces.ensure_lookup_table()
    for f in bm_dst.faces[prev:]:
        f.material_index = mat_idx


def box_bm(sx: float, sy: float, sz: float, bevel: float = 0.0, segs: int = 1) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm, geom=list(bm.edges), offset=bevel, offset_type="OFFSET",
            segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True
        )
    return bm


def cyl_bm(r1: float, r2: float, depth: float, segs: int = 16) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                          radius1=r1, radius2=r2, depth=depth)
    return bm


def sphere_bm(r: float, u_seg: int = 12, v_seg: int = 8, scale=(1.0, 1.0, 1.0)) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=r)
    if scale != (1.0, 1.0, 1.0):
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    return bm


def tube_bm(points, radius: float, segs: int = 6, closed_loop: bool = False) -> bmesh.types.BMesh:
    bm = bmesh.new()
    n = len(points)
    rings = []
    for i in range(n):
        p = Vector(points[i])
        if closed_loop:
            t = (Vector(points[(i + 1) % n]) - Vector(points[(i - 1) % n])).normalized()
        elif i == 0:
            t = (Vector(points[1]) - p).normalized()
        elif i == n - 1:
            t = (p - Vector(points[n - 2])).normalized()
        else:
            t = (Vector(points[i + 1]) - Vector(points[i - 1])).normalized()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        bn = t.cross(ref).normalized()
        nm = bn.cross(t).normalized()
        ring = []
        for j in range(segs):
            a = 2.0 * math.pi * j / segs
            ring.append(bm.verts.new(p + (nm * math.cos(a) + bn * math.sin(a)) * radius))
        rings.append(ring)
    count = n if closed_loop else n - 1
    for i in range(count):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    if not closed_loop:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def link_mesh(name: str, bm: bmesh.types.BMesh, materials: list, smooth: bool = False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def count_tris() -> int:
    total = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            total += len(o.data.loop_triangles)
    return total


def export_glb(path: str):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_materials="EXPORT",
    )


# ============================================================================
# SHARED: 13x11 CHECKERED FLOOR (top surface strictly at Blender Z = 0.0)
# ============================================================================

def build_floor(out_path: str, tile_a_hex: str, tile_b_hex: str, grout_hex: str, roughness: float):
    clear_scene()
    mat_a = make_material("TileA", tile_a_hex, roughness=roughness)
    mat_b = make_material("TileB", tile_b_hex, roughness=roughness)
    mat_g = make_material("Grout", grout_hex, roughness=0.90)
    mats = [mat_a, mat_b, mat_g]

    bm = bmesh.new()
    # Backing slab underneath tiles (z from -0.16 to -0.015)
    base = box_bm(13.0, 11.0, 0.145)
    add_bm(base, bm, 2, Matrix.Translation((0.0, 0.0, -0.0875)))

    # 13x11 individual slightly beveled tiles (top face strictly at z = 0.0!)
    tile_h = 0.04
    for gx in range(13):
        for gy in range(11):
            wx = gx - 6.0
            wy = gy - 5.0
            mat_idx = 0 if (gx + gy) % 2 == 0 else 1
            tile = box_bm(0.96, 0.96, tile_h, bevel=0.012, segs=1)
            add_bm(tile, bm, mat_idx, Matrix.Translation((wx, wy, -tile_h * 0.5)))

    link_mesh("FloorTiles", bm, mats, smooth=False)
    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")
    return tris


# ============================================================================
# ARENA 1: HACKATHON MASASI DECOR (Blender coords: +Y is North/-Z in Godot, -Y is South/+Z)
# Remember: Blender (x, y, z) -> Godot (x, z, -y)!
# So Blender +Y = Godot -Z (back/top of screen), Blender -Y = Godot +Z (front/bottom of screen).
# ============================================================================

def add_board_frame(bm, mat_idx: int, z_top: float = 0.06, z_bot: float = -0.18, thickness: float = 0.42):
    """Outer rounded-edge tray surrounding 13x11 playfield (strictly outside [-6.5,6.5]x[-5.5,5.5])."""
    h = z_top - z_bot
    zc = (z_top + z_bot) * 0.5
    # North & South rails (length 13 + 2*thickness)
    for sy in (-1.0, 1.0):
        rail = box_bm(13.0 + 2 * thickness, thickness, h, bevel=0.045, segs=2)
        add_bm(rail, bm, mat_idx, Matrix.Translation((0.0, sy * (5.5 + thickness * 0.5), zc)))
    # West & East rails
    for sx in (-1.0, 1.0):
        rail = box_bm(thickness, 11.0, h, bevel=0.045, segs=2)
        add_bm(rail, bm, mat_idx, Matrix.Translation((sx * (6.5 + thickness * 0.5), 0.0, zc)))


def add_laptop(bm, xform: Matrix, m_alu: int, m_dark: int, m_scr: int,
               m_blue: int, m_red: int, m_yel: int, m_grn: int, m_white: int):
    """Stylized modern developer laptop with colorful code bars & heart sticker."""
    # Base deck
    deck = box_bm(3.2, 2.2, 0.14, bevel=0.03, segs=1)
    add_bm(deck, bm, m_alu, xform @ Matrix.Translation((0.0, 0.0, 0.07)))

    # Keyboard recess
    kb = box_bm(2.65, 1.05, 0.04, bevel=0.01, segs=1)
    add_bm(kb, bm, m_dark, xform @ Matrix.Translation((0.0, 0.30, 0.14)))

    # Trackpad
    tp = box_bm(0.95, 0.60, 0.02, bevel=0.008, segs=1)
    add_bm(tp, bm, m_dark, xform @ Matrix.Translation((0.0, -0.58, 0.142)))

    # Cute pixel heart sticker on right palm rest (white backing + red heart)
    st_bg = cyl_bm(0.24, 0.24, 0.012, segs=12)
    add_bm(st_bg, bm, m_white, xform @ Matrix.Translation((0.92, -0.56, 0.148)))
    st_h = box_bm(0.22, 0.22, 0.016, bevel=0.02, segs=1)
    add_bm(st_h, bm, m_red, xform @ Matrix.Translation((0.92, -0.56, 0.152)) @ Matrix.Rotation(math.radians(45), 4, "Z"))

    # Lid / Screen standing UP and tilted slightly back (108 deg open)
    lid_xf = xform @ Matrix.Translation((0.0, 1.08, 0.14)) @ Matrix.Rotation(math.radians(74), 4, "X")
    lid = box_bm(3.2, 2.15, 0.10, bevel=0.025, segs=1)
    add_bm(lid, bm, m_alu, lid_xf @ Matrix.Translation((0.0, 1.08, 0.0)))
    screen = box_bm(2.92, 1.88, 0.03, bevel=0.01, segs=1)
    add_bm(screen, bm, m_scr, lid_xf @ Matrix.Translation((0.0, 1.08, 0.048)))

    # Emissive syntax-highlighted code bars on screen
    bar_colors = [m_blue, m_grn, m_yel, m_red, m_blue, m_yel, m_grn]
    for row in range(7):
        y_row = 1.72 - row * 0.21
        indent = 0.0 if row % 3 == 0 else (0.28 if row % 3 == 1 else 0.52)
        w1 = 0.65 + (row % 3) * 0.28
        bar1 = box_bm(w1, 0.085, 0.02, bevel=0.005, segs=1)
        add_bm(bar1, bm, bar_colors[row], lid_xf @ Matrix.Translation((-1.25 + indent + w1 * 0.5, y_row, 0.065)))
        if row % 2 == 0:
            w2 = 0.48
            bar2 = box_bm(w2, 0.085, 0.02, bevel=0.005, segs=1)
            add_bm(bar2, bm, bar_colors[(row + 2) % len(bar_colors)],
                   lid_xf @ Matrix.Translation((-1.25 + indent + w1 + 0.18 + w2 * 0.5, y_row, 0.065)))


def add_coffee_mug(bm, xform: Matrix, m_ceramic: int, m_coffee: int):
    """Chunky ceramic hackathon coffee mug with handle."""
    # Outer cup
    cup = cyl_bm(0.50, 0.54, 1.05, segs=18)
    add_bm(cup, bm, m_ceramic, xform @ Matrix.Translation((0.0, 0.0, 0.525)))
    # Dark coffee surface near top
    coffee = cyl_bm(0.46, 0.46, 0.06, segs=16)
    add_bm(coffee, bm, m_coffee, xform @ Matrix.Translation((0.0, 0.0, 0.99)))
    # Curved C-handle
    pts = []
    for i in range(9):
        a = -math.pi * 0.48 + math.pi * 0.96 * (i / 8.0)
        pts.append((0.52 + math.cos(a) * 0.30, 0.0, 0.54 + math.sin(a) * 0.32))
    handle = tube_bm(pts, radius=0.075, segs=8)
    add_bm(handle, bm, m_ceramic, xform)


def add_succulent_pot(bm, xform: Matrix, m_pot: int, m_soil: int, m_leaf: int, scale: float = 1.0):
    """Matte ceramic pot + dark soil + layered succulent rosette."""
    S = Matrix.Scale(scale, 4)
    pot = cyl_bm(0.55, 0.72, 0.95, segs=16)
    add_bm(pot, bm, m_pot, xform @ S @ Matrix.Translation((0.0, 0.0, 0.475)))
    soil = cyl_bm(0.64, 0.64, 0.08, segs=14)
    add_bm(soil, bm, m_soil, xform @ S @ Matrix.Translation((0.0, 0.0, 0.92)))
    # Outer ring of plump leaves (8)
    for i in range(8):
        ang = i * (2.0 * math.pi / 8.0)
        leaf = sphere_bm(0.30, u_seg=8, v_seg=6, scale=(0.55, 1.25, 0.36))
        rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(math.radians(-26), 4, "X")
        add_bm(leaf, bm, m_leaf, xform @ S @ Matrix.Translation((0.0, 0.0, 1.05)) @ rot @ Matrix.Translation((0.0, 0.36, 0.0)))
    # Inner ring of leaves (5)
    for i in range(5):
        ang = i * (2.0 * math.pi / 5.0) + 0.35
        leaf = sphere_bm(0.22, u_seg=8, v_seg=6, scale=(0.55, 1.15, 0.38))
        rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(math.radians(-52), 4, "X")
        add_bm(leaf, bm, m_leaf, xform @ S @ Matrix.Translation((0.0, 0.0, 1.16)) @ rot @ Matrix.Translation((0.0, 0.22, 0.0)))


def add_coiled_cable(bm, xform: Matrix, m_cable: int, m_plug: int, radius: float = 0.58):
    """Coiled USB-C cable with 2 plug tips."""
    pts = []
    for i in range(28):
        t = i / 27.0
        ang = t * 2.15 * 2.0 * math.pi
        r = radius * (0.85 + 0.22 * t)
        pts.append((math.cos(ang) * r, math.sin(ang) * r, 0.045))
    coil = tube_bm(pts, radius=0.042, segs=6)
    add_bm(coil, bm, m_cable, xform)
    # USB-C plug at end
    p_end = Vector(pts[-1])
    plug = box_bm(0.24, 0.12, 0.09, bevel=0.015, segs=1)
    add_bm(plug, bm, m_plug, xform @ Matrix.Translation(p_end + Vector((0.12, 0.0, 0.0))))


def add_sticky_note(bm, xform: Matrix, mat_idx: int, size: float = 1.15):
    """Flat square sticky note with slight curled corner."""
    note = box_bm(size, size, 0.025, bevel=0.006, segs=1)
    for v in note.verts:
        if v.co.x > 0.2 and v.co.y < -0.2:
            v.co.z += 0.045 * ((v.co.x - 0.2) / (size * 0.5))
    add_bm(note, bm, mat_idx, xform @ Matrix.Translation((0.0, 0.0, 0.015)))


def add_sticker(bm, xform: Matrix, m_white: int, m_color: int, shape: str = "badge"):
    """Die-cut laptop/desk sticker (no logos)."""
    if shape == "heart":
        bg = cyl_bm(0.42, 0.42, 0.015, segs=14)
        add_bm(bg, bm, m_white, xform @ Matrix.Translation((0.0, 0.0, 0.008)))
        fg = box_bm(0.38, 0.38, 0.022, bevel=0.04, segs=1)
        add_bm(fg, bm, m_color, xform @ Matrix.Translation((0.0, 0.0, 0.014)) @ Matrix.Rotation(math.radians(45), 4, "Z"))
    else:
        bg = box_bm(0.82, 0.58, 0.015, bevel=0.08, segs=1)
        add_bm(bg, bm, m_white, xform @ Matrix.Translation((0.0, 0.0, 0.008)))
        fg = box_bm(0.64, 0.40, 0.022, bevel=0.05, segs=1)
        add_bm(fg, bm, m_color, xform @ Matrix.Translation((0.0, 0.0, 0.014)))


def build_hackathon_decor(out_path: str):
    clear_scene()
    mats = [
        make_material("OakDesk", "#C49764", roughness=0.86),        # 0
        make_material("OakTrim", "#A87E4E", roughness=0.88),        # 1
        make_material("BoardFrame", "#485368", roughness=0.68),     # 2
        make_material("Alu", "#CFD5DF", metallic=0.65, roughness=0.35),  # 3
        make_material("DarkPlastic", "#282C34", roughness=0.55),    # 4
        make_material("ScreenDark", "#181C24", roughness=0.22),     # 5
        make_material("Ceramic", "#F5F2EB", roughness=0.45),        # 6
        make_material("Coffee", "#3B2416", roughness=0.25),         # 7
        make_material("Soil", "#4A3728", roughness=0.92),           # 8
        make_material("Succulent", "#5C9A52", roughness=0.68),      # 9
        make_material("CableLight", "#D5D9E0", roughness=0.55),     # 10
        make_material("NoteYellow", "#FFF2A6", roughness=0.82),     # 11
        make_material("NotePink", "#FFD1DC", roughness=0.82),       # 12
        make_material("NoteMint", "#C8F5D4", roughness=0.82),       # 13
        make_material("NoteBlue", "#C8E4FF", roughness=0.82),       # 14
        make_material("CodeBlue", "#4285F4", emission_hex="#4285F4", emission_strength=1.2),  # 15
        make_material("CodeRed", "#EA4335", emission_hex="#EA4335", emission_strength=1.1),   # 16
        make_material("CodeYellow", "#F9AB00", emission_hex="#F9AB00", emission_strength=1.2),# 17
        make_material("CodeGreen", "#34A853", emission_hex="#34A853", emission_strength=1.2), # 18
        make_material("StickerWhite", "#FFFFFF", roughness=0.50),   # 19
        make_material("RoomWall", "#E8DFD3", roughness=0.92),       # 20
        make_material("RoomFloor", "#CFC3B2", roughness=0.92),      # 21
        make_material("WindowGlow", "#F2F7FC", roughness=0.35, emission_hex="#EBF4FF", emission_strength=0.65),  # 22
        make_material("WindowFrame", "#D6CBBF", roughness=0.82),    # 23
    ]

    bm = bmesh.new()

    # Large warm oak wooden desk slab (top surface at z = -0.15, extends well around arena)
    desk_top_z = -0.15
    desk = box_bm(27.0, 18.5, 0.55, bevel=0.08, segs=2)
    add_bm(desk, bm, 0, Matrix.Translation((0.0, 0.2, desk_top_z - 0.275)))
    # Subtle wood desk front apron
    apron = box_bm(26.2, 17.7, 0.45)
    add_bm(apron, bm, 1, Matrix.Translation((0.0, 0.2, desk_top_z - 0.75)))

    # Rounded outer bezel tray around 13x11 floor
    add_board_frame(bm, mat_idx=2, z_top=0.05, z_bot=desk_top_z, thickness=0.45)

    # All props rest on desk_top_z (-0.15) and stay strictly outside x in [-6.5, 6.5], y in [-5.5, 5.5]
    # 1. Laptop (top-left, Blender x=-9.2, y=+3.5 -> Godot x=-9.2, z=-3.5)
    laptop_xf = Matrix.Translation((-9.4, 3.4, desk_top_z)) @ Matrix.Rotation(math.radians(-28), 4, "Z")
    add_laptop(bm, laptop_xf, 3, 4, 5, 15, 16, 17, 18, 19)

    # 2. Coffee mug (top-left-back, x=-5.6, y=+7.2 -> Godot z=-7.2)
    mug_xf = Matrix.Translation((-5.4, 7.1, desk_top_z)) @ Matrix.Rotation(math.radians(-35), 4, "Z")
    add_coffee_mug(bm, mug_xf, 6, 7)

    # 3. Coiled USB-C cables (top-back, left side, bottom-right)
    add_coiled_cable(bm, Matrix.Translation((-2.2, 7.3, desk_top_z)), 10, 3, radius=0.55)
    add_coiled_cable(bm, Matrix.Translation((-9.1, -1.6, desk_top_z)) @ Matrix.Rotation(math.radians(40), 4, "Z"), 10, 3, radius=0.58)
    add_coiled_cable(bm, Matrix.Translation((5.2, -7.1, desk_top_z)) @ Matrix.Rotation(math.radians(150), 4, "Z"), 4, 3, radius=0.55)

    # 4. Sticky notes (top-back & right side)
    add_sticky_note(bm, Matrix.Translation((0.8, 7.1, desk_top_z)) @ Matrix.Rotation(math.radians(14), 4, "Z"), 12, 1.25)
    add_sticky_note(bm, Matrix.Translation((2.4, 6.9, desk_top_z)) @ Matrix.Rotation(math.radians(-18), 4, "Z"), 13, 1.20)
    add_sticky_note(bm, Matrix.Translation((8.8, 0.2, desk_top_z)) @ Matrix.Rotation(math.radians(-12), 4, "Z"), 11, 1.30)
    add_sticky_note(bm, Matrix.Translation((8.6, -1.7, desk_top_z)) @ Matrix.Rotation(math.radians(10), 4, "Z"), 14, 1.25)

    # 5. Stickers (left desk area)
    add_sticker(bm, Matrix.Translation((-8.8, 0.8, desk_top_z)) @ Matrix.Rotation(math.radians(12), 4, "Z"), 19, 15, "badge")
    add_sticker(bm, Matrix.Translation((-8.4, -0.3, desk_top_z)) @ Matrix.Rotation(math.radians(-18), 4, "Z"), 19, 16, "heart")
    add_sticker(bm, Matrix.Translation((-8.6, -3.4, desk_top_z)) @ Matrix.Rotation(math.radians(22), 4, "Z"), 19, 18, "badge")
    add_sticker(bm, Matrix.Translation((-7.8, -4.5, desk_top_z)) @ Matrix.Rotation(math.radians(-8), 4, "Z"), 19, 16, "heart")

    # 6. Potted succulents (top-right & bottom-right)
    add_succulent_pot(bm, Matrix.Translation((9.1, 3.6, desk_top_z)), 6, 8, 9, scale=1.15)
    add_succulent_pot(bm, Matrix.Translation((8.9, -4.4, desk_top_z)) @ Matrix.Rotation(math.radians(42), 4, "Z"), 6, 8, 9, scale=1.0)

    # 7. Soft low-detail hackathon room background (far behind desk edge, non-distracting)
    # Warm studio floor below desk so desk edge reads cleanly over a cozy room
    room_floor = box_bm(60.0, 44.0, 0.2)
    add_bm(room_floor, bm, 21, Matrix.Translation((0.0, 4.0, desk_top_z - 3.6)))
    # Distant warm-cream back wall (Blender +Y = Godot -Z)
    back_wall = box_bm(56.0, 0.4, 18.0)
    add_bm(back_wall, bm, 20, Matrix.Translation((0.0, 15.8, 3.2)))
    # Subtle soft sunlit window recess on left-center of back wall
    win_frame = box_bm(11.5, 0.25, 6.2)
    add_bm(win_frame, bm, 23, Matrix.Translation((-5.5, 15.5, 4.2)))
    win_pane = box_bm(10.6, 0.15, 5.4)
    add_bm(win_pane, bm, 22, Matrix.Translation((-5.5, 15.38, 4.2)))
    # Minimal window mullion crossbars
    mull_v = box_bm(0.24, 0.22, 5.4)
    add_bm(mull_v, bm, 23, Matrix.Translation((-5.5, 15.30, 4.2)))
    mull_h = box_bm(10.6, 0.22, 0.24)
    add_bm(mull_h, bm, 23, Matrix.Translation((-5.5, 15.30, 4.2)))
    # Subtle distant wooden wall shelf on right side
    shelf = box_bm(7.0, 0.8, 0.22)
    add_bm(shelf, bm, 1, Matrix.Translation((8.2, 15.1, 2.2)))

    link_mesh("HackathonDecor", bm, mats, smooth=False)
    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")
    return tris


# ============================================================================
# ARENA 2: KAMPUS LAB DECOR (Night, neon accents, blinking background monitors)
# ============================================================================

def add_monitor_body(bm, xform: Matrix, width: float, height: float, m_body: int, m_stand: int):
    """Monitor casing + stand (screen face is built as a separate mesh for blinking animation)."""
    # Stand base
    base = box_bm(width * 0.42, 0.55, 0.08, bevel=0.015, segs=1)
    add_bm(base, bm, m_stand, xform @ Matrix.Translation((0.0, 0.0, 0.04)))
    # Neck pillar
    neck = box_bm(0.24, 0.16, 0.65, bevel=0.02, segs=1)
    add_bm(neck, bm, m_stand, xform @ Matrix.Translation((0.0, 0.10, 0.40)))
    # Bezel housing
    housing = box_bm(width, 0.18, height, bevel=0.035, segs=1)
    add_bm(housing, bm, m_body, xform @ Matrix.Translation((0.0, 0.0, 0.65 + height * 0.5)))


def build_monitor_screen_obj(name: str, xform: Matrix, width: float, height: float,
                             m_scr_bg, m_wave_a, m_wave_b):
    """Separate MeshInstance3D for each monitor screen so lab_screens.gd can animate them!"""
    bm = bmesh.new()
    # Dark glowing screen pane
    pane = box_bm(width - 0.18, 0.03, height - 0.18)
    add_bm(pane, bm, 0, xform @ Matrix.Translation((0.0, -0.092, 0.65 + height * 0.5)))

    # Stylized glowing waveform / data bars on screen front (-Y local)
    pts_a = []
    pts_b = []
    n = 14
    w_span = width - 0.46
    z_mid = 0.65 + height * 0.5
    for i in range(n):
        t = -0.5 + i / (n - 1)
        px = t * w_span
        za = z_mid + math.sin(t * 2.4 * math.pi) * (height * 0.22)
        zb = z_mid + math.cos(t * 1.8 * math.pi + 0.6) * (height * 0.18)
        pts_a.append((px, -0.112, za))
        pts_b.append((px, -0.112, zb))
    wave_a = tube_bm(pts_a, radius=0.032, segs=5)
    wave_b = tube_bm(pts_b, radius=0.028, segs=5)
    add_bm(wave_a, bm, 1, xform)
    add_bm(wave_b, bm, 2, xform)

    return link_mesh(name, bm, [m_scr_bg, m_wave_a, m_wave_b], smooth=False)


def add_server_tower(bm, xform: Matrix, m_body: int, m_vent: int):
    """Dark lab PC / mini-server tower."""
    tower = box_bm(1.05, 1.55, 2.05, bevel=0.04, segs=1)
    add_bm(tower, bm, m_body, xform @ Matrix.Translation((0.0, 0.0, 1.025)))
    # Front vent slats
    for k in range(4):
        slat = box_bm(0.75, 0.05, 0.12)
        add_bm(slat, bm, m_vent, xform @ Matrix.Translation((0.0, -0.78, 0.45 + k * 0.24)))


def add_server_leds(bm, xform: Matrix, m_g: int, m_b: int, m_r: int):
    """Column of emissive status LEDs on front of server tower."""
    cols = [m_g, m_g, m_b, m_g, m_r, m_b]
    for k, c in enumerate(cols):
        led = box_bm(0.08, 0.04, 0.06)
        add_bm(led, bm, c, xform @ Matrix.Translation((0.32, -0.79, 0.48 + k * 0.22)))


def add_rgb_keyboard_and_mouse(bm, xform: Matrix, m_body: int, m_key: int,
                               m_cyan: int, m_pink: int, m_yel: int, m_grn: int):
    """Mechanical RGB keyboard + glowing mouse + neon braided cables."""
    # Keyboard chassis
    kb = box_bm(2.85, 1.15, 0.16, bevel=0.03, segs=1)
    add_bm(kb, bm, m_body, xform @ Matrix.Translation((0.0, 0.0, 0.08)))
    # Glowing RGB underglow strip along keyboard perimeter
    rgb_strip = box_bm(2.88, 1.18, 0.04)
    add_bm(rgb_strip, bm, m_cyan, xform @ Matrix.Translation((0.0, 0.0, 0.03)))
    # Rows of keycap strips with RGB glow accents
    row_cols = [m_cyan, m_pink, m_yel, m_grn]
    for r in range(4):
        ky = 0.34 - r * 0.22
        row_glow = box_bm(2.55, 0.15, 0.05)
        add_bm(row_glow, bm, row_cols[r], xform @ Matrix.Translation((0.0, ky, 0.17)))
        # Individual dark keycap tops (6 segments per row for clean low-poly look)
        for c in range(7):
            kx = -1.08 + c * 0.36
            cap = box_bm(0.28, 0.13, 0.05, bevel=0.01, segs=1)
            add_bm(cap, bm, m_key, xform @ Matrix.Translation((kx, ky, 0.205)))

    # Gaming mouse next to keyboard
    mx = Matrix.Translation((1.85, 0.45, 0.0))
    mouse = sphere_bm(0.36, u_seg=10, v_seg=6, scale=(0.75, 1.18, 0.48))
    add_bm(mouse, bm, m_body, xform @ mx @ Matrix.Translation((0.0, 0.0, 0.14)))
    m_rim = box_bm(0.46, 0.72, 0.035)
    add_bm(m_rim, bm, m_grn, xform @ mx @ Matrix.Translation((0.0, 0.0, 0.03)))

    # Glowing neon cables looping behind keyboard
    pts = [
        (0.0, 0.58, 0.06), (0.2, 1.15, 0.06), (0.9, 1.45, 0.06),
        (1.6, 1.35, 0.06), (1.85, 0.90, 0.06)
    ]
    cable = tube_bm(pts, radius=0.035, segs=6)
    add_bm(cable, bm, m_pink, xform)


def build_lab_decor(out_path: str):
    clear_scene()
    m_desk = make_material("LabDesk", "#181D2B", roughness=0.80)
    m_trim = make_material("LabTrim", "#111520", roughness=0.85)
    m_frame = make_material("LabFrame", "#1F2536", metallic=0.25, roughness=0.50)
    m_neon_cyan = make_material("NeonCyan", "#18C8E8", emission_hex="#26DFFF", emission_strength=1.15)
    m_neon_pink = make_material("NeonPink", "#E83890", emission_hex="#FF4DA6", emission_strength=1.10)
    m_neon_yel = make_material("NeonYellow", "#E8B828", emission_hex="#FFD14D", emission_strength=1.10)
    m_neon_grn = make_material("NeonGreen", "#20C860", emission_hex="#34E87A", emission_strength=1.10)
    m_neon_blue = make_material("NeonBlue", "#2E6EE0", emission_hex="#4285F4", emission_strength=1.15)
    m_neon_red = make_material("NeonRed", "#D93528", emission_hex="#EA4335", emission_strength=1.15)
    m_chassis = make_material("ChassisDark", "#252B3B", metallic=0.20, roughness=0.55)
    m_vent = make_material("VentDark", "#121622", roughness=0.85)
    m_key = make_material("KeyDark", "#1A1E2B", roughness=0.50)

    # Separate screen background materials so each monitor can pulse independently
    m_scr_a = make_material("ScreenBgA", "#132138", roughness=0.20, emission_hex="#1E4B8A", emission_strength=0.9)
    m_scr_b = make_material("ScreenBgB", "#1A1838", roughness=0.20, emission_hex="#3B2580", emission_strength=0.9)
    m_scr_c = make_material("ScreenBgC", "#10292B", roughness=0.20, emission_hex="#16686E", emission_strength=0.9)

    mats = [
        m_desk, m_trim, m_frame, m_neon_cyan, m_neon_pink,
        m_neon_yel, m_neon_grn, m_chassis, m_vent, m_key
    ]

    bm = bmesh.new()
    desk_top_z = -0.15

    # Dark lab bench surface
    desk = box_bm(28.0, 19.0, 0.55, bevel=0.06, segs=1)
    add_bm(desk, bm, 0, Matrix.Translation((0.0, 0.2, desk_top_z - 0.275)))
    apron = box_bm(27.2, 18.2, 0.50)
    add_bm(apron, bm, 1, Matrix.Translation((0.0, 0.2, desk_top_z - 0.75)))

    # Outer dark metallic frame around 13x11 arena
    add_board_frame(bm, mat_idx=2, z_top=0.06, z_bot=desk_top_z, thickness=0.45)

    # Glowing neon cyan perimeter light strip around the outer frame (strictly outside [-6.5,6.5]x[-5.5,5.5])
    for sy in (-1.0, 1.0):
        strip = box_bm(13.95, 0.07, 0.06)
        add_bm(strip, bm, 3, Matrix.Translation((0.0, sy * 5.96, 0.02)))
    for sx in (-1.0, 1.0):
        strip = box_bm(0.07, 11.95, 0.06)
        add_bm(strip, bm, 3, Matrix.Translation((sx * 6.96, 0.0, 0.02)))

    # Left bank of 3 angled monitors (all strictly at x <= -8.0, angled toward camera)
    mon_a_xf = Matrix.Translation((-9.2, 3.3, desk_top_z)) @ Matrix.Rotation(math.radians(-30), 4, "Z")
    mon_b_xf = Matrix.Translation((-9.4, -0.2, desk_top_z)) @ Matrix.Rotation(math.radians(-36), 4, "Z")
    mon_c_xf = Matrix.Translation((-8.8, -3.5, desk_top_z)) @ Matrix.Rotation(math.radians(-28), 4, "Z")

    add_monitor_body(bm, mon_a_xf, 2.8, 1.75, 7, 8)
    add_monitor_body(bm, mon_b_xf, 2.4, 1.55, 7, 8)
    add_monitor_body(bm, mon_c_xf, 1.9, 1.25, 7, 8)

    # Neon cables snaking from left monitors toward back
    c_pts = [(-8.6, 2.6, desk_top_z + 0.04), (-7.8, 1.5, desk_top_z + 0.04), (-8.4, 0.4, desk_top_z + 0.04)]
    add_bm(tube_bm(c_pts, 0.038, 6), bm, 3)
    c_pts2 = [(-8.5, 2.2, desk_top_z + 0.04), (-7.6, 1.0, desk_top_z + 0.04), (-8.2, -0.1, desk_top_z + 0.04)]
    add_bm(tube_bm(c_pts2, 0.034, 6), bm, 4)

    # Background server/PC towers (top-left, top-right, right side)
    towers = [
        Matrix.Translation((-7.4, 7.2, desk_top_z)) @ Matrix.Rotation(math.radians(-14), 4, "Z"),
        Matrix.Translation((-5.8, 7.5, desk_top_z)) @ Matrix.Rotation(math.radians(-10), 4, "Z"),
        Matrix.Translation((6.6, 7.3, desk_top_z)) @ Matrix.Rotation(math.radians(15), 4, "Z"),
        Matrix.Translation((9.4, 2.5, desk_top_z)) @ Matrix.Rotation(math.radians(55), 4, "Z"),
        Matrix.Translation((9.8, 0.8, desk_top_z)) @ Matrix.Rotation(math.radians(65), 4, "Z"),
    ]
    for t_xf in towers:
        add_server_tower(bm, t_xf, 7, 8)

    # Right side RGB mechanical keyboard + mouse (x >= 7.8, y <= -1.8)
    kb_xf = Matrix.Translation((8.6, -3.4, desk_top_z)) @ Matrix.Rotation(math.radians(38), 4, "Z")
    add_rgb_keyboard_and_mouse(bm, kb_xf, 7, 9, 3, 4, 5, 6)

    link_mesh("LabDecorStatic", bm, mats, smooth=False)

    # Separate animated screen meshes (ScreenA, ScreenB, ScreenC) + ServerLEDs
    build_monitor_screen_obj("ScreenA", mon_a_xf, 2.8, 1.75, m_scr_a, m_neon_cyan, m_neon_pink)
    build_monitor_screen_obj("ScreenB", mon_b_xf, 2.4, 1.55, m_scr_b, m_neon_grn, m_neon_yel)
    build_monitor_screen_obj("ScreenC", mon_c_xf, 1.9, 1.25, m_scr_c, m_neon_pink, m_neon_cyan)

    bm_leds = bmesh.new()
    for t_xf in towers:
        add_server_leds(bm_leds, t_xf, 0, 1, 2)
    link_mesh("ServerLEDs", bm_leds, [m_neon_grn, m_neon_blue, m_neon_red], smooth=False)

    tris = count_tris()
    export_glb(out_path)
    print(f"[OK] {os.path.basename(out_path)} | tris={tris}")
    return tris


if __name__ == "__main__":
    t_hf = build_floor(os.path.join(HACK_DIR, "floor_hackathon.glb"), "#EBE7DF", "#C6CED8", "#AEB6C2", 0.84)
    t_hd = build_hackathon_decor(os.path.join(HACK_DIR, "decor_hackathon.glb"))
    print(f"TOTAL arn_hackathon tris = {t_hf + t_hd}")

    t_lf = build_floor(os.path.join(LAB_DIR, "floor_lab.glb"), "#353D52", "#444E68", "#202534", 0.76)
    t_ld = build_lab_decor(os.path.join(LAB_DIR, "decor_lab.glb"))
    print(f"TOTAL arn_lab tris = {t_lf + t_ld}")
