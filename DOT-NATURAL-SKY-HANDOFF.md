# Natural sky — separate stage, 29 December 2026

The previous car and waterfront stage was completed first, with all 32 native suites, import and smoke passing. See DOT-RED-RIVER-HANDOFF.md. The user then requested the exact downloaded Citrus Orchard Road (Pure Sky) panorama instead of a black sky.

## What changed

- Original user-supplied 2048x1024 HDR copied byte-for-byte, SHA-256 b4e5f7d0e7ba17e53d42ee01d2cc5a215d5faea3c703b7911d5cf4fd39a7f541. Source and credits verified with Poly Haven; CC0. See assets/environment/CITRUS-SKY-CREDITS.md.
- City environment now uses BG_SKY with the actual PanoramaSkyMaterial (0.82 energy), AMBIENT_SOURCE_SKY and REFLECTION_SOURCE_SKY. 128-face static sky radiance; dawn-warm fill and lighter regional fog, zero sky fog to expose photographed natural clouds. The scene still has falling rain, city lights and district palette transitions.
- The previous HDR asset and license entries retained; no source assets removed. In particular, all 19 frozen files from the previous car and river stage hash-identical, including the car model, camera, river shaders, derived source geometry and foliage.
- No natural cloud animation is claimed. A dynamically time-driven Godot sky shader forces radiance cubemap updates per frame (official Godot stable sky shader reference: https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html). Given the 8 GB target and no valid isolated FPS measurement, the single photographed static sky is deliberately preferred. Once a valid renderer benchmark exists, evaluate separate visual-only clouds without per-frame IBL updates.

## Evidence

The input HDR is 4,978,718 bytes; Godot imported texture cache is approximately 8 MB. Source upper-sky sample luminance median 1.020, p95 2.665, max 7.680 in linear HDR. The offline CPU preview of the actual source shows partly cloudy sky (approximate tone mapping; not a Godot gameplay screenshot). Runtime headless tests verify image hash, format/dimensions, loaded background and IBL, sky fog, static sky settings, unchanged sky under 600 district updates and correct 22-car chase. Scoped natural_sky 10/10, CPU scene setup 250.19 ms and atmosphere update p95 0.002 ms / max 0.035 ms. GPU throughput and visible gameplay appearance not evaluated. Final second-stage gate: all 33 native suites, asset import and 120-frame headless smoke passed with exit 0 and no ERROR or WARNING in logs (.checks/dot-natural-sky-final). All 19 frozen car/waterfront file hashes still match. The current playable game is ready for the user's independent visual and performance check.

No foreground game, focus changes, downloads or installation. No valid 1080p benchmark. User can reopen the project and check sky/river/car together, including rain contrast, wet street reflections and visual appearance.
