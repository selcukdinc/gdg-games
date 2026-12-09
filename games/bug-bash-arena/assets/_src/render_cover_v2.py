"""Render the Merge Conflict v2.0 3D Hero Cover in Blender Cycles (1280x720)
featuring all 4 new v2.0 characters + bomb + gift & magma crates on a festive arena stage.
Outputs:
  - games/bug-bash-arena/assets/_src/cover_v2_raw.png
"""
import math
import os
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "models"))
OUT_RAW = os.path.join(SCRIPT_DIR, "cover_v2_raw.png")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 32
scene.cycles.use_denoising = False
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.filepath = OUT_RAW

# Vibrant twilight-indigo studio sky gradient
world = bpy.data.worlds.new("CoverWorld")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.09, 0.14, 0.28, 1.0)
bg.inputs["Strength"].default_value = 0.75

# Checkered beveled diorama arena floor
def make_mat(name, col, rough=0.65, metal=0.0, em=None, em_s=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if em and em_s > 0:
        bsdf.inputs["Emission Color"].default_value = (*em, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_s
    return m

m_a = make_mat("TileA", (0.88, 0.92, 0.97), 0.72)
m_b = make_mat("TileB", (0.72, 0.80, 0.90), 0.72)
m_glow = make_mat("RimGlow", (0.26, 0.52, 0.96), 0.4, em=(0.26, 0.52, 0.96), em_s=1.8)

for gx in range(-4, 5):
    for gy in range(-3, 4):
        bpy.ops.mesh.primitive_cube_add(size=0.95, location=(gx, gy, -0.05))
        ob = bpy.context.active_object
        ob.scale = (1.0, 1.0, 0.1)
        ob.data.materials.append(m_a if (gx + gy) % 2 == 0 else m_b)

# Glowing accent strip behind heroes
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 3.6, 0.05))
st = bpy.context.active_object
st.scale = (9.0, 0.12, 0.08)
st.data.materials.append(m_glow)

# Studio 3-point lighting
bpy.ops.object.light_add(type="AREA", location=(-3.2, -4.5, 4.8))
key = bpy.context.active_object
key.data.energy = 320.0
key.data.size = 3.5
key.data.color = (1.0, 0.95, 0.86)
key.rotation_euler = (math.radians(48), 0, math.radians(-30))

bpy.ops.object.light_add(type="AREA", location=(4.0, 3.0, 3.5))
rim = bpy.context.active_object
rim.data.energy = 240.0
rim.data.size = 3.0
rim.data.color = (0.45, 0.78, 1.0)
rim.rotation_euler = (math.radians(-42), 0, math.radians(138))

bpy.ops.object.light_add(type="POINT", location=(0.0, -0.6, 1.1))
fill = bpy.context.active_object
fill.data.energy = 65.0
fill.data.color = (1.0, 0.55, 0.15)


def place_glb(fname, loc, rot_z_deg=0.0, scale=1.0):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, fname))
    added = set(bpy.context.scene.objects) - before
    holder = bpy.data.objects.new(f"H_{fname}", None)
    bpy.context.collection.objects.link(holder)
    holder.location = loc
    holder.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    holder.scale = (scale, scale, scale)
    for o in added:
        if o.animation_data:
            o.animation_data.use_nla = False
        if o.parent is None:
            o.parent = holder


# 4 Hero Characters in dynamic V-formation!
place_glb("chr_blue.glb", (-1.55, -0.25, 0.0), rot_z_deg=20, scale=1.22)
place_glb("chr_red.glb", (-0.52, -0.55, 0.0), rot_z_deg=8, scale=1.18)
place_glb("chr_yellow.glb", (0.55, -0.50, 0.0), rot_z_deg=-10, scale=1.18)
place_glb("chr_green.glb", (1.58, -0.20, 0.0), rot_z_deg=-22, scale=1.24)

# Foreground glowing bomb + themed crates in background
place_glb("bmb_commit.glb", (0.0, -1.25, 0.0), rot_z_deg=15, scale=1.05)
place_glb("blk_gift.glb", (-2.6, 1.1, 0.0), rot_z_deg=12, scale=1.0)
place_glb("blk_gift.glb", (-1.9, 1.9, 0.0), rot_z_deg=-8, scale=1.0)
place_glb("blk_magma_crate.glb", (2.6, 1.1, 0.0), rot_z_deg=-14, scale=1.0)
place_glb("blk_magma_crate.glb", (1.9, 1.9, 0.0), rot_z_deg=10, scale=1.0)
place_glb("blk_bug.glb", (0.0, 1.9, 0.0), rot_z_deg=4, scale=1.0)

# Hero low-angle dynamic camera with generous framing for flame crown & Meet camera
cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 36.0
cam_obj = bpy.data.objects.new("Cam", cam_data)
bpy.context.collection.objects.link(cam_obj)
scene.camera = cam_obj
cam_obj.location = Vector((0.0, -5.85, 2.35))
direction = Vector((0.0, -0.10, 0.78)) - cam_obj.location
cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

bpy.ops.render.render(write_still=True)
print("RENDERED COVER:", OUT_RAW)
