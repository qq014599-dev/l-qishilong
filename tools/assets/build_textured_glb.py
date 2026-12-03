import argparse
import sys
from pathlib import Path

import bpy


def arguments():
    values = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", required=True)
    parser.add_argument("--textures", required=True)
    parser.add_argument("--output-blend", required=True)
    parser.add_argument("--output-glb", required=True)
    parser.add_argument("--action-list", required=True)
    return parser.parse_args(values)


def find_texture(root: Path, name: str) -> Path:
    matches = list(root.rglob(name))
    if not matches:
        raise FileNotFoundError(f"Texture not found: {name}")
    return matches[0]


def load_image(root: Path, name: str, non_color=False):
    image = bpy.data.images.load(str(find_texture(root, name)), check_existing=True)
    if non_color:
        image.colorspace_settings.name = "Non-Color"
    image.pack()
    return image


def image_node(nodes, image, label, x, y):
    node = nodes.new("ShaderNodeTexImage")
    node.image = image
    node.label = label
    node.name = label
    node.location = (x, y)
    return node


def build_eye(material, textures: Path):
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (520, 0)
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (220, 0)
    shader.inputs["Roughness"].default_value = 0.28
    shader.inputs["Metallic"].default_value = 0.05
    eye = image_node(nodes, load_image(textures, "T_Eye.png"), "Eye Albedo", -320, 80)
    links.new(eye.outputs["Color"], shader.inputs["Base Color"])
    links.new(eye.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 0.12
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])


def build_body(material, textures: Path):
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (620, 0)
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (320, 0)
    shader.inputs["Roughness"].default_value = 0.52
    shader.inputs["Metallic"].default_value = 0.08

    albedo = image_node(nodes, load_image(textures, "T_Irval_The_Wyven_Albedo_Grey.png"), "Body Albedo", -520, 180)
    normal = image_node(nodes, load_image(textures, "T_Irval_The_Wyven_Normal.png", True), "Body Normal", -520, -120)
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.location = (-80, -120)
    normal_map.inputs["Strength"].default_value = 0.85
    links.new(albedo.outputs["Color"], shader.inputs["Base Color"])
    links.new(normal.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])

    # Keep auxiliary maps packed into the Blend file for later material tuning.
    image_node(nodes, load_image(textures, "T_Irval_The_Wyven_AO.png", True), "Body AO", -520, -360)
    image_node(nodes, load_image(textures, "T_Irval_The_Wyven__MSmoothness_1.png", True), "Body Metallic Smoothness", -520, -580)


def main():
    args = arguments()
    source_blend = Path(args.blend)
    texture_root = Path(args.textures)
    output_blend = Path(args.output_blend)
    output_glb = Path(args.output_glb)
    action_list = Path(args.action_list)
    output_blend.parent.mkdir(parents=True, exist_ok=True)
    output_glb.parent.mkdir(parents=True, exist_ok=True)
    action_list.parent.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.open_mainfile(filepath=str(source_blend))
    eye = bpy.data.materials.get("MI_Eye_Yellow")
    body = bpy.data.materials.get("MI_Wyvern_Realistic_Grey")
    if eye is None or body is None:
        raise RuntimeError("Expected Irval eye/body materials were not found")
    build_eye(eye, texture_root)
    build_body(body, texture_root)

    # Godot's glTF importer internally creates a clip named WD_C_Sleep while
    # processing this particular source action. Give the original base clip a
    # unique name so a clean import does not report an AnimationLibrary clash.
    sleep_action = bpy.data.actions.get("WD_C_Sleep")
    if sleep_action is not None:
        sleep_action.name = "WD_C_Sleep_Base"

    actions = sorted(action.name for action in bpy.data.actions)
    action_list.write_text("\n".join(actions) + "\n", encoding="utf-8")
    bpy.ops.wm.save_as_mainfile(filepath=str(output_blend))
    bpy.ops.export_scene.gltf(
        filepath=str(output_glb),
        export_format="GLB",
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_anim_single_armature=True,
        export_bake_animation=True,
        export_force_sampling=True,
        export_def_bones=True,
        export_leaf_bone=False,
        export_morph=True,
        export_morph_animation=True,
        export_reset_pose_bones=True,
    )
    print(f"TEXTURED_EXPORT actions={len(actions)} glb={output_glb}")


if __name__ == "__main__":
    main()
