"""Run from repo root: blender -b -t 2 -P game/labs/benchmark/art/build_soldier_lod.py"""
from pathlib import Path
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
root = Path.cwd()
bpy.ops.import_scene.gltf(filepath=str(root / "assets/soldiers/paladin.glb"))
model, = (obj for obj in bpy.context.scene.objects if obj.type == "MESH")
bpy.context.view_layer.objects.active = model
model.select_set(True)
# Preserve loop UVs, but weld duplicated position vertices so decimation
# can simplify the silhouette along UV seams rather than breaking it apart.
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.000015)
bpy.ops.object.mode_set(mode="OBJECT")
model.data.materials.clear()  # The benchmark binds the existing paladin albedo.
decimate = model.modifiers.new("Marching soldier: 1050 triangles", "DECIMATE")
decimate.ratio = min(1.0, 1050.0 / len(model.data.polygons))
decimate.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=decimate.name)
model.name = "Paladin_Army_LOD"
print("Army LOD triangles:", len(model.data.polygons))
bpy.ops.export_scene.gltf(
    filepath=str(root / "game/labs/benchmark/art/paladin_army.glb"),
    export_format="GLB",
    export_texcoords=True,
    export_normals=True,
    export_materials="NONE",
    export_animations=False,
)
