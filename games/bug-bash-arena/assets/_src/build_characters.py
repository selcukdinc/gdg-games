"""
Build the 4 Merge Conflict (v2.0 High-Detail GDG Theme) character GLBs in Blender:
  - chr_blue.glb   (Flutter Dash — adorable layered blue bird mascot)
  - chr_green.glb  (Android Bugdroid — sleek vinyl-toy green robot)
  - chr_red.glb    (Firebase Flame Robot — armored chibi bot with sculpted multi-layer flame crown)
  - chr_yellow.glb (Google Meet Camera Robot — cheerful golden bot with gimbal-mounted 4-color Meet camera)

Concept references: games/bug-bash-arena/assets/concepts/v2/chr_*_v2.jpg

Run headless:
  blender -b -P games/bug-bash-arena/assets/_src/build_characters.py

Contract: docs/ASSET_SPEC.md & PLAN_v2_0_POLISH_AND_MODES.md
  - Pivot: bottom center (0, 0, 0)
  - Height: ~0.95 - 1.24 m, base diameter <= 0.80 m
  - Facing: +Z in glTF/Godot (-Y in Blender)
  - Triangle budget: ~4,000 - 7,500 tris per character (WebGL2 60 FPS safe)
  - Nodes: Head, Body, ArmL, ArmR, LegL, LegR, BombHand
  - AnimationPlayer clips: idle, walk, place, eliminated, win
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "models"))
os.makedirs(MODELS_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Color & Material Helpers
# ---------------------------------------------------------------------------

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


def make_material(
    name: str,
    hex_color: str,
    metallic: float = 0.0,
    roughness: float = 0.62,
    emission_hex: str = None,
    emission_strength: float = 0.0,
    coat: float = 0.0,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_color)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.15
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_rgba(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(mesh):
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


# ---------------------------------------------------------------------------
# BMesh Primitives & Sculpting Helpers
# ---------------------------------------------------------------------------

def add_bm_to_target(bm_src: bmesh.types.BMesh, bm_dst: bmesh.types.BMesh, mat_idx: int,
                     transform: Matrix = None):
    if transform is not None:
        bmesh.ops.transform(bm_src, matrix=transform, verts=bm_src.verts)
    tmp = bpy.data.meshes.new("_tmp_merge")
    bm_src.to_mesh(tmp)
    bm_src.free()
    prev_face_count = len(bm_dst.faces)
    bm_dst.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    bm_dst.faces.ensure_lookup_table()
    for f in bm_dst.faces[prev_face_count:]:
        f.material_index = mat_idx


def create_rounded_box_bm(sx: float, sy: float, sz: float, bevel_width: float, segments: int = 3) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    bmesh.ops.bevel(
        bm, geom=list(bm.edges), offset=bevel_width, offset_type="OFFSET",
        segments=segments, profile=0.55, affect="EDGES", clamp_overlap=True,
    )
    return bm


def create_uv_sphere_bm(radius: float, u_seg: int = 20, v_seg: int = 12, scale=(1.0, 1.0, 1.0)) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=radius)
    if scale != (1.0, 1.0, 1.0):
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    return bm


def create_cylinder_bm(r1: float, r2: float, depth: float, segs: int = 18) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2, depth=depth,
    )
    return bm


def create_capsule_bm(radius: float, height: float, segs: int = 16, rings: int = 6) -> bmesh.types.BMesh:
    """Vertical capsule centered at origin, total height = height + 2*radius."""
    bm = bmesh.new()
    half_h = height * 0.5
    ring_verts = []

    # Bottom hemisphere
    for r in range(1, rings):
        phi = -math.pi * 0.5 + (math.pi * 0.5) * (r / rings)
        z = -half_h + math.sin(phi) * radius
        rad = math.cos(phi) * radius
        ring_verts.append([
            bm.verts.new((math.cos(2 * math.pi * s / segs) * rad, math.sin(2 * math.pi * s / segs) * rad, z))
            for s in range(segs)
        ])
    # Cylinder rings
    for z in (-half_h, half_h):
        ring_verts.append([
            bm.verts.new((math.cos(2 * math.pi * s / segs) * radius, math.sin(2 * math.pi * s / segs) * radius, z))
            for s in range(segs)
        ])
    # Top hemisphere
    for r in range(1, rings):
        phi = (math.pi * 0.5) * (r / rings)
        z = half_h + math.sin(phi) * radius
        rad = math.cos(phi) * radius
        ring_verts.append([
            bm.verts.new((math.cos(2 * math.pi * s / segs) * rad, math.sin(2 * math.pi * s / segs) * rad, z))
            for s in range(segs)
        ])

    bot_pole = bm.verts.new((0.0, 0.0, -half_h - radius))
    top_pole = bm.verts.new((0.0, 0.0, half_h + radius))

    for s in range(segs):
        bm.faces.new((bot_pole, ring_verts[0][(s + 1) % segs], ring_verts[0][s]))
    for ri in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    last = ring_verts[-1]
    for s in range(segs):
        bm.faces.new((last[s], last[(s + 1) % segs], top_pole))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_dome_bm(radius: float, segs: int = 28, rings: int = 12, squash_z: float = 1.0) -> bmesh.types.BMesh:
    """Smooth hemisphere dome with base at z = 0, apex at z = radius * squash_z."""
    bm = bmesh.new()
    ring_verts = []
    for r in range(rings):
        phi = (math.pi * 0.5) * (r / rings)
        z = math.sin(phi) * radius * squash_z
        rad = math.cos(phi) * radius
        ring_verts.append([
            bm.verts.new((math.cos(2 * math.pi * s / segs) * rad, math.sin(2 * math.pi * s / segs) * rad, z))
            for s in range(segs)
        ])
    top_pole = bm.verts.new((0.0, 0.0, radius * squash_z))
    bot_center = bm.verts.new((0.0, 0.0, 0.0))

    for ri in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    last = ring_verts[-1]
    for s in range(segs):
        bm.faces.new((last[s], last[(s + 1) % segs], top_pole))
    first = ring_verts[0]
    for s in range(segs):
        bm.faces.new((bot_center, first[(s + 1) % segs], first[s]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_torus_bm(major_r: float, minor_r: float, major_seg: int = 24, minor_seg: int = 10) -> bmesh.types.BMesh:
    bm = bmesh.new()
    rings = []
    for i in range(major_seg):
        theta = 2.0 * math.pi * i / major_seg
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_seg):
            phi = 2.0 * math.pi * j / minor_seg
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            ring.append(bm.verts.new((r * ct, r * st, minor_r * sp)))
        rings.append(ring)
    for i in range(major_seg):
        r0, r1 = rings[i], rings[(i + 1) % major_seg]
        for j in range(minor_seg):
            jn = (j + 1) % minor_seg
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_flame_lobe_bm(
    height: float,
    radius_x: float,
    radius_y: float,
    curve_x: float = 0.0,
    curve_y: float = 0.04,
    segs: int = 14,
    rings: int = 10,
) -> bmesh.types.BMesh:
    """Sculpted teardrop/flame tongue starting at z=0 and tapering to a graceful curved point."""
    bm = bmesh.new()
    ring_verts = []
    for r in range(1, rings):
        t = r / rings
        # Plump belly around t=0.28, graceful S-taper toward tip
        profile = math.sin(math.pi * (t ** 0.72)) * ((1.0 - t) ** 0.28)
        z = t * height
        cx = curve_x * (t ** 1.7)
        cy = curve_y * (t ** 1.6)
        rx = radius_x * profile
        ry = radius_y * profile
        ring_verts.append([
            bm.verts.new((cx + math.cos(2 * math.pi * s / segs) * rx,
                          cy + math.sin(2 * math.pi * s / segs) * ry, z))
            for s in range(segs)
        ])
    bot = bm.verts.new((0.0, 0.0, 0.0))
    tip = bm.verts.new((curve_x, curve_y, height))
    for s in range(segs):
        bm.faces.new((bot, ring_verts[0][(s + 1) % segs], ring_verts[0][s]))
    for ri in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    last = ring_verts[-1]
    for s in range(segs):
        bm.faces.new((last[s], last[(s + 1) % segs], tip))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_feather_bm(length: float, width: float, thickness: float, curve: float = 0.03) -> bmesh.types.BMesh:
    """Sculpted rounded feather blade extending along +Z with gentle curl."""
    return create_flame_lobe_bm(length, width, thickness, curve_x=0.0, curve_y=curve, segs=12, rings=8)


def create_beveled_cylinder_bm(r_bot: float, r_top: float, height: float, bevel: float, segs: int = 28) -> bmesh.types.BMesh:
    bm = create_cylinder_bm(r_bot, r_top, height, segs=segs)
    bmesh.ops.bevel(
        bm, geom=[e for e in bm.edges if len(e.link_faces) == 2 and abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4],
        offset=bevel, offset_type="OFFSET", segments=4, profile=0.55, affect="EDGES", clamp_overlap=True,
    )
    return bm


def finish_mesh_object(name: str, bm: bmesh.types.BMesh, materials: list, location=(0, 0, 0)):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    set_smooth(mesh)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    bpy.context.collection.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# 1. DASH — Flutter Blue Bird Mascot (chr_blue.glb)
# ---------------------------------------------------------------------------

def build_dash_character():
    m_sky = make_material("Dash_Sky", "#42A5F5", roughness=0.58, coat=0.12)
    m_cobalt = make_material("Dash_Cobalt", "#1A56C4", roughness=0.56, coat=0.12)
    m_belly = make_material("Dash_Belly", "#E3F2FD", roughness=0.66)
    m_ruff = make_material("Dash_Ruff", "#81D4FA", roughness=0.60)
    m_beak = make_material("Dash_Beak", "#FFB300", roughness=0.42, coat=0.20)
    m_mouth = make_material("Dash_Mouth", "#D84315", roughness=0.55)
    m_white = make_material("Dash_White", "#FFFFFF", roughness=0.25, coat=0.30)
    m_eye = make_material("Dash_EyeDark", "#121A26", metallic=0.05, roughness=0.10, coat=0.60)
    m_catch = make_material("Dash_Catchlight", "#FFFFFF", roughness=0.1, emission_hex="#FFFFFF", emission_strength=1.1)

    mats = [m_sky, m_cobalt, m_belly, m_ruff, m_beak, m_mouth, m_white, m_eye, m_catch]

    # --- Body (pivot at 0, 0, 0.36) ---
    bm_b = bmesh.new()
    # Plump round bird torso
    torso = create_uv_sphere_bm(0.245, u_seg=26, v_seg=18, scale=(1.04, 1.00, 1.12))
    add_bm_to_target(torso, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.02)))
    # Pale ice-blue belly patch
    belly = create_uv_sphere_bm(0.205, u_seg=22, v_seg=16, scale=(0.90, 0.56, 0.94))
    add_bm_to_target(belly, bm_b, 2, Matrix.Translation((0.0, -0.145, -0.01)))
    # Ruffled chest collar feathers (5 overlapping soft tufts)
    for idx, (ang, sc, dz) in enumerate([
        (-0.55, 0.78, 0.02), (-0.28, 0.92, 0.00), (0.0, 1.05, -0.015), (0.28, 0.92, 0.00), (0.55, 0.78, 0.02)
    ]):
        x = math.sin(ang) * 0.17
        y = -math.cos(ang) * 0.195
        tuft = create_feather_bm(0.11 * sc, 0.048 * sc, 0.032 * sc, curve=-0.015)
        rot = Euler((math.radians(172), 0.0, -ang)).to_matrix().to_4x4()
        add_bm_to_target(tuft, bm_b, 3, Matrix.Translation((x, y, 0.22 + dz)) @ rot)
    # Back cobalt shoulder mantle
    for ang in (-0.75, -0.35, 0.0, 0.35, 0.75):
        x = math.sin(ang) * 0.175
        y = math.cos(ang) * 0.175
        tuft = create_feather_bm(0.11, 0.055, 0.030, curve=0.02)
        rot = Euler((math.radians(150), 0.0, ang)).to_matrix().to_4x4()
        add_bm_to_target(tuft, bm_b, 1, Matrix.Translation((x, y, 0.23)) @ rot)
    # Cute fanned cobalt tail (3 sculpted feathers)
    for yaw, pitch, length in [(-24, -46, 0.19), (0, -52, 0.23), (24, -46, 0.19)]:
        tail = create_feather_bm(length, 0.058, 0.028, curve=0.025)
        rot = Euler((math.radians(pitch), 0.0, math.radians(yaw))).to_matrix().to_4x4()
        add_bm_to_target(tail, bm_b, 1, Matrix.Translation((0.0, 0.20, -0.04)) @ rot)
    # Thigh cuffs
    for side in (-1.0, +1.0):
        cuff = create_uv_sphere_bm(0.075, u_seg=14, v_seg=10, scale=(1.0, 1.0, 0.78))
        add_bm_to_target(cuff, bm_b, 0, Matrix.Translation((side * 0.105, -0.01, -0.20)))
    body = finish_mesh_object("Body", bm_b, mats, location=(0.0, 0.0, 0.36))

    # --- Head (pivot at 0, 0, 0.59) ---
    bm_h = bmesh.new()
    # Cute round head with soft cheeks
    cranium = create_uv_sphere_bm(0.245, u_seg=28, v_seg=20, scale=(1.06, 0.98, 0.96))
    add_bm_to_target(cranium, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.16)))
    for side in (-1.0, +1.0):
        cheek = create_uv_sphere_bm(0.105, u_seg=16, v_seg=12, scale=(1.12, 0.92, 0.80))
        add_bm_to_target(cheek, bm_h, 0, Matrix.Translation((side * 0.155, -0.08, 0.085)))
        # Side cheek feather tufts
        ct = create_feather_bm(0.085, 0.036, 0.024, curve=0.015)
        rot = Euler((math.radians(15), side * math.radians(-78), side * math.radians(-20))).to_matrix().to_4x4()
        add_bm_to_target(ct, bm_h, 0, Matrix.Translation((side * 0.22, -0.01, 0.075)) @ rot)

    # Prominent 3-tuft Dash head crest
    crest_specs = [
        (0.00, -0.02, 0.37, 0.21, 0.056, 0.042, math.radians(-16), math.radians(-10)),
        (-0.045, 0.01, 0.35, 0.15, 0.045, 0.034, math.radians(-8), math.radians(18)),
        (0.055, 0.02, 0.34, 0.14, 0.042, 0.032, math.radians(-24), math.radians(-28)),
    ]
    for cx, cy, cz, h, rx, ry, px, py in crest_specs:
        tuft = create_feather_bm(h, rx, ry, curve=0.04)
        rot = Euler((px, py, 0.0)).to_matrix().to_4x4()
        add_bm_to_target(tuft, bm_h, 0, Matrix.Translation((cx, cy, cz)) @ rot)

    # Large expressive cartoon eyes (white surround + dark glossy eye + catchlights + cobalt brows)
    for side in (-1.0, +1.0):
        # White eye ring
        ring = create_uv_sphere_bm(0.082, u_seg=18, v_seg=14, scale=(0.88, 0.42, 1.08))
        rot_e = Euler((0.0, 0.0, side * math.radians(-18))).to_matrix().to_4x4()
        add_bm_to_target(ring, bm_h, 6, Matrix.Translation((side * 0.102, -0.205, 0.165)) @ rot_e)
        # Glossy dark pupil/iris
        iris = create_uv_sphere_bm(0.062, u_seg=18, v_seg=14, scale=(0.85, 0.45, 1.05))
        add_bm_to_target(iris, bm_h, 7, Matrix.Translation((side * 0.098, -0.224, 0.162)) @ rot_e)
        # Main catchlight + small secondary catchlight
        c1 = create_uv_sphere_bm(0.021, u_seg=10, v_seg=8, scale=(1.0, 0.5, 1.0))
        add_bm_to_target(c1, bm_h, 8, Matrix.Translation((side * 0.082 + 0.014, -0.248, 0.186)))
        c2 = create_uv_sphere_bm(0.011, u_seg=8, v_seg=6, scale=(1.0, 0.5, 1.0))
        add_bm_to_target(c2, bm_h, 8, Matrix.Translation((side * 0.112 - 0.008, -0.246, 0.138)))
        # Cute cobalt eyebrow ridge
        brow = create_capsule_bm(0.018, 0.068, segs=10, rings=4)
        rot_b = Euler((math.radians(82), side * math.radians(74), side * math.radians(-16))).to_matrix().to_4x4()
        add_bm_to_target(brow, bm_h, 1, Matrix.Translation((side * 0.105, -0.215, 0.258)) @ rot_b)

    # Rounded cheerful golden-orange beak (upper + lower + warm inner mouth)
    upper_beak = create_uv_sphere_bm(0.072, u_seg=18, v_seg=12, scale=(1.05, 1.38, 0.65))
    rot_ub = Euler((math.radians(-14), 0.0, 0.0)).to_matrix().to_4x4()
    add_bm_to_target(upper_beak, bm_h, 4, Matrix.Translation((0.0, -0.255, 0.108)) @ rot_ub)
    lower_beak = create_uv_sphere_bm(0.056, u_seg=16, v_seg=10, scale=(0.95, 1.15, 0.52))
    rot_lb = Euler((math.radians(18), 0.0, 0.0)).to_matrix().to_4x4()
    add_bm_to_target(lower_beak, bm_h, 4, Matrix.Translation((0.0, -0.242, 0.064)) @ rot_lb)
    mouth_in = create_uv_sphere_bm(0.042, u_seg=12, v_seg=8, scale=(0.95, 0.85, 0.45))
    add_bm_to_target(mouth_in, bm_h, 5, Matrix.Translation((0.0, -0.238, 0.082)))

    head = finish_mesh_object("Head", bm_h, mats, location=(0.0, 0.0, 0.59))

    # --- Layered Wings (ArmL, ArmR) ---
    def build_wing(name: str, side: float):
        bm_w = bmesh.new()
        # Upper sky-blue wing base
        upper = create_uv_sphere_bm(0.115, u_seg=16, v_seg=12, scale=(0.50, 0.92, 1.45))
        rot_u = Euler((math.radians(8), side * math.radians(-14), 0.0)).to_matrix().to_4x4()
        add_bm_to_target(upper, bm_w, 0, Matrix.Translation((side * 0.045, 0.01, -0.10)) @ rot_u)
        # 4 sculpted cobalt primary wingtip feathers fanning cleanly
        for i, (dz, dy, spread, ln) in enumerate([
            (-0.18, -0.055, -18, 0.14),
            (-0.22, -0.015, -6, 0.165),
            (-0.21, 0.032, 8, 0.155),
            (-0.17, 0.072, 22, 0.13),
        ]):
            fe = create_feather_bm(ln, 0.038, 0.022, curve=0.012)
            rot_f = Euler((math.radians(176 + spread), side * math.radians(14), 0.0)).to_matrix().to_4x4()
            add_bm_to_target(fe, bm_w, 1, Matrix.Translation((side * 0.058, dy, dz + 0.04)) @ rot_f)
        return finish_mesh_object(name, bm_w, mats, location=(side * 0.245, 0.01, 0.50))

    arm_l = build_wing("ArmL", +1.0)
    arm_r = build_wing("ArmR", -1.0)

    # --- Sturdy Orange Webbed Feet (LegL, LegR, resting flat at z = 0.0) ---
    def build_foot(name: str, side: float):
        bm_l = bmesh.new()
        ankle = create_cylinder_bm(0.032, 0.038, 0.12, segs=14)
        add_bm_to_target(ankle, bm_l, 4, Matrix.Translation((0.0, 0.0, -0.08)))
        # Foot pad resting at local z = -0.16 -> world z = 0.0
        heel = create_uv_sphere_bm(0.046, u_seg=14, v_seg=10, scale=(1.0, 1.0, 0.56))
        add_bm_to_target(heel, bm_l, 4, Matrix.Translation((0.0, -0.01, -0.134)))
        # 3 front toes
        for yaw, length in [(-28, 0.095), (0, 0.115), (28, 0.095)]:
            toe = create_capsule_bm(0.025, length * 0.65, segs=10, rings=4)
            rot_t = Euler((math.radians(90), 0.0, math.radians(yaw))).to_matrix().to_4x4()
            dx = math.sin(math.radians(yaw)) * 0.055
            dy = -math.cos(math.radians(yaw)) * 0.065 - 0.01
            add_bm_to_target(toe, bm_l, 4, Matrix.Translation((dx, dy, -0.135)) @ rot_t)
        return finish_mesh_object(name, bm_l, mats, location=(side * 0.105, -0.01, 0.16))

    leg_l = build_foot("LegL", +1.0)
    leg_r = build_foot("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


# ---------------------------------------------------------------------------
# 2. ANDROID — Sleek Vinyl-Toy Bugdroid (chr_green.glb)
# ---------------------------------------------------------------------------

def build_android_character():
    m_main = make_material("Android_Main", "#3DDC84", roughness=0.46, coat=0.18)
    m_groove = make_material("Android_Groove", "#229656", roughness=0.55)
    m_dark = make_material("Android_Dark", "#165C36", roughness=0.60)
    m_eye = make_material("Android_Eye", "#FFFFFF", roughness=0.18, emission_hex="#FFFFFF", emission_strength=0.45)

    mats = [m_main, m_groove, m_dark, m_eye]

    # --- Body (chamfered clean cylinder with subtle neck/hip rings) ---
    bm_b = bmesh.new()
    torso = create_beveled_cylinder_bm(0.245, 0.245, 0.375, bevel=0.055, segs=32)
    add_bm_to_target(torso, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.02)))
    # Recessed dark neck cylinder
    neck = create_cylinder_bm(0.215, 0.215, 0.055, segs=28)
    add_bm_to_target(neck, bm_b, 2, Matrix.Translation((0.0, 0.0, 0.218)))
    # Shoulder joint sockets
    for side in (-1.0, +1.0):
        sock = create_cylinder_bm(0.058, 0.058, 0.04, segs=16)
        rot_s = Euler((0.0, math.radians(90), 0.0)).to_matrix().to_4x4()
        add_bm_to_target(sock, bm_b, 1, Matrix.Translation((side * 0.245, 0.0, 0.135)) @ rot_s)
    body = finish_mesh_object("Body", bm_b, mats, location=(0.0, 0.0, 0.40))

    # --- Head (iconic smooth hemisphere dome + angled antennae + glossy white eyes) ---
    bm_h = bmesh.new()
    dome = create_dome_bm(0.252, segs=34, rings=14, squash_z=0.92)
    add_bm_to_target(dome, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.0)))
    # Subtle beveled base lip of dome (cleanly tucked under dome rim)
    lip = create_torus_bm(0.248, 0.010, major_seg=34, minor_seg=8)
    add_bm_to_target(lip, bm_h, 1, Matrix.Translation((0.0, 0.0, 0.002)))
    # Angled antennae with rounded tips
    for side in (-1.0, +1.0):
        ant = create_capsule_bm(0.017, 0.135, segs=12, rings=5)
        rot_a = Euler((0.0, side * math.radians(29), 0.0)).to_matrix().to_4x4()
        add_bm_to_target(ant, bm_h, 0, Matrix.Translation((side * 0.132, 0.0, 0.238)) @ rot_a)
        base_r = create_torus_bm(0.022, 0.007, major_seg=14, minor_seg=6)
        add_bm_to_target(base_r, bm_h, 1, Matrix.Translation((side * 0.105, 0.0, 0.190)) @ rot_a)
    # Bright glossy white oval eyes
    for side in (-1.0, +1.0):
        eye = create_uv_sphere_bm(0.042, u_seg=16, v_seg=12, scale=(1.0, 0.55, 1.0))
        rot_e = Euler((0.0, 0.0, side * math.radians(-16))).to_matrix().to_4x4()
        add_bm_to_target(eye, bm_h, 3, Matrix.Translation((side * 0.098, -0.214, 0.118)) @ rot_e)
    head = finish_mesh_object("Head", bm_h, mats, location=(0.0, 0.0, 0.642))

    # --- Articulated Capsule Arms (ArmL, ArmR) ---
    def build_arm(name: str, side: float):
        bm_a = bmesh.new()
        cap = create_capsule_bm(0.066, 0.225, segs=18, rings=6)
        add_bm_to_target(cap, bm_a, 0, Matrix.Translation((side * 0.015, 0.0, -0.115)))
        # Subtle wrist seam ring
        ring = create_torus_bm(0.065, 0.006, major_seg=18, minor_seg=6)
        add_bm_to_target(ring, bm_a, 1, Matrix.Translation((side * 0.015, 0.0, -0.215)))
        return finish_mesh_object(name, bm_a, mats, location=(side * 0.312, 0.0, 0.535))

    arm_l = build_arm("ArmL", +1.0)
    arm_r = build_arm("ArmR", -1.0)

    # --- Sturdy Capsule Legs (LegL, LegR, resting flat at z = 0.0) ---
    def build_leg(name: str, side: float):
        bm_l = bmesh.new()
        leg = create_beveled_cylinder_bm(0.072, 0.072, 0.24, bevel=0.026, segs=18)
        add_bm_to_target(leg, bm_l, 0, Matrix.Translation((0.0, 0.0, -0.12)))
        # Subtle ankle ring detail
        ring = create_torus_bm(0.070, 0.006, major_seg=18, minor_seg=6)
        add_bm_to_target(ring, bm_l, 1, Matrix.Translation((0.0, 0.0, -0.195)))
        return finish_mesh_object(name, bm_l, mats, location=(side * 0.106, 0.0, 0.24))

    leg_l = build_leg("LegL", +1.0)
    leg_r = build_leg("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


# ---------------------------------------------------------------------------
# 3. FIREBASE FLAME ROBOT (chr_red.glb)
# ---------------------------------------------------------------------------

def build_firebase_character():
    m_red = make_material("FB_Red", "#D93829", roughness=0.48, coat=0.16)
    m_red_dark = make_material("FB_RedDark", "#9E1F18", roughness=0.54)
    m_charcoal = make_material("FB_Charcoal", "#2A2E37", metallic=0.22, roughness=0.44)
    m_visor = make_material("FB_Visor", "#14161C", metallic=0.12, roughness=0.12, coat=0.50)
    m_ember = make_material("FB_Ember", "#FF6D00", roughness=0.32, emission_hex="#FF6D00", emission_strength=1.55)
    m_gold = make_material("FB_GoldFlame", "#FFCA28", roughness=0.26, emission_hex="#FFCA28", emission_strength=2.15)
    m_outer_flame = make_material("FB_OuterFlame", "#F4511E", roughness=0.38, emission_hex="#EA4335", emission_strength=0.95)

    mats = [m_red, m_red_dark, m_charcoal, m_visor, m_ember, m_gold, m_outer_flame]

    # --- Body (armored chibi chest with glowing ember V-trim + charcoal waist) ---
    bm_b = bmesh.new()
    # Charcoal inner waist/abdomen
    waist = create_cylinder_bm(0.145, 0.165, 0.18, segs=20)
    add_bm_to_target(waist, bm_b, 2, Matrix.Translation((0.0, 0.0, -0.05)))
    # Upper armored chest plate
    chest = create_rounded_box_bm(0.36, 0.27, 0.24, bevel_width=0.065, segments=3)
    add_bm_to_target(chest, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.095)))
    # Dark red hip/pelvis guard
    pelvis = create_rounded_box_bm(0.28, 0.22, 0.10, bevel_width=0.038, segments=2)
    add_bm_to_target(pelvis, bm_b, 1, Matrix.Translation((0.0, 0.0, -0.14)))
    # Glowing ember V-line accents on chest
    for side in (-1.0, +1.0):
        vent = create_capsule_bm(0.013, 0.095, segs=8, rings=3)
        rot_v = Euler((0.0, side * math.radians(48), side * math.radians(-12))).to_matrix().to_4x4()
        add_bm_to_target(vent, bm_b, 4, Matrix.Translation((side * 0.072, -0.132, 0.115)) @ rot_v)
    # Center ember core pip
    core = create_rounded_box_bm(0.075, 0.03, 0.035, bevel_width=0.01, segments=2)
    add_bm_to_target(core, bm_b, 5, Matrix.Translation((0.0, -0.136, 0.068)))
    # Back jetpack / heat-sink vents
    pack = create_rounded_box_bm(0.22, 0.10, 0.18, bevel_width=0.032, segments=2)
    add_bm_to_target(pack, bm_b, 1, Matrix.Translation((0.0, 0.145, 0.09)))
    for side in (-1.0, +1.0):
        nozzle = create_cylinder_bm(0.036, 0.028, 0.055, segs=12)
        add_bm_to_target(nozzle, bm_b, 4, Matrix.Translation((side * 0.058, 0.155, -0.01)))
    # Neck ring
    neck = create_cylinder_bm(0.095, 0.095, 0.06, segs=18)
    add_bm_to_target(neck, bm_b, 2, Matrix.Translation((0.0, 0.0, 0.23)))
    body = finish_mesh_object("Body", bm_b, mats, location=(0.0, 0.0, 0.40))

    # --- Head (armored helmet + glossy visor + warm LED eyes + sculpted Firebase flame crown) ---
    bm_h = bmesh.new()
    # Rounded chibi helmet shell
    helmet = create_uv_sphere_bm(0.245, u_seg=28, v_seg=20, scale=(1.08, 0.98, 0.92))
    add_bm_to_target(helmet, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.185)))
    # Chin guard trim
    chin = create_rounded_box_bm(0.32, 0.18, 0.075, bevel_width=0.028, segments=2)
    add_bm_to_target(chin, bm_h, 1, Matrix.Translation((0.0, -0.09, 0.038)))
    # Ear audio pods with glowing orange rings
    for side in (-1.0, +1.0):
        pod = create_cylinder_bm(0.082, 0.072, 0.065, segs=18)
        rot_p = Euler((0.0, math.radians(90), 0.0)).to_matrix().to_4x4()
        add_bm_to_target(pod, bm_h, 1, Matrix.Translation((side * 0.252, 0.0, 0.18)) @ rot_p)
        ring = create_torus_bm(0.052, 0.010, major_seg=18, minor_seg=6)
        add_bm_to_target(ring, bm_h, 4, Matrix.Translation((side * 0.282, 0.0, 0.18)) @ rot_p)
    # Recessed dark glossy visor (clears helmet front cleanly)
    visor = create_rounded_box_bm(0.37, 0.14, 0.23, bevel_width=0.048, segments=3)
    add_bm_to_target(visor, bm_h, 3, Matrix.Translation((0.0, -0.195, 0.175)))
    # Warm glowing amber oval LED eyes
    for side in (-1.0, +1.0):
        eye = create_uv_sphere_bm(0.046, u_seg=16, v_seg=12, scale=(0.82, 0.42, 1.18))
        add_bm_to_target(eye, bm_h, 5, Matrix.Translation((side * 0.092, -0.264, 0.178)))

    # Sculpted Multi-Layered Firebase Flame Crown (unmistakable from overhead 53 deg camera!)
    # Outer red-orange flame tongues (5 lobes)
    outer_flames = [
        (0.0, 0.01, 0.35, 0.36, 0.145, 0.115, 0.02, 0.06),
        (-0.125, -0.01, 0.33, 0.26, 0.092, 0.082, -0.05, 0.04),
        (0.125, -0.01, 0.33, 0.27, 0.095, 0.082, 0.055, 0.04),
        (-0.18, 0.04, 0.30, 0.17, 0.065, 0.060, -0.06, 0.05),
        (0.18, 0.04, 0.30, 0.17, 0.065, 0.060, 0.06, 0.05),
    ]
    for fx, fy, fz, h, rx, ry, cx, cy in outer_flames:
        fl = create_flame_lobe_bm(h, rx, ry, curve_x=cx, curve_y=cy, segs=14, rings=10)
        add_bm_to_target(fl, bm_h, 6, Matrix.Translation((fx, fy, fz)))
    # Middle bright orange flame tongues (3 lobes)
    mid_flames = [
        (0.0, -0.035, 0.34, 0.28, 0.115, 0.085, 0.015, 0.03),
        (-0.085, -0.045, 0.32, 0.20, 0.072, 0.062, -0.03, 0.02),
        (0.085, -0.045, 0.32, 0.20, 0.072, 0.062, 0.03, 0.02),
    ]
    for fx, fy, fz, h, rx, ry, cx, cy in mid_flames:
        fl = create_flame_lobe_bm(h, rx, ry, curve_x=cx, curve_y=cy, segs=14, rings=10)
        add_bm_to_target(fl, bm_h, 4, Matrix.Translation((fx, fy, fz)))
    # Front inner golden-yellow heart flame (glowing core)
    core_fl = create_flame_lobe_bm(0.185, 0.082, 0.058, curve_x=0.0, curve_y=-0.015, segs=14, rings=10)
    add_bm_to_target(core_fl, bm_h, 5, Matrix.Translation((0.0, -0.095, 0.315)))

    head = finish_mesh_object("Head", bm_h, mats, location=(0.0, 0.0, 0.625))

    # --- Armored Arms (ArmL, ArmR) ---
    def build_arm(name: str, side: float):
        bm_a = bmesh.new()
        pauldron = create_uv_sphere_bm(0.084, u_seg=16, v_seg=12, scale=(1.05, 1.0, 0.92))
        add_bm_to_target(pauldron, bm_a, 0, Matrix.Translation((side * 0.01, 0.0, -0.02)))
        upper = create_cylinder_bm(0.046, 0.052, 0.10, segs=14)
        add_bm_to_target(upper, bm_a, 2, Matrix.Translation((side * 0.02, 0.0, -0.10)))
        gauntlet = create_beveled_cylinder_bm(0.066, 0.058, 0.125, bevel=0.016, segs=16)
        add_bm_to_target(gauntlet, bm_a, 0, Matrix.Translation((side * 0.025, -0.01, -0.19)))
        hand = create_uv_sphere_bm(0.058, u_seg=14, v_seg=10, scale=(0.95, 1.05, 0.95))
        add_bm_to_target(hand, bm_a, 2, Matrix.Translation((side * 0.025, -0.015, -0.275)))
        return finish_mesh_object(name, bm_a, mats, location=(side * 0.245, 0.0, 0.545))

    arm_l = build_arm("ArmL", +1.0)
    arm_r = build_arm("ArmR", -1.0)

    # --- Armored Boots with Glowing Thruster Soles (LegL, LegR, flat at z = 0.0) ---
    def build_leg(name: str, side: float):
        bm_l = bmesh.new()
        thigh = create_cylinder_bm(0.055, 0.062, 0.095, segs=14)
        add_bm_to_target(thigh, bm_l, 2, Matrix.Translation((0.0, 0.0, -0.05)))
        knee = create_uv_sphere_bm(0.064, u_seg=14, v_seg=10, scale=(1.0, 1.05, 0.85))
        add_bm_to_target(knee, bm_l, 1, Matrix.Translation((0.0, -0.015, -0.10)))
        boot = create_rounded_box_bm(0.145, 0.195, 0.12, bevel_width=0.036, segments=3)
        add_bm_to_target(boot, bm_l, 0, Matrix.Translation((0.0, -0.022, -0.185)))
        # Glowing orange thruster sole resting at local z = -0.26 -> world z = 0.0
        sole = create_rounded_box_bm(0.132, 0.182, 0.028, bevel_width=0.010, segments=2)
        add_bm_to_target(sole, bm_l, 4, Matrix.Translation((0.0, -0.022, -0.246)))
        return finish_mesh_object(name, bm_l, mats, location=(side * 0.115, 0.0, 0.26))

    leg_l = build_leg("LegL", +1.0)
    leg_r = build_leg("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


# ---------------------------------------------------------------------------
# 4. GOOGLE MEET CAMERA ROBOT (chr_yellow.glb)
# ---------------------------------------------------------------------------

def build_meet_character():
    m_yellow = make_material("Meet_Yellow", "#F9AB00", roughness=0.46, coat=0.18)
    m_trim = make_material("Meet_Trim", "#C97D00", roughness=0.54)
    m_charcoal = make_material("Meet_Charcoal", "#232730", metallic=0.18, roughness=0.44)
    m_visor = make_material("Meet_Visor", "#14171E", metallic=0.12, roughness=0.12, coat=0.50)
    m_eye = make_material("Meet_Eye", "#FFE57F", roughness=0.22, emission_hex="#FFE082", emission_strength=1.85)
    m_metal = make_material("Meet_Metal", "#B0BAC6", metallic=0.82, roughness=0.30)
    m_g_blue = make_material("Meet_Blue", "#4285F4", roughness=0.42, coat=0.20)
    m_g_red = make_material("Meet_Red", "#EA4335", roughness=0.42, coat=0.20)
    m_g_green = make_material("Meet_Green", "#34A853", roughness=0.42, coat=0.20)
    m_lens = make_material("Meet_Lens", "#0E2A3A", metallic=0.35, roughness=0.06, coat=0.85,
                           emission_hex="#18A0B8", emission_strength=0.35)
    m_rec = make_material("Meet_REC", "#FF1744", roughness=0.20, emission_hex="#FF1744", emission_strength=2.6)

    mats = [m_yellow, m_trim, m_charcoal, m_visor, m_eye, m_metal, m_g_blue, m_g_red, m_g_green, m_lens, m_rec]

    # --- Body (cheerful golden robot torso + backpack + articulated metal gimbal arm) ---
    bm_b = bmesh.new()
    waist = create_cylinder_bm(0.14, 0.155, 0.14, segs=20)
    add_bm_to_target(waist, bm_b, 2, Matrix.Translation((0.0, 0.0, -0.06)))
    torso = create_rounded_box_bm(0.33, 0.255, 0.235, bevel_width=0.062, segments=3)
    add_bm_to_target(torso, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.09)))
    chest_plate = create_rounded_box_bm(0.22, 0.04, 0.14, bevel_width=0.018, segments=2)
    add_bm_to_target(chest_plate, bm_b, 1, Matrix.Translation((0.0, -0.118, 0.095)))
    pelvis = create_rounded_box_bm(0.26, 0.20, 0.095, bevel_width=0.036, segments=2)
    add_bm_to_target(pelvis, bm_b, 0, Matrix.Translation((0.0, 0.0, -0.14)))
    neck = create_cylinder_bm(0.09, 0.09, 0.055, segs=18)
    add_bm_to_target(neck, bm_b, 2, Matrix.Translation((0.0, 0.0, 0.225)))

    # Compact yellow backpack unit
    pack = create_rounded_box_bm(0.21, 0.11, 0.19, bevel_width=0.032, segments=2)
    add_bm_to_target(pack, bm_b, 0, Matrix.Translation((0.0, 0.155, 0.095)))
    body = finish_mesh_object("Body", bm_b, mats, location=(0.0, 0.0, 0.39))

    # --- Head (helmet + cute smiling visor + gimbal arm + iconic 4-color Google Meet Camera!) ---
    # Putting the camera + upper gimbal on Head keeps the camera looking where the head tilts!
    bm_h = bmesh.new()
    helmet = create_rounded_box_bm(0.45, 0.38, 0.36, bevel_width=0.115, segments=3)
    add_bm_to_target(helmet, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.19)))
    # Ear pods
    for side in (-1.0, +1.0):
        pod = create_cylinder_bm(0.082, 0.075, 0.058, segs=18)
        rot_p = Euler((0.0, math.radians(90), 0.0)).to_matrix().to_4x4()
        add_bm_to_target(pod, bm_h, 0, Matrix.Translation((side * 0.232, 0.0, 0.19)) @ rot_p)
        cap = create_cylinder_bm(0.054, 0.054, 0.025, segs=16)
        add_bm_to_target(cap, bm_h, 2, Matrix.Translation((side * 0.258, 0.0, 0.19)) @ rot_p)
    # Recessed dark screen visor
    visor = create_rounded_box_bm(0.35, 0.095, 0.23, bevel_width=0.044, segments=3)
    add_bm_to_target(visor, bm_h, 3, Matrix.Translation((0.0, -0.165, 0.185)))
    # Cute happy-arc glowing eyes (arched crescents made from half-torus / curved capsules)
    for side in (-1.0, +1.0):
        cx = side * 0.088
        for k in range(5):
            ang = math.radians(-58 + k * 29)
            px = cx + math.sin(ang) * 0.042
            pz = 0.175 + math.cos(ang) * 0.036
            dot = create_uv_sphere_bm(0.019, u_seg=10, v_seg=8, scale=(1.0, 0.55, 1.0))
            add_bm_to_target(dot, bm_h, 4, Matrix.Translation((px, -0.212, pz)))

    # Articulated Satin-Metal Gimbal Arm curving from right-back up to camera above head
    arm_pts = [
        (0.14, 0.15, -0.02),
        (0.25, 0.14, 0.14),
        (0.27, 0.06, 0.34),
        (0.22, -0.01, 0.49),
    ]
    for i in range(len(arm_pts) - 1):
        p0, p1 = Vector(arm_pts[i]), Vector(arm_pts[i + 1])
        mid = (p0 + p1) * 0.5
        diff = p1 - p0
        ln = diff.length
        seg = create_cylinder_bm(0.024, 0.024, ln, segs=12)
        rot_q = Vector((0, 0, 1)).rotation_difference(diff.normalized()).to_matrix().to_4x4()
        add_bm_to_target(seg, bm_h, 5, Matrix.Translation(mid) @ rot_q)
        joint = create_uv_sphere_bm(0.034, u_seg=12, v_seg=10)
        add_bm_to_target(joint, bm_h, 5, Matrix.Translation(p1))

    # Iconic Oversized 4-Color Google Meet Camera Housing (centered at 0, -0.02, 0.505)
    cam_c = Vector((0.0, -0.02, 0.505))
    # Main yellow camera body (top-right & core)
    cam_body = create_rounded_box_bm(0.32, 0.21, 0.24, bevel_width=0.048, segments=3)
    add_bm_to_target(cam_body, bm_h, 0, Matrix.Translation(cam_c))
    # Blue front-left quadrant trim
    q_blue = create_rounded_box_bm(0.165, 0.218, 0.15, bevel_width=0.034, segments=2)
    add_bm_to_target(q_blue, bm_h, 6, Matrix.Translation(cam_c + Vector((-0.082, -0.002, -0.045))))
    # Red top-left corner accent
    q_red = create_rounded_box_bm(0.15, 0.218, 0.105, bevel_width=0.032, segments=2)
    add_bm_to_target(q_red, bm_h, 7, Matrix.Translation(cam_c + Vector((-0.088, -0.002, 0.072))))
    # Green bottom-right corner accent + iconic angled viewfinder wedge on back-right
    q_green = create_rounded_box_bm(0.165, 0.218, 0.11, bevel_width=0.032, segments=2)
    add_bm_to_target(q_green, bm_h, 8, Matrix.Translation(cam_c + Vector((0.082, -0.002, -0.068))))
    # Meet viewfinder prism on the back
    wedge = create_rounded_box_bm(0.14, 0.09, 0.15, bevel_width=0.024, segments=2)
    add_bm_to_target(wedge, bm_h, 8, Matrix.Translation(cam_c + Vector((0.0, 0.115, 0.0))))

    # Deep Multi-Ringed Glossy Camera Lens (facing forward -Y)
    rot_lens = Euler((math.radians(90), 0.0, 0.0)).to_matrix().to_4x4()
    barrel_out = create_cylinder_bm(0.096, 0.090, 0.065, segs=24)
    add_bm_to_target(barrel_out, bm_h, 2, Matrix.Translation(cam_c + Vector((0.0, -0.115, -0.005))) @ rot_lens)
    barrel_ring = create_torus_bm(0.088, 0.011, major_seg=24, minor_seg=8)
    add_bm_to_target(barrel_ring, bm_h, 5, Matrix.Translation(cam_c + Vector((0.0, -0.142, -0.005))) @ rot_lens)
    lens_glass = create_uv_sphere_bm(0.074, u_seg=20, v_seg=12, scale=(1.0, 0.36, 1.0))
    add_bm_to_target(lens_glass, bm_h, 9, Matrix.Translation(cam_c + Vector((0.0, -0.138, -0.005))))
    # Glowing Red REC indicator light (top-right of camera front)
    rec = create_uv_sphere_bm(0.022, u_seg=12, v_seg=8)
    add_bm_to_target(rec, bm_h, 10, Matrix.Translation(cam_c + Vector((0.112, -0.105, 0.078))))

    head = finish_mesh_object("Head", bm_h, mats, location=(0.0, 0.0, 0.605))

    # --- Arms (ArmL, ArmR) ---
    def build_arm(name: str, side: float):
        bm_a = bmesh.new()
        sh = create_uv_sphere_bm(0.076, u_seg=16, v_seg=12)
        add_bm_to_target(sh, bm_a, 0, Matrix.Translation((side * 0.01, 0.0, -0.02)))
        elbow = create_cylinder_bm(0.044, 0.048, 0.095, segs=14)
        add_bm_to_target(elbow, bm_a, 2, Matrix.Translation((side * 0.02, 0.0, -0.095)))
        forearm = create_beveled_cylinder_bm(0.060, 0.054, 0.115, bevel=0.015, segs=16)
        add_bm_to_target(forearm, bm_a, 0, Matrix.Translation((side * 0.024, -0.01, -0.18)))
        hand = create_uv_sphere_bm(0.054, u_seg=14, v_seg=10)
        add_bm_to_target(hand, bm_a, 2, Matrix.Translation((side * 0.024, -0.015, -0.26)))
        return finish_mesh_object(name, bm_a, mats, location=(side * 0.23, 0.0, 0.53))

    arm_l = build_arm("ArmL", +1.0)
    arm_r = build_arm("ArmR", -1.0)

    # --- Legs & Sturdy Boots (LegL, LegR, flat at z = 0.0) ---
    def build_leg(name: str, side: float):
        bm_l = bmesh.new()
        thigh = create_cylinder_bm(0.052, 0.058, 0.09, segs=14)
        add_bm_to_target(thigh, bm_l, 2, Matrix.Translation((0.0, 0.0, -0.045)))
        knee = create_uv_sphere_bm(0.060, u_seg=14, v_seg=10, scale=(1.0, 1.05, 0.85))
        add_bm_to_target(knee, bm_l, 1, Matrix.Translation((0.0, -0.012, -0.095)))
        boot = create_rounded_box_bm(0.138, 0.185, 0.115, bevel_width=0.034, segments=3)
        add_bm_to_target(boot, bm_l, 0, Matrix.Translation((0.0, -0.02, -0.175)))
        sole = create_rounded_box_bm(0.134, 0.182, 0.028, bevel_width=0.010, segments=2)
        add_bm_to_target(sole, bm_l, 2, Matrix.Translation((0.0, -0.02, -0.236)))
        return finish_mesh_object(name, bm_l, mats, location=(side * 0.11, 0.0, 0.25))

    leg_l = build_leg("LegL", +1.0)
    leg_r = build_leg("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


# ---------------------------------------------------------------------------
# NLA Animation Builder (richer per-archetype motion, exact 5-clip contract)
# ---------------------------------------------------------------------------

def set_key(obj, prop: str, frame: int, value):
    setattr(obj, prop, value)
    obj.keyframe_insert(data_path=prop, frame=frame)


def create_nla_animations(parts: dict, archetype: str):
    head = parts["Head"]
    body = parts["Body"]
    arm_l = parts["ArmL"]
    arm_r = parts["ArmR"]
    leg_l = parts["LegL"]
    leg_r = parts["LegR"]

    base_loc = {k: obj.location.copy() for k, obj in parts.items()}
    base_rot = {k: obj.rotation_euler.copy() for k, obj in parts.items()}

    def reset_pose():
        for k, obj in parts.items():
            obj.location = base_loc[k].copy()
            obj.rotation_euler = base_rot[k].copy()
            obj.scale = (1.0, 1.0, 1.0)

    def push_action(clip_name: str, key_fn):
        reset_pose()
        for obj in parts.values():
            if not obj.animation_data:
                obj.animation_data_create()
            act = bpy.data.actions.new(name=f"{clip_name}_{obj.name}")
            obj.animation_data.action = act

        key_fn()

        for obj in parts.values():
            act = obj.animation_data.action
            if act and (len(act.layers) > 0 if hasattr(act, "layers") else len(act.fcurves) > 0):
                track = obj.animation_data.nla_tracks.new()
                track.name = clip_name
                strip = track.strips.new(clip_name, int(act.frame_range[0]), act)
                strip.name = clip_name
            obj.animation_data.action = None
        reset_pose()

    is_bird = (archetype == "dash")

    # 1. idle (frames 0..36, 1.2s smooth breathing + subtle head curiosity)
    def anim_idle():
        for f, dz, tilt, yaw in [(0, 0.0, 0.0, 0.0), (18, 0.022, 0.045, 0.05), (36, 0.0, 0.0, 0.0)]:
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, dz)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, dz * 1.18)))
            set_key(head, "rotation_euler", f, Euler((tilt, 0.0, yaw)))
            wing_flap = dz * (7.5 if is_bird else 3.2)
            set_key(arm_l, "rotation_euler", f, Euler((0.0, -wing_flap, 0.0)))
            set_key(arm_r, "rotation_euler", f, Euler((0.0, wing_flap, 0.0)))

    # 2. walk (frames 0..16, 0.53s bouncy arcade stride + bird wing-flap)
    def anim_walk():
        swing = math.radians(34)
        arm_swing = math.radians(28)
        for f, phase, bob in [(0, 0.0, 0.0), (4, 1.0, 0.036), (8, 0.0, 0.0), (12, -1.0, 0.036), (16, 0.0, 0.0)]:
            set_key(leg_l, "rotation_euler", f, Euler((swing * phase, 0.0, 0.0)))
            set_key(leg_r, "rotation_euler", f, Euler((-swing * phase, 0.0, 0.0)))
            if is_bird:
                flap = math.radians(22) * (1.0 if bob > 0.0 else -0.3)
                set_key(arm_l, "rotation_euler", f, Euler((-arm_swing * 0.4 * phase, -flap, 0.0)))
                set_key(arm_r, "rotation_euler", f, Euler((arm_swing * 0.4 * phase, flap, 0.0)))
            else:
                set_key(arm_l, "rotation_euler", f, Euler((-arm_swing * phase, 0.0, 0.0)))
                set_key(arm_r, "rotation_euler", f, Euler((arm_swing * phase, 0.0, 0.0)))
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, bob)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, bob * 1.15)))
            set_key(head, "rotation_euler", f, Euler((0.06, 0.0, phase * 0.07)))

    # 3. place (frames 0..10, snappy crouch & bomb drop)
    def anim_place():
        for f, dip, reach in [(0, 0.0, 0.0), (4, -0.06, math.radians(-58)), (10, 0.0, 0.0)]:
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, dip)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, dip * 1.1)))
            set_key(arm_l, "rotation_euler", f, Euler((reach, 0.0, 0.0)))
            set_key(arm_r, "rotation_euler", f, Euler((reach, 0.0, 0.0)))

    # 4. eliminated (frames 0..16, dramatic comedic knockback)
    def anim_eliminated():
        for f, back, arms in [(0, 0.0, 0.0), (8, math.radians(26), math.radians(-125)), (16, math.radians(18), math.radians(-110))]:
            set_key(head, "rotation_euler", f, Euler((back, 0.0, math.radians(14) if f > 0 else 0.0)))
            set_key(arm_l, "rotation_euler", f, Euler((arms, math.radians(28) if f > 0 else 0.0, 0.0)))
            set_key(arm_r, "rotation_euler", f, Euler((arms, math.radians(-28) if f > 0 else 0.0, 0.0)))

    # 5. win (frames 0..24, joyful celebratory jump & wave)
    def anim_win():
        for f, jump, wave in [(0, 0.0, -1.75), (6, 0.115, -2.35), (12, 0.0, -1.75), (18, 0.115, -2.35), (24, 0.0, -1.75)]:
            dz = Vector((0, 0, jump))
            set_key(body, "location", f, base_loc["Body"] + dz)
            set_key(head, "location", f, base_loc["Head"] + dz)
            set_key(arm_l, "location", f, base_loc["ArmL"] + dz)
            set_key(arm_r, "location", f, base_loc["ArmR"] + dz)
            set_key(leg_l, "location", f, base_loc["LegL"] + dz * 0.72)
            set_key(leg_r, "location", f, base_loc["LegR"] + dz * 0.72)
            set_key(arm_l, "rotation_euler", f, Euler((wave, math.radians(24), 0.0)))
            set_key(arm_r, "rotation_euler", f, Euler((wave, math.radians(-24), 0.0)))

    push_action("idle", anim_idle)
    push_action("walk", anim_walk)
    push_action("place", anim_place)
    push_action("eliminated", anim_eliminated)
    push_action("win", anim_win)

    for obj in parts.values():
        if obj.animation_data:
            obj.animation_data.use_nla = False
    reset_pose()


# ---------------------------------------------------------------------------
# Build & Export Pipeline
# ---------------------------------------------------------------------------

def count_scene_triangles() -> int:
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.data
            mesh.calc_loop_triangles()
            total += len(mesh.loop_triangles)
    return total


def compute_bounds():
    min_co = Vector((1e9, 1e9, 1e9))
    max_co = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            for v in obj.data.vertices:
                w = obj.matrix_world @ v.co
                min_co.x = min(min_co.x, w.x)
                min_co.y = min(min_co.y, w.y)
                min_co.z = min(min_co.z, w.z)
                max_co.x = max(max_co.x, w.x)
                max_co.y = max(max_co.y, w.y)
                max_co.z = max(max_co.z, w.z)
    return min_co, max_co


CHARACTERS = [
    ("chr_blue", "dash", build_dash_character),
    ("chr_green", "android", build_android_character),
    ("chr_red", "firebase", build_firebase_character),
    ("chr_yellow", "meet", build_meet_character),
]


def build_one(key: str, archetype: str, builder_fn):
    clear_scene()
    bpy.context.scene.render.fps = 30

    parts = builder_fn()

    # BombHand marker (in Blender -Y is front -> +Z in Godot)
    bomb_hand = bpy.data.objects.new("BombHand", None)
    bomb_hand.empty_display_type = "PLAIN_AXES"
    bomb_hand.location = (0.0, -0.34, 0.36)
    bpy.context.collection.objects.link(bomb_hand)

    create_nla_animations(parts, archetype)

    bpy.context.view_layer.update()
    tris = count_scene_triangles()
    min_co, max_co = compute_bounds()
    width = max_co.x - min_co.x
    depth = max_co.y - min_co.y
    height = max_co.z - min_co.z

    out_path = os.path.join(MODELS_DIR, f"{key}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips_merged_animation_name="",
        export_materials="EXPORT",
    )
    print(
        f"[OK] {key}.glb | tris={tris} | "
        f"W={width:.3f} D={depth:.3f} H={height:.3f} | "
        f"minZ={min_co.z:.4f} maxZ={max_co.z:.4f}"
    )


if __name__ == "__main__":
    for key, arch, fn in CHARACTERS:
        build_one(key, arch, fn)
