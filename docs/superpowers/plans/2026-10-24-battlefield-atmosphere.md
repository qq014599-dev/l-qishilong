# Battlefield Atmosphere Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans for the main integration; delegate the independent mist visual component and read-only review.

**Goal:** Add switchable golden haze, sunlight and ground mist under Ctrl+F3.

**Architecture:** Independent debug addon owns a shallow duplicated Environment preset, shares the unedited authored Sky, and restores original resources/light state on disable. Separate mist/glare/soft glow renderers provide bounded terrain cards and UI-safe screen light. Reuse the shared tuning panel shortcut and pause lifecycle.

**Tech Stack:** Godot 4.5.1 GDScript and Compatibility spatial shaders.

**Spec:** docs/superpowers/specs/2026-10-24-battlefield-atmosphere-design.md

## Global Constraints

Preserve gl_compatibility. Do not edit original fire/dragon/NPC behavior scripts. Default new master off; original resource reference and light values must restore exactly. Both Demo and inherited Scene2 supported. No Git repository exists.

## Review Focus

- Master off must restore authored sky/environment/light and stop mist work.
- Repeated enabling/editing must not compound light brightness or leak nodes/resources.
- Ctrl+F3 must honor shared controller pause and resume across other Debug sections.
- Ground mist must follow terrain and avoid camera-near opaque cards at any viewing angle.
- Both scene reloads must remove old resources and show working controls in the new world.

### Task 1: Reversible preset and Debug integration

Files: scripts/battlefield_atmosphere_debug.gd, demo/Demo.tscn; tests scripts/verify_battlefield_atmosphere.gd.
Interface: set_enabled(bool), set_feature(StringName,bool), apply_setting(StringName,float), reset_settings(). Public enabled/settings, environment_instance, mist. Ctrl+F3 toggles shared panel section battlefield_environment.

- [x] Write test then observe missing-feature failure. Capture hashes of protected source and scene baseline.
- [x] Implement cloned environment preset, independent feature toggles and parameter UI; reuse panel pause lifecycle.
- [x] Test live settings, exact on/off baseline restoration, repeated toggles and original Debug shortcuts.

### Task 2: Terrain-anchored drifting mist

Files: scripts/battlefield_ground_mist.gd, shaders/battlefield_ground_mist.gdshader. Interface setup(world:Node), configure(enabled:bool,settings:Dictionary), advance(delta:float,anchor:Vector3). settings mist_opacity/mist_height/mist_speed. Node3D owns bounded cards and hides/stops on disable; sample FlatGrass/Terrain3D ground.

- [x] Add finite-card and idle/no-updates/terrain-follow checks to integration test.
- [x] Implement independent world mist component; integrate with preset.
- [x] Verify headless lifecycle and graphics shader compilation/appearance.

### Task 3: Visual tuning and regressions

Files: scripts/preview_battlefield_atmosphere.gd, BATTLEFIELD_ATMOSPHERE_GUIDE_CN.md.

- [x] Render identical before/after battlefield camera with 500 soldiers, inspect and tune near/far legibility.
- [x] Render Ctrl+F3 UI, test mountain/flat scene switching, original soldier regression as needed.
- [x] Independent read-only review; resolve important findings. Record exact verification results and hashes.

## Verification / rulings — 2026-10-24

- Missing node test failed first as expected. Full atmosphere test passed headless and then real graphics with `ATMOSPHERE failures=0`, exit0. Covers three enable/disable cycles, resource identity/Sky material preservation, sun restore, feature switches/live settings, bounded24 mist cards, disabled no-work, F3 pause/resume/scroll, F2 interop, both scene switches and retained settings.
- Reviewer found mounted camera's own collider falsely occluding glare. Added actual camera-inside-dragon regression, saw failure, excluded camera ancestor collision RIDs through an assigned local array; test passed. Environment walls remain occluders.
- Graphics preview passed: `ATMOSPHERE_PREVIEW fps=126 cards=24 glare=0.65`; `ATMOSPHERE_RESTORE mean_rgb_error=0.000589`. Small residual comes from still-advancing animation/temporal sampling, while 3D pose/controller positions are held. No new GL texture leakage or shader errors in final run.
- Ruling: retain authored Sky without copies — redundant deep Sky copies produced GLES3 radiance texture leakage. Shallow Environment duplication eliminates it and still protects source values.
- Ruling: use new LDR highlight bloom at layer0 instead of native Environment glow — native glow toggling caused mean restored RGB error~0.0846. Isolated no-glow preview restored~0.00058. Custom glow restores~0.000589 and preserves native flags; this follows user's clarification to prioritize adjustable values over exact visual reconstruction.
- `verify_soldier_fear.gd`: failures=0, 10/100/500 coverage preserved.
- SHA256 check: 13 original fire/dragon/NPC/shared panel/project/environment files match `.atmosphere_work/unchanged-hashes.json`; production existing-file change is Demo.tscn's additional resource/node.
- Final fresh read-only review: no remaining blockers in controls, lifecycle, shared Sky, ground mist, glare or soft glow.
