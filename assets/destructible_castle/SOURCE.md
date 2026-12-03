# Fortress source

User-provided source: `I:/demo/模型/城堡散件/source/fortress.fbx`; matching BaseColor and Normal images from its sibling `textures` folder. Original source files remain unchanged.

Selected meshes 2, 3, 7, 9 and 10 form the runtime castle. Mesh 18 is also converted for reuse. Local FBX orientation and scale are baked, triangle positions/normals/UVs are clipped into 2.6m cells, and internal cut faces are closed with a stone material. Repeated modules share mesh and material resources. Selected source textures above 2048 pixels are resampled to 2048 for the runtime assets; normal maps and original UV layout are retained.

`library.res` references the converted meshes and shared materials. `modules.json` is an inspection manifest, not a runtime dependency. Conversion entry: `res://tools/build_castle.gd`. No additional asset rights or license are asserted by this conversion.
