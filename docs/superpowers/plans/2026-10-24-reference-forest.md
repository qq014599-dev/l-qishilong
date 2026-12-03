# Reference Forest Implementation Plan

Goal: Import the actual beech tree/texture assets from the user-provided godot-volumetrics-test project and expose a separate Ctrl+F4 forest/lighting section. Preserve current gl_compatibility and original dragon/fire/NPC behavior.

Design decision: Original reference uses Forward+ FogVolume. Keep current renderer and adapt its warm fog/low sun/shaft atmosphere using existing reversible F3 effects plus new world-space light shafts. User previously prioritized adjustable values over an exact visual copy. Actual tree geometry/materials are bundled locally with original source/attribution records. No dependency on external project at runtime.

Architecture: reference_forest.gd owns fixed terrain-anchored batched trees with a central battlefield clearing; reference_forest_debug.gd handles settings/session/Ctrl+F4 and world light shafts. Add an external profile API to battlefield_atmosphere_debug.gd: F4 atmosphere overrides F3 rendering while active, leaving F3 settings untouched; removal re-applies current F3 settings. No two controllers independently writing the same sun/environment.

Files: assets/reference_forest/beech_tree.res + license/attribution; scripts/reference_forest.gd, reference_forest_debug.gd, forest_light_shafts.gd; shaders/forest_light_shafts.gdshader; Demo.tscn addon node; additive external profile API in battlefield_atmosphere_debug.gd.

- [x] Failing behavior verification; inspect/import self-contained original tree asset.
- [x] Deterministic batched trees, count/scale/spacing/inner-outer radius/seed, terrain heights, explicit relocation and optional shadows/collision. Default off.
- [x] F4 settings/shortcut with shared panel lifecycle, reference light profile, world-space shafts, clean F3 restoration and session scene switching.
- [x] Real graphics/UI preview and lifecycle/terrain/count/stack regressions. Fresh independent review; fix important findings; record final evidence.

Verification — 2026-10-24:

- Initial verification failed for missing ReferenceForestDebug as expected.
- Original beech asset imported using the reference project's own resource resolution; embedded3 image textures,3 material surfaces; mesh bounds height13.13713m. ResourceLoader reports zero external dependencies for the local bundled asset.
- verify_reference_forest.gd: headless and real Compatibility graphics runs exit0, failures=0. Counts20/200/600 exactly; stable layouts, central clearing, flat/mountain root height, original texture retention, source material isolation, optional collision pool and hiding, F3/F4 priority both enable orders, F4 shortcut/scroll/controller restore, both scene reloads/session restore.
- verify_battlefield_atmosphere.gd after external-profile integration: exit0, ATMOSPHERE failures=0; original F3 behavior retained.
- Real forest preview:200 trees +500 soldiers, one observed sample45fps; overview/near forest/Debug screenshots inspected. No shader compilation, texture loading or new GL resource errors. This is a visual check, not a guaranteed performance figure.
- Independent read-only review: no P1/P2. Minor region-edge NaN risk in light-shaft terrain offset fixed with valid tree-root-height fallback; mountain shaft finite-transform assertion passed.
- Protected-source SHA256:13 original dragon/fire/NPC/shared panel/project/authored environment files unchanged. Existing production modifications limited to Demo's addon resource/node and F3's additive effective-profile API/notice.
- User-facing parameters remain the priority; no Forward+ switch, source grass addon or scene/player controller was imported. Guide: REFERENCE_FOREST_GUIDE_CN.md; attribution/license beside asset.
