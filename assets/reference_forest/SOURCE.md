# Imported reference assets

Source supplied by the user: `I:/demo/特效/godot-volumetrics-test-main/godot-volumetrics-test-main`.

Project: Steveplays28 / godot-volumetrics-test. Its README credits *27 Vegetation 3d Assets* by L4M0S for vegetation. The Collada source identifies Michael Betke as original model author. The supplied project's CC0 license is preserved in SOURCE_LICENSE.txt.

beech_tree.res contains the actual `resources/models/beech_a.res` geometry and its beech leaf/bark diffuse and bark normal textures. Textures are embedded ImageTextures, so runtime does not depend on the source project's paths/import cache. Original custom leaf materials were adapted to alpha cutout materials; the game applies a compatible wind shader at runtime.

The reference main scene uses FogVolume density0.1, warm yellow albedo/pink emission and a15-degree sun. Current game keeps gl_compatibility: F4 adapts its atmosphere with distance/ground mist, reversible low sun, highlight glow and world-space shaft cards. It does not import the source's player controller, grass addon or 81,052 grass instances.
