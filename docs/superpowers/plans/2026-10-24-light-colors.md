# Independent Light Colors

User requested editable light colors. Existing sun_color controlled sun/glare/shafts together. Retain sun control with clear label; add rays_color and glow_color in F3/F4 and beam_color for F4 world shafts. White glow tint preserves source highlights by default, and default ray/shaft colors match their prior sunlight colors. Reuse existing color pickers, session storage and F4 profile restoration.

- [x] Observe missing independent-color control failure in verify_light_colors.gd.
- [x] Wire color pickers to actual sun, glare shader, world shaft shader and new glow-tint uniform without tinting the base screen image.
- [x] Run real Compatibility graphics verification: LIGHT_COLORS failures=0, exit0; checks independent RGB updates, F4 override, restoration of all F3 light colors, and authored sunlight restoration after disabling effects. Shader draw passes exercised; no new rendering errors.
- [x] Update F3/F4 guides. Original fire, dragon and NPC behavior unchanged.
