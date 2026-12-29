# Heist Drift — red car, recurring opposing police and corrected source waterfront

29 December 2026. User asked for actual downloaded sources, not visual substitutes, then asked to complete these tasks before touching the new sky. Sky remained unchanged until the full first-stage checks passed; the separate sky handoff follows. No foreground game, graphical benchmark, or listening run; no new download or install. Existing chase, damage rules, collision graph, and source rights notices retained.

## Vehicles and camera

- Original downloaded LaFerrari 2013 concept restyled (zenox3d) adaptation has all 26 source mesh instances and four wheel assemblies; existing coupe.glb retained byte-for-byte. Cherry red lacquer, no fabricated add-on wing, side trim or rear light strip. Original source lights remain. See assets/VEHICLE-APPEARANCE.md for hashes and rights.
- New closer chase camera gives +24.34% projected width at ready and +27.91% driving 20 m/s, with full bounding projection in 1920×1080 view. Physical size/collision unchanged. Q/E inspect left/right, Shift look behind, each uses protected camera sweep.
- All current procedural police painted black and white. New requested police asset not present in Downloads at time of checking. Existing uncleared fan art stays excluded.

## Recurring opposing police

Earlier source work introduced eight rotating forward reserves within the continuing 20 mobile plus two parked units. Cars follow physical lanes after dispatch and rotate into legal upcoming streets, with 3.5-second pacing and conservative road visibility distances, not instant visible teleports. Native measured strict opposite-direction pass events on straight 120-second test increased from 3 to 14, max gap 112.88 to 16.53 seconds; damage remained 26.57%. Turning 120-second route increased 0 to 6 events (max gap 33 seconds), eight legs. Actual gameplay regression showed 102.18 seconds / 50 genuine police hits before capture. These are deterministic software scenarios, not a difficulty or player guarantee.

## Actual Blender environment

The prior river appeared flat because its raw source plane was exported without the Ocean modifier. The corrected asset safely bakes original Ocean geometry and source bank modifiers, separate near/far LODs, no script execution. Actual downloaded trees have proper leaf and bark surfaces with denser original leaf components; actual downloaded grass forms denser source clusters. Three directly adjacent waterfront lots use the imported meshes and existing road boundary. Original bank texture provenance remains uncertain, so surface finish is locally generated; no claim of identical Blender rendering. See environment credits, asset manifest and source test logs.

Native opening-camera audit: 3 actual water parts, 6 bank parts, 6 actual source tree instances, 135 grass clusters; actual mesh sample projection at ready and three subsequent positions [3,7,1,2] after bank occlusion; side-look Q sees four unobstructed actual surface samples. Car source audit 15/15, opening 12/12.

## Verification

All 32 native regression suites, import and 120-frame headless smoke passed via HEIST_CHECK_DIR=.checks/dot-red-river-final bash tools/check.sh (exit 0; no ERROR or WARNING in logs). Source waterfront 14/14, environment pack 14/14, scenic world 11/11. Source water near 2,048 triangles, total river 5,022 tris, LOD 2,632; near trees 15,992 each with 12,000 leaf triangles. Peak streamed near environment 345,173 triangles / 127 nodes, tile crossing CPU p95 0.686 ms in final run (0.964 ms in scoped run); scenic world 355,233 peak imported triangles, 284,544 loaded far indexed triangles and zero placement violations on 12,673 near and 288,107 far placements; 56 teleport audit p95 16.741 ms (17.678 ms in scoped run). Actual chase CPU tick plus sync p95 1.606 ms (max 6.264 ms). These headless CPU figures are not GPU frame rate. Actual game appearance, lighting, native-render performance, sound and human difficulty are not verified. A source-only asset preview is not a rendered Godot gameplay shot. No valid 1080p benchmark. User needs to test the stable build independently; do not launch or take focus without explicit approval.
