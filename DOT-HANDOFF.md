# Heist Drift — continuation 2026-12-28

The original `HANDOFF.md` is preserved byte-for-byte and remains the authority on controls, baseline architecture, asset notices and license restrictions. This is a local Godot 4.8 arcade vertical slice, not photorealistic or a finished game. No Git repository was initialized, no downloads/installs or external code were introduced, no embedded model scripts were executed. The original police model remains procedural, not the quarantined fan-art asset. No files outside this project were modified by this continuation.

## Play the verified build

```sh
cd ~/projects/HeistDrift
G=/Applications/Godot.app/Contents/MacOS/Godot
"$G" --path .
```

W / S accelerator and brake-reverse, A / D steering, Space drift, Shift look back, Tab map, F3 police debug, C alternate mode, R restart, M mute, Esc exit. Default 1280×720. `--resolution 1920x1080` requests full 1080p. Cargo pickup → lose sight for 3.25 s → safehouse. The original defensive pursuit/capture state machine and driving model are unchanged. Immediate chase mode now shows no cargo case. Drift score is an optional arcade challenge, not a requirement to deliver cargo: clean slip accrues an unbanked chain; a 0.55 s recovery banks it once; wall/vehicle impact before bank forfeits the chain. Banked points and best chain persist only for the current attempt.

## Staged changes

1. `art/city.gd`, `art/facade.gdshaderinc`, `art/asphalt.gdshader`, `game/chase_camera.gd`: distinct storefront panels, canopies and trim; elevated transit deck and transverse supports outside driveable footprints; restrained nighttime lighting, road marks and broad wet reflection tuning; shorter/low follow camera with clearance retained. Existing city geometry remains a procedural grid.
2. `art/coachwork.gdshader`, `art/coupe.gd`, `art/vehicle.gd`: less aliased body highlights, darker glazing, original rear wing/trim/diffuser and cruiser grille; no changes to the imported car binary or asset notices. `game/run.gd`, `game/hud.gd`: drift feedback and final score. `game/main.gd`: remove cargo from alternate chase mode. `tests/continuation.gd`: scoring regression (clean release and one-time banking, idle, collision and restart) plus 1,792 curb-constrained camera poses through junctions/perimeter, including deck-height guard. It does not ray-test every street prop.
3. Final render: all nine capture frames regenerated in `screenshots/` (1280×720). The pursuit, drift, pickup, cruiser, search, escape, delivered, caught and district frames were inspected; captured HUD shows actual drift chain and mission states. The original captures and changed originals are backed up in `.checks/dot-original/`. Final contact sheet is `.checks/dot-final/contact-sheet.jpg`.

## Native gates

Baseline and each stage passed existing native gates; final run included added tests. Godot version 4.8.stable.official.6b1d9928d. No `SCRIPT ERROR`, `SHADER ERROR` or `ERROR:` found in final gate/capture/benchmark logs. All original test scripts remain unchanged.

- `run`: 40 checks, 0 failures
- `routes`: 3,000 seeded routes and 300 stationary reports, 0 failures
- `scene`: 20 checks, 0 failures (simulated keyboard input completes mission)
- `handling`: 10 checks, 0 failures; identical 9/16/23 m/s drift retention and 0.58° recovered heading as baseline
- `mission`: 11 checks, 0 failures; exact ticks 122 pickup, 564 escape, 580 delivery
- `continuation`: 9 checks, 0 failures; 1,792 camera poses, 0 footprint obstruction, 0 out-of-perimeter, 0 deck-height conflict
- 120-frame headless smoke passed; all nine final rendered captures exited cleanly

```sh
mkdir -p .checks/future
"$G" --headless --path . --log-file .checks/future/import.log --import
for t in run routes scene handling mission continuation; do
  "$G" --headless --path . --log-file ".checks/future/$t.log" --script "res://tests/$t.gd" || exit $?
done
"$G" --headless --path . --log-file .checks/future/smoke.log --quit-after 120
# After the play window is closed; capture and benchmark separately.
"$G" --path . --log-file .checks/future/capture.log --script res://tests/capture.gd
"$G" --path . --resolution 1920x1080 --log-file .checks/future/benchmark.log --script res://tests/benchmark.gd
```

## Measured foreground benchmark

Actual final build on the user's Apple M2, Metal 4.0 Forward+. Rendered capture process exited before benchmark; no other HeistDrift game process identified, no focus-changing actions or competing work performed during timed run. A pre-existing idle Godot process (cwd `/`, no project arguments) was left untouched. Existing benchmark confirmed focused 1920×1080 window, 3D scale 1.00, VSync mode 1. Two scripted deliveries, 1,162 measured frames. **59.95 FPS**, mean 16.68 ms, median 16.66 ms, p95 17.57 ms, p99 17.98 ms, maximum 35.76 ms, one frame over 33.33 ms, zero focus losses. Exit 0. Raw logs `.checks/dot-final/benchmark.log` and `.checks/dot-final/*.log`.

This is a short VSync-limited scripted route, not a sustained thermal test, worst-case stress test, human-control test or guarantee of 60 FPS on all machines/releases. The new graphics are not equivalent to `visual-references/key-art.webp`: buildings and police remain low-poly and repetitive, car reflections and wet roads are stylized approximations, layout is open and traffic-free, character of the city still needs more variation. Caught/delivered are scripted state checks; the user should independently play before further gameplay tuning. Priority: real keyboard feel and corner recovery; improve intersection silhouette/material separation and visible street clutter without adding obstacles outside the existing collision model; more local pursuit/search scenarios and long-running profiling before considering extra units or traffic. Do not change police asset clearance or distribute original/private `.checks`/`.tools` content. Preserve the existing notices and all concept references. No new dependency or third-party asset without specific approval.
