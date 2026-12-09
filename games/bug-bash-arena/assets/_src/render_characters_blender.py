"""Render a studio lineup of the 4 exported v2 character GLBs using Blender Cycles CPU."""
import math
import os
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "models"))
OUT_PATH = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "concepts", "v2", "characters_3d_lineup.png"))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.render.resolution_x = 1280
scene.render.resolution_y = 640
scene.render.filepath = OUT_PATH

# Soft studio world
world = bpy.data.worlds.new("Studio")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.84, 0.86, 0.90, 1.0)
bg.inputs["Strength"].default_value = 0.85

# Floor plane
bpy.ops.mesh.primitive_plane_add(size=14.0, location=(0, 0, 0))
fl = bpy.context.active_object
fmat = bpy.data.materials.new("Floor")
fmat.use_nodes = True
fmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.76, 0.78, 0.82, 1.0)
fmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
fl.data.materials.append(fmat)

# Key & rim lights
bpy.ops.object.light_add(type="AREA", location=(-2.5, -3.5, 4.2))
key = bpy.context.active_object
key.data.energy = 160.0
key.data.size = 3.0
key.rotation_euler = (math.radians(48), 0, math.radians(-32))

bpy.ops.object.light_add(type="AREA", location=(3.0, 2.5, 3.0))
rim = bpy.context.active_object
rim.data.energy = 90.0
rim.data.size = 2.5
rim.rotation_euler = (math.radians(-45), 0, math.radians(140))

# Import all 4 GLBs side by side
items = [
    ("chr_blue.glb", -1.65),
    ("chr_green.glb", -0.55),
    ("chr_red.glb", 0.55),
    ("chr_yellow.glb", 1.65),
]
for fname, x in items:
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, fname))
    added = set(bpy.context.scene.objects) - before
    holder = bpy.data.objects.new(f"Holder_{fname}", None)
    bpy.context.collection.objects.link(holder)
    holder.location = (x, 0.0, 0.0)
    holder.rotation_euler = (0.0, 0.0, math.radians(16))
    for o in added:
        if o.animation_data:
            o.animation_data.use_nla = False
        if o.parent is None:
            o.parent = holder

# Camera
cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 45.0
cam_obj = bpy.data.objects.new("Cam", cam_data)
bpy.context.collection.objects.link(cam_obj)
scene.camera = cam_obj
cam_obj.location = Vector((0.0, -5.8, 1.85))
direction = Vector((0.0, 0.0, 0.62)) - cam_obj.location
cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

bpy.ops.render.render(write_still=True)
print("RENDERED:", OUT_PATH)
