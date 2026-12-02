#!/usr/bin/env python3
"""Blender Python script to procedurally generate all 12 T-11 GLB prop assets
for Bug Bash Arena (Merge Conflict), strictly complying with docs/ASSET_SPEC.md
and STYLE_GUIDE.md.

Usage:
    blender -b -P games/bug-bash-arena/assets/_src/generate_props.py
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ASSETS_DIR = os.path.dirname(SCRIPT_DIR)
MODELS_DIR = os.path.join(ASSETS_DIR, "models")
TEX_PATH = os.path.join(SCRIPT_DIR, "_tmp_tex", "bug_crate_albedo.png")
os.makedirs(MODELS_DIR, exist_ok=True)


def srgb_to_linear(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h, alpha=1.0):
    h = h.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color_hex, metallic=0.0, roughness=0.72,
             emission_hex=None, emission_strength=0.0, image_path=None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_rgba(color_hex)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    if image_path and os.path.exists(image_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        img.pack()
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if emission_hex and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = hex_rgba(emission_hex)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = hex_rgba(emission_hex)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_beveled_box(name, size, center, bevel_width=0.04, mat=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel_width > 0:
        bmesh.ops.bevel(
            bm, geom=bm.edges[:], offset=bevel_width,
            segments=1, affect="EDGES", clamp_overlap=True
        )
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_cylinder(name, radius, depth, center, segments=12, rot=(0, 0, 0), mat=None, radius2=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    r2 = radius if radius2 is None else radius2
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments,
        radius1=radius, radius2=r2, depth=depth
    )
    rot_m = Euler(rot, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_uv_sphere(name, radius, center, u_seg=12, v_seg=8, scale=(1, 1, 1), mat=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_extruded_poly(name, pts_2d, thickness, center, rot=(0, 0, 0), mat=None):
    """Create a clean low-poly 3D extruded shape from 2D (x, y) polygon points."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, -thickness / 2.0)) for (x, y) in pts_2d]
    bm.verts.ensure_lookup_table()
    face = bm.faces.new(verts)
    res = bmesh.ops.extrude_face_region(bm, geom=[face])
    ext_verts = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=Vector((0, 0, thickness)), verts=ext_verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    rot_m = Euler(rot, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    if mat:
        obj.data.materials.append(mat)
    return obj


def add_torus(name, major_r, minor_r, center, maj_seg=16, min_seg=6, rot=(0, 0, 0), mat=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for i in range(maj_seg):
        theta = 2.0 * math.pi * i / maj_seg
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(min_seg):
            phi = 2.0 * math.pi * j / min_seg
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            ring.append(bm.verts.new((r * ct, r * st, minor_r * sp)))
        rings.append(ring)
    for i in range(maj_seg):
        r0 = rings[i]
        r1 = rings[(i + 1) % maj_seg]
        for j in range(min_seg):
            jn = (j + 1) % min_seg
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    rot_m = Euler(rot, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    if mat:
        obj.data.materials.append(mat)
    return obj


def join_objects(objs, final_name):
    if len(objs) == 1:
        objs[0].name = final_name
        return objs[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    active = bpy.context.view_layer.objects.active
    active.name = final_name
    return active


def count_scene_tris():
    total = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            total += len(bm.faces)
            bm.free()
    return total


def scene_bbox():
    mins = [1e9, 1e9, 1e9]
    maxs = [-1e9, -1e9, -1e9]
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            for v in obj.data.vertices:
                w = obj.matrix_world @ v.co
                for i in range(3):
                    mins[i] = min(mins[i], w[i])
                    maxs[i] = max(maxs[i], w[i])
    return (maxs[0] - mins[0], maxs[1] - mins[1], maxs[2] - mins[2]), mins[2]


def export_glb(filename, max_tris=500):
    tris = count_scene_tris()
    size, min_z = scene_bbox()
    out_path = os.path.join(MODELS_DIR, f"{filename}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    kb = os.path.getsize(out_path) / 1024.0
    status = "OK" if tris <= max_tris else "OVER BUDGET!"
    print(f"| `{filename}.glb` | {tris} | {size[0]:.2f}×{size[1]:.2f}×{size[2]:.2f} m | z_min={min_z:.3f} | {kb:.1f} KB | {status} |")
    if tris > max_tris:
        raise RuntimeError(f"{filename}.glb exceeded triangle budget: {tris} > {max_tris}")
    return tris


# ─────────────────────────────────────────────────────────────────
# 1. BLOCKS & CRATE & BOMB
# ─────────────────────────────────────────────────────────────────

def build_blk_wall():
    """Unbreakable inner block: chunky matte dark mechanical keycap / mini server."""
    clear_scene()
    m_base = make_mat("WallDark", "#3C4043", metallic=0.05, roughness=0.72)
    m_top = make_mat("WallTop", "#4D5156", metallic=0.05, roughness=0.68)
    m_led = make_mat("WallLED", "#4285F4", roughness=0.35, emission_hex="#4285F4", emission_strength=1.4)

    # Tapered keycap base
    mesh = bpy.data.meshes.new("Keycap")
    obj = bpy.data.objects.new("Keycap", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if v.co.z > 0:
            v.co.x *= 0.78
            v.co.y *= 0.78
            v.co.z = 0.88
        else:
            v.co.x *= 0.96
            v.co.y *= 0.96
            v.co.z = 0.0
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.05, segments=1, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(m_base)

    # Slight top cap pad + tiny LED indicator on front (-Y)
    cap = add_beveled_box("CapPad", (0.64, 0.64, 0.07), (0, 0, 0.885), bevel_width=0.02, mat=m_top)
    led = add_beveled_box("LED", (0.16, 0.04, 0.05), (0, -0.43, 0.22), bevel_width=0.01, mat=m_led)
    join_objects([obj, cap, led], "blk_wall")
    return export_glb("blk_wall")


def build_blk_border():
    """Arena border wall block: slightly lower solid chamfered curb matching blk_wall."""
    clear_scene()
    m_body = make_mat("BorderDark", "#2E3342", metallic=0.08, roughness=0.72)
    m_trim = make_mat("BorderTrim", "#5F6368", metallic=0.15, roughness=0.62)

    body = add_beveled_box("BorderBody", (0.98, 0.98, 0.68), (0, 0, 0.34), bevel_width=0.045, mat=m_body)
    trim = add_beveled_box("BorderTrim", (0.86, 0.86, 0.10), (0, 0, 0.72), bevel_width=0.025, mat=m_trim)
    join_objects([body, trim], "blk_border")
    return export_glb("blk_border")


def build_blk_bug():
    """Breakable bug crate with embedded 256x256 pixel-beetle albedo texture.
    ASSET_SPEC §5: mesh object MUST be named 'Body'.
    """
    clear_scene()
    m_crate = make_mat("BugCrateMat", "#C99A6B", metallic=0.0, roughness=0.86, image_path=TEX_PATH)

    mesh = bpy.data.meshes.new("Body")
    obj = bpy.data.objects.new("Body", mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((0.92, 0.92, 0.90)), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.045, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.translate(bm, vec=Vector((0, 0, 0.45)), verts=bm.verts)

    # Clean box projection UVs so each main face shows the pixel-beetle stencil cleanly
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u = (co.x / 0.92) + 0.5
                v = (co.y / 0.92) + 0.5
            elif ax >= ay:
                u = (co.y / 0.92) + 0.5
                v = (co.z / 0.90)
            else:
                u = (co.x / 0.92) + 0.5
                v = (co.z / 0.90)
            loop[uv_layer].uv = (max(0.0, min(1.0, u)), max(0.0, min(1.0, v)))

    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(m_crate)
    return export_glb("blk_bug")


def build_blk_server():
    """Sudden-death falling server rack block: dark metallic chassis + red warning LEDs."""
    clear_scene()
    m_chassis = make_mat("ServerChassis", "#202124", metallic=0.55, roughness=0.48)
    m_rail = make_mat("ServerRail", "#80868B", metallic=0.80, roughness=0.35)
    m_vent = make_mat("ServerVent", "#3C4043", metallic=0.10, roughness=0.75)
    m_warn = make_mat("ServerWarnLED", "#EA4335", roughness=0.30, emission_hex="#EA4335", emission_strength=2.2)

    chassis = add_beveled_box("Chassis", (0.94, 0.94, 0.92), (0, 0, 0.46), bevel_width=0.035, mat=m_chassis)
    # 2 top satin-metal rails
    r1 = add_beveled_box("RailL", (0.10, 0.80, 0.05), (-0.32, 0, 0.935), bevel_width=0.01, mat=m_rail)
    r2 = add_beveled_box("RailR", (0.10, 0.80, 0.05), (0.32, 0, 0.935), bevel_width=0.01, mat=m_rail)
    # Front server blade slots (-Y)
    s1 = add_beveled_box("Slot1", (0.74, 0.04, 0.14), (0, -0.46, 0.24), bevel_width=0.008, mat=m_vent)
    s2 = add_beveled_box("Slot2", (0.74, 0.04, 0.14), (0, -0.46, 0.48), bevel_width=0.008, mat=m_vent)
    # Red warning LED bar on front & top
    led_f = add_beveled_box("WarnFront", (0.68, 0.04, 0.08), (0, -0.46, 0.72), bevel_width=0.008, mat=m_warn)
    led_t = add_beveled_box("WarnTop", (0.42, 0.10, 0.03), (0, -0.22, 0.925), bevel_width=0.006, mat=m_warn)

    join_objects([chassis, r1, r2, s1, s2, led_f, led_t], "blk_server")
    return export_glb("blk_server")


def build_bmb_commit():
    """Round commit bomb (~0.70m dia).
    ASSET_SPEC §5:
    - Mesh 'Body' with StandardMaterial3D & emission_enabled = true
    - Node3D (Empty) 'FuseTip' at fuse end
    """
    clear_scene()
    # Dark anthracite/black bomb with subtle metallic sheen; near-zero orange emission keeps
    # emission_enabled=true on import so ArenaView can pulse it without tinting the rest state.
    m_body = make_mat(
        "BombBodyMat", "#2B2F36", metallic=0.35, roughness=0.34,
        emission_hex="#FF8A00", emission_strength=0.002
    )
    m_collar = make_mat("BombCollarMat", "#9AA0A6", metallic=0.80, roughness=0.35)
    m_fuse = make_mat("BombFuseMat", "#E8DEC8", metallic=0.0, roughness=0.90)

    # Main sphere 'Body' (sitting at z=0..0.68)
    body = add_uv_sphere("Body", radius=0.34, center=(0, 0, 0.34), u_seg=14, v_seg=9, mat=m_body)

    # Collar + curved 2-segment fuse as separate mesh 'Fuse' so scaling 'Body' works cleanly
    collar = add_cylinder("Collar", radius=0.11, depth=0.10, center=(0, 0, 0.68), segments=10, mat=m_collar)
    f1 = add_cylinder("Fuse1", radius=0.026, depth=0.14, center=(0.02, 0, 0.78),
                      segments=6, rot=(0, math.radians(18), 0), mat=m_fuse)
    f2 = add_cylinder("Fuse2", radius=0.024, depth=0.12, center=(0.08, 0, 0.87),
                      segments=6, rot=(0, math.radians(48), 0), mat=m_fuse)
    join_objects([collar, f1, f2], "Fuse")

    # Mandatory FuseTip Empty at exact tip of fuse
    tip = bpy.data.objects.new("FuseTip", None)
    tip.empty_display_type = "PLAIN_AXES"
    tip.empty_display_size = 0.08
    tip.location = Vector((0.125, 0.0, 0.91))
    bpy.context.collection.objects.link(tip)

    return export_glb("bmb_commit")


# ─────────────────────────────────────────────────────────────────
# 2. SEVEN POWER-UPS (each <= 0.60m cube, <= 500 tris, NO Google logos)
# ─────────────────────────────────────────────────────────────────

def build_pwr_range():
    """Range+: Stylized cloud + glowing blue signal ring."""
    clear_scene()
    m_cloud = make_mat("PwrCloud", "#FFFFFF", roughness=0.68)
    m_ring = make_mat("PwrBlue", "#4285F4", roughness=0.45, emission_hex="#4285F4", emission_strength=0.6)

    c1 = add_uv_sphere("C1", 0.14, (-0.11, 0, 0.24), u_seg=8, v_seg=6, mat=m_cloud)
    c2 = add_uv_sphere("C2", 0.17, (0.0, 0, 0.28), u_seg=8, v_seg=6, mat=m_cloud)
    c3 = add_uv_sphere("C3", 0.13, (0.12, 0, 0.23), u_seg=8, v_seg=6, mat=m_cloud)
    ring = add_torus("Ring", 0.24, 0.032, (0, 0, 0.26), maj_seg=14, min_seg=6,
                     rot=(math.radians(28), math.radians(-18), 0), mat=m_ring)
    join_objects([c1, c2, c3, ring], "pwr_range")
    return export_glb("pwr_range")


def build_pwr_batch():
    """Batch+: 3 stacked rounded green/white file layers."""
    clear_scene()
    m_green = make_mat("PwrGreen", "#34A853", roughness=0.58, emission_hex="#34A853", emission_strength=0.35)
    m_white = make_mat("PwrWhite", "#F8F9FA", roughness=0.65)

    p1 = add_beveled_box("Layer1", (0.44, 0.40, 0.09), (0, 0, 0.14), bevel_width=0.02, mat=m_green)
    p2 = add_beveled_box("Layer2", (0.44, 0.40, 0.09), (0, 0, 0.28), bevel_width=0.02, mat=m_white)
    p3 = add_beveled_box("Layer3", (0.44, 0.40, 0.09), (0, 0, 0.42), bevel_width=0.02, mat=m_green)
    # Small folder tab on top layer
    tab = add_beveled_box("Tab", (0.18, 0.08, 0.05), (-0.10, 0.14, 0.48), bevel_width=0.01, mat=m_white)
    join_objects([p1, p2, p3, tab], "pwr_batch")
    return export_glb("pwr_batch")


def build_pwr_cache():
    """Cache: Bold 3D yellow lightning bolt."""
    clear_scene()
    m_bolt = make_mat("PwrYellow", "#F9AB00", roughness=0.45, emission_hex="#F9AB00", emission_strength=0.55)
    pts = [
        (0.05, 0.26), (-0.16, -0.02), (-0.01, -0.02),
        (-0.08, -0.26), (0.16, 0.04), (0.01, 0.04),
    ]
    bolt = add_extruded_poly("pwr_cache", pts, thickness=0.14, center=(0, 0, 0.30),
                             rot=(math.radians(90), 0, 0), mat=m_bolt)
    return export_glb("pwr_cache")


def build_pwr_push():
    """Push: Chunky 3D upward arrow + golden speed bar."""
    clear_scene()
    m_blue = make_mat("PwrBlue", "#4285F4", roughness=0.50, emission_hex="#4285F4", emission_strength=0.45)
    m_bar = make_mat("PwrGold", "#FFD14D", roughness=0.45, emission_hex="#F9AB00", emission_strength=0.5)

    pts = [
        (0.0, 0.24), (0.22, 0.02), (0.10, 0.02),
        (0.10, -0.16), (-0.10, -0.16), (-0.10, 0.02), (-0.22, 0.02),
    ]
    arrow = add_extruded_poly("Arrow", pts, thickness=0.14, center=(0, 0, 0.33),
                              rot=(math.radians(90), 0, 0), mat=m_blue)
    bar = add_beveled_box("SpeedBar", (0.28, 0.12, 0.06), (0, 0, 0.09), bevel_width=0.015, mat=m_bar)
    join_objects([arrow, bar], "pwr_push")
    return export_glb("pwr_push")


def build_pwr_firewall():
    """Firewall: Chunky rounded pentagon shield."""
    clear_scene()
    m_outer = make_mat("PwrShieldOut", "#34A853", roughness=0.48, emission_hex="#34A853", emission_strength=0.4)
    m_inner = make_mat("PwrShieldIn", "#FFFFFF", roughness=0.55)

    outer_pts = [
        (0.0, 0.26), (0.22, 0.16), (0.19, -0.09),
        (0.0, -0.25), (-0.19, -0.09), (-0.22, 0.16),
    ]
    inner_pts = [(x * 0.65, y * 0.65) for (x, y) in outer_pts]
    s_out = add_extruded_poly("ShieldOut", outer_pts, thickness=0.12, center=(0, 0, 0.30),
                              rot=(math.radians(90), 0, 0), mat=m_outer)
    s_in = add_extruded_poly("ShieldIn", inner_pts, thickness=0.15, center=(0, 0, 0.30),
                             rot=(math.radians(90), 0, 0), mat=m_inner)
    join_objects([s_out, s_in], "pwr_firewall")
    return export_glb("pwr_firewall")


def build_pwr_deploy():
    """Deploy: Chunky toy rocket."""
    clear_scene()
    m_body = make_mat("RocketBody", "#FFFFFF", roughness=0.55)
    m_red = make_mat("RocketRed", "#EA4335", roughness=0.55)
    m_win = make_mat("RocketWin", "#4285F4", roughness=0.25, emission_hex="#4285F4", emission_strength=0.6)
    m_fire = make_mat("RocketFire", "#FF6D00", roughness=0.40, emission_hex="#FF6D00", emission_strength=1.4)

    body = add_cylinder("Body", radius=0.11, depth=0.26, center=(0, 0, 0.28), segments=10, mat=m_body)
    nose = add_cylinder("Nose", radius=0.11, radius2=0.015, depth=0.14, center=(0, 0, 0.48), segments=10, mat=m_red)
    flame = add_cylinder("Flame", radius=0.01, radius2=0.075, depth=0.10, center=(0, 0, 0.10), segments=8, mat=m_fire)
    win = add_uv_sphere("Win", 0.055, (0, -0.095, 0.31), u_seg=8, v_seg=6, mat=m_win)

    fins = []
    for k in range(3):
        ang = math.radians(k * 120 + 30)
        fx, fy = math.cos(ang) * 0.13, math.sin(ang) * 0.13
        fin = add_beveled_box(f"Fin{k}", (0.10, 0.03, 0.14), (0, 0, 0), bevel_width=0.008, mat=m_red)
        fin.rotation_euler = (0, 0, ang)
        fin.location = (fx, fy, 0.19)
        bpy.context.view_layer.update()
        fins.append(fin)

    join_objects([body, nose, flame, win] + fins, "pwr_deploy")
    # Apply slight jaunty rocket tilt around Y
    obj = bpy.data.objects["pwr_deploy"]
    obj.rotation_euler = (0, math.radians(-14), 0)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return export_glb("pwr_deploy")


def build_pwr_hotfix():
    """Hotfix (bad): Crossed red-and-white warning patch/bandage."""
    clear_scene()
    m_red = make_mat("HotfixRed", "#EA4335", roughness=0.50, emission_hex="#EA4335", emission_strength=0.55)
    m_white = make_mat("HotfixWhite", "#FFFFFF", roughness=0.65)
    m_warn = make_mat("HotfixWarn", "#F9AB00", roughness=0.45, emission_hex="#F9AB00", emission_strength=0.7)

    b1 = add_beveled_box("Bar1", (0.46, 0.12, 0.15), (0, 0, 0), bevel_width=0.02, mat=m_red)
    b1.rotation_euler = (0, math.radians(45), 0)
    b1.location = (0, 0, 0.30)

    b2 = add_beveled_box("Bar2", (0.46, 0.12, 0.15), (0, 0, 0), bevel_width=0.02, mat=m_white)
    b2.rotation_euler = (0, math.radians(-45), 0)
    b2.location = (0, 0, 0.30)

    core = add_beveled_box("Core", (0.16, 0.15, 0.16), (0, 0, 0.30), bevel_width=0.02, mat=m_warn)
    bpy.context.view_layer.update()
    join_objects([b1, b2, core], "pwr_hotfix")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return export_glb("pwr_hotfix")


def main():
    print("\n| Dosya | Üçgen | Boyut (X×Y×Z) | Taban | Dosya Boyutu | Durum |")
    print("| --- | --- | --- | --- | --- | --- |")
    build_blk_wall()
    build_blk_border()
    build_blk_bug()
    build_blk_server()
    build_bmb_commit()
    build_pwr_range()
    build_pwr_batch()
    build_pwr_cache()
    build_pwr_push()
    build_pwr_firewall()
    build_pwr_deploy()
    build_pwr_hotfix()
    print("\nAll 12 GLB models generated successfully.")


if __name__ == "__main__":
    main()
