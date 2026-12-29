# Heist Drift • Open Asphalt continuation

Work inside ~/projects/HeistDrift. Base bbfd648, first release 8521b02, then expanded inbound response on main. The prior cargo, traffic and night-city guides describe archived modes. The live game is solo survival on dry rolling asphalt. No finish line. A longer time is better. Only full collision damage from police ends a run. Session best lasts until exit.

## Current release b2fd721 • inbound pursuit

Pushed to main. [Pages deployment](https://github.com/Hackhash07/HeistDrift/actions/runs/52492618832) was running at save time. Confirm its result before assuming the site updated. Earlier 36-car results below are historical.

- ai/containment.gd adds 84 staggered opposing vehicles and 36 flank units to the 36 core police. Their courses use sightings and projected movement. The inbound stream holds its final line inside 40 m and recycles distant units outside 550 m at both ends. Flank vehicles can still pace the player. ai/squad.gd uses broad-phase collision sorting and reduces repeat-hit protection at low speed. art/patrol_lod.gd and game/main.gd simplify distant cars.
- HUD AHEAD requires over 12 m forward within 230 m. ONCOMING also requires police velocity over 5 m/s against the heading and over 4 m/s toward the player. Neither guarantees visibility. tests/coverage.gd recorded minimum ahead counts of 26 straight, 32 weaving, 16 drifting and 15 reactive. Straight and weave maintained ten inbound after 0.35 s. Reactive turns had up to 2.63 s with zero inbound and 20.48 s below ten inbound. Longest gap without any police within 55 m across profiles was 0.183 s. Next priority is a crossing attack from the flanks on direction changes without forcing unavoidable hits.
- Native import passed. approach 36, coverage 22 and plain_asphalt 18 passed with zero failures. Straight full throttle first hit at 3.75 s and capture at 35.10 s, both timed dodges clean for 6 s. Slow capture at 36.22 s after 102 hits. Reactive steering survived 120 s with 59.53% damage. Scripted only. Rendered capture confirmed the damage end screen and saved desktop and three portrait sizes. Earlier full suite and audio checks predate this expansion. Phone, current web play, human balance and final audio unverified.
- Isolated foreground Apple M2 Metal 4 Forward+, VSync 1, 1920×1080 scale 1.0, 120 warmup frames then 1,800 post-draw intervals, scripted drift, one simulation step per frame. 156 active, 0 focus losses, 1 hit, 16% damage. 59.97 FPS, mean 16.675 ms, median 16.664, p95 17.492, p99 20.296, max 34.581, two over 33.33 ms. At least 14 ahead, minimum 8 projected in camera, 1,296 frames with ten projected, longest shortfall 2.35 s. Projection does not test occlusion. At least one police car within 55 m every frame.

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
D=.checks/drive-final-wave
mkdir -p "$D" .checks/drive-detail
"$G" --headless --path . --log-file "$D/import.log" --import
for t in approach coverage plain_asphalt; do
  "$G" --headless --path . --log-file "$D/$t.log" --script "res://tests/$t.gd" || break
done
"$G" --path . --log-file "$D/render.log" --script res://tests/asphalt_render_capture.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/drive-detail/final156.log --script res://tests/asphalt_benchmark.gd -- --drift-stress --half-minute
```

## Play and reproduce

Open [Pages](https://hackhash07.github.io/HeistDrift/) or use Godot 4.8.stable.official.6b1d9928d. Hold W/Up or S/Down to accelerate or brake then reverse. Use A/D or arrows to turn. Space initiates drift, release and countersteer. Hold Shift to look behind and Q/E to look sideways. Tab opens radar, F3 debugging, M mute, R reset, Esc exit. On a phone hold GO and steer with another finger. Brake cancels GO while both are held. DRIFT and REAR are independent. Oncoming cues are car-relative. The gold ring marks a cruiser committed to a predicted crossing. Move off the predicted line and avoid contact to score a clean dodge.

Run commands from the project root. Ask first before future foreground game, recording or benchmark runs. Do not overlap a user's game. Keep .checks and .tools private.

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p .checks/drive-detail .checks/drive-release .checks/drive-intercept
"$G" --headless --path . --log-file .checks/drive-release/import.log --import
"$G" --path .
HEIST_CHECK_DIR=.checks/drive-full bash tools/check.sh
for t in rolling_dynamics approach coverage dry_tire_physics plain_asphalt_pbr dry_tire_effects dry_tire_scene plain_front_waves manual_steering plain_large_fleet chase_touch road_profile road_surface road_contact plain_asphalt; do
  "$G" --headless --path . --log-file ".checks/drive-release/$t.log" --script "res://tests/$t.gd" || break
done
"$G" --path . --log-file .checks/drive-intercept/render.log --script res://tests/asphalt_render_capture.gd
"$G" --path . --log-file .checks/drive-detail/listen.log --script res://tests/listen.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/drive-detail/benchmark.log --script res://tests/asphalt_benchmark.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/drive-detail/stress.log --script res://tests/asphalt_benchmark.gd -- --drift-stress
```

## First release 8521b02 • historical changes and results

- ai/line_intercept.gd and ai/squad.gd detect sustained predictable velocity using actual sightings. One existing oncoming unit at 82–119 m commits to a fixed target. It cannot follow a last-second swerve through its lock. Reuse waits four seconds after the crossing. Late-run wave scheduling shortens from 2.0 to 1.72 s for low-damage survivors. Original physical contact limits, 36 mobile units, observation and radio logic remain. Some distant units recycle beyond 550 m. No claim that all are nearby.
- game/hud.gd shows the threat bearing, intercept cue and dodge result. Corrected reversed left/right on portrait radar and occluded drift label. game/chase_touch.gd and game/main.gd move portrait utilities below the road and adjust short-screen lens by speed. game/chase_camera.gd adds drift clearance and slight impact recoil.
- game/car.gd and game/run.gd use an arcade brake/turn budget, body heave estimated from terrain curvature and scored panel wear. Grade affects presentation and contact. The horizontal model does not integrate gravity down slopes. art/vehicle.gd limits loaded suspension travel, rotates wheels by inner/outer travel, animates police bar materials and culls distant lettering, pipes and hub detail. art/coupe.gd and art/coachwork.gdshader separate paint, glass and localized scuffing. No structural deformation.
- art/daylight_sky.gdshader grades the existing HDR panorama. art/plain_asphalt.gdshader mixes two rotated photographic scales, roughness, patch edges, fissures and underbody occlusion. art/dry_road_terrain.gd tones down glaring stones. art/dry_tire_effects.gd and art/dry_rubber_mark.gdshader emit hard-brake grit and fade rubber after 5–13 s. Original surface and bounded pools remain. Touch mode uses a shorter single shadow cascade.
- game/sound.gd uses original procedural audio, three pitched siren patterns, four spatial slots, power cuts at shifts, load and slip response, road grit and impact-dependent pitch. No downloaded sounds. Tests and CI gates include approach and rolling_dynamics. See [research](ROAD-RESEARCH.md) and git show --stat 8521b02.

## First release verification record (36 units)

The initial ten focused suites passed on bbfd648. During development tools/check.sh completed 48 suites and both smoke launches with zero exit status, before the last straight-line interception changes. Historical tests include the old city, navigation and missions. tests/plain_large_fleet retains its previous 20/36 comparison with committed crossings disabled and adds live-policy checks for every profile. Old absolute encounter counts and a mandatory post-60-second encounter were incompatible with earlier capture. Live checks compare encounters per second and intervals actually reached, active participation, dispatch safety and survival.

- 60 Hz scripted full throttle receives the first warning at 1.92 s, first hit at 3.75 s and capture at 31.28 s. Before the new crossing policy the full-throttle first hit was 8.12 s and capture 32.75 s. Right swerves 32 or 75 ticks after warning both scored a dodge with zero damage through six seconds. A left swerve can hit another car. The slow braking profile ended at 17.90 s after 60 scored contacts.
- At a 27 m/s target the straight profile lasted 39.98 s, changing headings every 17 s lasted 81.23 s, reactive steering survived 120 s with 41.71% damage. Each had 36 moving cruisers and at least 25 simultaneously within 150 m. Minimum individual travel across the three runs was 544.8 m excluding distant dispatch. The longest gap in narrow frontal encounters was 34.17 s. A separate reactive policy avoided all damage for two minutes. These are deterministic tests, not human difficulty measurements.
- From rest, reaching 10/20/28 m/s took the same 43/89/135 ticks. Stops from the first tick at or above those targets went from 2.59/10.17/19.99 m to 3.53/13.80/27.09 m. Half-second handbrake turns reached 40.77/37.72/35.16 degrees, then under one degree after half a second of release. Three 70 m/s relative closing tests passed. Fixed-step two-disc contacts can still bunch or overlap under crowd pressure.
- Terrain probes cover 60 seams, 648 body poses, 1,920 camera samples and negative elevations. Body support is analytic, actual triangle interpolation differs by millimeters. Native Metal captures include 1280×720 and portrait 320×568, 360×800 and 390×844. The latter are desktop viewport simulations. No phone hardware or manual difficulty session. Original screenshots in .checks/drive-base and new ones in .checks/drive-intercept. The capture tool itself writes .checks/dot-tire-pbr/rendered. Drift fixture disables police, full chase warning, dodge and capture sequences use the fleet. Tire protrusion fixed on the reproduced drift frame. Extreme crowd occlusion and other poses remain possible.
- Master-bus recording before final line policy, .checks/drive-detail/mix.wav, 6.014 s stereo 44.1 kHz peak 11931/32767 and RMS 2781. Listened to mono fold-down. Distinct engine, tires and siren, still synthetic. Hardware spatial balance unverified.
- Isolated foreground Apple M2, Metal 4 Forward+, VSync 1, 1920×1080 window, internal scale 1.0. After 120 warmup frames, 3,600 wall-clock post-draw intervals with one scripted 60 Hz tick per frame and normal audio/camera processing. 36-car drift stress had 36 active, 8 hits, 83.24% damage, no restarts, peak 62 puffs, 1,704 marks, 561 draw calls, zero focus losses. 59.98 FPS, mean 16.671 ms, median 16.658, p95 17.719, p99 21.078, max 35.751, one above 33.33. Earlier non-drift baseline before line interception averaged 59.98 FPS, p95 17.218, p99 20.173 with no contacts. No web FPS inference.

## Assets and next work

Keep [vehicle attribution](assets/CREDITS.md) and [bundled notice](assets/74782-license.txt). The zenox3d LaFerrari archive states CC BY-SA 3.0 and listing information says 4.0. Existing adaptation credited under BY-SA 4.0, now with shader finish and wear updates. No trademark or design rights asserted. The police Camaro fan-art archive has a BY 3.0 notice plus non-commercial restriction conflicting with reported BY 4.0. It remains excluded, police geometry is project-authored. No archives changed, scripts executed from assets or new dependencies. Existing official pinned Pages pipeline expressly approved. See the historical HANDOFF for private staging details. Keep the Poly Haven and other notices including legacy environmental credits.

Next test real phones, web audio unlocking and frame tails. Gather novice and experienced player data on warning readability, repeated straight driving and long survival. Improve the low-detail patrol silhouettes, reduce distant crack aliasing and profile smoke overdraw. This is a stylized prototype with repeated procedural terrain, synthetic sound and simplified shading.
