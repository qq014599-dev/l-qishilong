# Fog Controls

User wants more editable fog values, including concentration and height. Add controls to both Ctrl+F3 and Ctrl+F4, keeping their independent profiles and restoration. Existing mist_height becomes explicitly vertical thickness and supports up to30m; add ground-relative altitude, concentration multiplier, vertical fade, coverage range, noise scale, wind direction, edge feather, native fog brightness and sky influence. Defaults preserve current appearance.

- [x] Observe missing-control test failure.
- [x] Add shared supported values and real shader/geometry mapping, clear cached terrain heights on coverage changes; zero concentration stops mist work.
- [x] Verify F3/F4 controls/restoration, flat and sloped terrain, shader compilation, and existing atmosphere/forest regressions. Update concise guide.

Verification: actual Compatibility graphics run of verify_fog_parameters.gd exit0, FOG_PARAMETERS failures=0. Checks shader rendering, altitude5m/thickness12m, F4 altitude12m and restoration toF3 altitude5m, concentration0 stopping updates, wind90deg, actual fog brightness/sky influence, and terrain resampling on sloped ground for ranges35/140/66. This test requires graphics: headless dummy MultiMesh getters return identity transforms. Existing verify_battlefield_atmosphere.gd and verify_reference_forest.gd both exit0/failures=0. Independent read-only scoped review found no blockers. Defaults keep previous height, coverage, softness and concentration appearance; original dragon/fire/NPC scripts untouched.
