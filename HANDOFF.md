> **Current release** — [Open Asphalt handoff](OPEN-ASPHALT-HANDOFF.md). The cargo and city instructions below are historical. Follow the newer guide for the default game.

# Heist Drift · continuation for Dot

Work only in `~/projects/HeistDrift`. This folder initially had no Git repository. Preserve the four concept images in `visual-references/` and both original ZIPs in Downloads. The user authorized Blender from blender.org for the two car conversions. No other software, dependency, asset or repository download, install or execution has approval. Keep model scripts disabled. Do not use the broken Homebrew Blender wrapper.

## Play now

Run from this folder. The installed engine is Godot 4.8.stable.official.6b1d9928d. Import first after a clean copy so Godot builds the glTF cache. The editor entry is `project.godot` and F5 starts `main.tscn`.

```sh
cd ~/projects/HeistDrift
G=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p .checks
"$G" --headless --path . --log-file .checks/import.log --import
"$G" --path .
```

W accelerates, S brakes then reverses, A/D steer. Arrows work too. Tap Space while turning at speed to initiate slip, release and briefly countersteer. Hold Shift for a rear view. Tab toggles the live map, F3 the police route and sight debug, M mute, R restart current mode, C reset into the other mode, Esc quit. The default 1280 × 720 window uses a 1920 × 1080 design resolution. Append `--resolution 1920x1080` to request the larger window.

Default cargo mode starts at (12,36) in world X,Z heading west. Cross the amber pickup at (-16,36), then get out of sight for 3.25 continuous seconds. A viable route turns right, right, then left. Follow the teal map line to the safehouse (36,-86) and cross its ring after escape. Continuous visible proximity within 5.8 m for 1.25 s ends the run. C starts an immediate chase in the same district where escape ends the run. Tab does not pause.

## Implementation

- `game/main.gd` connects the scene, controls, camera and sound. `game/run.gd` holds the mission and original chase. `game/car.gd` runs fixed 60 Hz planar arcade driving, grip, steering, impacts, two-disc contacts and visual load shift. `game/block.gd` supplies curb and segment tests. The original single-block geometry remains available in logic tests.
- `ai/road_graph.gd` runs A* over visible junctions, `ai/chaser.gd` steers by pure pursuit and controls speed by PID. `ai/pursuit.gd` gates observations, records a last sighting and uses the observed direction for a one-junction sweep. One police unit only. No learned behavior, team roles, heat, traffic, economy or progression.
- `game/chase_camera.gd` handles street, look-back and overview. `game/hud.gd` draws objectives, status, north-up route and frame timing. `game/sound.gd` synthesizes three mono loops locally. `art/` contains original procedural buildings, shader-based wet pavement and windows, original police geometry, player materials, cargo case, marks, spray, debug rendering and rings. `assets/coupe.glb` is the adapted player model.
- Primary target is `visual-references/key-art.webp`. The other images guide pursuit identity, debug view and routing. These are concept images and do not ship as scene assets.

## Native checks

Run from the root with G set as above. After each meaningful change run the import and all tests before continuing. Check logs for script and shader errors even on success. The last import completed, the following headless suite exited 0, and a 120-frame headless startup showed no errors.

```sh
set -e
"$G" --headless --path . --log-file .checks/import.log --import
for test in run routes scene handling mission; do
  "$G" --headless --path . --log-file ".checks/$test.log" --script "res://tests/$test.gd"
done
"$G" --headless --path . --log-file .checks/smoke.log --quit-after 120
```

| Script | Observed result |
| --- | --- |
| run | 40 checks, 0 failures, including sight, capture, escape, route selection, controller and drift |
| routes | 3,000 seeded routes and 300 stationary reports on the original block, 0 failures |
| scene | 20 checks, 0 failures. Simulated Godot key events exercised toggles, drift, restart and a complete district delivery. Camera-to-car segments stayed clear of the square building footprints on that route. |
| handling | 10 checks, 0 failures. At 9, 16, 23 m/s entry, a half-second W + D + Space retained 7.49, 14.30, 21.00 m/s. Slip 37.3°, 37.3°, 35.8°. After 0.5 s recovery including 0.1 s countersteer, heading error was 0.58° at each speed. |
| mission | 11 checks, 0 failures, including 300 district routes, 40 pursuits, occlusion, reacquisition, search, caught, early drop rejection and delivery. Zero-based ticks 122 pickup, 564 escape, 580 delivery. |

A temporary Python translation before Godot was available passed 37 checks, 3,000 routes, four slab cases and four stationary pursuits on the earlier prototype. Those are historical math probes only. The native results above supersede them.

## Rendered validation and remaining work

```sh
"$G" --path . --log-file .checks/capture.log --script res://tests/capture.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/benchmark.log --script res://tests/benchmark.gd
```

Use the capture script only when the user's game window is closed. It writes nine scripted frames under `screenshots/`. A rendered check found and fixed a stretched pickup sign and six audio instances retained on shutdown. The following capture exited cleanly. Repeat for final visuals. The benchmark must run separately in foreground, without switching apps, competing workloads or other play windows. Ignore all earlier performance numbers due to interruptions. Final measurement pending. The benchmark rejects focus loss and wrong dimensions.

## Model sources and boundaries

- [La ferrari 2013 concept restyled](https://blendswap.com/blend/13053), zenox3d. ZIP in `~/Downloads/La ferrari 2013 concept restyled.zip`. Bundled notice says BY-SA 3.0, supplied listing information says 4.0. Original notice preserved in `assets/74782-license.txt`. Adaptation under BY-SA 4.0 per [3.0 section 4(b)](https://creativecommons.org/licenses/by-sa/3.0/legalcode.en). See `assets/CREDITS.md`. Retain attribution, license, changes and share-alike terms with shared adaptations. Do not assume clearance of vehicle design or trademarks.
- [police camero super charger](https://blendswap.com/blend/12112), redwind33556, based on Chris Plush's CG Masters tutorial. ZIP in `~/Downloads/police camero super charger.zip`. Supplied listing says BY 4.0. Bundled BY 3.0 notice explicitly prohibits commercial use as Fan Art. Two embedded text blocks were not executed. Do not distribute the private evaluation or use it as a production asset without resolving rights. Play uses original police geometry.
- Official Blender 4.5.18 LTS for Apple Silicon is installed only at `.tools/Blender.app`. The Blender Foundation checksum and Apple signature were verified. The original ZIPs remain unchanged. Local staging is under `.checks/raw/player` and `.checks/raw/police`. Conversion scripts are under `tools/`. Use factory settings, offline mode, disabled auto-execution and use_scripts=False. Keep all of `.checks` and `.tools` private and out of exports.
- Read-only GitHub research, no third-party code integrated. See research notes in the project documentation.

## Gaps and next work

This is an arcade vertical slice. Scripted runs do not validate human steering feel or sound quality. The user's prior manual run was on the earlier prototype. The traffic-free district uses repeated storefronts and a bounded grid. Reflections approximate facades and light pools. Camera checks cover buildings on the test route, not every prop or heading. Search is short and police can pivot tightly. Validate real keyboard play at corners, long sessions, different machines and audio balance. Check release rights before publishing. Next priorities are control feedback from human play, material and district variation, perimeter behavior and broader search tests. Do not claim a finished game, photorealism or sustained 60 FPS.
