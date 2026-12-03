"""
Build the 4 Merge Conflict (v1.1 GDG Theme) character GLBs in Blender (T-50):
  - chr_blue.glb   (#42A5F5 / #4285F4, Flutter Dash-inspired blue bird mascot)
  - chr_red.glb    (#EA4335, GDG '<' angle-bracket crest mascot)
  - chr_yellow.glb (#F9AB00, GDG '>' angle-bracket + glowing lightbulb idea mascot)
  - chr_green.glb  (#3DDC84 / #34A853, Android robot — CC BY 3.0 Google)

Run headless:
  blender -b -P games/bug-bash-arena/assets/_src/build_characters.py

Contract: docs/ASSET_SPEC.md (§1, §3, §5, §8) & STYLE_GUIDE.md (§1, §3, §4)
  - Pivot: bottom center (0, 0, 0)
  - Height: 0.90 - 1.20 m, base diameter <= 0.80 m
  - Facing: +Z in glTF/Godot (-Y in Blender)
  - Triangle budget: <= 3,000 tris per character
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


def make_material(name: str, hex_color: str, metallic: float = 0.0, roughness: float = 0.72,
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


def set_smooth(mesh):
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def add_bm_to_target(bm_src: bmesh.types.BMesh, bm_dst: bmesh.types.BMesh, mat_idx: int,
                     transform: Matrix = None):
    if transform is not None:
        bmesh.ops.transform(bm_src, matrix=transform, verts=bm_src.verts)
    # Copy geometry into bm_dst via temporary mesh
    tmp = bpy.data.meshes.new("_tmp_merge")
    bm_src.to_mesh(tmp)
    bm_src.free()
    prev_face_count = len(bm_dst.faces)
    bm_dst.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    bm_dst.faces.ensure_lookup_table()
    for f in bm_dst.faces[prev_face_count:]:
        f.material_index = mat_idx


def create_rounded_box_bm(size_x: float, size_y: float, size_z: float,
                          bevel_width: float, segments: int = 3) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(size_x, size_y, size_z), verts=bm.verts)
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=bevel_width,
        offset_type="OFFSET",
        segments=segments,
        profile=0.55,
        affect="EDGES",
        clamp_overlap=True,
    )
    return bm


def create_uv_sphere_bm(radius: float, u_seg: int = 14, v_seg: int = 10,
                        scale=(1.0, 1.0, 1.0)) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=radius)
    if scale != (1.0, 1.0, 1.0):
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    return bm


def create_cylinder_bm(r1: float, r2: float, depth: float, segs: int = 14) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r1,
        radius2=r2,
        depth=depth,
    )
    return bm


def create_capsule_bm(radius: float, cyl_height: float, segs: int = 12, rings: int = 4) -> bmesh.types.BMesh:
    """Vertical capsule centered at origin, total height = cyl_height + 2*radius."""
    bm = bmesh.new()
    half_h = cyl_height * 0.5
    # Build rings from bottom pole to top pole
    ring_verts = []
    # Bottom pole
    v_bot = bm.verts.new((0.0, 0.0, -half_h - radius))
    # Bottom hemisphere rings
    for i in range(1, rings + 1):
        theta = -math.pi * 0.5 + (math.pi * 0.5) * (i / rings)
        r = radius * math.cos(theta)
        z = -half_h + radius * math.sin(theta)
        ring = [bm.verts.new((r * math.cos(2 * math.pi * j / segs),
                              r * math.sin(2 * math.pi * j / segs), z)) for j in range(segs)]
        ring_verts.append(ring)
    # Top hemisphere rings
    for i in range(0, rings):
        theta = (math.pi * 0.5) * (i / rings)
        r = radius * math.cos(theta)
        z = half_h + radius * math.sin(theta)
        ring = [bm.verts.new((r * math.cos(2 * math.pi * j / segs),
                              r * math.sin(2 * math.pi * j / segs), z)) for j in range(segs)]
        ring_verts.append(ring)
    v_top = bm.verts.new((0.0, 0.0, half_h + radius))

    # Bottom cap fan
    first_ring = ring_verts[0]
    for j in range(segs):
        bm.faces.new((v_bot, first_ring[(j + 1) % segs], first_ring[j]))
    # Side quads
    for k in range(len(ring_verts) - 1):
        r0 = ring_verts[k]
        r1 = ring_verts[k + 1]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    # Top cap fan
    last_ring = ring_verts[-1]
    for j in range(segs):
        bm.faces.new((v_top, last_ring[j], last_ring[(j + 1) % segs]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_tube_along_points_bm(points, radius: float, segs: int = 8,
                                closed_loop: bool = False, cap_ends: bool = True) -> bmesh.types.BMesh:
    """Sweep a circular cross-section along a 3D polyline."""
    bm = bmesh.new()
    n = len(points)
    rings = []
    for i in range(n):
        p = Vector(points[i])
        if closed_loop:
            tangent = (Vector(points[(i + 1) % n]) - Vector(points[(i - 1) % n])).normalized()
        elif i == 0:
            tangent = (Vector(points[1]) - p).normalized()
        elif i == n - 1:
            tangent = (p - Vector(points[n - 2])).normalized()
        else:
            tangent = (Vector(points[i + 1]) - Vector(points[i - 1])).normalized()

        ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
        binorm = tangent.cross(ref).normalized()
        norm = binorm.cross(tangent).normalized()

        ring = []
        for j in range(segs):
            ang = 2.0 * math.pi * j / segs
            offset = (norm * math.cos(ang) + binorm * math.sin(ang)) * radius
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    ring_count = n if closed_loop else n - 1
    for i in range(ring_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % n]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))

    if not closed_loop and cap_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def create_torus_bm(major_r: float, minor_r: float, major_seg: int = 18,
                    minor_seg: int = 8) -> bmesh.types.BMesh:
    pts = [
        (major_r * math.cos(2 * math.pi * i / major_seg),
         major_r * math.sin(2 * math.pi * i / major_seg), 0.0)
        for i in range(major_seg)
    ]
    return create_tube_along_points_bm(pts, minor_r, segs=minor_seg, closed_loop=True, cap_ends=False)


def finish_mesh_object(name: str, bm: bmesh.types.BMesh, materials: list,
                       location=(0.0, 0.0, 0.0)):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    set_smooth(mesh)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    bpy.context.collection.objects.link(obj)
    return obj


def build_body(mats: dict):
    """Plump chibi torso + neck collar, pivot at waist (0, 0, 0.22)."""
    mat_list = [mats["main"], mats["metal"], mats["dark"]]
    bm = bmesh.new()

    # Main plump egg torso (local z from -0.02 to +0.32 -> world 0.20 to 0.54)
    torso = create_uv_sphere_bm(0.185, u_seg=12, v_seg=8, scale=(1.0, 0.88, 0.96))
    add_bm_to_target(torso, bm, 0, Matrix.Translation((0.0, 0.0, 0.145)))

    # Neck collar (metal)
    neck = create_cylinder_bm(0.082, 0.088, 0.055, segs=10)
    add_bm_to_target(neck, bm, 1, Matrix.Translation((0.0, 0.0, 0.325)))

    # Subtle chest seam / belt detail ring
    belt = create_torus_bm(0.172, 0.010, major_seg=14, minor_seg=5)
    add_bm_to_target(belt, bm, 0, Matrix.Translation((0.0, 0.0, 0.075)) @ Matrix.Scale(0.88, 4, (0, 1, 0)))

    return finish_mesh_object("Body", bm, mat_list, location=(0.0, 0.0, 0.22))


def build_arm(name: str, side: float, mats: dict):
    """
    Arm with pivot at shoulder joint (side = +1 for ArmL, -1 for ArmR).
    Contains silver shoulder ball + angled forearm cuff + rounded mitten hand + thumb.
    """
    mat_list = [mats["main"], mats["metal"]]
    bm = bmesh.new()

    # Shoulder ball joint at origin
    shoulder = create_uv_sphere_bm(0.062, u_seg=8, v_seg=6)
    add_bm_to_target(shoulder, bm, 1, Matrix.Identity(4))

    # Upper arm connector (metal)
    upper = create_cylinder_bm(0.032, 0.038, 0.065, segs=8)
    ang = side * math.radians(-26)
    rot_arm = Matrix.Rotation(ang, 4, "Y")
    add_bm_to_target(upper, bm, 1, rot_arm @ Matrix.Translation((0.0, 0.0, -0.055)))

    # Forearm cuff (player color, rounded capsule)
    forearm = create_capsule_bm(0.058, 0.075, segs=9, rings=2)
    add_bm_to_target(forearm, bm, 0, rot_arm @ Matrix.Translation((0.0, 0.0, -0.125)))

    # Rounded mitten hand
    hand = create_uv_sphere_bm(0.056, u_seg=9, v_seg=6, scale=(0.95, 0.85, 1.08))
    add_bm_to_target(hand, bm, 0, rot_arm @ Matrix.Translation((0.0, 0.0, -0.205)))

    # Cute thumb pointing inward/forward
    thumb = create_capsule_bm(0.024, 0.028, segs=6, rings=2)
    thumb_rot = Matrix.Rotation(side * math.radians(38), 4, "Y") @ Matrix.Rotation(math.radians(20), 4, "X")
    add_bm_to_target(thumb, bm, 0, rot_arm @ Matrix.Translation((-side * 0.042, -0.022, -0.195)) @ thumb_rot)

    return finish_mesh_object(name, bm, mat_list, location=(side * 0.205, 0.0, 0.445))


def build_leg(name: str, side: float, mats: dict, white_cuff: bool = False):
    """
    Chunky toy leg + boot with pivot at hip joint (world z = 0.22).
    Bottom of boot rests cleanly at world z = 0.00 (local z = -0.22).
    """
    mat_list = [mats["main"], mats["metal"], mats["white"]]
    bm = bmesh.new()

    # Hip ball joint (metal)
    hip = create_uv_sphere_bm(0.052, u_seg=8, v_seg=6)
    add_bm_to_target(hip, bm, 1, Matrix.Translation((0.0, 0.0, -0.01)))

    # Leg shaft (local z = -0.15 to -0.04)
    shaft = create_cylinder_bm(0.068, 0.058, 0.115, segs=10)
    add_bm_to_target(shaft, bm, 0, Matrix.Translation((0.0, 0.0, -0.095)))

    if white_cuff:
        cuff = create_torus_bm(0.066, 0.017, major_seg=10, minor_seg=5)
        add_bm_to_target(cuff, bm, 2, Matrix.Translation((0.0, 0.0, -0.055)))

    # Chunky rounded boot base (flat bottom at local z = -0.22 -> world z = 0.000)
    boot_body = create_rounded_box_bm(0.145, 0.185, 0.095, bevel_width=0.028, segments=1)
    add_bm_to_target(boot_body, bm, 0, Matrix.Translation((0.0, -0.022, -0.1725)))

    return finish_mesh_object(name, bm, mat_list, location=(side * 0.105, 0.0, 0.22))


def add_eyes_to_bm(bm: bmesh.types.BMesh, eye_mat_idx: int, style: str, visor_y: float):
    """Add glowing emissive LED eyes (and optional happy smile) on the front visor."""
    # Visor front surface is around y = visor_y (-0.186 in local head space)
    ey = visor_y - 0.006
    ez = 0.195

    if style == "happy_arcs":
        # Red character: two happy ^ ^ curved LED arches + cute small smile
        for sx in (-0.088, 0.088):
            pts = []
            for k in range(7):
                t = -1.0 + 2.0 * (k / 6.0)
                ang = t * (math.pi * 0.42)
                px = sx + math.sin(ang) * 0.044
                pz = ez - 0.005 + math.cos(ang) * 0.030
                pts.append((px, ey, pz))
            arc = create_tube_along_points_bm(pts, radius=0.011, segs=6, cap_ends=True)
            add_bm_to_target(arc, bm, eye_mat_idx)
        # Small happy smile
        spts = []
        for k in range(7):
            t = -1.0 + 2.0 * (k / 6.0)
            ang = t * (math.pi * 0.38)
            px = math.sin(ang) * 0.042
            pz = ez - 0.042 - math.cos(ang) * 0.018
            spts.append((px, ey, pz))
        smile = create_tube_along_points_bm(spts, radius=0.008, segs=6, cap_ends=True)
        add_bm_to_target(smile, bm, eye_mat_idx)
    else:
        # Glowing rounded oval/pill LED eyes (Blue, Yellow, Green)
        for sx in (-0.085, 0.085):
            eye = create_uv_sphere_bm(0.036, u_seg=8, v_seg=6, scale=(1.0, 0.35, 1.15))
            add_bm_to_target(eye, bm, eye_mat_idx, Matrix.Translation((sx, ey, ez)))
        if style == "round_smile":
            # Cute small LED smile for Blue
            spts = []
            for k in range(5):
                t = -1.0 + 2.0 * (k / 4.0)
                ang = t * (math.pi * 0.36)
                px = math.sin(ang) * 0.038
                pz = ez - 0.056 - math.cos(ang) * 0.015
                spts.append((px, ey, pz))
            smile = create_tube_along_points_bm(spts, radius=0.007, segs=5, cap_ends=True)
            add_bm_to_target(smile, bm, eye_mat_idx)


def add_accessory_headphones(bm: bmesh.types.BMesh, idx_main: int, idx_white: int):
    """Over-ear studio headphones (Blue): white arch + blue padded top + earcups."""
    # Headband arch spanning over head (local head z: 0.01..0.38, width x: ±0.24)
    arch_pts = []
    steps = 12
    for i in range(steps + 1):
        ang = math.radians(-12) + math.radians(204) * (i / steps)
        px = math.cos(ang) * 0.278
        pz = 0.22 + math.sin(ang) * 0.258
        arch_pts.append((px, 0.0, pz))
    band = create_tube_along_points_bm(arch_pts, radius=0.022, segs=6, cap_ends=True)
    add_bm_to_target(band, bm, idx_white)

    # Top blue padded cushion along top portion of arch
    pad_pts = []
    for i in range(7):
        ang = math.radians(48) + math.radians(84) * (i / 6)
        px = math.cos(ang) * 0.282
        pz = 0.22 + math.sin(ang) * 0.264
        pad_pts.append((px, 0.0, pz))
    pad = create_tube_along_points_bm(pad_pts, radius=0.032, segs=6, cap_ends=True)
    add_bm_to_target(pad, bm, idx_main)

    # Left & Right earcups
    rot_x = Matrix.Rotation(math.pi * 0.5, 4, "Y")
    for side in (-1.0, 1.0):
        # Soft white cushion
        cushion = create_uv_sphere_bm(0.098, u_seg=10, v_seg=7, scale=(0.45, 0.92, 1.05))
        add_bm_to_target(cushion, bm, idx_white, Matrix.Translation((side * 0.258, 0.0, 0.195)))
        # Blue outer cup dome
        cup = create_uv_sphere_bm(0.082, u_seg=10, v_seg=6, scale=(0.48, 0.85, 0.95))
        add_bm_to_target(cup, bm, idx_main, Matrix.Translation((side * 0.285, 0.0, 0.195)))
        # Small decorative ring on outer cup
        ring = create_torus_bm(0.048, 0.008, major_seg=10, minor_seg=5)
        add_bm_to_target(ring, bm, idx_white, Matrix.Translation((side * 0.318, 0.0, 0.195)) @ rot_x)


def add_accessory_cap(bm: bmesh.types.BMesh, idx_main: int, idx_white: int):
    """Baseball cap (Red): red dome + white front panel + compact upturned visor + top button.
    T-20b: Compact & lifted brim so the face visor stays clearly visible from 45-62 deg overhead camera.
    """
    # Tilt cap slightly back for jaunty silhouette and clear face readability
    cap_xform = Matrix.Translation((0.0, 0.020, 0.378)) @ Matrix.Rotation(math.radians(-9), 4, "X")

    # Main red cap crown (squashed hemisphere)
    crown = create_uv_sphere_bm(0.242, u_seg=12, v_seg=8, scale=(1.04, 0.96, 0.62))
    # Flatten/trim bottom half of crown slightly by clamping z >= -0.025
    for v in crown.verts:
        if v.co.z < -0.025:
            v.co.z = -0.025
    add_bm_to_target(crown, bm, idx_main, cap_xform)

    # White front panel (cleanly proud of red crown on front -Y, zero Z-fighting)
    front_panel = create_uv_sphere_bm(0.250, u_seg=12, v_seg=8, scale=(0.66, 0.99, 0.61))
    del_verts = [v for v in front_panel.verts if v.co.y > -0.015 or v.co.z < -0.020]
    bmesh.ops.delete(front_panel, geom=del_verts, context="VERTS")
    add_bm_to_target(front_panel, bm, idx_white, cap_xform @ Matrix.Translation((0.0, -0.010, 0.004)))

    # Top red button
    btn = create_uv_sphere_bm(0.028, u_seg=8, v_seg=5, scale=(1.0, 1.0, 0.6))
    add_bm_to_target(btn, bm, idx_main, cap_xform @ Matrix.Translation((0.0, 0.0, 0.152)))

    # Compact upturned baseball visor/brim extending toward -Y (front, +Z in Godot)
    brim = create_rounded_box_bm(0.32, 0.145, 0.028, bevel_width=0.010, segments=1)
    for v in brim.verts:
        if v.co.y < 0:
            v.co.y *= (1.0 - 0.24 * (v.co.x / 0.17) ** 2)
        v.co.z -= 0.024 * (v.co.x / 0.17) ** 2
    brim_xform = cap_xform @ Matrix.Translation((0.0, -0.225, 0.022)) @ Matrix.Rotation(math.radians(-12), 4, "X")
    add_bm_to_target(brim, bm, idx_main, brim_xform)


def add_accessory_antenna(bm: bmesh.types.BMesh, idx_metal: int, idx_bulb: int):
    """Coiled metallic spring antenna + glowing yellow bulb (Yellow). Total world height ~1.16m."""
    # Head top is at local z = 0.375 (world z = 0.925)
    base = create_cylinder_bm(0.052, 0.040, 0.026, segs=10)
    add_bm_to_target(base, bm, idx_metal, Matrix.Translation((0.0, 0.0, 0.382)))

    # Helical spring rising from local z = 0.39 to 0.545 (world z = 0.94 to 1.095)
    pts = []
    turns = 3.8
    samples = 28
    for i in range(samples + 1):
        t = i / samples
        ang = t * turns * 2.0 * math.pi
        # Slight taper near top
        rad = 0.036 * (1.0 - 0.30 * t)
        if i == samples:
            rad = 0.0
        px = math.cos(ang) * rad
        py = math.sin(ang) * rad
        pz = 0.392 + t * 0.155
        pts.append((px, py, pz))
    spring = create_tube_along_points_bm(pts, radius=0.0085, segs=5, cap_ends=True)
    add_bm_to_target(spring, bm, idx_metal)

    # Glowing yellow sphere at top (local z = 0.578 -> world z = 1.128, top = 1.170m <= 1.20m)
    bulb = create_uv_sphere_bm(0.042, u_seg=10, v_seg=7)
    add_bm_to_target(bulb, bm, idx_bulb, Matrix.Translation((0.0, 0.0, 0.578)))


def add_accessory_glasses(bm: bmesh.types.BMesh, idx_dark: int):
    """Big thick-rimmed round glasses (Green) with bridge and side temples."""
    rot_front = Matrix.Rotation(math.pi * 0.5, 4, "X")
    gy = -0.205  # Just in front of the visor
    gz = 0.195

    # Left and right thick circular rims
    for sx in (-0.095, 0.095):
        rim = create_torus_bm(0.078, 0.015, major_seg=14, minor_seg=6)
        add_bm_to_target(rim, bm, idx_dark, Matrix.Translation((sx, gy, gz)) @ rot_front)

    # Nose bridge connecting the two rims
    bridge_pts = [(-0.022, gy, gz + 0.012), (0.0, gy - 0.004, gz + 0.022), (0.022, gy, gz + 0.012)]
    bridge = create_tube_along_points_bm(bridge_pts, radius=0.012, segs=5, cap_ends=True)
    add_bm_to_target(bridge, bm, idx_dark)

    # Side hinges + temple arms wrapping around the sides of the head
    for side in (-1.0, 1.0):
        temple_pts = [
            (side * 0.172, gy, gz + 0.008),
            (side * 0.245, gy + 0.025, gz + 0.008),
            (side * 0.248, 0.06, gz + 0.006),
            (side * 0.242, 0.125, gz - 0.025),
        ]
        temple = create_tube_along_points_bm(temple_pts, radius=0.011, segs=5, cap_ends=True)
        add_bm_to_target(temple, bm, idx_dark)


def add_bracket_chevron(bm: bmesh.types.BMesh, idx_main: int, idx_white: int,
                        point_left: bool, z_base: float = 0.395, bar_len: float = 0.20,
                        v_spread: float = 0.048):
    """Bold chunky 3D '<' or '>' GDG bracket crest sitting atop the head."""
    # Two angled beveled bars meeting at an apex pointing left (-X) or right (+X)
    sign = -1.0 if point_left else 1.0
    for z_dir in (+1.0, -1.0):
        bar = create_rounded_box_bm(bar_len, 0.068, 0.054, bevel_width=0.013, segments=1)
        # Angle each arm +-30 deg so point_left=True forms '<' and point_left=False forms '>'
        # when viewed from the front (-Y in Blender / +Z in Godot)
        ang = math.radians(30.0 * z_dir * sign)
        mid_x = sign * 0.015
        mid_z = z_base + (v_spread * 2.1) + z_dir * v_spread
        xf = Matrix.Translation((mid_x, -0.01, mid_z)) @ Matrix.Rotation(ang, 4, "Y")
        add_bm_to_target(bar, bm, idx_main, xf)
        # White front face inlay for crisp readability on dark/light arenas
        inlay = create_rounded_box_bm(bar_len * 0.75, 0.016, 0.028, bevel_width=0.005, segments=1)
        xf_in = xf @ Matrix.Translation((0.0, -0.032, 0.0))
        add_bm_to_target(inlay, bm, idx_white, xf_in)


def add_accessory_gdg_left(bm: bmesh.types.BMesh, idx_main: int, idx_white: int, idx_metal: int):
    """Red GDG '<' mascot: metallic mount + bold chunky '<' bracket crest (zero face overhang)."""
    base = create_cylinder_bm(0.058, 0.046, 0.030, segs=10)
    add_bm_to_target(base, bm, idx_metal, Matrix.Translation((0.0, 0.0, 0.382)))
    add_bracket_chevron(bm, idx_main, idx_white, point_left=True, z_base=0.395)


def add_accessory_gdg_right_idea(bm: bmesh.types.BMesh, idx_main: int, idx_white: int,
                                 idx_metal: int, idx_bulb: int):
    """Yellow GDG '>' + Idea Lightbulb mascot: compact '>' bracket crest + glowing bulb orb (H <= 1.19m)."""
    base = create_cylinder_bm(0.054, 0.042, 0.024, segs=10)
    add_bm_to_target(base, bm, idx_metal, Matrix.Translation((0.0, 0.0, 0.378)))
    add_bracket_chevron(bm, idx_main, idx_white, point_left=False, z_base=0.382, bar_len=0.17, v_spread=0.038)
    # Glowing idea lightbulb sitting neatly above the '>' crest (top local z ~0.635 -> world H ~1.185m)
    socket = create_cylinder_bm(0.032, 0.028, 0.026, segs=10)
    add_bm_to_target(socket, bm, idx_metal, Matrix.Translation((0.0, -0.01, 0.542)))
    bulb = create_uv_sphere_bm(0.050, u_seg=10, v_seg=8)
    add_bm_to_target(bulb, bm, idx_bulb, Matrix.Translation((0.0, -0.01, 0.588)))


# ─────────────────────────────────────────────────────────────────
# DASH (Flutter blue bird mascot inspired) — chr_blue.glb
# ─────────────────────────────────────────────────────────────────

def build_dash_character(mats: dict) -> dict:
    """Plump Flutter-blue bird mascot with big eyes, orange beak, 3 head tufts, wings & webbed feet."""
    m_blue = mats["main"]
    m_wing = mats["accent"]
    m_belly = mats["belly"]
    m_beak = mats["beak"]
    m_white = mats["white"]
    m_dark = mats["dark"]
    m_eye = mats["eye"]

    # 1) Body (plump bird torso + light-blue belly patch + cute tail nub)
    bm_b = bmesh.new()
    torso = create_uv_sphere_bm(0.245, u_seg=14, v_seg=10, scale=(1.02, 0.96, 1.02))
    add_bm_to_target(torso, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.0)))
    belly = create_uv_sphere_bm(0.195, u_seg=12, v_seg=8, scale=(0.92, 0.55, 0.88))
    add_bm_to_target(belly, bm_b, 1, Matrix.Translation((0.0, -0.145, -0.02)))
    tail = create_uv_sphere_bm(0.085, u_seg=8, v_seg=6, scale=(0.8, 1.4, 0.65))
    add_bm_to_target(tail, bm_b, 2, Matrix.Translation((0.0, 0.21, -0.04)) @ Matrix.Rotation(math.radians(22), 4, "X"))
    body = finish_mesh_object("Body", bm_b, [m_blue, m_belly, m_wing], location=(0.0, 0.0, 0.34))

    # 2) Head (round bird head + big expressive eyes + orange beak + 3 feather crest tufts)
    bm_h = bmesh.new()
    head_s = create_uv_sphere_bm(0.245, u_seg=14, v_seg=10, scale=(1.04, 0.98, 0.96))
    add_bm_to_target(head_s, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.21)))

    # Big cute eyes angled cleanly for 45-deg overhead camera
    for side in (-1.0, +1.0):
        # White sclera ring
        sclera = create_uv_sphere_bm(0.080, u_seg=10, v_seg=8, scale=(1.0, 0.55, 1.05))
        add_bm_to_target(sclera, bm_h, 3, Matrix.Translation((side * 0.098, -0.205, 0.245)))
        # Dark pupil
        pupil = create_uv_sphere_bm(0.052, u_seg=10, v_seg=8, scale=(1.0, 0.55, 1.05))
        add_bm_to_target(pupil, bm_h, 4, Matrix.Translation((side * 0.098, -0.232, 0.252)))
        # Bright cyan-white sparkle catchlight
        glint = create_uv_sphere_bm(0.020, u_seg=6, v_seg=5)
        add_bm_to_target(glint, bm_h, 5, Matrix.Translation((side * 0.082, -0.252, 0.272)))

    # Cute golden-orange beak (two small rounded cones)
    beak_top = create_cylinder_bm(0.064, 0.012, 0.105, segs=10)
    add_bm_to_target(
        beak_top, bm_h, 2,
        Matrix.Translation((0.0, -0.265, 0.165)) @ Matrix.Rotation(math.radians(-82), 4, "X")
    )

    # 3 signature feather crest tufts on top of head
    tuft_specs = [
        (0.0, 0.0, 0.485, 0.0, 0.0, (0.048, 0.048, 0.115)),
        (-0.070, 0.015, 0.460, 0.0, math.radians(-26), (0.042, 0.042, 0.095)),
        (0.070, 0.015, 0.460, 0.0, math.radians(26), (0.042, 0.042, 0.095)),
    ]
    for tx, ty, tz, rx, ry, sc in tuft_specs:
        tuft = create_uv_sphere_bm(1.0, u_seg=8, v_seg=6, scale=sc)
        add_bm_to_target(tuft, bm_h, 1, Matrix.Translation((tx, ty, tz)) @ Matrix.Rotation(ry, 4, "Y"))

    head = finish_mesh_object("Head", bm_h, [m_blue, m_wing, m_beak, m_white, m_dark, m_eye], location=(0.0, 0.0, 0.54))

    # 3) Wings (ArmL, ArmR)
    def build_wing(name: str, side: float):
        bm_w = bmesh.new()
        wing = create_uv_sphere_bm(0.115, u_seg=10, v_seg=8, scale=(0.45, 0.85, 1.25))
        add_bm_to_target(
            wing, bm_w, 0,
            Matrix.Translation((side * 0.045, 0.0, -0.07)) @ Matrix.Rotation(math.radians(side * 16), 4, "Y")
        )
        return finish_mesh_object(name, bm_w, [m_wing], location=(side * 0.235, 0.0, 0.40))

    arm_l = build_wing("ArmL", +1.0)
    arm_r = build_wing("ArmR", -1.0)

    # 4) Webbed bird feet (LegL, LegR, resting flat at z = 0.0)
    def build_bird_leg(name: str, side: float):
        bm_l = bmesh.new()
        ankle = create_cylinder_bm(0.036, 0.032, 0.11, segs=8)
        add_bm_to_target(ankle, bm_l, 0, Matrix.Translation((0.0, 0.0, -0.055)))
        foot = create_rounded_box_bm(0.135, 0.185, 0.052, bevel_width=0.018, segments=1)
        add_bm_to_target(foot, bm_l, 0, Matrix.Translation((0.0, -0.035, -0.124)))
        return finish_mesh_object(name, bm_l, [m_beak], location=(side * 0.115, 0.0, 0.15))

    leg_l = build_bird_leg("LegL", +1.0)
    leg_r = build_bird_leg("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


# ─────────────────────────────────────────────────────────────────
# ANDROID ROBOT (CC BY 3.0 Google) — chr_green.glb
# ─────────────────────────────────────────────────────────────────

def build_android_character(mats: dict) -> dict:
    """Classic Android robot (#3DDC84) with semi-circular dome head, 2 antennae, capsule limbs."""
    m_main = mats["main"]
    m_accent = mats["accent"]
    m_white = mats["white"]
    m_dark = mats["dark"]

    # 1) Body: iconic rounded-bottom cylindrical Android torso + dark neck seam ring
    bm_b = bmesh.new()
    cyl = create_cylinder_bm(0.232, 0.232, 0.33, segs=16)
    add_bm_to_target(cyl, bm_b, 0, Matrix.Translation((0.0, 0.0, 0.025)))
    bot_cap = create_uv_sphere_bm(0.232, u_seg=16, v_seg=6, scale=(1.0, 1.0, 0.32))
    add_bm_to_target(bot_cap, bm_b, 0, Matrix.Translation((0.0, 0.0, -0.135)))
    neck = create_cylinder_bm(0.185, 0.185, 0.038, segs=14)
    add_bm_to_target(neck, bm_b, 1, Matrix.Translation((0.0, 0.0, 0.205)))
    body = finish_mesh_object("Body", bm_b, [m_main, m_dark], location=(0.0, 0.0, 0.405))

    # 2) Head: semi-circular dome + 2 angled antennae + 2 crisp white eyes
    bm_h = bmesh.new()
    dome = create_uv_sphere_bm(0.235, u_seg=16, v_seg=10, scale=(1.0, 1.0, 0.98))
    for v in dome.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    add_bm_to_target(dome, bm_h, 0, Matrix.Translation((0.0, 0.0, 0.015)))

    # Two iconic angled capsule antennae
    for side in (-1.0, +1.0):
        ant = create_capsule_bm(0.023, 0.135, segs=8, rings=3)
        xf = Matrix.Translation((side * 0.138, 0.0, 0.268)) @ Matrix.Rotation(math.radians(side * -26), 4, "Y")
        add_bm_to_target(ant, bm_h, 1, xf)

    # Two crisp white circular eyes on upper-front dome (clearly visible at 45-deg overhead!)
    for side in (-1.0, +1.0):
        eye = create_uv_sphere_bm(0.040, u_seg=10, v_seg=6, scale=(1.0, 0.55, 1.0))
        add_bm_to_target(eye, bm_h, 2, Matrix.Translation((side * 0.094, -0.202, 0.132)))

    head = finish_mesh_object("Head", bm_h, [m_main, m_accent, m_white], location=(0.0, 0.0, 0.625))

    # 3) Classic capsule arms (ArmL, ArmR)
    def build_and_arm(name: str, side: float):
        bm_a = bmesh.new()
        cap = create_capsule_bm(0.064, 0.22, segs=10, rings=4)
        add_bm_to_target(cap, bm_a, 0, Matrix.Translation((side * 0.01, 0.0, -0.11)))
        return finish_mesh_object(name, bm_a, [m_main], location=(side * 0.312, 0.0, 0.535))

    arm_l = build_and_arm("ArmL", +1.0)
    arm_r = build_and_arm("ArmR", -1.0)

    # 4) Classic capsule legs (LegL, LegR, resting flat at z = 0.0)
    def build_and_leg(name: str, side: float):
        bm_l = bmesh.new()
        cap = create_capsule_bm(0.068, 0.144, segs=10, rings=4)
        add_bm_to_target(cap, bm_l, 0, Matrix.Translation((0.0, 0.0, -0.140)))
        return finish_mesh_object(name, bm_l, [m_main], location=(side * 0.106, 0.0, 0.280))

    leg_l = build_and_leg("LegL", +1.0)
    leg_r = build_and_leg("LegR", -1.0)

    return {"Head": head, "Body": body, "ArmL": arm_l, "ArmR": arm_r, "LegL": leg_l, "LegR": leg_r}


def build_head(accessory: str, eye_style: str, mats: dict):
    """
    Rounded-bevel TV/monitor head + recessed glossy visor + emissive eyes + GDG accessory.
    Pivot at neck (0, 0, 0.55). Head extends local z = 0.01 to 0.38 (world z = 0.56 to 0.93).
    """
    mat_list = [mats["main"], mats["visor"], mats["eye"], mats["white"], mats["metal"], mats["dark"], mats["bulb"]]
    bm = bmesh.new()

    shell = create_rounded_box_bm(0.47, 0.36, 0.37, bevel_width=0.082, segments=2)
    add_bm_to_target(shell, bm, 0, Matrix.Translation((0.0, 0.0, 0.195)))

    visor = create_rounded_box_bm(0.36, 0.048, 0.265, bevel_width=0.022, segments=1)
    add_bm_to_target(visor, bm, 1, Matrix.Translation((0.0, -0.164, 0.195)))

    add_eyes_to_bm(bm, 2, eye_style, visor_y=-0.186)

    if accessory == "gdg_left":
        add_accessory_gdg_left(bm, idx_main=0, idx_white=3, idx_metal=4)
    elif accessory == "gdg_right_idea":
        add_accessory_gdg_right_idea(bm, idx_main=0, idx_white=3, idx_metal=4, idx_bulb=6)
    elif accessory == "headphones":
        add_accessory_headphones(bm, idx_main=0, idx_white=3)
    elif accessory == "cap":
        add_accessory_cap(bm, idx_main=0, idx_white=3)
    elif accessory == "antenna":
        add_accessory_antenna(bm, idx_metal=4, idx_bulb=6)
    elif accessory == "glasses":
        add_accessory_glasses(bm, idx_dark=5)

    return finish_mesh_object("Head", bm, mat_list, location=(0.0, 0.0, 0.55))


def set_key(obj, prop: str, frame: int, value):
    setattr(obj, prop, value)
    obj.keyframe_insert(data_path=prop, frame=frame)


def create_nla_animations(parts: dict):
    """
    Build 5 clean node-transform clips (idle, walk, place, eliminated, win)
    stored as NLA tracks so glTF exports them into Godot's AnimationPlayer.
    """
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

    # 1. idle (frames 0..36, 1.2s loop)
    def anim_idle():
        for f, dz, tilt in [(0, 0.0, 0.0), (18, 0.018, 0.04), (36, 0.0, 0.0)]:
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, dz)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, dz * 1.15)))
            set_key(head, "rotation_euler", f, Euler((tilt, 0, 0)))
            set_key(arm_l, "rotation_euler", f, Euler((0, -dz * 3.0, 0)))
            set_key(arm_r, "rotation_euler", f, Euler((0, dz * 3.0, 0)))

    # 2. walk (frames 0..16, 0.53s snappy loop)
    def anim_walk():
        swing = math.radians(32)
        arm_swing = math.radians(26)
        for f, phase, bob in [(0, 0.0, 0.0), (4, 1.0, 0.03), (8, 0.0, 0.0), (12, -1.0, 0.03), (16, 0.0, 0.0)]:
            set_key(leg_l, "rotation_euler", f, Euler((swing * phase, 0, 0)))
            set_key(leg_r, "rotation_euler", f, Euler((-swing * phase, 0, 0)))
            set_key(arm_l, "rotation_euler", f, Euler((-arm_swing * phase, 0, 0)))
            set_key(arm_r, "rotation_euler", f, Euler((arm_swing * phase, 0, 0)))
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, bob)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, bob * 1.1)))
            set_key(head, "rotation_euler", f, Euler((0.05, 0, phase * 0.06)))

    # 3. place (frames 0..10, quick bomb-drop crouch)
    def anim_place():
        for f, dip, reach in [(0, 0.0, 0.0), (4, -0.055, math.radians(-55)), (10, 0.0, 0.0)]:
            set_key(body, "location", f, base_loc["Body"] + Vector((0, 0, dip)))
            set_key(head, "location", f, base_loc["Head"] + Vector((0, 0, dip)))
            set_key(arm_l, "rotation_euler", f, Euler((reach, 0, 0)))
            set_key(arm_r, "rotation_euler", f, Euler((reach, 0, 0)))

    # 4. eliminated (frames 0..16, knockback)
    def anim_eliminated():
        for f, back, arms in [(0, 0.0, 0.0), (8, math.radians(22), math.radians(-120)), (16, math.radians(15), math.radians(-105))]:
            set_key(head, "rotation_euler", f, Euler((back, 0, math.radians(12) if f > 0 else 0)))
            set_key(arm_l, "rotation_euler", f, Euler((arms, math.radians(25) if f > 0 else 0, 0)))
            set_key(arm_r, "rotation_euler", f, Euler((arms, math.radians(-25) if f > 0 else 0, 0)))

    # 5. win (frames 0..24, joyful jump & cheer loop)
    def anim_win():
        for f, jump, wave in [(0, 0.0, -1.8), (6, 0.10, -2.3), (12, 0.0, -1.8), (18, 0.10, -2.3), (24, 0.0, -1.8)]:
            dz = Vector((0, 0, jump))
            set_key(body, "location", f, base_loc["Body"] + dz)
            set_key(head, "location", f, base_loc["Head"] + dz)
            set_key(arm_l, "location", f, base_loc["ArmL"] + dz)
            set_key(arm_r, "location", f, base_loc["ArmR"] + dz)
            set_key(leg_l, "location", f, base_loc["LegL"] + dz * 0.7)
            set_key(leg_r, "location", f, base_loc["LegR"] + dz * 0.7)
            set_key(arm_l, "rotation_euler", f, Euler((wave, math.radians(20), 0)))
            set_key(arm_r, "rotation_euler", f, Euler((wave, math.radians(-20), 0)))

    push_action("idle", anim_idle)
    push_action("walk", anim_walk)
    push_action("place", anim_place)
    push_action("eliminated", anim_eliminated)
    push_action("win", anim_win)

    # Disable NLA evaluation on the scene so the exported rest pose is the neutral standing pose
    for obj in parts.values():
        if obj.animation_data:
            obj.animation_data.use_nla = False
    reset_pose()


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
    {
        "key": "chr_blue",
        "archetype": "dash",
        "main_hex": "#42A5F5",
        "accent_hex": "#1E88E5",
        "belly_hex": "#D8EEFF",
        "beak_hex": "#F9AB00",
        "eye_hex": "#74E8FF",
    },
    {
        "key": "chr_red",
        "archetype": "gdg_robot",
        "main_hex": "#EA4335",
        "eye_hex": "#FFB74D",
        "eye_style": "happy_arcs",
        "accessory": "gdg_left",
        "white_cuff": True,
    },
    {
        "key": "chr_yellow",
        "archetype": "gdg_robot",
        "main_hex": "#F9AB00",
        "eye_hex": "#FFF176",
        "eye_style": "round",
        "accessory": "gdg_right_idea",
        "white_cuff": False,
    },
    {
        "key": "chr_green",
        "archetype": "android",
        "main_hex": "#3DDC84",
        "accent_hex": "#34A853",
        "eye_hex": "#FFFFFF",
    },
]


def build_one(cfg: dict):
    clear_scene()
    bpy.context.scene.render.fps = 30

    mats = {
        "main": make_material(f"{cfg['key']}_Main", cfg["main_hex"], metallic=0.0, roughness=0.72),
        "accent": make_material(f"{cfg['key']}_Accent", cfg.get("accent_hex", cfg["main_hex"]), metallic=0.0, roughness=0.68),
        "belly": make_material(f"{cfg['key']}_Belly", cfg.get("belly_hex", "#E8F0FE"), metallic=0.0, roughness=0.78),
        "beak": make_material(f"{cfg['key']}_Beak", cfg.get("beak_hex", "#F9AB00"), metallic=0.0, roughness=0.55),
        "visor": make_material(f"{cfg['key']}_Visor", "#161920", metallic=0.10, roughness=0.18),
        "eye": make_material(f"{cfg['key']}_Eye", cfg["eye_hex"], metallic=0.0, roughness=0.30,
                             emission_hex=cfg["eye_hex"], emission_strength=1.35),
        "white": make_material(f"{cfg['key']}_White", "#F5F7FA", metallic=0.0, roughness=0.58),
        "metal": make_material(f"{cfg['key']}_Metal", "#B0B8C4", metallic=0.80, roughness=0.35),
        "dark": make_material(f"{cfg['key']}_Dark", "#20242C", metallic=0.08, roughness=0.45),
        "bulb": make_material(f"{cfg['key']}_Bulb", "#FFE066", metallic=0.0, roughness=0.28,
                              emission_hex="#FFD54F", emission_strength=1.55),
    }

    arch = cfg.get("archetype", "gdg_robot")
    if arch == "dash":
        parts = build_dash_character(mats)
    elif arch == "android":
        parts = build_android_character(mats)
    else:
        parts = {
            "Body": build_body(mats),
            "Head": build_head(cfg["accessory"], cfg["eye_style"], mats),
            "ArmL": build_arm("ArmL", +1.0, mats),
            "ArmR": build_arm("ArmR", -1.0, mats),
            "LegL": build_leg("LegL", +1.0, mats, white_cuff=cfg["white_cuff"]),
            "LegR": build_leg("LegR", -1.0, mats, white_cuff=cfg["white_cuff"]),
        }

    # BombHand marker (in Blender -Y is front -> +Z in Godot)
    bomb_hand = bpy.data.objects.new("BombHand", None)
    bomb_hand.empty_display_type = "PLAIN_AXES"
    bomb_hand.location = (0.0, -0.34, 0.36)
    bpy.context.collection.objects.link(bomb_hand)

    create_nla_animations(parts)

    bpy.context.view_layer.update()
    tris = count_scene_triangles()
    min_co, max_co = compute_bounds()
    width = max_co.x - min_co.x
    depth = max_co.y - min_co.y
    height = max_co.z - min_co.z

    out_path = os.path.join(MODELS_DIR, f"{cfg['key']}.glb")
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
        f"[OK] {cfg['key']}.glb | tris={tris} | "
        f"W={width:.3f} D={depth:.3f} H={height:.3f} | "
        f"minZ={min_co.z:.4f} maxZ={max_co.z:.4f}"
    )


if __name__ == "__main__":
    for cfg in CHARACTERS:
        build_one(cfg)
